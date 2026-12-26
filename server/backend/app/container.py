"""Composition root: every long-lived object, built once per process."""

from __future__ import annotations

from dataclasses import dataclass, field

from sqlalchemy import Engine
from sqlalchemy.orm import Session, sessionmaker

from app.config import Settings
from app.db import make_engine, make_session_factory
from app.observability import Metrics
from app.services import auth, idempotency, matches
from app.services.allocation import GameServerAllocator, make_allocator
from app.services.catalog import Catalog
from app.services.iap import ReceiptValidator, make_validators
from app.services.matchmaking import Matchmaker


@dataclass
class Container:
    settings: Settings
    engine: Engine
    sessions: sessionmaker[Session]
    catalog: Catalog
    allocator: GameServerAllocator
    matchmaker: Matchmaker
    receipt_validators: dict[str, ReceiptValidator]
    metrics: Metrics = field(default_factory=Metrics)

    @classmethod
    def build(cls, settings: Settings) -> Container:
        engine = make_engine(settings.database_url)
        allocator = make_allocator(settings)
        container = cls(
            settings=settings,
            engine=engine,
            sessions=make_session_factory(engine),
            catalog=Catalog.load(settings.catalog_path),
            allocator=allocator,
            matchmaker=Matchmaker(settings, allocator),
            receipt_validators=make_validators(settings.fake_iap_enabled),
        )
        container.metrics.gauge("penfight_game_servers_active", allocator.active_count)
        return container

    def sweep(self) -> None:
        """Periodic housekeeping; safe to run on every instance at once."""
        gone = self.allocator.reap()
        with self.sessions.begin() as db:
            abandoned = matches.abandon(db, gone) + matches.abandon_overdue(db, self.settings)
            auth.delete_expired(db)
            idempotency.delete_expired(db, self.settings.idempotency_ttl_s)
            self.matchmaker.delete_stale(db)
        if abandoned:
            self.metrics.inc("penfight_matches_abandoned_total", abandoned)
