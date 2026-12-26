"""Hostile and unlucky callers: bad input, bad tokens, other people's things, races."""

import json
import random
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

import jwt
import pytest
from sqlalchemy import func, select, update

from app.models import Match, PlayerStats, QueueTicket, RefreshToken, Room
from app.network import client_network
from app.security import JWT_AUDIENCE, JWT_ISSUER, hmac_hex
from app.services.remote_config import bucket
from tests.conftest import (
    ADMIN_TOKEN,
    CATALOG,
    SERVER_SECRET,
    Api,
    error_code,
    queue_match,
    room_match,
    sign,
)

JSON = {"Content-Type": "application/json"}
TICKETS = "/v1/matchmaking/tickets"


def together(*calls):
    """Runs all calls at the same moment; returns their results in order."""
    barrier = Barrier(len(calls))

    def run(call):
        barrier.wait(10)
        return call()

    with ThreadPoolExecutor(len(calls)) as pool:
        return list(pool.map(run, calls))


def sessions(client):
    return client.app.state.container.sessions


def live_matches(client) -> int:
    with sessions(client)() as db:
        return db.scalar(select(func.count()).select_from(Match).where(Match.status == "live"))


# --- Load and races -----------------------------------------------------------


def test_a_burst_far_above_the_thread_pool_is_served(client, new_player):
    """Without ConcurrencyMiddleware this burst blocks itself for minutes, then 5xx."""
    player = new_player()
    started = time.monotonic()
    replies = together(*[lambda: player.get("/v1/wallet")] * 60)
    assert {r.status_code for r in replies} == {200}
    assert time.monotonic() - started < 10


def test_many_different_purchases_spend_each_coin_once(new_player):
    player = new_player()
    replies = together(*[lambda: player.buy("lancer")] * 10, *[lambda: player.buy("tank")] * 10)
    assert [r.status_code for r in replies].count(200) == 1
    assert player.wallet()["coins"] == sum(row["delta"] for row in player.ledger()) >= 0


def test_racing_refreshes_have_one_winner_and_revoke_the_session(client, new_player):
    body = {"refresh_token": new_player().tokens["refresh_token"]}
    replies = together(*[lambda: client.post("/v1/auth/refresh", json=body)] * 2)
    winner, loser = sorted(replies, key=lambda r: r.status_code)
    assert (winner.status_code, loser.status_code) == (200, 401)
    assert error_code(loser) == "refresh_token_reused"
    renewed = {"refresh_token": winner.json()["refresh_token"]}
    assert client.post("/v1/auth/refresh", json=renewed).status_code == 401


def test_logout_racing_refresh_leaves_no_usable_token(client, new_player):
    for _ in range(5):
        body = {"refresh_token": new_player().tokens["refresh_token"]}
        together(
            lambda body=body: client.post("/v1/auth/refresh", json=body),
            lambda body=body: client.post("/v1/auth/logout", json=body),
        )
    with sessions(client)() as db:
        usable = RefreshToken.used_at.is_(None) & RefreshToken.revoked_at.is_(None)
        assert db.scalar(select(func.count()).select_from(RefreshToken).where(usable)) == 0


def test_first_login_from_one_device_twice_at_once(client):
    login = lambda: client.post("/v1/auth/guest", json={"device_id": "same-device-0000001"})  # noqa: E731
    replies = [r.json() for r in together(*[login] * 6)]
    assert len({r["player_id"] for r in replies}) == 1
    assert [r["is_new_player"] for r in replies].count(True) == 1


def test_two_sessions_of_one_player_share_one_ticket(client, new_player):
    player = new_player()
    replies = together(*[lambda: player.post(TICKETS, {})] * 6)
    assert len({r.json()["ticket_id"] for r in replies}) == 1
    assert {r.json()["status"] for r in replies} == {"queued"}  # never paired with oneself


