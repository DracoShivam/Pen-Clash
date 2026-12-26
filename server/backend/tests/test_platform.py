"""Profiles, catalog, remote config, ops, limits and settings."""

import json
import re

import pytest
from sqlalchemy.exc import OperationalError

from app.config import Settings
from app.security import make_join_ticket, verify_join_ticket
from app.services.remote_config import bucket
from tests.conftest import ADMIN_TOKEN, CATALOG, error_code, room_match

# openssl dgst -sha256 -hmac penfight-test-secret  over  match-0001|player-0001|0|1893456000
TICKET_VECTOR = "1893456000.9783327beb83c74a52f192601fbcfb091b5ffd741dcca1012f8bd73667ff302a"
ADMIN = {"X-Admin-Token": ADMIN_TOKEN}


def test_profile(new_player):
    player = new_player()
    body = {"name": "  Ink   Lord ", "selected_pen_id": "classic", "selected_skin_id": "ink"}
    profile = player.patch("/v1/players/me", body).json()
    assert (profile["name"], profile["selected_pen_id"]) == ("Ink Lord", "classic")
    assert error_code(player.patch("/v1/players/me", {"selected_pen_id": "tank"})) == "not_owned"
    assert error_code(player.patch("/v1/players/me", {"selected_pen_id": "ink"})) == "unknown_item"
    for name in ("ab", "x" * 17, "<script>", "a\u202eevil"):
        assert error_code(player.patch("/v1/players/me", {"name": name})) == "invalid_name"
    assert error_code(player.patch("/v1/players/me", {"name": "sh1t pen"})) == "name_not_allowed"
    assert player.get("/v1/players/me").json()["name"] == "Ink Lord"


def test_catalog_is_public_and_cacheable(client):
    response = client.get("/v1/catalog")
    assert response.json() == CATALOG
    cached = client.get("/v1/catalog", headers={"If-None-Match": response.headers["etag"]})
    assert cached.status_code == 304 and cached.content == b""
    assert client.get("/v1/catalog/version").json() == {"version": "testcatalog"}


def put_config(client, **body):
    return client.put("/admin/config", json={"expected_version": 0, **body}, headers=ADMIN)


def test_remote_config_shape_and_versions(client):
    empty = client.get("/v1/config")
    assert empty.json() == {"rules": {}, "physics": {}, "feel": {}}
    assert empty.headers["x-config-version"] == "0"
    overrides = {"rules": {"turn_time": 15, "coins_win": 100}}
    assert put_config(client, overrides=overrides).json()["version"] == 1
    live = client.get("/v1/config")
    assert live.json() == {**overrides, "physics": {}, "feel": {}}
    assert live.headers["x-config-version"] == "1"
    assert error_code(put_config(client, overrides={})) == "stale_version"


def test_remote_config_changes_match_rewards(client, new_player, report):
    put_config(client, overrides={"rules": {"coins_win": 100}})
    match_id = room_match(new_player(), new_player())[0]["match_id"]
    assert report(match_id).json()["coins_awarded"] == [120, 25]


def test_remote_config_is_validated_and_admin_only(client):
    body = {"expected_version": 0, "overrides": {}}
    for headers in ({}, {"X-Admin-Token": "wrong"}):
        response = client.put("/admin/config", json=body, headers=headers)
        assert response.status_code == 401 and error_code(response) == "not_admin"
    assert error_code(put_config(client, overrides={"cheats": {}})) == "invalid_request"
    assert error_code(put_config(client, overrides={"rules": {"a": [1]}})) == "invalid_request"
    assert (
        error_code(put_config(client, overrides={"rules": {"coins_win": -1}})) == "invalid_reward"
    )
    half = [{"name": "x", "variants": [{"name": "a", "weight": 50}]}]
    assert error_code(put_config(client, overrides={}, experiments=half)) == "invalid_experiment"


def test_experiments_are_stable_per_player(client, new_player):
    variants = [
        {"name": "control", "weight": 50},
        {"name": "strong", "weight": 50, "overrides": {"feel": {"shake": 2.0}}},
    ]
    put_config(client, overrides={}, experiments=[{"name": "shake", "variants": variants}])
    seen = set()
    for player in (new_player() for _ in range(12)):
        expected = "control" if bucket("shake", player.id) < 50 else "strong"
        response = player.get("/v1/config")
        assert response.headers["x-config-experiments"] == f"shake={expected}"
        assert response.json()["feel"] == ({"shake": 2.0} if expected == "strong" else {})
        seen.add(expected)
    assert seen == {"control", "strong"}
    assert client.get("/v1/config").json()["feel"] == {}


def test_ops_endpoints(client):
    assert client.get("/healthz").json() == {"status": "ok"}
    assert client.get("/readyz").json()["status"] == "ready"
    client.get("/v1/rooms/SECRET")
    text = client.get("/metrics").text
    assert 'route="/v1/rooms/{code}",status="401"' in text and "SECRET" not in text
    assert "penfight_game_servers_active 0" in text


