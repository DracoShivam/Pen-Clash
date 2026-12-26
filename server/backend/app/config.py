"""12-factor settings: every value comes from a PENFIGHT_* environment variable.

Fails closed: without PENFIGHT_ENV this is production, which refuses to start with the
development secrets or plugins below (see `Settings.production_problems`).
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from pathlib import Path
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

BACKEND_ROOT = Path(__file__).resolve().parents[1]
PROJECT_ROOT = BACKEND_ROOT.parents[1]
DEV_SECRET_PREFIX = "dev-only-"
MIN_SECRET_LENGTH = 32


class Settings(BaseModel):
    """Field `foo_bar` is read from env `PENFIGHT_FOO_BAR` (DATABASE_URL has no prefix)."""

    model_config = ConfigDict(frozen=True)

    env: Literal["development", "test", "production"] = "production"
    log_level: str = "INFO"

    # Storage and content
    database_url: str = f"sqlite:///{BACKEND_ROOT / '.run' / 'penfight.db'}"
    catalog_path: Path = BACKEND_ROOT / "catalog.json"

    # Secrets
    jwt_secret: str = DEV_SECRET_PREFIX + "jwt-secret-do-not-use-in-production"
    server_secret: str = DEV_SECRET_PREFIX + "server-secret-do-not-use-in-production"
    admin_token: str = DEV_SECRET_PREFIX + "admin-token-do-not-use-in-production"

    # Token lifetimes
    access_token_ttl_s: int = 15 * 60
    refresh_token_ttl_s: int = 30 * 24 * 3600
    join_ticket_ttl_s: int = 180

    # Economy
    starting_coins: int = Field(default=300, ge=0)
    starting_gems: int = Field(default=0, ge=0)
    idempotency_ttl_s: int = 48 * 3600
    fake_iap_enabled: bool = True

    # Matchmaking
    regions: tuple[str, ...] = ("local", "ap-south", "eu-west", "us-east")
    room_ttl_s: int = 600
    queue_window_base: int = 100
    queue_window_growth_per_s: float = 10.0
    queue_window_max: int = 800
    queue_heartbeat_timeout_s: float = 15.0
    max_live_matches_per_player: int = 1
    # Everyone behind one address shares this (a household, a cafe, some mobile carriers).
    max_live_matches_per_address: int = 8
    # From the second match abandoned within the window on: 30 s, 60 s, 120 s, ...
    abandon_window_s: float = 600.0
    abandon_cooldown_s: float = 30.0
    allocation_timeout_s: float = 60.0

    # Rating
    elo_start: int = 1000
    elo_k: int = 32

    # Game-server allocation
    allocator: Literal["local", "fake", "agones", "gamelift"] = "local"
    game_server_host: str = "127.0.0.1"
    # Interface the game servers listen on. "*" = all (needed for phones on the LAN).
    game_server_bind: str = "127.0.0.1"
    game_server_port_min: int = 7800
    game_server_port_max: int = 7849
    game_server_command: str = str(PROJECT_ROOT / "tools" / "gd.sh")
    game_server_log_dir: Path = BACKEND_ROOT / ".run" / "logs"
    backend_url: str = "http://127.0.0.1:8000"
    match_max_lifetime_s: float = 900.0
    # A game server nobody plays on gives up this fast, so no-shows hold it only briefly.
    match_start_timeout_s: int = 40
    match_release_grace_s: float = 8.0
    sweep_interval_s: float = 2.0

    # Abuse protection
    rate_limit_ip_per_min: int = Field(default=600, gt=0)
    rate_limit_player_per_min: int = Field(default=180, gt=0)
    rate_limit_login_per_min: int = Field(default=60, gt=0)
    rate_limit_signup_per_min: int = Field(default=10, gt=0)
    max_body_bytes: int = 64 * 1024
    # Each running request may need one worker thread and one database connection. Must
    # stay below the 40 threads of the pool, or requests can block each other for good.
    max_concurrent_requests: int = Field(default=20, gt=0, le=32)

    @classmethod
    def from_env(cls, environ: Mapping[str, str] | None = None) -> Settings:
        source = os.environ if environ is None else environ
        values: dict[str, object] = {}
        for name in cls.model_fields:
            raw = source.get(f"PENFIGHT_{name.upper()}")
            if raw is not None:
                values[name] = _split(raw) if name == "regions" else raw
        if "DATABASE_URL" in source:
            values["database_url"] = source["DATABASE_URL"]
        settings = cls.model_validate(values)
        problems = settings.production_problems()
        if problems:
            raise RuntimeError("Refusing to start in production: " + "; ".join(problems))
        return settings

    @property
    def is_production(self) -> bool:
        return self.env == "production"

    def production_problems(self) -> list[str]:
        """Everything that makes this configuration unsafe to run in production."""
        if not self.is_production:
            return []
        problems = []
        secrets = {
            "PENFIGHT_JWT_SECRET": self.jwt_secret,
            "PENFIGHT_SERVER_SECRET": self.server_secret,
            "PENFIGHT_ADMIN_TOKEN": self.admin_token,
        }
        for name, value in secrets.items():
            if value.startswith(DEV_SECRET_PREFIX) or len(value) < MIN_SECRET_LENGTH:
                problems.append(
                    f"{name} must be a unique secret of {MIN_SECRET_LENGTH}+ characters"
                )
        if len(set(secrets.values())) != len(secrets):
            problems.append("the three secrets must differ from each other")
        if self.fake_iap_enabled:
            problems.append("PENFIGHT_FAKE_IAP_ENABLED must be false")
        if self.allocator == "fake":
            problems.append("PENFIGHT_ALLOCATOR must not be 'fake'")
        if self.database_url.startswith("sqlite"):
            problems.append("DATABASE_URL must point at Postgres")
        return problems


def _split(text: str) -> list[str]:
    return [part.strip() for part in text.split(",") if part.strip()]