def test_parallel_room_creation_opens_one_room(new_player):
    player = new_player()
    replies = together(*[lambda: player.post("/v1/rooms", {})] * 6)
    assert len({r.json()["code"] for r in replies}) == 1


def test_race_for_the_last_seat(new_player):
    host, a, b = new_player(), new_player(), new_player()
    code = host.post("/v1/rooms", {}).json()["code"]
    replies = together(*[lambda p=p: p.post(f"/v1/rooms/{code}/join") for p in (a, b)])
    assert sorted(r.status_code for r in replies) == [200, 409]
    assert len(host.get(f"/v1/rooms/{code}").json()["players"]) == 2


def test_hosts_joining_each_others_rooms_at_once(new_player):
    a, b = new_player(), new_player()
    codes = [p.post("/v1/rooms", {}).json()["code"] for p in (a, b)]
    replies = together(
        lambda: a.post(f"/v1/rooms/{codes[1]}/join"), lambda: b.post(f"/v1/rooms/{codes[0]}/join")
    )
    assert sorted(r.status_code for r in replies) == [200, 409]


def test_racing_identical_results_pay_once(new_player, report):
    a, b = new_player(), new_player()
    match_id = queue_match(a, b)[0]["match_id"]
    replies = [r.json() for r in together(*[lambda: report(match_id)] * 6)]
    assert [r["duplicate"] for r in replies].count(False) == 1
    assert len({json.dumps({**r, "duplicate": None}) for r in replies}) == 1
    assert (a.wallet()["coins"], b.wallet()["coins"]) == (370, 325)


def test_racing_different_results_accept_one(new_player, report):
    a, b = new_player(), new_player()
    match_id = queue_match(a, b)[0]["match_id"]
    replies = together(*[lambda s=s: report(match_id, winner_seat=s) for s in (0, 1)])
    assert sorted(r.status_code for r in replies) == [200, 409]
    assert a.wallet()["coins"] + b.wallet()["coins"] == 600 + 50 + 15 + 30


def test_one_receipt_raced_by_two_players(new_player):
    body = {"platform": "fake", "product_id": "coins_small", "receipt": "fake:coins_small:tx9"}
    players = new_player(), new_player()
    replies = together(
        *[lambda p=p: p.post("/v1/iap/validate", body, uuid.uuid4().hex) for p in players]
    )
    assert sorted(r.status_code for r in replies) == [200, 409]
    assert sum(p.wallet()["coins"] for p in players) == 1100


# --- Tokens -------------------------------------------------------------------


def test_token_edge_cases(client, new_player, settings):
    player, now = new_player(), int(time.time())
    base = {"sub": player.id, "iss": JWT_ISSUER, "aud": JWT_AUDIENCE, "exp": now + 60}

    def encode(changes, algorithm="HS256"):
        claims = {k: v for k, v in {**base, **changes}.items() if v is not None}
        return jwt.encode(claims, settings.jwt_secret, algorithm=algorithm)

    head, body, signature = encode({}).split(".")
    other_body = encode({"sub": new_player().id}).split(".")[1]
    bad = [
        encode({"nbf": now + 600}), encode({"iat": now + 600}), encode({"exp": None}),
        encode({"iss": "evil"}), encode({"sub": None}), encode({}, "HS512"),
        f"{head}.{other_body}.{signature}", f"{head}.{body}.", f"{head}.{body}", "",
        player.tokens["refresh_token"],  # a refresh token is not an access token
    ]  # fmt: skip
    for token in bad:
        reply = client.get("/v1/wallet", headers={"Authorization": f"Bearer {token}"})
        assert reply.status_code == 401, token
    assert client.get("/v1/wallet", headers={"Authorization": b"Bearer \xff"}).status_code == 401
    # ... and an access token is not a refresh token.
    swapped = {"refresh_token": player.tokens["access_token"]}
    assert client.post("/v1/auth/refresh", json=swapped).status_code in (401, 422)
    assert client.post("/v1/auth/refresh", json={"refresh_token": "x" * 64}).status_code == 401
    # A valid token of a player who no longer exists.
    gone = client.get("/v1/wallet", headers={"Authorization": f"Bearer {encode({'sub': 'gone'})}"})
    assert gone.status_code == 401
    assert client.get("/v1/wallet", headers={"Authorization": f"Bearer {encode({})}"}).is_success


