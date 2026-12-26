"""Engine and session factory.

SQLite (dev/tests): every transaction starts with BEGIN IMMEDIATE, so writers are
fully serialized. Postgres: row locks (`with_for_update`), conditional updates and
unique constraints give the same guarantees with real concurrency.
"""

from __future__ import annotations

from pathlib import Path

from sqlalchemy import Engine, create_engine, event, text
from sqlalchemy.engine import make_url
from sqlalchemy.orm import Session, sessionmaker

SQLITE_BUSY_TIMEOUT_S = 15
POOL_TIMEOUT_S = 5
SPARE_CONNECTIONS = 5  # housekeeping and /readyz, on top of one per running request
POSTGRES_OPTIONS = (
    "-c lock_timeout=5000 -c statement_timeout=10000 -c idle_in_transaction_session_timeout=15000"
)


def make_engine(database_url: str, connections: int = 5) -> Engine:
    url = make_url(database_url)
    pool = {
        "pool_size": connections, "max_overflow": SPARE_CONNECTIONS, "pool_timeout": POOL_TIMEOUT_S,
    }  # fmt: skip
    if url.get_backend_name() != "sqlite":
        if url.drivername in ("postgresql", "postgres"):
            url = url.set(drivername="postgresql+psycopg")
        return create_engine(
            url, pool_pre_ping=True, connect_args={"options": POSTGRES_OPTIONS}, **pool
        )

    if url.database and url.database != ":memory:":
        Path(url.database).parent.mkdir(parents=True, exist_ok=True)
    if url.database in (None, "", ":memory:"):
        pool = {}  # one shared connection
    engine = create_engine(
        url, connect_args={"timeout": SQLITE_BUSY_TIMEOUT_S, "check_same_thread": False}, **pool
    )

    @event.listens_for(engine, "connect")
    def _configure(dbapi_connection, _record) -> None:  # noqa: ANN001
        dbapi_connection.isolation_level = None  # we issue BEGIN ourselves
        dbapi_connection.execute("PRAGMA journal_mode=WAL")
        dbapi_connection.execute("PRAGMA foreign_keys=ON")

    @event.listens_for(engine, "begin")
    def _begin(connection) -> None:  # noqa: ANN001
        connection.exec_driver_sql("BEGIN IMMEDIATE")

    return engine


def make_session_factory(engine: Engine) -> sessionmaker[Session]:
    return sessionmaker(engine, expire_on_commit=False)


def advisory_lock(db: Session, key: int) -> None:
    """Cluster-wide lock held until the transaction ends (SQLite is already serialized)."""
    if db.get_bind().dialect.name == "postgresql":
        db.execute(text("SELECT pg_advisory_xact_lock(:key)"), {"key": key})
