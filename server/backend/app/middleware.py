"""Pure ASGI middleware: request ids + logs + metrics, body size limit, rate limits."""

from __future__ import annotations

import logging
import re
import threading
import time
import uuid

from starlette.datastructures import Headers, MutableHeaders
from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.container import Container
from app.errors import ApiError, envelope
from app.observability import log, log_event
from app.security import read_access_token

REQUEST_ID_PATTERN = re.compile(r"[A-Za-z0-9_-]{8,64}")
# Probes, and server-to-server calls that are signed and network-restricted.
UNLIMITED_PREFIXES = ("/healthz", "/readyz", "/metrics", "/internal/")
LOGIN_PREFIX = "/v1/auth/"
WINDOW_S = 60.0


class RequestContextMiddleware:
    """Outermost layer. Also turns unexpected exceptions into the error envelope."""

    def __init__(self, app: ASGIApp, container: Container) -> None:
        self._app = app
        self._metrics = container.metrics

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self._app(scope, receive, send)
            return
        incoming = Headers(scope=scope).get("x-request-id", "")
        request_id = incoming if REQUEST_ID_PATTERN.fullmatch(incoming) else uuid.uuid4().hex
        started = time.perf_counter()
        status = 0

        async def send_with_id(message: Message) -> None:
            nonlocal status
            if message["type"] == "http.response.start":
                status = message["status"]
                MutableHeaders(scope=message)["X-Request-Id"] = request_id
            await send(message)

        try:
            await self._app(scope, receive, send_with_id)
        except Exception:
            log.exception("unhandled_error", extra={"fields": {"request_id": request_id}})
            if status == 0:
                body = envelope("internal_error", "Something went wrong")
                await JSONResponse(body, 500)(scope, receive, send_with_id)
        seconds = time.perf_counter() - started
        # The route template, not the raw path, keeps ids and room codes out of metrics.
        route = getattr(scope.get("route"), "path", "unmatched")
        self._metrics.observe_request(scope["method"], route, status, seconds)
        log_event(
            "request",
            logging.WARNING if status >= 500 else logging.INFO,
            request_id=request_id,
            method=scope["method"],
            route=route,
            status=status,
            ms=round(seconds * 1000, 1),
            ip=client_ip(scope),
            player_id=scope.get("player_id"),
        )


class BodyLimitMiddleware:
    """Buffers the (small, JSON) body and refuses anything over the limit."""

    def __init__(self, app: ASGIApp, max_bytes: int) -> None:
        self._app = app
        self._max_bytes = max_bytes

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self._app(scope, receive, send)
            return
        body = bytearray()
        more = True
        while more:
            message = await receive()
            if message["type"] == "http.disconnect":
                return
            body += message.get("body", b"")
            more = message.get("more_body", False)
            if len(body) > self._max_bytes:
                error = envelope("body_too_large", "Request body is too large")
                await JSONResponse(error, 413)(scope, receive, send)
                return
        delivered = False

        async def replay() -> Message:
            nonlocal delivered
            if delivered:
                return await receive()
            delivered = True
            return {"type": "http.request", "body": bytes(body), "more_body": False}

        await self._app(scope, replay, send)


class TokenBuckets:
    """In-memory token buckets. Per process: move to Redis when running several."""

    def __init__(self) -> None:
        self._buckets: dict[str, tuple[float, float]] = {}
        self._lock = threading.Lock()
        self._next_prune = time.monotonic() + WINDOW_S

    def take(self, key: str, per_minute: int) -> float:
        """Uses one token. Returns 0 when allowed, else seconds until the next one."""
        now = time.monotonic()
        with self._lock:
            if now >= self._next_prune:  # a bucket idle for a full window is full again
                self._buckets = {k: v for k, v in self._buckets.items() if now - v[1] < WINDOW_S}
                self._next_prune = now + WINDOW_S
            tokens, updated = self._buckets.get(key, (float(per_minute), now))
            tokens = min(float(per_minute), tokens + (now - updated) * per_minute / WINDOW_S)
            allowed = tokens >= 1.0
            self._buckets[key] = (tokens - 1.0 if allowed else tokens, now)
        return 0.0 if allowed else (1.0 - tokens) * WINDOW_S / per_minute


class RateLimitMiddleware:
    def __init__(self, app: ASGIApp, container: Container) -> None:
        self._app = app
        self._settings = container.settings
        self._metrics = container.metrics
        self._buckets = TokenBuckets()

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http" or scope["path"].startswith(UNLIMITED_PREFIXES):
            await self._app(scope, receive, send)
            return
        for key, per_minute in self._limits(scope):
            wait = self._buckets.take(key, per_minute)
            if wait > 0:
                self._metrics.inc("penfight_rate_limited_total", kind=key.partition(":")[0])
                response = JSONResponse(
                    envelope("rate_limited", "Too many requests; slow down"),
                    429,
                    {"Retry-After": str(int(wait) + 1)},
                )
                await response(scope, receive, send)
                return
        await self._app(scope, receive, send)

    def _limits(self, scope: Scope) -> list[tuple[str, int]]:
        ip = client_ip(scope)
        limits = [(f"ip:{ip}", self._settings.rate_limit_ip_per_min)]
        if scope["path"].startswith(LOGIN_PREFIX):
            limits.append((f"login:{ip}", self._settings.rate_limit_login_per_min))
        scheme, _, token = Headers(scope=scope).get("authorization", "").partition(" ")
        if scheme.lower() == "bearer":
            try:
                player_id = read_access_token(self._settings.jwt_secret, token)
            except ApiError:
                return limits  # the auth dependency will answer 401
            scope["player_id"] = player_id
            limits.append((f"player:{player_id}", self._settings.rate_limit_player_per_min))
        return limits


def client_ip(scope: Scope) -> str:
    """The TCP peer. Behind a load balancer run uvicorn with --forwarded-allow-ips so
    it fills this in from X-Forwarded-For; never trust that header directly."""
    client = scope.get("client")
    return client[0] if client else "unknown"