# --- Input --------------------------------------------------------------------


@pytest.mark.parametrize(
    ("content", "content_type", "status"),
    [
        (b"", "application/json", 422), (b"{", "application/json", 422),
        (b"[]", "application/json", 422), (b"null", "application/json", 422),
        (b"\xff\xfe", "application/json", 422), (b'{"device_id": 5}', "application/json", 422),
        (b'{"device_id": "\\ud800aaaaaaaaaaaaaaaaaaa"}', "application/json", 422),
        (b'{"device_id": "aaaaaaaaaaaaaaaaaaaa", "admin": true}', "application/json", 422),
        (b"device_id=aaaaaaaaaaaaaaaaaaaa", "application/x-www-form-urlencoded", 422),
        (b"[" * 50_000, "application/json", None),
    ],
)  # fmt: skip
def test_bad_bodies(client, content, content_type, status):
    reply = client.post(
        "/v1/auth/guest", content=content, headers={"Content-Type": content_type}
    )
    assert error_code(reply)
    assert reply.status_code == status or (status is None and 400 <= reply.status_code < 500)


@pytest.mark.parametrize("price", [-1, 1.5, "abc", None, True, 10**30, float("nan")])
def test_expected_price_is_never_trusted(new_player, price):
    player = new_player()
    raw = json.dumps({"item_id": "lancer", "currency": "coins", "expected_price": price})
    headers = {**player.headers, **JSON, "Idempotency-Key": "price-test-1"}
    reply = player.client.post("/v1/store/purchase", content=raw, headers=headers)
    if price is None:  # not sent = no opinion
        assert reply.json()["price"] == 200
    else:
        assert reply.status_code in (409, 422) and player.wallet()["coins"] == 300


@pytest.mark.parametrize("key", ["short", "x" * 81, "with space", "tab\tinside"])
def test_bad_idempotency_keys(new_player, key):
    assert new_player().buy("lancer", key=key).status_code == 422


@pytest.mark.parametrize(
    "path",
    ["/v1/rooms/AAAAA%00", "/v1/rooms/AAAAA%F0", "/v1/rooms/ABCDEFG", f"{TICKETS}/{'%00' * 32}",
     f"{TICKETS}/{'z' * 32}", "/v1/wallet/ledger?limit=0", "/v1/wallet/ledger?limit=101",
     "/v1/wallet/ledger?limit=x", "/v1/leaderboard?limit=-1"],
)  # fmt: skip
def test_bad_paths_and_queries(new_player, path):
    assert new_player().get(path).status_code == 422


def test_names_of_the_world(new_player):
    player = new_player()
    for name in ("शिवम", "José", "李小龙", "Ünal_7", "O'Neil", "สมชาย", "１２３"):
        assert player.patch("/v1/players/me", {"name": name}).status_code == 200, name
    blank = "\u3164" * 4  # a "letter" that draws nothing
    for name in (blank, "\u115f\u1160\u115f", "a\u200bbc", "Z" + "\u0335" * 9, "   ", "", "...",
                 "a\x00bc", "ab\ncd<", "\u0301abc", "👍👍👍", "\ufdfa" * 16):  # fmt: skip
        assert error_code(player.patch("/v1/players/me", {"name": name})) == "invalid_name", name
    assert player.patch("/v1/players/me", {"name": "x" * 65}).status_code == 422
    assert player.patch("/v1/players/me", {"rating": 9999}).status_code == 422


# --- Other people's things ----------------------------------------------------


