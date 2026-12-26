"""Where game servers come from. One server process (or container) per match."""

from __future__ import annotations

import os
import signal
import socket
import subprocess
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol

from app.config import Settings
from app.errors import ApiError
from app.observability import log_event
from app.security import match_secret

TERMINATE_TIMEOUT_S = 3.0
# The child sees only what it needs: never the database URL, JWT secret or admin token.
CHILD_ENV_ALLOWLIST = ("PATH", "HOME", "TMPDIR", "LANG", "USER", "GODOT_BIN")


@dataclass(frozen=True)
class ServerAddress:
    host: str
    port: int


class GameServerAllocator(Protocol):
    def allocate(self, match_id: str) -> ServerAddress:
        """Starts (or claims) a server for the match. Raises ApiError 503 when full."""
        ...

    def release(self, match_id: str) -> None:
        """The match is over; the server may be taken back. Safe to call repeatedly."""
        ...

    def reap(self) -> list[str]:
        """Housekeeping, called every few seconds. Returns matches whose server is gone."""
        ...

    def active_count(self) -> int: ...

    def shutdown(self) -> list[str]:
        """Stops everything this backend instance started; returns those matches."""
        ...


def no_capacity() -> ApiError:
    return ApiError(503, "no_server_capacity", "No game server is free", {"Retry-After": "3"})


@dataclass
class _Server:
    process: subprocess.Popen[bytes]
    port: int
    stop_at: float


class LocalProcessAllocator:
    """Runs headless Godot processes on this machine. For development and LAN events;
    state is in memory, so run exactly one backend instance with it."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._servers: dict[str, _Server] = {}
        self._lock = threading.Lock()

    def allocate(self, match_id: str) -> ServerAddress:
        with self._lock:
            port = self._free_port()
            process = self._spawn(match_id, port)
            self._servers[match_id] = _Server(
                process, port, time.monotonic() + self._settings.match_max_lifetime_s
            )
        log_event("game_server_started", match_id=match_id, port=port, pid=process.pid)
        return ServerAddress(self._settings.game_server_host, port)

    def release(self, match_id: str) -> None:
        """Leaves the server up for a short grace period so clients see the result."""
        stop_at = time.monotonic() + self._settings.match_release_grace_s
        with self._lock:
            server = self._servers.get(match_id)
            if server is not None:
                server.stop_at = min(server.stop_at, stop_at)

    def reap(self) -> list[str]:
        now = time.monotonic()
        with self._lock:
            gone = {
                match_id: server
                for match_id, server in self._servers.items()
                if server.process.poll() is not None or now >= server.stop_at
            }
        # Can take seconds, so not under the lock: new matches must be able to start.
        self._stop(list(gone.values()))
        with self._lock:
            for match_id in gone:
                self._servers.pop(match_id, None)
        for match_id, server in gone.items():
            log_event("game_server_stopped", match_id=match_id, exit_code=server.process.returncode)
        return list(gone)

    def active_count(self) -> int:
        return len(self._servers)

    def shutdown(self) -> list[str]:
        with self._lock:
            stopped = list(self._servers)
            self._stop(list(self._servers.values()))
            self._servers.clear()
        return stopped

    def _spawn(self, match_id: str, port: int) -> subprocess.Popen[bytes]:
        settings = self._settings
        command = [
            settings.game_server_command,
            "--headless",
            "--",
            "--server",
            f"--port={port}",
            f"--bind={settings.game_server_bind}",
            f"--match-id={match_id}",
            f"--backend-url={settings.backend_url}",
            f"--start-timeout={settings.match_start_timeout_s}",
        ]
        environment = {key: os.environ[key] for key in CHILD_ENV_ALLOWLIST if key in os.environ}
        environment["PENFIGHT_SERVER_SECRET"] = match_secret(settings.server_secret, match_id)
        log_dir = Path(settings.game_server_log_dir)
        log_dir.mkdir(parents=True, exist_ok=True)
        try:
            with (log_dir / f"{match_id}.log").open("wb") as log_file:
                return subprocess.Popen(
                    command,
                    env=environment,
                    stdin=subprocess.DEVNULL,
                    stdout=log_file,
                    stderr=subprocess.STDOUT,
                    start_new_session=True,
                )
        except OSError as error:
            log_event("game_server_spawn_failed", error=str(error))
            raise no_capacity() from error

    def _free_port(self) -> int:
        used = {server.port for server in self._servers.values()}
        for port in range(
            self._settings.game_server_port_min, self._settings.game_server_port_max + 1
        ):
            if port not in used and _udp_port_is_free(port):
                return port
        raise no_capacity()

    @staticmethod
    def _stop(servers: list[_Server]) -> None:
        running = [server.process for server in servers if server.process.poll() is None]
        for process in running:
            _signal_group(process, signal.SIGTERM)
        deadline = time.monotonic() + TERMINATE_TIMEOUT_S
        for process in running:
            try:
                process.wait(max(0.0, deadline - time.monotonic()))
            except subprocess.TimeoutExpired:
                _signal_group(process, signal.SIGKILL)
                process.wait()


def _signal_group(process: subprocess.Popen[bytes], sig: signal.Signals) -> None:
    try:
        os.killpg(process.pid, sig)
    except ProcessLookupError:
        pass  # exited in the meantime


def _udp_port_is_free(port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        try:
            probe.bind(("", port))
        except OSError:
            return False
    return True


class FakeAllocator:
    """Dry run: hands out addresses without starting anything. Tests and client work."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._ports = range(settings.game_server_port_min, settings.game_server_port_max + 1)
        self.active: dict[str, int] = {}
        self._lock = threading.Lock()

    def allocate(self, match_id: str) -> ServerAddress:
        with self._lock:
            port = next((p for p in self._ports if p not in self.active.values()), None)
            if port is None:
                raise no_capacity()
            self.active[match_id] = port
        return ServerAddress(self._settings.game_server_host, port)

    def release(self, match_id: str) -> None:
        with self._lock:
            self.active.pop(match_id, None)

    def reap(self) -> list[str]:
        return []

    def active_count(self) -> int:
        return len(self.active)

    def shutdown(self) -> list[str]:
        stopped = list(self.active)
        self.active.clear()
        return stopped


