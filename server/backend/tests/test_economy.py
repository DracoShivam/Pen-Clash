from concurrent.futures import ThreadPoolExecutor

import pytest
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from app.models import LedgerEntry
from app.services import economy
from tests.conftest import error_code


def test_purchase_charges_grants_and_writes_the_ledger(new_player):
    player = new_player()
    response = player.buy("lancer", expected_price=200)
    assert response.status_code == 200
    assert response.json() == {
        "item_id": "lancer", "currency": "coins", "price": 200,
        "wallet": {"coins": 100, "gems": 0},
    }  # fmt: skip
    assert "lancer" in player.get("/v1/inventory").json()["item_ids"]
    newest = player.ledger()[0]
    assert (newest["delta"], newest["balance_after"], newest["reason"], newest["reference"]) == (
        -200, 100, "purchase", "lancer",
    )  # fmt: skip


def test_same_key_replays_the_same_answer_and_charges_once(new_player):
    player = new_player()
    first = player.buy("lancer", key="purchase-key-1")
    second = player.buy("lancer", key="purchase-key-1")
    assert first.status_code == second.status_code == 200 and first.json() == second.json()
    assert player.wallet()["coins"] == 100


def test_same_key_for_something_else_is_refused(new_player):
    player = new_player()
    player.buy("lancer", key="purchase-key-1")
    response = player.buy("tank", key="purchase-key-1")
    assert response.status_code == 422 and error_code(response) == "idempotency_key_reused"


def test_keys_are_per_player(new_player):
    a, b = new_player(), new_player()
    assert a.buy("lancer", key="purchase-key-1").status_code == 200
    assert b.buy("lancer", key="purchase-key-1").status_code == 200
    assert b.wallet()["coins"] == 100


@pytest.mark.parametrize(
    ("item", "currency", "extra", "status", "code"),
    [
        ("lancer", "gems", {}, 402, "insufficient_funds"),
        ("tank", "gems", {}, 400, "not_for_sale"),
        ("classic", "coins", {}, 409, "already_owned"),
        ("nope", "coins", {}, 404, "unknown_item"),
        ("lancer", "coins", {"expected_price": 1}, 409, "price_changed"),
        ("lancer", "dollars", {}, 422, "invalid_request"),
        ("lancer", "coins", {"price": 1}, 422, "invalid_request"),
    ],
)
def test_refused_purchases_change_nothing(new_player, item, currency, extra, status, code):
    player = new_player()
    response = player.buy(item, currency, **extra)
    assert response.status_code == status and error_code(response) == code
    assert player.wallet() == {"coins": 300, "gems": 0} and len(player.ledger()) == 1


def test_key_is_required_and_reusable_after_a_failure(new_player):
    player = new_player()
    body = {"item_id": "gold", "currency": "gems"}
    assert player.post("/v1/store/purchase", body).status_code == 422
    assert player.post("/v1/store/purchase", body, "retry-key-1").status_code == 402
    receipt = {"platform": "fake", "product_id": "starter", "receipt": "fake:starter:t1"}
    assert player.post("/v1/iap/validate", receipt, "iap-key-0001").status_code == 200
    assert player.post("/v1/store/purchase", body, "retry-key-1").status_code == 200


def test_parallel_purchases_cannot_double_spend(new_player):
    """300 coins, two items costing 300 and 200, 16 parallel attempts: one succeeds."""
    player = new_player()
    with ThreadPoolExecutor(8) as pool:
        responses = list(pool.map(player.buy, ["tank", "lancer"] * 8))
    assert [r.status_code for r in responses].count(200) == 1
    assert {r.status_code for r in responses} <= {200, 402, 409}
    entries = player.ledger()
    assert len(entries) == 2
    assert player.wallet()["coins"] == sum(e["delta"] for e in entries) in (0, 100)


def test_parallel_retries_with_one_key_all_get_the_same_answer(new_player):
    player = new_player()
    with ThreadPoolExecutor(8) as pool:
        responses = list(pool.map(lambda _: player.buy("lancer", key="one-key-1"), range(12)))
    assert {r.status_code for r in responses} == {200}
    assert len({r.text for r in responses}) == 1
    assert player.wallet()["coins"] == 100


def test_ledger_is_append_only(client, new_player):
    new_player()
    with client.app.state.container.sessions() as db:
        db.scalars(select(LedgerEntry)).first().delta = 9999
        with pytest.raises(RuntimeError, match="append-only"):
            db.flush()


def test_the_same_event_cannot_be_paid_twice(client, new_player):
    player = new_player()
    with client.app.state.container.sessions() as db:
        economy.change_balance(db, player.id, "coins", 5, "match_reward", "m1")
        with pytest.raises(IntegrityError):
            economy.change_balance(db, player.id, "coins", 5, "match_reward", "m1")


# --- Real-money receipts ---


def validate(player, receipt="fake:coins_small:tx1", key="iap-key-0001", product="coins_small"):
    body = {"platform": "fake", "product_id": product, "receipt": receipt}
    return player.post("/v1/iap/validate", body, key)


def test_receipt_grants_currency_and_items(new_player):
    player = new_player()
    response = validate(player, "fake:starter:tx1", product="starter")
    assert response.json()["wallet"] == {"coins": 400, "gems": 20}
    assert {"lancer", "remove_ads"} <= set(player.get("/v1/inventory").json()["item_ids"])


def test_replayed_receipt_grants_once(new_player):
    player, thief = new_player(), new_player()
    assert validate(player).json()["already_granted"] is False
    replay = validate(player, key="iap-key-0002")
    assert replay.status_code == 200 and replay.json()["already_granted"] is True
    stolen = validate(thief)
    assert stolen.status_code == 409 and error_code(stolen) == "receipt_already_used"
    assert player.wallet()["coins"] == 800 and thief.wallet()["coins"] == 300


def test_bad_receipts(new_player):
    player = new_player()
    assert error_code(validate(player, "nonsense")) == "invalid_receipt"
    assert error_code(validate(player, "fake:starter:tx1")) == "invalid_receipt"
    assert error_code(validate(player, "fake:x:tx1", product="x")) == "unknown_product"
    body = {"platform": "google_play", "product_id": "coins_small", "receipt": "token"}
    assert player.post("/v1/iap/validate", body, "iap-key-0003").status_code == 501
    assert player.wallet()["coins"] == 300


def test_fake_receipts_can_be_switched_off(make_client, new_player):
    response = validate(new_player(on=make_client(fake_iap_enabled=False)))
    assert response.status_code == 400 and error_code(response) == "unsupported_platform"