def test_guessing_ids_reveals_and_changes_nothing(new_player):
    owner, guest, thief = new_player(), new_player(), new_player()
    code = owner.post("/v1/rooms", {}).json()["code"]
    guest.post(f"/v1/rooms/{code}/join")
    for reply in (
        thief.get(f"/v1/rooms/{code}"), thief.post(f"/v1/rooms/{code}/ready", {}),
        thief.post(f"/v1/rooms/{code}/leave"),
    ):  # fmt: skip
        assert reply.status_code == 404 and error_code(reply) == "unknown_room"
    assert len(owner.get(f"/v1/rooms/{code}").json()["players"]) == 2
    waiting = new_player()
    path = f"{TICKETS}/{waiting.post(TICKETS, {}).json()['ticket_id']}"
    assert (thief.get(path).status_code, thief.delete(path).status_code) == (404, 404)
    assert waiting.get(path).json()["status"] == "queued"
    owner.buy("lancer", key="shared-key-0001")
    assert "lancer" not in thief.get("/v1/inventory").json()["item_ids"]
    assert thief.wallet()["coins"] == 300 and len(thief.ledger()) == 1


def test_one_key_cannot_serve_two_endpoints(new_player):
    player = new_player()
    assert player.buy("lancer", key="one-key-0001").status_code == 200
    receipt = {"platform": "fake", "product_id": "coins_small", "receipt": "fake:coins_small:t"}
    reply = player.post("/v1/iap/validate", receipt, "one-key-0001")
    assert reply.status_code == 422 and error_code(reply) == "idempotency_key_reused"
    assert player.wallet()["coins"] == 100


def test_price_change_between_retries_keeps_the_first_answer(client, new_player):
    player = new_player()
    first = player.buy("lancer", key="price-change-1")
    client.app.state.container.catalog.items["lancer"]["price_coins"] = 1
    assert player.buy("lancer", key="price-change-1").json() == first.json()
    assert player.wallet()["coins"] == 100


# --- Results ------------------------------------------------------------------


def test_signature_is_bound_to_body_and_match(client, new_player, report):
    first = queue_match(new_player(), new_player())[0]["match_id"]
    second = queue_match(new_player(), new_player())[0]["match_id"]
    raw = json.dumps(
        {"winner_seat": 0, "scores": [2, 1], "rounds": 3, "duration_s": 60, "forfeit": False}
    ).encode()

    def send(match_id, body, signature):
        headers = {"X-Signature": signature}
        return client.post(f"/internal/matches/{match_id}/result", content=body, headers=headers)

    good = sign(first, raw)
    stolen = send(second, raw, good)  # another match's valid signature
    assert stolen.status_code == 401 and error_code(stolen) == "bad_signature"
    assert send(first, raw.replace(b"[2, 1]", b"[9, 1]"), good).status_code == 401
    assert send(first, raw, hmac_hex(SERVER_SECRET, raw)).status_code == 401
    assert send(first, raw, good[:-1]).status_code == 401
    assert send(first, raw, "é".encode()).status_code == 401
    assert send(first, b"", sign(first, b"")).status_code == 422
    assert send(first, raw.replace(b"60", b"NaN"), sign(first, raw.replace(b"60", b"NaN"))).status_code == 422  # noqa: E501
    assert send("a%00b", raw, "x").status_code == 422
    assert send(first, raw, good).status_code == 200


def test_ratings_stay_in_range(new_player, report):
    king, beggar = new_player(rating=0), new_player(rating=5)
    match_id = queue_match(king, beggar)[0]["match_id"]
    assert report(match_id, winner_seat=1).json()["ratings"] == [0, 21]


def test_mutual_forfeit_pays_nobody(new_player, report):
    match_id = queue_match(new_player(), new_player())[0]["match_id"]
    reply = report(match_id, winner_seat=-1, scores=[3, 3], forfeit=True).json()
    assert reply["coins_awarded"] == [0, 0]


# --- Matchmaking --------------------------------------------------------------