class _StubAllocator:
    """Base for fleet backends that are documented but not written yet."""

    name = "fleet"

    def __init__(self, _settings: Settings) -> None:
        raise RuntimeError(f"The {self.name} allocator is a documented stub, not implemented yet")


class AgonesAllocator(_StubAllocator):
    """STUB. Kubernetes fleet with https://agones.dev:

    allocate: create a `GameServerAllocation` (allocation.agones.dev/v1) selecting the
      warm `penfight` Fleet in the match region, with the match id and backend URL as
      annotations; the game server reads them through the Agones SDK. Return
      status.address and status.ports[0].port. state == "UnAllocated" means no capacity.
    release: the game server calls SDK.Shutdown() after posting its result; delete the
      GameServer as a fallback. reap: list GameServers in Unhealthy/Shutdown state.
    PENFIGHT_SERVER_SECRET must be this match's `match_secret()`: send it with the
      allocation (annotation), never put the master secret on the Fleet template.
    """

    name = "agones"


class GameLiftAllocator(_StubAllocator):
    """STUB. Amazon GameLift Servers:

    allocate: `StartGameSessionPlacement` on the region's queue with
      GameProperties match_id/backend_url, then wait for the FULFILLED event and return
      IpAddress and Port. release: the server process calls ProcessEnding().
    reap: consume TIMED_OUT/FAILED placement and session-termination events.
    """

    name = "gamelift"


def make_allocator(settings: Settings) -> GameServerAllocator:
    implementations = {
        "local": LocalProcessAllocator,
        "fake": FakeAllocator,
        "agones": AgonesAllocator,
        "gamelift": GameLiftAllocator,
    }
    return implementations[settings.allocator](settings)
