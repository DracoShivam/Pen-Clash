from app.services.matches import elo_change
from tests.conftest import error_code, queue_match, room_match


def stats(player):
    return player.get("/v1/players/me").json()["stats"]


def test_ranked_result_pays_and_moves_ratings(client, new_player, report):
    a, b = new_player(), new_player()
    match_id = queue_match(a, b)[0]["match_id"]
    response = report(match_id)
    assert response.json() == {
        "match_id": match_id, "duplicate": False, "coins_awarded": [70, 25],
        "ratings": [1016, 984],
    }  # fmt: skip
    assert (a.wallet()["coins"], b.wallet()["coins"]) == (370, 325)
    assert (stats(a)["wins"], stats(b)["losses"], stats(a)["ring_outs"]) == (1, 1, 2)
    assert a.ledger()[0]["reason"] == "match_reward" and a.ledger()[0]["reference"] == match_id
    assert client.app.state.container.allocator.active_count() == 0


def test_room_matches_pay_but_do_not_move_ratings(new_player, report):
    a, b = new_player(), new_player()
    assert report(room_match(a, b)[0]["match_id"]).json()["ratings"] == [1000, 1000]
    assert a.wallet()["coins"] == 370 and stats(a)["ranked_matches"] == 0


def test_duplicate_result_is_harmless_and_a_different_one_refused(new_player, report):
    a, b = new_player(), new_player()
    match_id = queue_match(a, b)[0]["match_id"]
    first, again = report(match_id).json(), report(match_id).json()
    assert again == {**first, "duplicate": True}
    changed = report(match_id, winner_seat=1)
    assert changed.status_code == 409 and error_code(changed) == "match_closed"
    assert a.wallet()["coins"] == 370 and stats(a)["matches"] == 1


def test_forged_unknown_and_malformed_results(new_player, report):
    a, b = new_player(), new_player()
    match_id = queue_match(a, b)[0]["match_id"]
    for signature in ("", "0" * 64, "\u00ff"):
        if signature.isascii():
            forged = report(match_id, signature=signature)
            assert forged.status_code == 401 and error_code(forged) == "bad_signature"
    assert error_code(report("no-such-match")) == "unknown_match"
    for bad in ({"winner_seat": 2}, {"scores": [1]}, {"rounds": -1}, {"extra": 1}):
        assert error_code(report(match_id, **bad)) == "invalid_request"
    assert a.wallet()["coins"] == 300


def test_forfeit_and_draw_rewards(new_player, report):
    a, b = new_player(), new_player()
    forfeit = report(queue_match(a, b)[0]["match_id"], winner_seat=1, scores=[1, 0], forfeit=True)
    assert forfeit.json()["coins_awarded"] == [0, 50]
    c, d = new_player(), new_player()
    draw = report(queue_match(c, d)[0]["match_id"], winner_seat=-1, scores=[1, 1]).json()
    assert draw["coins_awarded"] == [25, 25] and draw["ratings"] == [1000, 1000]


def test_abandoned_matches_pay_nobody(make_client, new_player, report):
    client = make_client(match_max_lifetime_s=0, sweep_interval_s=1000)
    a, b = new_player(on=client), new_player(on=client)
    match_id = room_match(a, b)[0]["match_id"]
    client.app.state.container.sweep()
    assert a.get("/v1/matches/current").json() == {"allocation": None}
    assert error_code(report(match_id, on=client)) == "match_closed"
    assert a.wallet()["coins"] == 300


def test_elo():
    assert elo_change(1000, 1000, 1.0, 32) == 16
    assert elo_change(1000, 1400, 1.0, 32) == 29
    assert elo_change(1400, 1000, 1.0, 32) == 3


def test_leaderboard(new_player, report):
    a, b, spectator = new_player(), new_player(), new_player()
    report(queue_match(a, b)[0]["match_id"])
    board = a.get("/v1/leaderboard").json()
    assert [(row["rank"], row["player_id"], row["rating"]) for row in board["top"]] == [
        (1, a.id, 1016), (2, b.id, 984),
    ]  # fmt: skip
    small = b.get("/v1/leaderboard?limit=1").json()
    assert len(small["top"]) == 1 and small["me"]["rank"] == 2
    assert spectator.get("/v1/leaderboard").json()["me"] is None