def test_repeating_join_after_a_lost_answer_returns_the_match(client, new_player, report):
    a, b = new_player(), new_player()
    a.post(TICKETS, {})
    first = b.post(TICKETS, {}).json()  # pretend this answer never arrived
    again = b.post(TICKETS, {}).json()
    assert again["status"] == "matched"
    assert (again["ticket_id"], again["allocation"]) == (first["ticket_id"], first["allocation"])
    assert a.post(TICKETS, {}).json()["allocation"]["match_id"] == first["allocation"]["match_id"]
    assert live_matches(client) == 1
    report(first["allocation"]["match_id"])  # after the match, joining means a new ticket
    fresh = b.post(TICKETS, {}).json()
    assert fresh["status"] == "queued" and fresh["ticket_id"] != first["ticket_id"]


def test_an_old_ticket_does_not_keep_its_waiting_time(client, new_player):
    player = new_player()
    old = player.post(TICKETS, {}).json()["ticket_id"]
    with sessions(client).begin() as db:
        hour_ago = time.time() - 3600
        db.execute(update(QueueTicket).values(created_at=hour_ago, last_seen_at=hour_ago))
    fresh = player.post(TICKETS, {}).json()
    assert fresh["ticket_id"] != old and fresh["rating_window"] == 100


def test_joining_a_room_leaves_the_queue(new_player):
    host, player, other = new_player(), new_player(), new_player()
    code = host.post("/v1/rooms", {}).json()["code"]
    ticket = player.post(TICKETS, {}).json()["ticket_id"]
    for _ in range(2):  # joining twice is harmless
        assert player.post(f"/v1/rooms/{code}/join").status_code == 200
    assert other.post(TICKETS, {}).json()["status"] == "queued"
    assert player.get(f"{TICKETS}/{ticket}").json()["status"] == "cancelled"
    assert player.delete(f"{TICKETS}/{ticket}").status_code == 204


def test_leaving_the_queue_while_being_matched(client, new_player):
    for _ in range(5):
        a, b = new_player(), new_player()
        path = f"{TICKETS}/{a.post(TICKETS, {}).json()['ticket_id']}"
        left, joined = together(lambda a=a, p=path: a.delete(p), lambda b=b: b.post(TICKETS, {}))
        status = "queued" if left.status_code == 204 else "matched"
        assert left.status_code in (204, 409) and joined.json()["status"] == status
        if status == "queued":
            b.delete(f"{TICKETS}/{joined.json()['ticket_id']}")


def test_ready_rechecks_the_match_limit(client, new_player):
    """A player who got a match elsewhere cannot start a second one from a room."""
    host, guest = new_player(), new_player()
    code = host.post("/v1/rooms", {}).json()["code"]
    guest.post(f"/v1/rooms/{code}/join")
    host.post(f"/v1/rooms/{code}/ready", {})
    other = room_match(new_player(), new_player())[0]["match_id"]
    with sessions(client).begin() as db:
        db.execute(update(Match).where(Match.id == other).values(seat0_player_id=host.id))
    assert error_code(guest.post(f"/v1/rooms/{code}/ready", {})) == "match_in_progress"
    assert live_matches(client) == 1


def test_an_expired_room_says_closed(client, new_player):
    host = new_player()
    code = host.post("/v1/rooms", {}).json()["code"]
    with sessions(client).begin() as db:
        db.execute(update(Room).values(expires_at=time.time() - 1))
    assert host.get(f"/v1/rooms/{code}").json()["status"] == "closed"
    assert host.post("/v1/rooms", {}).json()["code"] != code


def test_room_code_collisions(client, new_player, monkeypatch):
    letters = iter("AAAAAA" + "AAAAAA" + "BBBBBB")
    monkeypatch.setattr("app.services.matchmaking.secrets.choice", lambda _: next(letters))
    assert new_player().post("/v1/rooms", {}).json()["code"] == "AAAAAA"
    assert new_player().post("/v1/rooms", {}).json()["code"] == "BBBBBB"
    monkeypatch.setattr("app.services.matchmaking.secrets.choice", lambda _: "A")
    unlucky = new_player().post("/v1/rooms", {})
    assert unlucky.status_code == 503 and error_code(unlucky) == "no_room_code"


