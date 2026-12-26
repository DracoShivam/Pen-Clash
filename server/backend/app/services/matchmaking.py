"""Quick match (rating queue) and private rooms. Both end in a live match."""

from __future__ import annotations

import secrets
import time

from sqlalchemy import delete, func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import Settings
from app.db import advisory_lock
from app.errors import ApiError
from app.models import Player, PlayerStats, QueueTicket, Room
from app.schemas import QueueTicketResponse, RoomPlayer, RoomResponse
from app.services import matches
from app.services.allocation import GameServerAllocator

QUEUE_LOCK_KEY = 0x50454E  # "PEN": one pairing decision at a time, cluster-wide
CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # no 0/O, 1/I/L
CODE_LENGTH = 6
CODE_ATTEMPTS = 5
STALE_ROW_AGE_S = 24 * 3600


class Matchmaker:
    def __init__(self, settings: Settings, allocator: GameServerAllocator) -> None:
        self._settings = settings
        self._allocator = allocator

    # --- Quick match -----------------------------------------------------------

    def enqueue(self, db: Session, player_id: str, region: str) -> QueueTicketResponse:
        """Joins the queue. Calling again while queued returns the same ticket."""
        self._check_region(region)
        advisory_lock(db, QUEUE_LOCK_KEY)
        query = select(QueueTicket).where(
            QueueTicket.player_id == player_id, QueueTicket.status == "queued"
        )
        existing = db.scalar(query)
        if existing is not None and existing.region == region:
            return self.poll(db, player_id, existing.id)
        matches.require_free_slot(db, self._settings, player_id)
        self._leave_everything(db, player_id)
        now = time.time()
        ticket = QueueTicket(
            player_id=player_id,
            region=region,
            rating=db.get_one(PlayerStats, player_id).rating,
            status="queued",
            created_at=now,
            last_seen_at=now,
        )
        db.add(ticket)
        db.flush()
        return self.poll(db, player_id, ticket.id)

    def poll(self, db: Session, player_id: str, ticket_id: str) -> QueueTicketResponse:
        """Heartbeat, pairing attempt and status in one call; clients poll about once
        a second. Later a WebSocket or push message can carry the same response."""
        advisory_lock(db, QUEUE_LOCK_KEY)
        ticket = self._own_ticket(db, player_id, ticket_id)
        if ticket.status == "queued":
            ticket.last_seen_at = time.time()
            db.flush()
            self._try_pair(db, ticket)
        allocation = None
        if ticket.match_id is not None:
            allocation = matches.join_info(db, self._settings, ticket.match_id, player_id)
        waited = time.time() - ticket.created_at
        return QueueTicketResponse(
            ticket_id=ticket.id,
            region=ticket.region,
            status=ticket.status,
            waited_s=round(waited, 1),
            rating_window=self.rating_window(waited),
            allocation=allocation,
        )

    def cancel(self, db: Session, player_id: str, ticket_id: str) -> None:
        advisory_lock(db, QUEUE_LOCK_KEY)
        ticket = self._own_ticket(db, player_id, ticket_id)
        if ticket.status == "matched":
            raise ApiError(409, "already_matched", "An opponent was already found")
        ticket.status = "cancelled"
        db.flush()

    def rating_window(self, waited_s: float) -> int:
        """Largest rating gap accepted after waiting this long."""
        s = self._settings
        return min(
            s.queue_window_max, int(s.queue_window_base + s.queue_window_growth_per_s * waited_s)
        )

    def _try_pair(self, db: Session, ticket: QueueTicket) -> None:
        """Closest-rated opponent whose gap fits the window of whoever waited longer."""
        now = time.time()
        gap = func.abs(QueueTicket.rating - ticket.rating)
        candidates = db.scalars(
            select(QueueTicket)
            .where(
                QueueTicket.status == "queued",
                QueueTicket.region == ticket.region,
                QueueTicket.player_id != ticket.player_id,
                QueueTicket.last_seen_at > now - self._settings.queue_heartbeat_timeout_s,
                gap <= self._settings.queue_window_max,
            )
            .order_by(gap, QueueTicket.created_at)
            .limit(50)
        )
        for other in candidates:
            waited = now - min(ticket.created_at, other.created_at)
            if abs(other.rating - ticket.rating) > self.rating_window(waited):
                continue
            first, second = sorted((ticket, other), key=lambda t: t.created_at)
            try:
                match = matches.create_match(
                    db,
                    self._settings,
                    self._allocator,
                    (first.player_id, second.player_id),
                    ticket.region,
                    ranked=True,
                )
            except ApiError:  # fleet is full: both stay queued, the next poll retries
                return
            for paired in (first, second):
                paired.status = "matched"
                paired.match_id = match.id
            db.flush()
            return

    @staticmethod
    def _own_ticket(db: Session, player_id: str, ticket_id: str) -> QueueTicket:
        ticket = db.get(QueueTicket, ticket_id)
        if ticket is None or ticket.player_id != player_id:
            raise ApiError(404, "unknown_ticket", "No such matchmaking ticket")
        return ticket

    # --- Private rooms ---------------------------------------------------------

    def create_room(self, db: Session, player_id: str, region: str) -> RoomResponse:
        """Opens a room. Calling again while it is still empty returns the same room."""
        self._check_region(region)
        query = select(Room).where(
            Room.host_id == player_id,
            Room.guest_id.is_(None),
            Room.region == region,
            Room.status == "open",
            Room.expires_at > time.time(),
        )
        existing = db.scalar(query)
        if existing is not None:
            return self._room_response(db, existing, player_id)
        matches.require_free_slot(db, self._settings, player_id)
        self._leave_everything(db, player_id)
        return self._room_response(db, self._insert_room(db, player_id, region), player_id)

    def join_room(self, db: Session, player_id: str, code: str) -> RoomResponse:
        room = self._lock_room(db, code)
        if player_id not in (room.host_id, room.guest_id):
            self._require_open(room)
            if room.guest_id is not None:
                raise ApiError(409, "room_full", "This room already has two players")
            matches.require_free_slot(db, self._settings, player_id)
            self._leave_everything(db, player_id)
            room.guest_id = player_id
            db.flush()
        return self._room_response(db, room, player_id)

    def get_room(self, db: Session, player_id: str, code: str) -> RoomResponse:
        return self._room_response(db, self._member_room(db, player_id, code), player_id)

    def set_ready(self, db: Session, player_id: str, code: str, ready: bool) -> RoomResponse:
        """When both players are ready a game server is allocated in the same call."""
        room = self._member_room(db, player_id, code)
        if room.status != "matched":  # repeating "ready" after the match started is harmless
            self._require_open(room)
            if player_id == room.host_id:
                room.host_ready = ready
            else:
                room.guest_ready = ready
            if room.host_ready and room.guest_ready and room.guest_id is not None:
                match = matches.create_match(
                    db,
                    self._settings,
                    self._allocator,
                    (room.host_id, room.guest_id),
                    room.region,
                    ranked=False,
                )
                room.status = "matched"
                room.match_id = match.id
            db.flush()
        return self._room_response(db, room, player_id)

    def leave_room(self, db: Session, player_id: str, code: str) -> None:
        room = self._member_room(db, player_id, code)
        if room.status == "matched":
            raise ApiError(409, "match_started", "The match has already started")
        self._remove_from_room(room, player_id)
        db.flush()

    def _insert_room(self, db: Session, host_id: str, region: str) -> Room:
        for _ in range(CODE_ATTEMPTS):
            room = Room(
                code="".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH)),
                region=region,
                status="open",
                host_id=host_id,
                expires_at=time.time() + self._settings.room_ttl_s,
            )
            try:
                with db.begin_nested():
                    db.add(room)
                return room
            except IntegrityError:
                continue
        raise ApiError(503, "no_room_code", "Could not create a room; try again")

    @staticmethod
    def _lock_room(db: Session, code: str) -> Room:
        room = db.scalar(select(Room).where(Room.code == code.upper()).with_for_update())
        if room is None:
            raise ApiError(404, "unknown_room", "No room with this code")
        return room

    def _member_room(self, db: Session, player_id: str, code: str) -> Room:
        room = self._lock_room(db, code)
        if player_id not in (room.host_id, room.guest_id):
            # Same answer as a wrong code, so codes cannot be probed.
            raise ApiError(404, "unknown_room", "No room with this code")
        return room

    @staticmethod
    def _require_open(room: Room) -> None:
        if room.status != "open" or room.expires_at <= time.time():
            raise ApiError(409, "room_closed", "This room is closed")

    @staticmethod
    def _remove_from_room(room: Room, player_id: str) -> None:
        """The guest leaving reopens the seat; the host leaving closes the room."""
        room.host_ready = room.guest_ready = False
        if player_id == room.host_id:
            room.status = "closed"
        else:
            room.guest_id = None

    def _room_response(self, db: Session, room: Room, player_id: str) -> RoomResponse:
        players = []
        for seat, (member_id, ready) in enumerate(
            ((room.host_id, room.host_ready), (room.guest_id, room.guest_ready))
        ):
            if member_id is not None:
                name = db.get_one(Player, member_id).name
                players.append(RoomPlayer(player_id=member_id, name=name, seat=seat, ready=ready))
        allocation = None
        if room.match_id is not None:
            allocation = matches.join_info(db, self._settings, room.match_id, player_id)
        return RoomResponse(
            code=room.code,
            region=room.region,
            status=room.status,
            players=players,
            allocation=allocation,
        )

    # --- Shared ----------------------------------------------------------------

    def _check_region(self, region: str) -> None:
        if region not in self._settings.regions:
            raise ApiError(422, "unknown_region", f"Regions: {', '.join(self._settings.regions)}")

    def _leave_everything(self, db: Session, player_id: str) -> None:
        """A player waits in one place at a time."""
        db.execute(
            update(QueueTicket)
            .where(QueueTicket.player_id == player_id, QueueTicket.status == "queued")
            .values(status="cancelled")
        )
        rooms = db.scalars(
            select(Room)
            .where(
                Room.status == "open",
                or_(Room.host_id == player_id, Room.guest_id == player_id),
            )
            .with_for_update()
        )
        for room in rooms:
            self._remove_from_room(room, player_id)
        db.flush()

    @staticmethod
    def delete_stale(db: Session) -> None:
        cutoff = time.time() - STALE_ROW_AGE_S
        db.execute(delete(QueueTicket).where(QueueTicket.last_seen_at < cutoff))
        db.execute(delete(Room).where(Room.expires_at < cutoff))