def test_request_ids_and_error_envelope(client):
    echoed = client.get("/healthz", headers={"X-Request-Id": "my-request-1"})
    assert echoed.headers["x-request-id"] == "my-request-1"
    replaced = client.get("/healthz", headers={"X-Request-Id": "bad id!"})
    assert re.fullmatch("[0-9a-f]{32}", replaced.headers["x-request-id"])
    assert error_code(client.get("/nope")) == "not_found"
    assert error_code(client.delete("/healthz")) == "method_not_allowed"
    assert (
        "access-control-allow-origin"
        not in client.get("/healthz", headers={"Origin": "https://evil.example"}).headers
    )


def test_unexpected_errors_do_not_leak(client, new_player, monkeypatch):
    player = new_player()
    monkeypatch.setattr("app.services.economy.wallet", lambda *_: 1 / 0)
    response = player.get("/v1/wallet")
    assert response.status_code == 500 and error_code(response) == "internal_error"
    assert "ZeroDivision" not in response.text and response.headers["x-request-id"]


def test_database_trouble_is_retryable(client, new_player, monkeypatch):
    player = new_player()

    def deadlock(*_):
        raise OperationalError("SELECT secret", {}, Exception("deadlock detected"))

    monkeypatch.setattr("app.services.economy.wallet", deadlock)
    response = player.get("/v1/wallet")
    assert response.status_code == 503 and error_code(response) == "database_busy"
    assert response.headers["retry-after"] == "1" and "secret" not in response.text


def test_rate_limits(make_client, new_player):
    client = make_client(rate_limit_player_per_min=5)
    noisy, quiet = new_player(on=client), new_player(on=client)
    codes = [noisy.get("/v1/wallet").status_code for _ in range(7)]
    assert codes == [200] * 5 + [429] * 2
    limited = noisy.get("/v1/wallet")
    assert error_code(limited) == "rate_limited" and int(limited.headers["retry-after"]) >= 1
    assert quiet.get("/v1/wallet").status_code == 200

    client = make_client(rate_limit_login_per_min=2)
    logins = [
        client.post("/v1/auth/guest", json={"device_id": f"device-number-{n:06d}"}).status_code
        for n in range(3)
    ]
    assert logins == [200, 200, 429]
    client = make_client(rate_limit_ip_per_min=1)
    assert [client.get("/v1/catalog").status_code for _ in range(2)] == [200, 429]
    assert client.get("/healthz").status_code == 200


def test_body_limit(client):
    huge = json.dumps({"device_id": "x" * 100_000})
    response = client.post("/v1/auth/guest", content=huge)
    assert response.status_code == 413 and error_code(response) == "body_too_large"


def test_unset_environment_means_production():
    with pytest.raises(RuntimeError, match="JWT_SECRET"):
        Settings.from_env({})
    with pytest.raises(RuntimeError, match="FAKE_IAP"):
        Settings.from_env({"DATABASE_URL": "postgresql://db/penfight"})
    assert Settings.from_env({"PENFIGHT_ENV": "development"}).fake_iap_enabled


def test_production_refuses_unsafe_settings():
    with pytest.raises(RuntimeError) as error:
        Settings.from_env({"PENFIGHT_ENV": "production"})
    for name in ("JWT_SECRET", "SERVER_SECRET", "ADMIN_TOKEN", "FAKE_IAP", "Postgres"):
        assert name in str(error.value)
    good = {
        "PENFIGHT_ENV": "production",
        "PENFIGHT_JWT_SECRET": "a" * 40,
        "PENFIGHT_SERVER_SECRET": "b" * 40,
        "PENFIGHT_ADMIN_TOKEN": "c" * 40,
        "PENFIGHT_FAKE_IAP_ENABLED": "false",
        "PENFIGHT_REGIONS": "eu-west,us-east",
        "DATABASE_URL": "postgresql://db/penfight",
    }
    assert Settings.from_env(good).regions == ("eu-west", "us-east")
    with pytest.raises(RuntimeError, match="differ"):
        Settings.from_env({**good, "PENFIGHT_ADMIN_TOKEN": "a" * 40})


def test_join_ticket_vector():
    """Published in README.md and checked by tests/test_backend_ticket.gd."""
    ticket = make_join_ticket("penfight-test-secret", "match-0001", "player-0001", 0, 1893456000)
    assert ticket == TICKET_VECTOR
    ok = ("penfight-test-secret", ticket, "match-0001", "player-0001", 0)
    assert verify_join_ticket(*ok, now=1893455999)
    assert not verify_join_ticket(*ok, now=1893456000)
    for bad in ("", ".", "abc", ticket[:-1] + "x", "1893456001." + ticket.split(".")[1]):
        assert not verify_join_ticket(ok[0], bad, *ok[2:], now=0)
