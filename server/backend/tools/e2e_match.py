#!/usr/bin/env python3
"""Plays one real online match on this computer and checks that it was paid out.

    ./run.sh e2e

Backend (temporary database) -> two guests queue -> the backend starts a real Godot game
server -> two headless Godot clients join with their tickets and let bots play -> the
server reports the signed result -> wallets, ratings and server clean-up are checked.
Everything stays on 127.0.0.1.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import httpx

BACKEND_ROOT = Path(__file__).resolve().parents[1]
PROJECT_ROOT = BACKEND_ROOT.parents[1]
GODOT = str(PROJECT_ROOT / "tools" / "gd.sh")
CLIENT_SCENE = "res://game/net/net_test_scene.tscn"
API_PORT = 18080
API_URL = f"http://127.0.0.1:{API_PORT}"
STARTUP_TIMEOUT_S = 20
MATCH_TIMEOUT_S = 240
CLEANUP_TIMEOUT_S = 20


def main() -> int:
    work_dir = Path(tempfile.mkdtemp(prefix="penfight-e2e-"))
    print(f"logs: {work_dir}")
    processes: list[subprocess.Popen[bytes]] = []
    try:
        processes.append(start_backend(work_dir))
        with httpx.Client(base_url=API_URL, timeout=10) as api:
            wait_until(lambda: is_up(api), STARTUP_TIMEOUT_S, "backend did not start")
            players = [login(api, seat) for seat in (0, 1)]
            joins = pair(api, players)
            print(f"match {joins[0]['match_id']} on port {joins[0]['port']}")
            for player, join in zip(players, joins, strict=True):
                processes.append(start_client(work_dir, player["id"], join))
            check_payout(api, players)
        print("E2E PASSED")
        return 0
    except AssertionError as error:
        print(f"E2E FAILED: {error}")
        return 1
    finally:
        for process in reversed(processes):  # the backend last: it reaps the game server
            process.terminate()
        for process in processes:
            process.wait(timeout=15)


def start_backend(work_dir: Path) -> subprocess.Popen[bytes]:
    environment = {
        **os.environ,
        "DATABASE_URL": f"sqlite:///{work_dir / 'e2e.db'}",
        "PENFIGHT_ENV": "development",
        "PENFIGHT_ALLOCATOR": "local",
        "PENFIGHT_BACKEND_URL": API_URL,
        "PENFIGHT_GAME_SERVER_LOG_DIR": str(work_dir),
        "PENFIGHT_GAME_SERVER_PORT_MIN": "17850",
        "PENFIGHT_GAME_SERVER_PORT_MAX": "17859",
    }
    command = [
        sys.executable, "-m", "uvicorn", "--factory", "app.main:create_app",
        "--host", "127.0.0.1", "--port", str(API_PORT), "--no-access-log",
    ]  # fmt: skip
    with (work_dir / "backend.log").open("wb") as log:
        return subprocess.Popen(
            command, cwd=BACKEND_ROOT, env=environment, stdout=log, stderr=subprocess.STDOUT
        )


def start_client(work_dir: Path, player_id: str, join: dict) -> subprocess.Popen[bytes]:
    command = [
        GODOT, "--headless", CLIENT_SCENE, "--",
        f"--join={join['host']}", f"--port={join['port']}", f"--seat={join['seat']}",
        f"--player-id={player_id}", f"--ticket={join['ticket']}",
        "--auto-ready", "--autoplay", "--bare", "--quit-after-match", "--net-log",
    ]  # fmt: skip
    with (work_dir / f"client{join['seat']}.log").open("wb") as log:
        return subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT)


def is_up(api: httpx.Client) -> bool:
    try:
        return api.get("/readyz").status_code == 200
    except httpx.TransportError:
        return False


def login(api: httpx.Client, number: int) -> dict:
    body = api.post("/v1/auth/guest", json={"device_id": f"e2e-device-{number:010d}"}).json()
    headers = {"Authorization": f"Bearer {body['access_token']}"}
    return {"id": body["player_id"], "headers": headers}


def pair(api: httpx.Client, players: list[dict]) -> list[dict]:
    tickets = [
        api.post("/v1/matchmaking/tickets", json={}, headers=player["headers"]).json()
        for player in players
    ]
    path = f"/v1/matchmaking/tickets/{tickets[0]['ticket_id']}"
    first = api.get(path, headers=players[0]["headers"]).json()
    assert first["status"] == tickets[1]["status"] == "matched", "players were not paired"
    return [first["allocation"], tickets[1]["allocation"]]


def check_payout(api: httpx.Client, players: list[dict]) -> None:
    def rewards(player: dict) -> list[int]:
        rows = api.get("/v1/wallet/ledger", headers=player["headers"]).json()
        return [row["delta"] for row in rows if row["reason"] == "match_reward"]

    wait_until(lambda: any(map(rewards, players)), MATCH_TIMEOUT_S, "no result was reported")
    ratings = []
    for player in players:
        profile = api.get("/v1/players/me", headers=player["headers"]).json()
        ratings.append(profile["stats"]["rating"])
        assert profile["stats"]["matches"] == 1, "the match was not counted exactly once"
        assert len(rewards(player)) == 1, "a player was not paid exactly once"
    print(f"rewards {[rewards(player)[0] for player in players]}, ratings {ratings}")
    wait_until(
        lambda: "penfight_game_servers_active 0" in api.get("/metrics").text,
        CLEANUP_TIMEOUT_S,
        "the game server was not cleaned up",
    )


def wait_until(is_done, timeout_s: float, failure: str) -> None:  # noqa: ANN001
    deadline = time.monotonic() + timeout_s
    while not is_done():
        assert time.monotonic() < deadline, failure
        time.sleep(0.5)


if __name__ == "__main__":
    sys.exit(main())
