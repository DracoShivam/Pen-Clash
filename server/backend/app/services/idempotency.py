"""Makes a mutating call safe to retry: same key + same body = the first answer again.

The key is claimed inside the same transaction as the work. A failed call rolls the
claim back, so the client may retry with the same key after fixing the cause.
"""

from __future__ import annotations

import time
from collections.abc import Callable
from typing import TypeVar

from pydantic import BaseModel
from sqlalchemy import delete
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.errors import ApiError
from app.models import IdempotencyRecord
from app.security import sha256_hex

Response = TypeVar("Response", bound=BaseModel)


def run_once(
    db: Session,
    player_id: str,
    key: str,
    request: BaseModel,
    response_type: type[Response],
    action: Callable[[], Response],
) -> Response:
    request_hash = sha256_hex(f"{type(request).__name__}:{request.model_dump_json()}")
    record = IdempotencyRecord(
        player_id=player_id, key=key, request_hash=request_hash, created_at=time.time()
    )
    try:
        with db.begin_nested():
            db.add(record)
    except IntegrityError:
        previous = db.get_one(IdempotencyRecord, (player_id, key))
        if previous.request_hash != request_hash:
            raise ApiError(
                422, "idempotency_key_reused", "This key was used for a different request"
            ) from None
        return response_type.model_validate(previous.response)
    response = action()
    record.response = response.model_dump(mode="json")
    db.flush()
    return response


def delete_expired(db: Session, ttl_s: float) -> None:
    db.execute(delete(IdempotencyRecord).where(IdempotencyRecord.created_at < time.time() - ttl_s))
