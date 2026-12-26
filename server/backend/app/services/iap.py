"""Real-money purchases: validate with the store, then grant exactly once."""

from __future__ import annotations

import time
from dataclasses import dataclass
from typing import Protocol

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.errors import ApiError
from app.models import IapTransaction
from app.schemas import IapValidateRequest, IapValidateResponse
from app.services import economy
from app.services.catalog import Catalog


@dataclass(frozen=True)
class ValidatedReceipt:
    transaction_id: str
    product_id: str


class ReceiptValidator(Protocol):
    def validate(self, product_id: str, receipt: str) -> ValidatedReceipt:
        """Asks the store whether the receipt is genuine and paid.

        Raises ApiError 400 `invalid_receipt` when it is not, 503 when the store is down.
        """
        ...


class GooglePlayValidator:
    """STUB. Real implementation (`receipt` = the purchase token from Play Billing):

    1. OAuth2 service-account token, scope https://www.googleapis.com/auth/androidpublisher
    2. GET https://androidpublisher.googleapis.com/androidpublisher/v3/applications/
       {packageName}/purchases/products/{productId}/tokens/{token}
    3. Require purchaseState == 0 (purchased). transaction_id = orderId.
    4. After our commit, POST .../tokens/{token}:consume (coin packs) or :acknowledge
       (one-time items); Google refunds purchases not acknowledged within 3 days.
    5. Subscribe to Real-time Developer Notifications to claw back refunds.
    """

    def validate(self, product_id: str, receipt: str) -> ValidatedReceipt:
        raise ApiError(501, "not_implemented", "Google Play validation is not implemented yet")


class AppStoreValidator:
    """STUB. Real implementation (`receipt` = StoreKit 2 JWS signed transaction):

    1. Verify the JWS: x5c chain up to Apple Root CA - G3, ES256 signature.
    2. Require bundleId == ours, the expected environment, and no revocationDate.
    3. transaction_id = transactionId; product_id = productId from the signed payload.
    4. Optionally confirm with the App Store Server API:
       GET https://api.storekit.itunes.apple.com/inApps/v1/transactions/{transactionId}
    5. Subscribe to App Store Server Notifications V2 to claw back refunds.
    """

    def validate(self, product_id: str, receipt: str) -> ValidatedReceipt:
        raise ApiError(501, "not_implemented", "App Store validation is not implemented yet")


class FakeValidator:
    """Dev/tests only. Accepts `fake:<product_id>:<transaction_id>`."""

    def validate(self, product_id: str, receipt: str) -> ValidatedReceipt:
        prefix, _, rest = receipt.partition(":")
        receipt_product, _, transaction_id = rest.partition(":")
        if prefix != "fake" or not transaction_id.isprintable() or not 0 < len(transaction_id) <= 160:
            raise ApiError(400, "invalid_receipt", "The receipt is not valid")
        return ValidatedReceipt(transaction_id, receipt_product)


def make_validators(fake_enabled: bool) -> dict[str, ReceiptValidator]:
    validators: dict[str, ReceiptValidator] = {
        "google_play": GooglePlayValidator(),
        "app_store": AppStoreValidator(),
    }
    if fake_enabled:
        validators["fake"] = FakeValidator()
    return validators


def redeem(
    db: Session,
    catalog: Catalog,
    validators: dict[str, ReceiptValidator],
    player_id: str,
    request: IapValidateRequest,
) -> IapValidateResponse:
    validator = validators.get(request.platform)
    if validator is None:
        raise ApiError(400, "unsupported_platform", "This store is not enabled")
    product = catalog.product(request.product_id)
    receipt = validator.validate(request.product_id, request.receipt)
    if receipt.product_id != request.product_id:
        raise ApiError(400, "invalid_receipt", "The receipt is for a different product")

    already_granted = not _claim(db, request.platform, receipt, player_id)
    if not already_granted:
        reference = f"{request.platform}:{receipt.transaction_id}"
        economy.lock_wallet(db, player_id)
        economy.change_balance(db, player_id, "coins", product["grants_coins"], "iap", reference)
        economy.change_balance(db, player_id, "gems", product["grants_gems"], "iap", reference)
        for item_id in product["grants_item_ids"]:
            economy.grant_item(db, catalog, player_id, item_id, "iap")
    return IapValidateResponse(
        product_id=request.product_id,
        transaction_id=receipt.transaction_id,
        already_granted=already_granted,
        wallet=economy.wallet(db, player_id),
    )


def _claim(db: Session, platform: str, receipt: ValidatedReceipt, player_id: str) -> bool:
    """True the first time a transaction is seen. The same player asking again is fine
    (a crash before the client finished the purchase); another player is a replay."""
    try:
        with db.begin_nested():
            db.add(
                IapTransaction(
                    platform=platform,
                    transaction_id=receipt.transaction_id,
                    player_id=player_id,
                    product_id=receipt.product_id,
                    created_at=time.time(),
                )
            )
        return True
    except IntegrityError:
        previous = db.get_one(IapTransaction, (platform, receipt.transaction_id))
        if previous.player_id != player_id:
            raise ApiError(409, "receipt_already_used", "This receipt was already used") from None
        return False