# --- One client against the fleet ---------------------------------------------


def test_matches_per_address_are_limited(make_client, new_player, report):
    client = make_client(max_live_matches_per_address=1)
    a, b, c, d = (new_player(on=client) for _ in range(4))
    c.post(TICKETS, {"region": "eu-west"})  # both were waiting before the limit was reached
    ticket = f"{TICKETS}/{c.post(TICKETS, {}).json()['ticket_id']}"
    d_room = d.post("/v1/rooms", {}).json()["code"]
    c_match = room_match(a, b)[0]["match_id"]
    for reply in (d.post(TICKETS, {}), d.post("/v1/rooms", {"region": "eu-west"})):
        assert reply.status_code == 409 and error_code(reply) == "too_many_matches"
    assert c.get(ticket).json()["status"] == "queued"
    assert d.get(f"/v1/rooms/{d_room}").json()["status"] == "open"
    report(c_match, on=client)
    assert d.post(TICKETS, {}).json()["status"] == "matched"


def test_repeatedly_abandoned_matches_cost_a_growing_wait(make_client, new_player):
    client = make_client(match_max_lifetime_s=0, sweep_interval_s=1000)
    a, b = new_player(on=client), new_player(on=client)
    for _ in range(2):  # the first one is free: the opponent may be to blame
        room_match(a, b)
        client.app.state.container.sweep()
    waiting = a.post(TICKETS, {})
    assert waiting.status_code == 409 and error_code(waiting) == "matchmaking_cooldown"
    assert 25 <= int(waiting.headers["retry-after"]) <= 31
    with sessions(client).begin() as db:
        db.execute(update(Match).values(finished_at=time.time() - 31))
    assert a.post(TICKETS, {}).status_code == 200


def test_new_accounts_are_limited_more_than_logins(make_client):
    client = make_client(rate_limit_signup_per_min=2)
    ids = [f"signup-device-{n:06d}" for n in range(3)]
    login = lambda device: client.post("/v1/auth/guest", json={"device_id": device})  # noqa: E731
    assert [login(device).status_code for device in ids] == [200, 200, 429]
    assert error_code(login(ids[2])) == "rate_limited"
    assert login(ids[0]).status_code == 200  # existing players still get in


def test_forwarded_headers_do_not_dodge_limits(make_client):
    client = make_client(rate_limit_ip_per_min=2)
    codes = [
        client.get("/v1/catalog", headers={"X-Forwarded-For": f"10.0.0.{n}", "Forwarded": f"for={n}"}).status_code  # noqa: E501
        for n in range(3)
    ]
    assert codes == [200, 200, 429]


def test_networks():
    network = lambda ip: client_network({"client": (ip, 1)})  # noqa: E731
    assert network("2001:db8:1:2::1") == network("2001:db8:1:2:ffff::9") != network("2001:db8:1:3::1")
    assert network("::ffff:10.0.0.1") == network("10.0.0.1") != network("10.0.0.2")
    assert client_network({"client": None}) == "unknown"


# --- Starting servers ---------------------------------------------------------


def test_no_transaction_is_open_while_a_server_starts(client, new_player, monkeypatch):
    allocator = client.app.state.container.allocator
    original, seen = allocator.allocate, []
    a, b = new_player(), new_player()
    a_ticket = f"{TICKETS}/{a.post(TICKETS, {}).json()['ticket_id']}"

    def slow(match_id):
        seen.append(client.app.state.container.engine.pool.checkedout())
        seen.append(a.get(a_ticket).json())  # everybody else is served meanwhile
        seen.append(a.post(TICKETS, {}).json()["ticket_id"])
        return original(match_id)

    monkeypatch.setattr(allocator, "allocate", slow)
    assert b.post(TICKETS, {}).json()["status"] == "matched"
    assert seen[0] == 0
    assert (seen[1]["status"], seen[1]["allocation"]) == ("queued", None)
    assert a_ticket.endswith(seen[2])
    assert a.get(a_ticket).json()["status"] == "matched"


