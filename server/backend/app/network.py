"""Who is calling, and how often they may."""

from __future__ import annotations

import ipaddress
import threading
import time

from starlette.types import Scope

IPV6_SUBSCRIBER_PREFIX = 64
WINDOW_S = 60.0


def client_ip(scope: Scope) -> str:
    """The TCP peer. Behind a load balancer run uvicorn with --forwarded-allow-ips so
    it fills this in from X-Forwarded-For; never trust that header directly."""
    client = scope.get("client")
    return client[0] if client else "unknown"


def client_network(scope: Scope) -> str:
    """The key to limit by. One IPv6 subscriber owns a whole /64, so that counts as one."""
    text = client_ip(scope)
    try:
        address = ipaddress.ip_address(text.partition("%")[0])
    except ValueError:
        return text
    if address.version == 4:
        return str(address)
    if address.ipv4_mapped is not None:
        return str(address.ipv4_mapped)
    return str(ipaddress.ip_network((address, IPV6_SUBSCRIBER_PREFIX), strict=False))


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
