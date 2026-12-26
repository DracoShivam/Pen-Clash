"""App factory. Run with: uvicorn --factory app.main:create_app"""

from __future__ import annotations

import asyncio
import contextlib
from collections.abc import AsyncIterator

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy.exc import OperationalError, SQLAlchemyError
from sqlalchemy.exc import TimeoutError as PoolTimeoutError
from starlette.concurrency import run_in_threadpool
from starlette.exceptions import HTTPException

from app.api import admin, auth, catalog, config, economy, internal, matchmaking, ops, players
from app.config import Settings
from app.container import Container
from app.errors import ApiError, envelope
from app.middleware import (
    BodyLimitMiddleware,
    ConcurrencyMiddleware,
    RateLimitMiddleware,
    RequestContextMiddleware,
)
from app.models import Base
from app.observability import log, log_event, setup_logging
from app.schemas import ErrorResponse


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings.from_env()
    setup_logging(settings.log_level)
    container = Container.build(settings)

    @contextlib.asynccontextmanager
    async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
        # Alembic migrations replace this before the first schema change in production.
        Base.metadata.create_all(container.engine)
        await run_in_threadpool(container.close_orphaned_matches)
        sweeper = asyncio.create_task(_sweep_forever(container))
        if not settings.is_production:
            log.warning("INSECURE %s MODE: public secrets, fake purchases", settings.env.upper())
        log_event("started", env=settings.env, catalog=container.catalog.version)
        yield
        sweeper.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await sweeper
        await run_in_threadpool(container.stop_game_servers)
        container.engine.dispose()
        log_event("stopped")

    app = FastAPI(
        title="Pen Fight Backend",
        version="1.0.0",
        lifespan=lifespan,
        docs_url=None if settings.is_production else "/docs",
        redoc_url=None,
        openapi_url=None if settings.is_production else "/openapi.json",
        responses={"4XX": {"model": ErrorResponse}, "5XX": {"model": ErrorResponse}},
    )
    app.state.container = container
    for module in (
        auth, players, catalog, economy, matchmaking, config, admin, internal, ops,
    ):  # fmt: skip
        app.include_router(module.router)

    # Last added = outermost.
    app.add_middleware(ConcurrencyMiddleware, limit=settings.max_concurrent_requests)
    app.add_middleware(BodyLimitMiddleware, max_bytes=settings.max_body_bytes)
    app.add_middleware(RateLimitMiddleware, container=container)
    app.add_middleware(RequestContextMiddleware, container=container)
    _add_error_handlers(app)
    return app


async def _sweep_forever(container: Container) -> None:
    while True:
        await asyncio.sleep(container.settings.sweep_interval_s)
        try:
            await run_in_threadpool(container.sweep)
        except Exception:  # housekeeping must survive a database hiccup
            log.exception("sweep_failed")


def _add_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def _api_error(_request: Request, error: ApiError) -> JSONResponse:
        return JSONResponse(envelope(error.code, error.message), error.status, error.headers)

    @app.exception_handler(PoolTimeoutError)
    @app.exception_handler(OperationalError)
    async def _database_error(_request: Request, error: SQLAlchemyError) -> JSONResponse:
        """Lock timeouts, deadlocks, lost or no free connections: rolled back, so safe to retry."""
        log.error("database_error", exc_info=error)
        body = envelope("database_busy", "Please try again")
        return JSONResponse(body, 503, {"Retry-After": "1"})

    @app.exception_handler(RequestValidationError)
    async def _validation_error(_request: Request, error: RequestValidationError) -> JSONResponse:
        first = error.errors()[0]
        where = ".".join(str(part) for part in first["loc"])
        return JSONResponse(envelope("invalid_request", f"{where}: {first['msg']}"), 422)

    @app.exception_handler(HTTPException)
    async def _http_error(_request: Request, error: HTTPException) -> JSONResponse:
        code = {404: "not_found", 405: "method_not_allowed"}.get(error.status_code, "http_error")
        return JSONResponse(envelope(code, str(error.detail)), error.status_code, error.headers)
