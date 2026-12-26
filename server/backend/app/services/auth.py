"""Guest login and refresh-token rotation."""

from __future__ import annotations

import time
from collections.abc import Callable

from sqlalchemy import delete, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import Settings
from app.db import advisory_lock
from app.errors import ApiError
from app.models import Player, RefreshToken, new_id
from app.schemas import TokenResponse
from app.security import make_access_token, new_refresh_token, sha256_hex
from app.services import players


def login_guest(
    db: Session, settings: Settings, device_id: str, before_signup: Callable[[], None]
) -> TokenResponse:
    """`before_signup` may refuse (raise) before a new account is created."""
    device_hash = sha256_hex(f"device:{device_id}")
    by_device = select(Player).where(Player.device_hash == device_hash)
    player = db.scalar(by_device)
    is_new = player is None
    if player is None:
        before_signup()
        try:
            with db.begin_nested():
                player = players.create_player(db, settings, device_hash)
        except IntegrityError:  # the same device logged in twice at the same moment
            player = db.scalars(by_device).one()
            is_new = False
    player.last_login_at = time.time()
    return _issue(db, settings, player.id, family_id=new_id(), is_new=is_new)


def refresh(db: Session, settings: Settings, token: str) -> TokenResponse:
    now = time.time()
    row = _lock_session(db, token)
    if row is None or row.expires_at <= now or row.revoked_at is not None:
        raise ApiError(401, "invalid_refresh_token", "Please log in again")
    claimed = db.execute(
        update(RefreshToken)
        .where(RefreshToken.token_hash == row.token_hash, RefreshToken.used_at.is_(None))
        .values(used_at=now)
        .execution_options(synchronize_session=False)
    )
    if claimed.rowcount == 0:
        revoke_family(db, row.family_id)
        db.commit()  # must survive the error response, which rolls back
        raise ApiError(401, "refresh_token_reused", "Session revoked; please log in again")
    return _issue(db, settings, row.player_id, row.family_id, is_new=False)


def logout(db: Session, token: str) -> None:
    row = _lock_session(db, token)
    if row is not None:
        revoke_family(db, row.family_id)


def _lock_session(db: Session, token: str) -> RefreshToken | None:
    """The stored token, with its whole session locked: a refresh and a logout at the same
    moment can then never leave a fresh token behind in a revoked session."""
    row = db.get(RefreshToken, sha256_hex(token))
    if row is not None:
        advisory_lock(db, int(row.family_id[:15], 16))
        db.refresh(row)
    return row


def revoke_family(db: Session, family_id: str) -> None:
    db.execute(
        update(RefreshToken)
        .where(RefreshToken.family_id == family_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=time.time())
        .execution_options(synchronize_session=False)
    )


def delete_expired(db: Session) -> None:
    db.execute(delete(RefreshToken).where(RefreshToken.expires_at < time.time()))


def _issue(
    db: Session, settings: Settings, player_id: str, family_id: str, is_new: bool
) -> TokenResponse:
    token = new_refresh_token()
    db.add(
        RefreshToken(
            token_hash=sha256_hex(token),
            player_id=player_id,
            family_id=family_id,
            expires_at=time.time() + settings.refresh_token_ttl_s,
        )
    )
    db.flush()
    return TokenResponse(
        player_id=player_id,
        access_token=make_access_token(settings.jwt_secret, player_id, settings.access_token_ttl_s),
        refresh_token=token,
        expires_in=settings.access_token_ttl_s,
        is_new_player=is_new,
    )