@pytest.mark.parametrize("failure", ["allocate", "go_live"])
def test_a_failed_start_leaves_nothing_behind(client, new_player, monkeypatch, failure):
    allocator = client.app.state.container.allocator
    a, b = new_player(), new_player()
    a.post(TICKETS, {})

    def broken(*_):
        raise RuntimeError("boom")

    with monkeypatch.context() as patch:
        if failure == "allocate":
            patch.setattr(allocator, "allocate", broken)
        else:
            patch.setattr("app.services.matches.go_live", broken)
        assert b.post(TICKETS, {}).status_code == 500
    assert allocator.active_count() == 0 and live_matches(client) == 0
    assert b.post(TICKETS, {}).json()["status"] == "matched"


def test_a_failed_sweep_is_repeated(client, new_player, monkeypatch):
    container = client.app.state.container
    match_id = room_match(new_player(), new_player())[0]["match_id"]
    reaped = iter([[match_id]])
    monkeypatch.setattr(container.allocator, "reap", lambda: next(reaped, []))
    with monkeypatch.context() as patch:
        patch.setattr("app.services.matches.abandon", lambda *_: 1 / 0)
        with pytest.raises(ZeroDivisionError):
            container.sweep()
    container.sweep()
    assert live_matches(client) == 0


def test_restart_closes_matches_without_blaming_anyone(make_client, new_player):
    client = make_client()
    a, b = new_player(on=client), new_player(on=client)
    room_match(a, b)
    container = client.app.state.container
    container.stop_game_servers()
    assert a.get("/v1/matches/current").json() == {"allocation": None}
    with sessions(client)() as db:
        assert db.scalars(select(Match.status)).all() == ["cancelled"]
        assert db.scalar(select(func.sum(PlayerStats.matches))) == 0


# --- Remote config and ops ----------------------------------------------------


def put_config(client, raw: str):
    return client.put("/admin/config", content=raw, headers={"X-Admin-Token": ADMIN_TOKEN, **JSON})


@pytest.mark.parametrize(
    "overrides",
    ['{"rules": {"x": NaN}}', '{"rules": {"x": Infinity}}', '{"rules": {"x": 1e999}}',
     '{"rules": {"x": null}}', '{"rules": {"x": {}}}', '{"rules": {"X y": 1}}', '{"rules": []}',
     '{"rules": {"coins_win": 10001}}', '{"rules": {"coins_win": 1.5}}',
     '{"rules": {"coins_win": true}}', '{"rules": {"coins_win": "50"}}', "[]", "null"],
)  # fmt: skip
def test_bad_overrides_are_refused(client, overrides):
    reply = put_config(client, f'{{"expected_version": 0, "overrides": {overrides}}}')
    assert reply.status_code == 422
    assert client.get("/v1/config").headers["x-config-version"] == "0"


def test_bad_experiments_are_refused(client):
    arm = {"name": "a", "weight": 100}
    paying = {**arm, "overrides": {"rules": {"coins_win": 5}}}
    for experiments in (
        [{"name": "\u2603", "variants": [arm]}],  # would break the response header for everyone
        [{"name": "x\r\nSet-Cookie: a=b", "variants": [arm]}],
        [{"name": "x", "variants": [{**arm, "name": "a,b=c"}]}],
        [{"name": "x", "variants": []}],
        [{"name": "x", "variants": [arm]}] * 2,
        [{"name": "x", "variants": [paying]}],
    ):
        body = {"expected_version": 0, "overrides": {}, "experiments": experiments}
        assert put_config(client, json.dumps(body)).status_code == 422, experiments


