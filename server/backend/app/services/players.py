"""Profiles, names and the leaderboard."""

from __future__ import annotations

import re
import secrets
import time
import unicodedata

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import Settings
from app.errors import ApiError
from app.models import Player, PlayerStats, Wallet
from app.schemas import (
    LeaderboardResponse,
    LeaderboardRow,
    ProfileResponse,
    ProfileUpdateRequest,
    StatsResponse,
)
from app.services import economy
from app.services.catalog import Catalog

NAME_PATTERN = re.compile(r"^\w(?:[\w .'-]{1,14})\w$")

# Placeholder list. Swap `is_name_allowed` for a moderation service before launch.
BLOCKED_NAME_PARTS = frozenset({"fuck", "shit", "cunt", "nigger", "faggot", "admin", "moderator"})
LEETSPEAK = str.maketrans("013457@$", "oieastas")


def is_name_allowed(name: str) -> bool:
    """Profanity hook: the single place that decides whether a name may be shown."""
    squashed = re.sub(r"[\W_]", "", name.lower().translate(LEETSPEAK))
    return not any(part in squashed for part in BLOCKED_NAME_PARTS)


def clean_name(raw: str) -> str:
    name = " ".join(unicodedata.normalize("NFKC", raw).split())
    if not NAME_PATTERN.fullmatch(name):
        raise ApiError(
            422, "invalid_name", "Names are 3-16 letters, digits, spaces or . ' - characters"
        )
    if not is_name_allowed(name):
        raise ApiError(422, "name_not_allowed", "Please choose a different name")
    return name


def create_player(db: Session, settings: Settings, device_hash: str) -> Player:
    now = time.time()
    player = Player(
        device_hash=device_hash,
        name=f"Pen{secrets.randbelow(10**6):06d}",
        created_at=now,
        last_login_at=now,
    )
    db.add(player)
    db.flush()
    db.add_all(
        [
            Wallet(player_id=player.id, coins=0, gems=0),
            PlayerStats(player_id=player.id, rating=settings.elo_start),
        ]
    )
    db.flush()
    for currency, amount in (("coins", settings.starting_coins), ("gems", settings.starting_gems)):
        economy.change_balance(db, player.id, currency, amount, "starting_balance", "new_player")
    return player


def profile(db: Session, player: Player) -> ProfileResponse:
    return ProfileResponse(
        player_id=player.id,
        name=player.name,
        selected_pen_id=player.selected_pen_id,
        selected_skin_id=player.selected_skin_id,
        stats=StatsResponse.model_validate(db.get_one(PlayerStats, player.id)),
    )


def update_profile(
    db: Session, catalog: Catalog, player: Player, request: ProfileUpdateRequest
) -> None:
    if request.name is not None:
        player.name = clean_name(request.name)
    if request.selected_pen_id is not None:
        _require_usable(db, catalog, player.id, request.selected_pen_id, "pens")
        player.selected_pen_id = request.selected_pen_id
    if request.selected_skin_id is not None:
        _require_usable(db, catalog, player.id, request.selected_skin_id, "skins")
        player.selected_skin_id = request.selected_skin_id
    db.flush()


def _require_usable(
    db: Session, catalog: Catalog, player_id: str, item_id: str, kind: str
) -> None:
    if catalog.kinds.get(item_id) != kind:
        raise ApiError(404, "unknown_item", f"'{item_id}' is not one of the {kind}")
    if not economy.owns(db, catalog, player_id, item_id):
        raise ApiError(403, "not_owned", "You do not own this item")


def leaderboard(db: Session, player_id: str, limit: int) -> LeaderboardResponse:
    """Players with at least one ranked match; equal ratings share a rank."""
    rank = func.rank().over(order_by=PlayerStats.rating.desc()).label("rank")
    ranked = (
        select(PlayerStats.player_id, Player.name, PlayerStats.rating, PlayerStats.wins, rank)
        .join(Player, Player.id == PlayerStats.player_id)
        .where(PlayerStats.ranked_matches > 0)
        .subquery()
    )
    top = db.execute(
        select(ranked).order_by(ranked.c.rank, ranked.c.player_id).limit(limit)
    ).mappings()
    me = db.execute(select(ranked).where(ranked.c.player_id == player_id)).mappings().first()
    return LeaderboardResponse(
        top=[LeaderboardRow(**row) for row in top], me=LeaderboardRow(**me) if me else None
    )
