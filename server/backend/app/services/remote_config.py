"""Live tuning. Values are layered: base overrides, then the player's experiment arms."""

from __future__ import annotations

import time
from typing import Any

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.errors import ApiError
from app.models import RemoteConfigVersion
from app.schemas import RemoteConfigUpdate
from app.security import sha256_hex

SECTIONS = ("rules", "physics", "feel")
BUCKET_COUNT = 100
MAX_REWARD = 10_000  # a typo here would pay every player
REWARD_KEYS = ("coins_win", "coins_loss", "coins_per_ring_out")


def latest(db: Session) -> RemoteConfigVersion:
    row = db.scalar(select(RemoteConfigVersion).order_by(RemoteConfigVersion.version.desc()))
    return row or RemoteConfigVersion(
        version=0, overrides={}, experiments=[], note="", created_at=0
    )


def save(db: Session, update: RemoteConfigUpdate) -> RemoteConfigVersion:
    if latest(db).version != update.expected_version:
        raise _stale()
    names = [experiment.name for experiment in update.experiments]
    if len(set(names)) != len(names):
        raise ApiError(422, "invalid_experiment", "Experiment names must be unique")
    for experiment in update.experiments:
        if any(set(REWARD_KEYS) & set(arm.overrides.rules) for arm in experiment.variants):
            raise ApiError(422, "invalid_experiment", "Rewards cannot be part of an experiment")
        if sum(variant.weight for variant in experiment.variants) != BUCKET_COUNT:
            raise ApiError(422, "invalid_experiment", f"'{experiment.name}' weights must total 100")
    for key in REWARD_KEYS:
        value = update.overrides.rules.get(key, 0)
        if isinstance(value, bool) or not isinstance(value, int) or not 0 <= value <= MAX_REWARD:
            raise ApiError(422, "invalid_reward", f"rules.{key} must be a whole number, 0 to {MAX_REWARD}")
    row = RemoteConfigVersion(
        version=update.expected_version + 1,
        overrides=update.overrides.model_dump(),
        experiments=[experiment.model_dump() for experiment in update.experiments],
        note=update.note,
        created_at=time.time(),
    )
    try:
        with db.begin_nested():
            db.add(row)
    except IntegrityError:
        raise _stale() from None
    return row


def bucket(experiment_name: str, player_id: str) -> int:
    """Stable 0-99 bucket. Hashing the name too keeps experiments independent."""
    return int(sha256_hex(f"{experiment_name}:{player_id}")[:8], 16) % BUCKET_COUNT


def resolve(
    config: RemoteConfigVersion, player_id: str | None
) -> tuple[dict[str, dict[str, Any]], dict[str, str]]:
    """The overrides for one player and the variant they got in each experiment."""
    merged = {section: dict(config.overrides.get(section, {})) for section in SECTIONS}
    variants: dict[str, str] = {}
    for experiment in config.experiments if player_id else []:
        position = bucket(experiment["name"], player_id)
        for variant in experiment["variants"]:
            position -= variant["weight"]
            if position < 0:
                variants[experiment["name"]] = variant["name"]
                for section in SECTIONS:
                    merged[section].update(variant["overrides"].get(section, {}))
                break
    return merged, variants


def match_rewards(db: Session, catalog_rewards: dict[str, int]) -> dict[str, int]:
    """Coin rewards both players of a match are paid by (experiments never apply)."""
    rules = latest(db).overrides.get("rules", {})
    return {key: rules.get(key, catalog_rewards[key]) for key in REWARD_KEYS}


def _stale() -> ApiError:
    return ApiError(409, "stale_version", "Someone else changed the config; reload it first")