def test_buckets_are_stable_and_even():
    assert [bucket("shake", f"player-{n}") for n in range(3)] == [
        bucket("shake", f"player-{n}") for n in range(3)
    ]
    share = sum(bucket("shake", f"player-{n}") < 50 for n in range(2000)) / 2000
    assert 0.45 < share < 0.55


def test_racing_config_edits_keep_one(client):
    raw = '{"expected_version": 0, "overrides": {}}'
    replies = together(*[lambda: put_config(client, raw)] * 4)
    assert sorted(r.status_code for r in replies) == [200, 409, 409, 409]


def test_invented_methods_do_not_become_metrics(client):
    for n in range(3):
        client.request(f"FOO{n}", "/healthz")
    metrics = client.get("/metrics").text
    assert "FOO" not in metrics and 'method="OTHER"' in metrics


def test_readyz_reports_a_lost_database(client, monkeypatch):
    monkeypatch.setattr(client.app.state.container, "sessions", lambda: 1 / 0)
    assert client.get("/readyz").status_code == 503
    assert client.get("/healthz").status_code == 200


def test_catalog_etag_forms(client):
    etag = client.get("/v1/catalog").headers["etag"]
    for sent, status in ((f"W/{etag}", 304), (f'"old", {etag}', 304), ('"old"', 200)):
        assert client.get("/v1/catalog", headers={"If-None-Match": sent}).status_code == status
    assert CATALOG["version"] in etag


def test_player_text_never_reaches_the_server_command(client, new_player, monkeypatch):
    """The allocator only ever sees ids we made ourselves."""
    allocator, seen = client.app.state.container.allocator, []
    original = allocator.allocate
    monkeypatch.setattr(allocator, "allocate", lambda m: seen.append(m) or original(m))
    a, b = Api(client, "--backend-url=http://evil; rm -rf /"), new_player()
    a.patch("/v1/players/me", {"name": "o'--port.9"})
    room_match(a, b)
    assert len(seen) == 1 and len(seen[0]) == 32 and int(seen[0], 16)
    assert a.post(TICKETS, {"region": "local --x"}).status_code == 422


def test_random_calls_keep_every_player_in_one_place(client, new_player):
    """Many players queue, open, join, ready and leave at random, all at the same time."""
    players = [new_player() for _ in range(8)]
    codes: list[str] = []
    dice = random.Random(7)
    plans = [[dice.randrange(6) for _ in range(12)] for _ in players]

    def act(player, plan):
        statuses, ticket = [], None
        for choice in plan:
            code = codes[-1 - choice % min(3, len(codes))] if codes else "AAAAAA"
            if choice == 0:
                reply = player.post(TICKETS, {})
                ticket = reply.json().get("ticket_id", ticket)
            elif choice == 1 and ticket:
                reply = player.delete(f"{TICKETS}/{ticket}")
            elif choice <= 2:
                reply = player.post("/v1/rooms", {})
                codes.append(reply.json().get("code", "AAAAAA"))
            elif choice == 3:
                reply = player.post(f"/v1/rooms/{code}/join")
            elif choice == 4:
                reply = player.post(f"/v1/rooms/{code}/ready", {})
            else:
                reply = player.post(f"/v1/rooms/{code}/leave")
            statuses.append(reply.status_code)
        return statuses

    replies = together(*[lambda p=p, q=q: act(p, q) for p, q in zip(players, plans, strict=True)])
    assert {status for statuses in replies for status in statuses} <= {200, 204, 404, 409}
    with sessions(client)() as db:
        busy = []
        for match in db.scalars(select(Match).where(Match.status.in_(("live", "allocating")))):
            assert match.status == "live"
            busy += [match.seat0_player_id, match.seat1_player_id]
        waiting = QueueTicket.status == "queued"
        busy += db.scalars(select(QueueTicket.player_id).where(waiting))
        for room in db.scalars(select(Room).where(Room.status == "open")):
            busy += [room.host_id] + ([room.guest_id] if room.guest_id else [])
    assert len(busy) == len(set(busy))
