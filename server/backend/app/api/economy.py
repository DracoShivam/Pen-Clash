"""/v1: wallet, inventory, ledger, purchases and real-money receipts."""

from typing import Annotated

from fastapi import APIRouter, Query

from app.deps import ContainerDep, IdempotencyKey, PlayerDep, SessionDep
from app.schemas import (
    IapValidateRequest,
    IapValidateResponse,
    InventoryResponse,
    LedgerRow,
    PurchaseRequest,
    PurchaseResponse,
    WalletResponse,
)
from app.services import economy, iap
from app.services.idempotency import run_once

router = APIRouter(prefix="/v1", tags=["economy"])


@router.get("/wallet")
def get_wallet(player: PlayerDep, db: SessionDep) -> WalletResponse:
    return economy.wallet(db, player.id)


@router.get("/wallet/ledger")
def get_ledger(
    player: PlayerDep, db: SessionDep, limit: Annotated[int, Query(ge=1, le=100)] = 50
) -> list[LedgerRow]:
    """Newest first."""
    return [LedgerRow.model_validate(entry) for entry in economy.ledger(db, player.id, limit)]


@router.get("/inventory")
def get_inventory(player: PlayerDep, container: ContainerDep, db: SessionDep) -> InventoryResponse:
    return InventoryResponse(item_ids=economy.owned_item_ids(db, container.catalog, player.id))


@router.post("/store/purchase")
def purchase(
    body: PurchaseRequest,
    idempotency_key: IdempotencyKey,
    player: PlayerDep,
    container: ContainerDep,
    db: SessionDep,
) -> PurchaseResponse:
    """Buys a pen, skin or arena with coins or gems. The server decides the price."""
    return run_once(
        db, player.id, idempotency_key, body, PurchaseResponse,
        lambda: economy.purchase(db, container.catalog, player.id, body),
    )  # fmt: skip


@router.post("/iap/validate")
def validate_receipt(
    body: IapValidateRequest,
    idempotency_key: IdempotencyKey,
    player: PlayerDep,
    container: ContainerDep,
    db: SessionDep,
) -> IapValidateResponse:
    """Checks a store receipt and grants the product once. Only finish (consume or
    acknowledge) the purchase on the device after this returns 200."""
    return run_once(
        db, player.id, idempotency_key, body, IapValidateResponse,
        lambda: iap.redeem(db, container.catalog, container.receipt_validators, player.id, body),
    )  # fmt: skip
