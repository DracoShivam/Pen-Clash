"""Shared fixtures. Each test gets its own database file and a fixed small catalog, so
balance changes in res://data never break the suite.

Set TEST_DATABASE_URL to an EMPTY, DISPOSABLE Postgres database to run everything there
instead of SQLite; its tables are dropped before every test."""

from __future__ import annotations

import itertools
import json
import os
import uuid
from collections.abc import Callable, Iterator
from pathlib import Path
from typing import Any

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import update

from app.config import Settings
from app.db import make_engine
from app.main import create_app
from app.models import Base, PlayerStats
from app.security import hmac_hex, match_secret

SERVER_SECRET = "test-server-secret"
ADMIN_TOKEN = "test-admin-token"


def _item(item_id: str, coins: int = 0, gems: int = 0, free: bool = False) -> dict[str, Any]:
    return {
        "id": item_id, "display_name": item_id.title(), "price_coins": coins,
        "price_gems": gems, "unlocked_by_default": free, "rarity": "Common",
    }  # fmt: skip


CATALOG = {
    "version": "testcatalog",
    "pens": [_item("classic", free=True), _item("tank", 300), _item("lancer", 200, 25)],
    "skins": [_item("ink", free=True), _item("gold", 0, 10)],
    "arenas": [_item("desk", free=True)],
    "products": [
        {"id": "coins_small", "title": "Coins", "grants_coins": 500, "grants_gems": 0,
         "grants_item_ids": []},
        {"id": "starter", "title": "Starter", "grants_coins": 100, "grants_gems": 20,
         "grants_item_ids": ["lancer", "remove_ads"]},
    ],
    "rewards": {"coins_win": 50, "coins_loss": 15, "coins_per_ring_out": 10},
}  # fmt: skip


class Api:
    """One logged-in player talking to the backend."""

    def __init__(self, client: TestClient, device_id: str) -> None:
        self.client = client
        login = client.post("/v1/auth/guest", json={"device_id": device_id})
        assert login.status_code == 200, login.text
        self.tokens = login.json()
        self.id: str = self.tokens["player_id"]
        self.headers = {"Authorization": f"Bearer {self.tokens['access_token']}"}

    def get(self, path: str, **kwargs: Any):  # noqa: ANN201
        return self.client.get(path, headers=self.headers, **kwargs)

    def post(self, path: str, body: dict | None = None, key: str | None = None):  # noqa: ANN201
        headers = {**self.headers, **({"Idempotency-Key": key} if key else {})}
        return self.client.post(path, json=body, headers=headers)

    def patch(self, path: str, body: dict):  # noqa: ANN201
        return self.client.patch(path, json=body, headers=self.headers)

    def delete(self, path: str):  # noqa: ANN201
        return self.client.delete(path, headers=self.headers)

    def buy(self, item_id: str, currency: str = "coins", key: str | None = None, **extra: Any):  # noqa: ANN201
        body = {"item_id": item_id, "currency": currency, **extra}
        return self.post("/v1/store/purchase", body, key or uuid.uuid4().hex)

    def wallet(self) -> dict[str, int]:
        return self.get("/v1/wallet").json()

    def ledger(self) -> list[dict[str, Any]]:
        return self.get("/v1/wallet/ledger").json()


def error_code(response) -> str:  # noqa: ANN001
    body = response.json()
    assert set(body) == {"error"} and set(body["error"]) == {"code", "message"}
    return body["error"]["code"]


@pytest.fixture
def database_url(tmp_path: Path) -> str:
    url = os.environ.get("TEST_DATABASE_URL")
    if url is None:
        return f"sqlite:///{tmp_path / 'test.db'}"
    engine = make_engine(url)
    Base.metadata.drop_all(engine)
    engine.dispose()
    return url


@pytest.fixture
def settings(tmp_path: Path, database_url: str) -> Settings:
    catalog_path = tmp_path / "catalog.json"
    catalog_path.write_text(json.dumps(CATALOG))
    return Settings(
        env="test",
        log_level="ERROR",
        database_url=database_url,
        catalog_path=catalog_path,
        jwt_secret="test-jwt-secret-that-is-long-enough-for-hs256",
        server_secret=SERVER_SECRET,
        admin_token=ADMIN_TOKEN,
        allocator="fake",
        game_server_log_dir=tmp_path / "logs",
        rate_limit_ip_per_min=100_000,
        rate_limit_player_per_min=100_000,
        rate_limit_login_per_min=100_000,
        rate_limit_signup_per_min=100_000,
        max_live_matches_per_address=1000,
    )


@pytest.fixture
def make_client(settings: Settings) -> Iterator[Callable[..., TestClient]]:
    """Starts an app with some settings changed; everything is shut down afterwards."""
    clients: list[TestClient] = []

    def make(**overrides: Any) -> TestClient:
        client = TestClient(create_app(settings.model_copy(update=overrides)))
        client.__enter__()
        clients.append(client)
        return client

    yield make
    for client in clients:
        client.__exit__(None, None, None)


@pytest.fixture
def client(make_client: Callable[..., TestClient]) -> TestClient:
    return make_client()


@pytest.fixture
def new_player(client: TestClient) -> Callable[..., Api]:
    numbers = itertools.count()

    def make(on: TestClient = client, rating: int | None = None) -> Api:
        player = Api(on, f"test-device-number-{next(numbers):04d}")
        if rating is not None:
            with on.app.state.container.sessions.begin() as db:
                db.execute(
                    update(PlayerStats)
                    .where(PlayerStats.player_id == player.id)
                    .values(rating=rating)
                )
        return player

    return make


@pytest.fixture
def report(client: TestClient) -> Callable[..., Any]:
    """Posts a match result the way the game server does."""

    def send(match_id: str, on: TestClient = client, signature: str | None = None, **changes: Any):  # noqa: ANN202
        result = {
            "winner_seat": 0, "scores": [2, 1], "rounds": 3, "duration_s": 61.5, "forfeit": False,
            **changes,
        }  # fmt: skip
        raw = json.dumps(result).encode()
        headers = {"X-Signature": sign(match_id, raw) if signature is None else signature}
        return on.post(f"/internal/matches/{match_id}/result", content=raw, headers=headers)

    return send


def sign(match_id: str, raw: bytes) -> str:
    return hmac_hex(match_secret(SERVER_SECRET, match_id), raw)


def room_match(host: Api, guest: Api) -> tuple[dict[str, Any], dict[str, Any]]:
    """Plays through room creation; returns both players' join info."""
    code = host.post("/v1/rooms", {}).json()["code"]
    assert guest.post(f"/v1/rooms/{code}/join").status_code == 200
    assert host.post(f"/v1/rooms/{code}/ready", {}).json()["allocation"] is None
    guest_info = guest.post(f"/v1/rooms/{code}/ready", {}).json()["allocation"]
    host_info = host.get(f"/v1/rooms/{code}").json()["allocation"]
    return host_info, guest_info


def queue_match(first: Api, second: Api) -> tuple[dict[str, Any], dict[str, Any]]:
    """Pairs two players through quick match; returns both players' join info."""
    ticket = first.post("/v1/matchmaking/tickets", {}).json()
    assert ticket["status"] == "queued"
    second_info = second.post("/v1/matchmaking/tickets", {}).json()["allocation"]
    first_info = first.get(f"/v1/matchmaking/tickets/{ticket['ticket_id']}").json()["allocation"]
    return first_info, second_info
