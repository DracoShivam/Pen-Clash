import time

import jwt
import pytest

from app.security import JWT_AUDIENCE, JWT_ISSUER, make_access_token
from tests.conftest import Api, error_code


def forged(claims_changes, secret, algorithm="HS256"):
    claims = {
        "sub": "x", "iss": JWT_ISSUER, "aud": JWT_AUDIENCE, "exp": int(time.time()) + 60,
        **claims_changes,
    }  # fmt: skip
    return jwt.encode(claims, secret, algorithm=algorithm)


def test_same_device_gets_same_player(client):
    first = Api(client, "device-aaaaaaaaaaaaaaaa")
    again = Api(client, "device-aaaaaaaaaaaaaaaa")
    other = Api(client, "device-bbbbbbbbbbbbbbbb")
    assert first.id == again.id != other.id
    assert first.tokens["is_new_player"] and not again.tokens["is_new_player"]
    assert first.wallet() == {"coins": 300, "gems": 0}  # starting balance paid once


def test_short_device_id_is_refused(client):
    response = client.post("/v1/auth/guest", json={"device_id": "short"})
    assert response.status_code == 422 and error_code(response) == "invalid_request"


def test_refresh_rotates_and_reuse_revokes_the_session(client, new_player):
    first = new_player().tokens["refresh_token"]
    second = client.post("/v1/auth/refresh", json={"refresh_token": first}).json()["refresh_token"]
    assert second != first
    stolen = client.post("/v1/auth/refresh", json={"refresh_token": first})
    assert stolen.status_code == 401 and error_code(stolen) == "refresh_token_reused"
    after = client.post("/v1/auth/refresh", json={"refresh_token": second})
    assert after.status_code == 401 and error_code(after) == "invalid_refresh_token"


def test_logout_and_expired_refresh_token(client, new_player, make_client):
    token = new_player().tokens["refresh_token"]
    assert client.post("/v1/auth/logout", json={"refresh_token": token}).status_code == 204
    assert client.post("/v1/auth/refresh", json={"refresh_token": token}).status_code == 401
    short = make_client(refresh_token_ttl_s=0)
    token = new_player(on=short).tokens["refresh_token"]
    assert short.post("/v1/auth/refresh", json={"refresh_token": token}).status_code == 401


def test_refresh_tokens_are_stored_hashed(client, new_player, settings):
    token = new_player().tokens["refresh_token"]
    with client.app.state.container.engine.connect() as db:
        rows = db.exec_driver_sql("SELECT * FROM refresh_tokens").all()
    assert rows and token not in str(rows)


def test_bad_access_tokens(client, new_player, settings):
    player = new_player()
    good = settings.jwt_secret
    cases = {
        make_access_token(good, player.id, ttl_s=-5): "token_expired",
        forged({"sub": player.id}, "some-other-secret-that-is-long-enough"): "invalid_token",
        forged({"sub": player.id}, None, "none"): "invalid_token",
        forged({"sub": player.id, "aud": "other"}, good): "invalid_token",
        forged({"sub": "nobody"}, good): "invalid_token",
        "garbage": "invalid_token",
    }
    for token, code in cases.items():
        response = client.get("/v1/wallet", headers={"Authorization": f"Bearer {token}"})
        assert response.status_code == 401 and error_code(response) == code


PLAYER_ENDPOINTS = [
    ("GET", "/v1/players/me"), ("PATCH", "/v1/players/me"), ("GET", "/v1/leaderboard"),
    ("GET", "/v1/wallet"), ("GET", "/v1/wallet/ledger"), ("GET", "/v1/inventory"),
    ("POST", "/v1/store/purchase"), ("POST", "/v1/iap/validate"),
    ("POST", "/v1/rooms"), ("GET", "/v1/rooms/ABCDEF"), ("POST", "/v1/rooms/ABCDEF/join"),
    ("POST", "/v1/rooms/ABCDEF/ready"), ("POST", "/v1/rooms/ABCDEF/leave"),
    ("POST", "/v1/matchmaking/tickets"), ("GET", "/v1/matchmaking/tickets/" + "a" * 32),
    ("DELETE", "/v1/matchmaking/tickets/" + "a" * 32), ("GET", "/v1/matches/current"),
    ("POST", "/v1/auth/link/google"), ("POST", "/v1/auth/link/apple"),
]  # fmt: skip


@pytest.mark.parametrize(("method", "path"), PLAYER_ENDPOINTS)
def test_player_endpoints_need_a_token(client, method, path):
    response = client.request(method, path)
    assert response.status_code == 401 and error_code(response) == "not_authenticated"


def test_account_linking_is_a_documented_501(new_player):
    response = new_player().post("/v1/auth/link/google", {"id_token": "x"})
    assert response.status_code == 501 and error_code(response) == "not_implemented"
