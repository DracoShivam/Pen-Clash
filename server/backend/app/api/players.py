"""/v1/players/me and /v1/leaderboard."""

from typing import Annotated

from fastapi import APIRouter, Query

from app.deps import ContainerDep, PlayerDep, SessionDep
from app.schemas import LeaderboardResponse, ProfileResponse, ProfileUpdateRequest
from app.services import players

router = APIRouter(prefix="/v1", tags=["players"])


@router.get("/players/me")
def get_profile(player: PlayerDep, db: SessionDep) -> ProfileResponse:
    return players.profile(db, player)


@router.patch("/players/me")
def update_profile(
    body: ProfileUpdateRequest, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> ProfileResponse:
    """Changes only the fields sent. Pens and skins must be owned."""
    players.update_profile(db, container.catalog, player, body)
    return players.profile(db, player)


@router.get("/leaderboard")
def leaderboard(
    player: PlayerDep, db: SessionDep, limit: Annotated[int, Query(ge=1, le=100)] = 50
) -> LeaderboardResponse:
    return players.leaderboard(db, player.id, limit)
