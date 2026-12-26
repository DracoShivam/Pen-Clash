"""LocalProcessAllocator with a stand-in for the game server (a tiny shell script)."""

import os
import socket
import time
from pathlib import Path

import pytest

from app.errors import ApiError
from app.security import match_secret
from app.services.allocation import LocalProcessAllocator, make_allocator
from tests.conftest import error_code, room_match

STAND_IN = """#!/bin/sh
echo "args: $*"
env
exec sleep 60
"""


@pytest.fixture
def command(tmp_path: Path) -> str:
    script = tmp_path / "fake_server.sh"
    script.write_text(STAND_IN)
    script.chmod(0o755)
    return str(script)


@pytest.fixture
def make_local(settings, command):
    made = []

    def make(**overrides) -> LocalProcessAllocator:
        values = {
            "allocator": "local", "game_server_command": command, "match_release_grace_s": 0.0,
            "game_server_port_min": 17800, "game_server_port_max": 17801, **overrides,
        }  # fmt: skip
        made.append(make_allocator(settings.model_copy(update=values)))
        return made[-1]

    yield make
    for allocator in made:
        allocator.shutdown()


def wait_for_text(path: Path, text: str) -> str:
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        content = path.read_text()
        if text in content:
            return content
        time.sleep(0.02)
    raise AssertionError(f"{text!r} not in {path}")


def is_running(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def test_spawns_with_the_agreed_arguments_and_only_the_server_secret(
    make_local, settings, monkeypatch
):
    monkeypatch.setenv("PENFIGHT_JWT_SECRET", "must-not-leak")
    address = make_local().allocate("match1")
    log = wait_for_text(settings.game_server_log_dir / "match1.log", "PENFIGHT_SERVER_SECRET")
    assert (
        f"args: --headless -- --server --port={address.port} --bind=127.0.0.1 "
        "--match-id=match1 --backend-url=http://127.0.0.1:8000 --start-timeout=40"
    ) in log
    assert f"PENFIGHT_SERVER_SECRET={match_secret(settings.server_secret, 'match1')}" in log
    assert "must-not-leak" not in log


def test_ports_are_pooled_and_reused(make_local):
    allocator = make_local()
    ports = {allocator.allocate("a").port, allocator.allocate("b").port}
    assert ports == {17800, 17801}
    with pytest.raises(ApiError) as full:
        allocator.allocate("c")
    assert full.value.code == "no_server_capacity"
    allocator.release("a")
    assert allocator.reap() == ["a"] and allocator.active_count() == 1
    assert allocator.allocate("c").port in ports


def test_skips_ports_used_by_other_programs(make_local):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as other:
        other.bind(("", 17800))
        assert make_local().allocate("a").port == 17801


def test_grace_period_lifetime_and_crashes(make_local):
    graceful = make_local(match_release_grace_s=30.0)
    graceful.allocate("a")
    graceful.release("a")
    assert graceful.reap() == []  # still up so players see the result screen
    graceful.shutdown()
    overdue = make_local(match_max_lifetime_s=0.0)
    overdue.allocate("b")
    assert overdue.reap() == ["b"]
    crashing = make_local(game_server_command="/usr/bin/true")
    crashing.allocate("c")
    time.sleep(0.3)
    assert crashing.reap() == ["c"]


def test_missing_binary_is_no_capacity(make_local):
    with pytest.raises(ApiError):
        make_local(game_server_command="/does/not/exist").allocate("a")


def test_app_lifecycle_abandons_crashed_matches_and_reaps_on_shutdown(
    make_client, new_player, report, command
):
    client = make_client(
        allocator="local", game_server_command=command, sweep_interval_s=0.05,
        game_server_port_min=17810, game_server_port_max=17819,
    )  # fmt: skip
    a, b, c = (new_player(on=client) for _ in range(3))
    crashed, _ = room_match(a, b)
    servers = client.app.state.container.allocator._servers
    servers[crashed["match_id"]].process.kill()
    deadline = time.monotonic() + 5
    while a.get("/v1/matches/current").json()["allocation"] and time.monotonic() < deadline:
        time.sleep(0.05)
    assert error_code(report(crashed["match_id"], on=client)) == "match_closed"

    running, _ = room_match(a, c)
    pid = servers[running["match_id"]].process.pid
    assert is_running(pid)
    client.app.state.container.allocator.shutdown()
    assert not is_running(pid)


@pytest.mark.parametrize("name", ["agones", "gamelift"])
def test_fleet_stubs_say_so(settings, name):
    with pytest.raises(RuntimeError, match="stub"):
        make_allocator(settings.model_copy(update={"allocator": name}))
