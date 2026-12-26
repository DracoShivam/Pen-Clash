"""/v1: private rooms, quick-match queue, reconnecting to a running match."""

from typing import Annotated

from fastapi import APIRouter, Path

from app.deps import ContainerDep, PlayerDep, SessionDep
from app.schemas import (
    CurrentMatchResponse,
    QueueTicketResponse,
    ReadyRequest,
    RegionRequest,
    RoomResponse,
)
from app.services import matches

router = APIRouter(prefix="/v1", tags=["matchmaking"])

RoomCode = Annotated[str, Path(min_length=6, max_length=6)]
TicketId = Annotated[str, Path(min_length=32, max_length=32)]


@router.post("/rooms")
def create_room(
    body: RegionRequest, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> RoomResponse:
    return container.matchmaker.create_room(db, player.id, body.region)


@router.get("/rooms/{code}")
def get_room(
    code: RoomCode, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> RoomResponse:
    """Poll about once a second. `allocation` appears when both players are ready."""
    return container.matchmaker.get_room(db, player.id, code)


@router.post("/rooms/{code}/join")
def join_room(
    code: RoomCode, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> RoomResponse:
    return container.matchmaker.join_room(db, player.id, code)


@router.post("/rooms/{code}/leave", status_code=204)
def leave_room(
    code: RoomCode, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> None:
    container.matchmaker.leave_room(db, player.id, code)


@router.post("/rooms/{code}/ready")
def set_ready(
    code: RoomCode, body: ReadyRequest, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> RoomResponse:
    return container.matchmaker.set_ready(db, player.id, code, body.ready)


@router.post("/matchmaking/tickets")
def join_queue(
    body: RegionRequest, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> QueueTicketResponse:
    return container.matchmaker.enqueue(db, player.id, body.region)


@router.get("/matchmaking/tickets/{ticket_id}")
def poll_queue(
    ticket_id: TicketId, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> QueueTicketResponse:
    """Poll about once a second: polling is also the heartbeat that keeps the place in
    the queue. WebSocket or push delivery can be added later with the same body."""
    return container.matchmaker.poll(db, player.id, ticket_id)


@router.delete("/matchmaking/tickets/{ticket_id}", status_code=204)
def leave_queue(
    ticket_id: TicketId, player: PlayerDep, container: ContainerDep, db: SessionDep
) -> None:
    container.matchmaker.cancel(db, player.id, ticket_id)


@router.get("/matches/current")
def current_match(
    player: PlayerDep, container: ContainerDep, db: SessionDep
) -> CurrentMatchResponse:
    """Reconnect after an app restart: a fresh join ticket for the running match."""
    match_id = matches.current_match_id(db, player.id)
    if match_id is None:
        return CurrentMatchResponse(allocation=None)
    return CurrentMatchResponse(
        allocation=matches.join_info(db, container.settings, match_id, player.id)
    )
