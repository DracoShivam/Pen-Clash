"""Composition root: every long-lived object, built once per process."""

from __future__ import annotations

import time
from dataclasses import dataclass, field

from sqlalchemy import Engine
from sqlalchemy.orm import Session, sessionmaker

from app.config import Settings
from app.db import make_engine, make_session_factory
from app.errors import ApiError
from app.network import TokenBuckets
from app.observability import Metrics
from app.services import auth, idempotency, matches
from app.services.allocation import GameServerAllocator, make_allocator
from app.services.catalog import Catalog
from app.services.iap import ReceiptValidator, make_validators
from app.services.matchmaking import Matchmaker

GONE_MEMORY_S = 60.0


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
    signups: TokenBuckets = field(default_factory=TokenBuckets)
    # Matches whose server is gone -> when to stop trying to close them.
    _gone: dict[str, float] = field(default_factory=dict)

    @classmethod
    def build(cls, settings: Settings) -> Container:
        engine = make_engine(settings.database_url, settings.max_concurrent_requests)
        sessions = make_session_factory(engine)
        allocator = make_allocator(settings)
        container = cls(
            settings=settings,
            engine=engine,
            sessions=sessions,
            catalog=Catalog.load(settings.catalog_path),
            allocator=allocator,
            matchmaker=Matchmaker(settings, sessions, allocator),
            receipt_validators=make_validators(settings.fake_iap_enabled),
        )
        container.metrics.gauge("penfight_game_servers_active", allocator.active_count)
        return container

    def sweep(self) -> None:
        """Periodic housekeeping; safe to run on every instance at once."""
        # Kept for a while: the save below can fail, and a server can even die before the
        # request that started it has saved the match as live.
        now = time.monotonic()
        self._gone |= dict.fromkeys(self.allocator.reap(), now + GONE_MEMORY_S)
        gone = list(self._gone)
        with self.sessions.begin() as db:
            abandoned = matches.abandon(db, gone) + matches.abandon_overdue(db, self.settings)
            auth.delete_expired(db)
            idempotency.delete_expired(db, self.settings.idempotency_ttl_s)
            self.matchmaker.delete_stale(db)
        self._gone = {match_id: end for match_id, end in self._gone.items() if end > now}
        if abandoned:
            self.metrics.inc("penfight_matches_abandoned_total", abandoned)

    def check_signup_limit(self, network: str) -> None:
        """Guest accounts are free, so making them is limited more than logging in."""
        wait = self.signups.take(network, self.settings.rate_limit_signup_per_min)
        if wait > 0:
            self.metrics.inc("penfight_rate_limited_total", kind="signup")
            headers = {"Retry-After": str(int(wait) + 1)}
            raise ApiError(429, "rate_limited", "Too many new accounts; try later", headers)

    def close_orphaned_matches(self) -> None:
        """At startup: the local allocator forgets its servers when the backend stops."""
        if self.settings.allocator == "local":
            with self.sessions.begin() as db:
                matches.cancel_all_open(db)

    def stop_game_servers(self) -> None:
        stopped = self.allocator.shutdown()
        with self.sessions.begin() as db:
            matches.cancel(db, stopped)
