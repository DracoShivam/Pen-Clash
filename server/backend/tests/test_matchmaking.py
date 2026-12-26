import time
from concurrent.futures import ThreadPoolExecutor

from app.security import match_secret, verify_join_ticket
from tests.conftest import SERVER_SECRET, error_code, queue_match, room_match


def assert_consistent(infos, players):
    first, second = infos
    assert set(first) == {"host", "port", "match_id", "seat", "ticket"}
    for field in ("host", "port", "match_id"):
        assert first[field] == second[field]
    assert (first["seat"], second["seat"]) == (0, 1)
    for info, player in zip(infos, players, strict=True):
        args = (match_secret(SERVER_SECRET, info["match_id"]), info["ticket"], info["match_id"], player.id)
        assert verify_join_ticket(*args, info["seat"], time.time())
        assert not verify_join_ticket(*args, 1 - info["seat"], time.time())


def test_room_flow(new_player):
    host, guest = new_player(), new_player()
    assert_consistent(room_match(host, guest), (host, guest))


def test_room_rules(new_player):
    host, guest, third = new_player(), new_player(), new_player()
    room = host.post("/v1/rooms", {"region": "eu-west"}).json()
    code = room["code"]
    assert room["region"] == "eu-west"
    assert host.post("/v1/rooms", {"region": "eu-west"}).json()["code"] == code  # safe retry
    assert error_code(third.get(f"/v1/rooms/{code}")) == "unknown_room"
    assert guest.post(f"/v1/rooms/{code.lower()}/join").status_code == 200
    assert error_code(third.post(f"/v1/rooms/{code}/join")) == "room_full"
    host.post(f"/v1/rooms/{code}/ready", {})
    assert guest.post(f"/v1/rooms/{code}/leave").status_code == 204
    # The guest leaving frees the seat and clears "ready".
    after = host.get(f"/v1/rooms/{code}").json()
    assert [(p["seat"], p["ready"]) for p in after["players"]] == [(0, False)]
    assert host.post(f"/v1/rooms/{code}/leave").status_code == 204
    assert error_code(third.post(f"/v1/rooms/{code}/join")) == "room_closed"
    assert error_code(third.post("/v1/rooms/ZZZZZZ/join")) == "unknown_room"
    assert error_code(host.post("/v1/rooms", {"region": "moon"})) == "unknown_region"


def test_ready_is_repeatable_and_starts_one_server(client, new_player):
    host, guest = new_player(), new_player()
    code = host.post("/v1/rooms", {}).json()["code"]
    guest.post(f"/v1/rooms/{code}/join")
    with ThreadPoolExecutor(6) as pool:
        ready = lambda player: player.post(f"/v1/rooms/{code}/ready", {})  # noqa: E731
        assert {r.status_code for r in pool.map(ready, [host, guest] * 5)} == {200}
    assert client.app.state.container.allocator.active_count() == 1
    assert error_code(host.post(f"/v1/rooms/{code}/leave")) == "match_started"


def test_expired_room(make_client, new_player):
    client = make_client(room_ttl_s=0)
    host, guest = new_player(on=client), new_player(on=client)
    code = host.post("/v1/rooms", {}).json()["code"]
    assert error_code(guest.post(f"/v1/rooms/{code}/join")) == "room_closed"


def test_queue_pairs_two_players(new_player):
    first, second = new_player(), new_player()
    assert_consistent(queue_match(first, second), (first, second))


def test_queue_ticket_is_stable_while_polling(new_player):
    first, second = new_player(), new_player()
    ticket = first.post("/v1/matchmaking/tickets", {}).json()
    assert first.post("/v1/matchmaking/tickets", {}).json()["ticket_id"] == ticket["ticket_id"]
    second.post("/v1/matchmaking/tickets", {})
    path = f"/v1/matchmaking/tickets/{ticket['ticket_id']}"
    assert first.get(path).json()["allocation"] == first.get(path).json()["allocation"] != None  # noqa: E711
    assert error_code(second.get(path)) == "unknown_ticket"
    assert error_code(first.delete(path)) == "already_matched"


