"""Database tables. Times are unix seconds (UTC). Ids are 32-char hex uuids."""

from __future__ import annotations

import uuid
from typing import Any

from sqlalchemy import (
    JSON,
    BigInteger,
    CheckConstraint,
    Double,
    ForeignKey,
    Index,
    String,
    UniqueConstraint,
    event,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column


def new_id() -> str:
    return uuid.uuid4().hex


class Base(DeclarativeBase):
    type_annotation_map = {float: Double, dict[str, Any]: JSON, list[Any]: JSON}


class Player(Base):
    __tablename__ = "players"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    device_hash: Mapped[str] = mapped_column(String(64), unique=True)
    name: Mapped[str] = mapped_column(String(32))
    selected_pen_id: Mapped[str | None] = mapped_column(String(64))
    selected_skin_id: Mapped[str | None] = mapped_column(String(64))
    created_at: Mapped[float]
    last_login_at: Mapped[float]


class PlayerStats(Base):
    __tablename__ = "player_stats"

    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), primary_key=True)
    rating: Mapped[int] = mapped_column(index=True)
    ranked_matches: Mapped[int] = mapped_column(default=0)
    matches: Mapped[int] = mapped_column(default=0)
    wins: Mapped[int] = mapped_column(default=0)
    losses: Mapped[int] = mapped_column(default=0)
    draws: Mapped[int] = mapped_column(default=0)
    ring_outs: Mapped[int] = mapped_column(default=0)


class RefreshToken(Base):
    """One row per issued refresh token. Rotation marks the old one used; presenting a
    used token means it leaked, so the whole family (login session) is revoked."""

    __tablename__ = "refresh_tokens"

    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), index=True)
    family_id: Mapped[str] = mapped_column(String(32), index=True)
    expires_at: Mapped[float] = mapped_column(index=True)
    used_at: Mapped[float | None]
    revoked_at: Mapped[float | None]


class Wallet(Base):
    __tablename__ = "wallets"
    __table_args__ = (
        CheckConstraint("coins >= 0", name="coins_not_negative"),
        CheckConstraint("gems >= 0", name="gems_not_negative"),
    )

    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), primary_key=True)
    coins: Mapped[int] = mapped_column(BigInteger, default=0)
    gems: Mapped[int] = mapped_column(BigInteger, default=0)


class LedgerEntry(Base):
    """Append-only history of every balance change. The unique constraint is a second
    line of defence: the same event can never be paid or charged twice."""

    __tablename__ = "ledger"
    __table_args__ = (
        UniqueConstraint("player_id", "currency", "reason", "reference", name="ledger_once"),
    )

    id: Mapped[int] = mapped_column(primary_key=True, autoincrement=True)
    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"))
    currency: Mapped[str] = mapped_column(String(8))
    delta: Mapped[int] = mapped_column(BigInteger)
    balance_after: Mapped[int] = mapped_column(BigInteger)
    reason: Mapped[str] = mapped_column(String(32))
    reference: Mapped[str] = mapped_column(String(200))
    created_at: Mapped[float]


@event.listens_for(LedgerEntry, "before_update")
@event.listens_for(LedgerEntry, "before_delete")
def _ledger_is_append_only(*_args: object) -> None:
    raise RuntimeError("ledger rows are append-only; write a compensating entry instead")


class InventoryItem(Base):
    __tablename__ = "inventory"

    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), primary_key=True)
    item_id: Mapped[str] = mapped_column(String(64), primary_key=True)
    source: Mapped[str] = mapped_column(String(32))
    acquired_at: Mapped[float]


class IdempotencyRecord(Base):
    __tablename__ = "idempotency_keys"

    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), primary_key=True)
    key: Mapped[str] = mapped_column(String(80), primary_key=True)
    request_hash: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict[str, Any] | None]
    created_at: Mapped[float] = mapped_column(index=True)


class IapTransaction(Base):
    """Primary key = store transaction, so one receipt can grant exactly once, ever."""

    __tablename__ = "iap_transactions"

    platform: Mapped[str] = mapped_column(String(16), primary_key=True)
    transaction_id: Mapped[str] = mapped_column(String(160), primary_key=True)
    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), index=True)
    product_id: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[float]


class Room(Base):
    __tablename__ = "rooms"

    code: Mapped[str] = mapped_column(String(8), primary_key=True)
    region: Mapped[str] = mapped_column(String(16))
    status: Mapped[str] = mapped_column(String(12))  # open | matched | closed
    host_id: Mapped[str] = mapped_column(ForeignKey("players.id"), index=True)
    guest_id: Mapped[str | None] = mapped_column(ForeignKey("players.id"), index=True)
    host_network: Mapped[str] = mapped_column(String(32))
    guest_network: Mapped[str | None] = mapped_column(String(32))
    host_ready: Mapped[bool] = mapped_column(default=False)
    guest_ready: Mapped[bool] = mapped_column(default=False)
    match_id: Mapped[str | None] = mapped_column(ForeignKey("matches.id"))
    expires_at: Mapped[float] = mapped_column(index=True)


class QueueTicket(Base):
    __tablename__ = "queue_tickets"
    __table_args__ = (Index("queue_lookup", "status", "region", "rating"),)

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), index=True)
    region: Mapped[str] = mapped_column(String(16))
    network: Mapped[str] = mapped_column(String(32))  # keyed hash of the client address
    rating: Mapped[int]
    status: Mapped[str] = mapped_column(String(12))  # queued | matched | cancelled
    match_id: Mapped[str | None] = mapped_column(ForeignKey("matches.id"))
    created_at: Mapped[float]
    last_seen_at: Mapped[float]


class Match(Base):
    __tablename__ = "matches"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    # allocating -> live -> finished | abandoned (server died, overran or nobody came).
    # cancelled = closed by us (restart, no server); nobody is blamed.
    status: Mapped[str] = mapped_column(String(12), index=True)
    ranked: Mapped[bool]
    region: Mapped[str] = mapped_column(String(16))
    seat0_player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), index=True)
    seat1_player_id: Mapped[str] = mapped_column(ForeignKey("players.id"), index=True)
    seat0_network: Mapped[str] = mapped_column(String(32), index=True)
    seat1_network: Mapped[str] = mapped_column(String(32), index=True)
    host: Mapped[str] = mapped_column(String(255), default="")  # empty while allocating
    port: Mapped[int] = mapped_column(default=0)
    ticket_expires_at: Mapped[int]
    created_at: Mapped[float]
    finished_at: Mapped[float | None]
    result: Mapped[dict[str, Any] | None]


class RemoteConfigVersion(Base):
    """Every edit is a new row, so history and rollback come for free."""

    __tablename__ = "remote_config"

    version: Mapped[int] = mapped_column(primary_key=True, autoincrement=True)
    overrides: Mapped[dict[str, Any]]
    experiments: Mapped[list[Any]]
    note: Mapped[str] = mapped_column(String(200))
    created_at: Mapped[float]
