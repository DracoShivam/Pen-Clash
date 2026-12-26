"""Wallet, ledger and inventory. `change_balance` is the only code that touches money."""

from __future__ import annotations

import time

from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.errors import ApiError
from app.models import InventoryItem, LedgerEntry, Wallet
from app.schemas import Currency, PurchaseRequest, PurchaseResponse, WalletResponse
from app.services.catalog import Catalog


def change_balance(
    db: Session, player_id: str, currency: Currency, delta: int, reason: str, reference: str
) -> None:
    """Adds (or removes) currency and records why, in the caller's transaction.

    The check and the write are one conditional UPDATE, so concurrent spenders can
    never both succeed on the same coins.
    """
    if delta == 0:
        return
    column = getattr(Wallet, currency)
    balance = db.execute(
        update(Wallet)
        .where(Wallet.player_id == player_id, column + delta >= 0)
        .values({column: column + delta})
        .returning(column)
        .execution_options(synchronize_session=False)
    ).scalar_one_or_none()
    if balance is None:
        raise ApiError(402, "insufficient_funds", f"Not enough {currency}")
    db.add(
        LedgerEntry(
            player_id=player_id,
            currency=currency,
            delta=delta,
            balance_after=balance,
            reason=reason,
            reference=reference,
            created_at=time.time(),
        )
    )
    db.flush()


def wallet(db: Session, player_id: str) -> WalletResponse:
    row = db.execute(
        select(Wallet.coins, Wallet.gems).where(Wallet.player_id == player_id)
    ).one()
    return WalletResponse(coins=row.coins, gems=row.gems)


def lock_wallet(db: Session, player_id: str) -> None:
    """Serializes everything that touches one player's economy (no-op on SQLite)."""
    db.execute(select(Wallet.player_id).where(Wallet.player_id == player_id).with_for_update())


def owned_item_ids(db: Session, catalog: Catalog, player_id: str) -> list[str]:
    bought = db.scalars(select(InventoryItem.item_id).where(InventoryItem.player_id == player_id))
    return sorted({*catalog.free_item_ids, *bought})


def owns(db: Session, catalog: Catalog, player_id: str, item_id: str) -> bool:
    if catalog.items.get(item_id, {}).get("unlocked_by_default"):
        return True
    return db.get(InventoryItem, (player_id, item_id)) is not None


def grant_item(db: Session, catalog: Catalog, player_id: str, item_id: str, source: str) -> bool:
    """Gives an item; returns False when the player already had it."""
    if owns(db, catalog, player_id, item_id):
        return False
    db.add(
        InventoryItem(
            player_id=player_id, item_id=item_id, source=source, acquired_at=time.time()
        )
    )
    db.flush()
    return True


def purchase(
    db: Session, catalog: Catalog, player_id: str, request: PurchaseRequest
) -> PurchaseResponse:
    item = catalog.item(request.item_id)
    price = item[f"price_{request.currency}"]
    lock_wallet(db, player_id)
    if owns(db, catalog, player_id, request.item_id):
        raise ApiError(409, "already_owned", "You already own this item")
    if price <= 0:
        raise ApiError(400, "not_for_sale", f"This item is not sold for {request.currency}")
    if request.expected_price is not None and request.expected_price != price:
        raise ApiError(409, "price_changed", "The price has changed; reload the catalog")
    change_balance(db, player_id, request.currency, -price, "purchase", request.item_id)
    grant_item(db, catalog, player_id, request.item_id, "purchase")
    return PurchaseResponse(
        item_id=request.item_id,
        currency=request.currency,
        price=price,
        wallet=wallet(db, player_id),
    )


def ledger(db: Session, player_id: str, limit: int) -> list[LedgerEntry]:
    query = select(LedgerEntry).where(LedgerEntry.player_id == player_id)
    return list(db.scalars(query.order_by(LedgerEntry.id.desc()).limit(limit)))