def test_queue_pairs_everyone_once_under_load(client, new_player):
    players = [new_player() for _ in range(10)]
    with ThreadPoolExecutor(10) as pool:
        tickets = list(pool.map(lambda p: p.post("/v1/matchmaking/tickets", {}).json(), players))
    polls = [
        p.get(f"/v1/matchmaking/tickets/{t['ticket_id']}").json()
        for p, t in zip(players, tickets, strict=True)
    ]
    match_ids = [poll["allocation"]["match_id"] for poll in polls]
    assert len(set(match_ids)) == 5 and all(match_ids.count(m) == 2 for m in match_ids)
    assert client.app.state.container.allocator.active_count() == 5


def test_rating_window_widens(client, make_client, new_player):
    low, high = new_player(rating=1000), new_player(rating=1300)
    low.post("/v1/matchmaking/tickets", {})
    assert high.post("/v1/matchmaking/tickets", {}).json()["status"] == "queued"
    window = client.app.state.container.matchmaker.rating_window
    assert (window(0), window(20), window(9999)) == (100, 300, 800)

    fast = make_client(queue_window_growth_per_s=100_000)
    low, high = new_player(on=fast, rating=1000), new_player(on=fast, rating=1300)
    low.post("/v1/matchmaking/tickets", {})
    time.sleep(0.02)
    assert high.post("/v1/matchmaking/tickets", {}).json()["status"] == "matched"


def test_queue_ignores_other_regions_cancelled_and_silent_players(make_client, new_player):
    client = make_client(queue_heartbeat_timeout_s=0.2)
    a, b, c, d = (new_player(on=client) for _ in range(4))
    a.post("/v1/matchmaking/tickets", {"region": "eu-west"})
    ticket = b.post("/v1/matchmaking/tickets", {}).json()
    assert b.delete(f"/v1/matchmaking/tickets/{ticket['ticket_id']}").status_code == 204
    c.post("/v1/matchmaking/tickets", {})
    time.sleep(0.25)  # c's app was closed
    assert d.post("/v1/matchmaking/tickets", {}).json()["status"] == "queued"


def test_full_fleet(make_client, new_player):
    client = make_client(game_server_port_min=7800, game_server_port_max=7800)
    a, b, c, d = (new_player(on=client) for _ in range(4))
    room_match(a, b)
    code = c.post("/v1/rooms", {}).json()["code"]
    d.post(f"/v1/rooms/{code}/join")
    c.post(f"/v1/rooms/{code}/ready", {})
    full = d.post(f"/v1/rooms/{code}/ready", {})
    assert full.status_code == 503 and error_code(full) == "no_server_capacity"
    c.post("/v1/matchmaking/tickets", {})
    assert d.post("/v1/matchmaking/tickets", {}).json()["status"] == "queued"  # waits, not fails


def test_reconnect_and_live_match_limit(new_player, report):
    a, b, c = new_player(), new_player(), new_player()
    assert a.get("/v1/matches/current").json() == {"allocation": None}
    info, _ = room_match(a, b)
    assert a.get("/v1/matches/current").json()["allocation"] == info
    assert error_code(a.post("/v1/rooms", {})) == "match_in_progress"
    assert error_code(a.post("/v1/matchmaking/tickets", {})) == "match_in_progress"
    code = c.post("/v1/rooms", {}).json()["code"]
    assert error_code(a.post(f"/v1/rooms/{code}/join")) == "match_in_progress"
    assert report(info["match_id"]).status_code == 200
    assert a.post("/v1/rooms", {}).status_code == 200


def test_reconnect_renews_an_old_ticket(make_client, new_player):
    client = make_client(join_ticket_ttl_s=2)
    a, b = new_player(on=client), new_player(on=client)
    info, _ = room_match(a, b)
    time.sleep(1.2)
    renewed = a.get("/v1/matches/current").json()["allocation"]
    assert int(renewed["ticket"].split(".")[0]) > int(info["ticket"].split(".")[0])
