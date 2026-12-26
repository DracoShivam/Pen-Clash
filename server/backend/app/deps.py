"""FastAPI dependencies shared by the routers."""

from __future__ import annotations

from collections.abc import Iterator
from typing import Annotated

from fastapi import Depends, Header, Path, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.container import Container
from app.errors import ApiError
from app.models import Player
from app.network import client_network
from app.security import constant_time_equals, hmac_hex, match_secret, read_access_token

bearer_scheme = HTTPBearer(auto_error=False)


def get_container(request: Request) -> Container:
    return request.app.state.container


ContainerDep = Annotated[Container, Depends(get_container)]


def get_session(container: ContainerDep) -> Iterator[Session]:
    """One transaction per request: commit on success, roll back on any error."""
    with container.sessions.begin() as session:
        yield session


# scope="function": the commit happens BEFORE the response is sent, so a client is
# never told "purchased" for something that then fails to save.
SessionDep = Annotated[Session, Depends(get_session, scope="function")]


Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer_scheme)]


def current_player(
    container: ContainerDep, db: SessionDep, credentials: Credentials
) -> Player:
    if credentials is None:
        raise ApiError(401, "not_authenticated", "Send Authorization: Bearer <access token>")
    player = db.get(
        Player, read_access_token(container.settings.jwt_secret, credentials.credentials)
    )
    if player is None:
        raise ApiError(401, "invalid_token", "Access token is not valid")
    return player


PlayerDep = Annotated[Player, Depends(current_player)]


def current_player_id(container: ContainerDep, credentials: Credentials) -> str:
    """For endpoints that run their own short transactions: keeps no connection."""
    with container.sessions.begin() as db:
        return current_player(container, db, credentials).id


PlayerIdDep = Annotated[str, Depends(current_player_id)]


def _client_network(request: Request, container: ContainerDep) -> str:
    """Keyed hash of the caller's network: enough to count by, without storing addresses."""
    network = client_network(request.scope)
    return hmac_hex(container.settings.server_secret, f"network:{network}".encode())[:32]


ClientNetwork = Annotated[str, Depends(_client_network)]
MatchId = Annotated[str, Path(pattern=r"^[A-Za-z0-9_-]{1,64}$")]

IdempotencyKey = Annotated[
    str,
    Header(
        alias="Idempotency-Key",
        pattern=r"^[\x21-\x7e]+$",
        min_length=8,
        max_length=80,
        description="A fresh random id per user action; reuse it only when retrying that action.",
    ),
]


async def signed_body(
    request: Request,
    container: ContainerDep,
    match_id: MatchId,
    x_signature: Annotated[
        str, Header(description="hex hmac_sha256(match secret, raw body)")
    ] = "",
) -> bytes:
    """Raw body of a server-to-server call, after its signature has been checked."""
    body = await request.body()
    secret = match_secret(container.settings.server_secret, match_id)
    if not constant_time_equals(x_signature, hmac_hex(secret, body)):
        container.metrics.inc("penfight_bad_signatures_total")
        raise ApiError(401, "bad_signature", "X-Signature does not match the body")
    return body


def require_admin(container: ContainerDep, x_admin_token: Annotated[str, Header()] = "") -> None:
    if not constant_time_equals(x_admin_token, container.settings.admin_token):
        raise ApiError(401, "not_admin", "A valid X-Admin-Token is required")
