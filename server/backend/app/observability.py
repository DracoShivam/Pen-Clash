"""Structured JSON logs and a tiny Prometheus text-format registry."""

from __future__ import annotations

import json
import logging
import sys
import threading
import time
from collections import defaultdict
from collections.abc import Callable

log = logging.getLogger("penfight")

LATENCY_BUCKETS_S = (0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5)

Labels = tuple[tuple[str, str], ...]


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        entry = {
            "ts": round(record.created, 3),
            "level": record.levelname.lower(),
            "msg": record.getMessage(),
            **getattr(record, "fields", {}),
        }
        if record.exc_info:
            entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(entry, default=str)


def setup_logging(level: str) -> None:
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    log.handlers = [handler]
    log.setLevel(level.upper())
    log.propagate = False


def log_event(message: str, level: int = logging.INFO, **fields: object) -> None:
    log.log(level, message, extra={"fields": fields})


class Metrics:
    """Per-process counters; Prometheus sums them across instances."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._counters: dict[str, dict[Labels, float]] = defaultdict(lambda: defaultdict(float))
        self._gauges: dict[str, Callable[[], float]] = {}
        self._started = time.time()

    def inc(self, name: str, amount: float = 1.0, **labels: object) -> None:
        with self._lock:
            self._counters[name][_labels(labels)] += amount

    def gauge(self, name: str, read: Callable[[], float]) -> None:
        self._gauges[name] = read

    def observe_request(self, method: str, route: str, status: int, seconds: float) -> None:
        self.inc("penfight_http_requests_total", method=method, route=route, status=status)
        name = "penfight_http_request_seconds"
        with self._lock:
            for bound in LATENCY_BUCKETS_S:
                if seconds <= bound:
                    self._counters[f"{name}_bucket"][_labels({"route": route, "le": bound})] += 1
            self._counters[f"{name}_bucket"][_labels({"route": route, "le": "+Inf"})] += 1
            self._counters[f"{name}_sum"][_labels({"route": route})] += seconds
            self._counters[f"{name}_count"][_labels({"route": route})] += 1

    def render(self) -> str:
        lines = ["# TYPE penfight_http_request_seconds histogram"]
        with self._lock:
            for name, series in sorted(self._counters.items()):
                if name.endswith("_total"):
                    lines.append(f"# TYPE {name} counter")
                for labels, value in series.items():
                    text = ",".join(f'{key}="{val}"' for key, val in labels)
                    lines.append(f"{name}{{{text}}} {value:g}" if text else f"{name} {value:g}")
        for name, read in self._gauges.items():
            lines += [f"# TYPE {name} gauge", f"{name} {read():g}"]
        lines += [
            "# TYPE penfight_uptime_seconds gauge",
            f"penfight_uptime_seconds {time.time() - self._started:.0f}",
        ]
        return "\n".join(lines) + "\n"


def _labels(labels: dict[str, object]) -> Labels:
    return tuple(
        (key, str(value).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " "))
        for key, value in labels.items()
    )
