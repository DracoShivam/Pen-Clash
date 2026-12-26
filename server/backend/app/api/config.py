"""/v1/config: live tuning, in exactly the shape Config.apply_overrides() consumes."""

from typing import Any

from fastapi import APIRouter, Depends, Response
from fastapi.security import HTTPAuthorizationCredentials

from app.deps import ContainerDep, SessionDep, bearer_scheme
from app.security import read_access_token
from app.services import remote_config

router = APIRouter(prefix="/v1/config", tags=["config"])


@router.get("")
def get_config(
    response: Response,
    container: ContainerDep,
    db: SessionDep,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict[str, dict[str, Any]]:
    """Works without login. When logged in, the player's experiment variants are applied.

    Version and variants travel in headers so the body can go straight into the game:
    `X-Config-Version: 7`, `X-Config-Experiments: shake_test=strong`.
    """
    player_id = None
    if credentials is not None:
        player_id = read_access_token(container.settings.jwt_secret, credentials.credentials)
    config = remote_config.latest(db)
    overrides, variants = remote_config.resolve(config, player_id)
    response.headers["X-Config-Version"] = str(config.version)
    response.headers["X-Config-Experiments"] = ",".join(f"{k}={v}" for k, v in variants.items())
    return overrides
