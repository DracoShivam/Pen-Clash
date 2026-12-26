"""Quick match (rating queue) and private rooms. Both end in a live match.

Every call is a few short transactions, and no transaction is open while a game server
starts. Locks are always taken in this order, so they cannot deadlock:
players (by id), then rooms (by code). Whoever changes where a player waits or plays holds
that player's lock. Pairing takes the opponent's lock only if it is free (SKIP LOCKED).
"""

from __future__ import annotations

import secrets
import time

from sqlalchemy import delete, func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, sessionmaker

from app.config import Settings
from app.errors import ApiError
from app.models import Match, Player, PlayerStats, QueueTicket, Room
from app.schemas import QueueTicketResponse, RoomPlayer, RoomResponse
from app.services import matches
from app.services.allocation import GameServerAllocator

CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # no 0/O, 1/I/L
CODE_LENGTH = 6
CODE_ATTEMPTS = 5
STALE_ROW_AGE_S = 24 * 3600


def lock_players(db: Session, *player_ids: str) -> None:
    """Makes these players' other matchmaking calls wait until this transaction ends."""
    db.execute(
        select(Player.id)
        .where(Player.id.in_(player_ids))
        .order_by(Player.id)
        .with_for_update(key_share=True)
    )


class Matchmaker:
    def __init__(
        self, settings: Settings, sessions: sessionmaker[Session], allocator: GameServerAllocator
    ) -> None:
        self._settings = settings
        self._sessions = sessions
        self._allocator = allocator

    # --- Quick match -----------------------------------------------------------

    def enqueue(self, player_id: str, network: str, region: str) -> QueueTicketResponse:
        """Joins the queue. Safe to repeat: a player who is still queued, or was matched
        without hearing about it, gets the same ticket again."""
        self._check_region(region)
        with self._sessions.begin() as db:
            lock_players(db, player_id)
            ticket = self._reusable_ticket(db, player_id, region)
            if ticket is None:
                matches.require_may_play(db, self._settings, player_id, network)
                self._leave_everything(db, player_id)
                now = time.time()
                ticket = QueueTicket(
                    player_id=player_id,
                    region=region,
                    network=network,
                    rating=db.get_one(PlayerStats, player_id).rating,
                    status="queued",
                    created_at=now,
                    last_seen_at=now,
                )
                db.add(ticket)
                db.flush()
            ticket_id = ticket.id
        return self.poll(player_id, ticket_id)

    def poll(self, player_id: str, ticket_id: str) -> QueueTicketResponse:
        """Heartbeat, pairing attempt and status in one call; clients poll about once
        a second. Later a WebSocket or push message can carry the same response."""
        paired = None
        with self._sessions.begin() as db:
            lock_players(db, player_id)
            ticket = self._own_ticket(db, player_id, ticket_id)
            if ticket.status == "queued":
                ticket.last_seen_at = time.time()
                db.flush()
                paired = self._try_pair(db, ticket)
        if paired is not None:
            try:
                self._start_server(paired)
            except ApiError:  # fleet is full: both are queued again, the next poll retries
                pass
        with self._sessions.begin() as db:
            return self._ticket_response(db, self._own_ticket(db, player_id, ticket_id))

    def cancel(self, player_id: str, ticket_id: str) -> None:
        with self._sessions.begin() as db:
            lock_players(db, player_id)
            ticket = self._own_ticket(db, player_id, ticket_id)
            if ticket.status == "matched":
                raise ApiError(409, "already_matched", "An opponent was already found")
            ticket.status = "cancelled"

    def rating_window(self, waited_s: float) -> int:
        """Largest rating gap accepted after waiting this long."""
        s = self._settings
        return min(
            s.queue_window_max, int(s.queue_window_base + s.queue_window_growth_per_s * waited_s)
        )

    def _reusable_ticket(self, db: Session, player_id: str, region: str) -> QueueTicket | None:
        mine = QueueTicket.player_id == player_id
        matched = db.scalar(
            select(QueueTicket)
            .join(Match, Match.id == QueueTicket.match_id)
            .where(mine, QueueTicket.status == "matched", Match.status.in_(matches.OPEN))
            .order_by(QueueTicket.created_at.desc())
            .limit(1)
        )
        if matched is not None:
            return matched
        # A ticket left behind by a closed app must not bring its old waiting time along.
        fresh = QueueTicket.last_seen_at > time.time() - self._settings.queue_heartbeat_timeout_s
        return db.scalar(
            select(QueueTicket)
            .where(mine, QueueTicket.status == "queued", QueueTicket.region == region, fresh)
            .limit(1)
        )

    def _try_pair(self, db: Session, ticket: QueueTicket) -> str | None:
        """Closest-rated opponent whose gap fits the window of whoever waited longer.
        Returns the id of the new match, which still needs a server."""
        settings = self._settings
        if not matches.network_has_room(db, settings, ticket.network):
            return None
        now = time.time()
        gap = func.abs(QueueTicket.rating - ticket.rating)
        candidates = db.scalars(
            select(QueueTicket)
            .where(
                QueueTicket.status == "queued",
                QueueTicket.region == ticket.region,
                QueueTicket.player_id != ticket.player_id,
                QueueTicket.last_seen_at > now - settings.queue_heartbeat_timeout_s,
                gap <= settings.queue_window_max,
            )
            .order_by(gap, QueueTicket.created_at)
            .limit(50)
        ).all()
        for other in candidates:
            waited = now - min(ticket.created_at, other.created_at)
            if abs(other.rating - ticket.rating) > self.rating_window(waited):
                continue
            if not matches.network_has_room(db, settings, other.network):
                continue
            if not self._claim_opponent(db, other):
                continue
            first, second = sorted((ticket, other), key=lambda t: t.created_at)
            seats = ((first.player_id, first.network), (second.player_id, second.network))
            match = matches.open_match(db, seats, ticket.region, ranked=True)
            for paired in (first, second):
                paired.status = "matched"
                paired.match_id = match.id
            db.flush()
            return match.id
        return None

    @staticmethod
    def _claim_opponent(db: Session, ticket: QueueTicket) -> bool:
        """Locks the opponent unless they are busy, then checks they are still waiting."""
        lock = select(Player.id).where(Player.id == ticket.player_id)
        if db.scalar(lock.with_for_update(key_share=True, skip_locked=True)) is None:
            return False
        db.refresh(ticket)
        return ticket.status == "queued"

    def _ticket_response(self, db: Session, ticket: QueueTicket) -> QueueTicketResponse:
        status, allocation = ticket.status, None
        if ticket.match_id is not None:
            allocation = matches.join_info(db, self._settings, ticket.match_id, ticket.player_id)
            if allocation is None and db.get_one(Match, ticket.match_id).status == "allocating":
                status = "queued"  # the opponent's call is starting the server right now
        waited = time.time() - ticket.created_at
        return QueueTicketResponse(
            ticket_id=ticket.id,
            region=ticket.region,
            status=status,
            waited_s=round(waited, 1),
            rating_window=self.rating_window(waited),
            allocation=allocation,
        )

    @staticmethod
    def _own_ticket(db: Session, player_id: str, ticket_id: str) -> QueueTicket:
        ticket = db.get(QueueTicket, ticket_id)
        if ticket is None or ticket.player_id != player_id:
            raise ApiError(404, "unknown_ticket", "No such matchmaking ticket")
        return ticket

    # --- Private rooms ---------------------------------------------------------

    def create_room(self, player_id: str, network: str, region: str) -> RoomResponse:
        """Opens a room. Calling again while it is still empty returns the same room."""
        self._check_region(region)
        with self._sessions.begin() as db:
            lock_players(db, player_id)
            query = select(Room).where(
                Room.host_id == player_id,
                Room.guest_id.is_(None),
                Room.region == region,
                Room.status == "open",
                Room.expires_at > time.time(),
            )
            room = db.scalar(query)
            if room is None:
                matches.require_may_play(db, self._settings, player_id, network)
                self._leave_everything(db, player_id)
                room = self._insert_room(db, player_id, network, region)
            return self._room_response(db, room, player_id)

    def join_room(self, player_id: str, network: str, code: str) -> RoomResponse:
        with self._sessions.begin() as db:
            lock_players(db, player_id)
            self._lock_own_rooms(db, player_id, code)
            room = self._lock_room(db, code)
            if player_id not in (room.host_id, room.guest_id):
                self._require_open(room)
                if room.guest_id is not None:
                    raise ApiError(409, "room_full", "This room already has two players")
                matches.require_may_play(db, self._settings, player_id, network)
                self._leave_everything(db, player_id)
                room.guest_id = player_id
                room.guest_network = network
                db.flush()
            return self._room_response(db, room, player_id)

    def get_room(self, player_id: str, code: str) -> RoomResponse:
        with self._sessions.begin() as db:
            return self._room_response(db, self._member_room(db, player_id, code), player_id)

    def set_ready(self, player_id: str, code: str, ready: bool) -> RoomResponse:
        """When both players are ready a game server is allocated in the same call."""
        started = None
        with self._sessions.begin() as db:
            members = db.execute(
                select(Room.host_id, Room.guest_id).where(Room.code == code.upper())
            ).first()
            locked = {player_id, *(member for member in members or () if member is not None)}
            lock_players(db, *locked)
            room = self._member_room(db, player_id, code)
            if room.status != "matched":  # repeating "ready" after the start is harmless
                self._require_open(room)
                if player_id == room.host_id:
                    room.host_ready = ready
                else:
                    room.guest_ready = ready
                if room.host_ready and room.guest_ready and room.guest_id is not None:
                    if not {room.host_id, room.guest_id} <= locked:
                        raise ApiError(503, "try_again", "The room just changed; try again")
                    started = self._open_room_match(db, room)
                db.flush()
        if started is not None:
            self._start_server(started)
        return self.get_room(player_id, code)

    def leave_room(self, player_id: str, code: str) -> None:
        with self._sessions.begin() as db:
            lock_players(db, player_id)
            room = self._member_room(db, player_id, code)
            if room.status == "matched":
                raise ApiError(409, "match_started", "The match has already started")
            self._remove_from_room(room, player_id)

    def _open_room_match(self, db: Session, room: Room) -> str:
        seats = ((room.host_id, room.host_network), (room.guest_id, room.guest_network))
        for player_id, network in seats:
            matches.require_may_play(db, self._settings, player_id, network)
        match = matches.open_match(db, seats, room.region, ranked=False)
        room.status = "matched"
        room.match_id = match.id
        return match.id

    def _insert_room(self, db: Session, host_id: str, network: str, region: str) -> Room:
        for _ in range(CODE_ATTEMPTS):
            room = Room(
                code="".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH)),
                region=region,
                status="open",
                host_id=host_id,
                host_network=network,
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
    def _lock_own_rooms(db: Session, player_id: str, code: str) -> None:
        """The room being joined and the ones being left, in the agreed order."""
        member = or_(Room.host_id == player_id, Room.guest_id == player_id)
        db.execute(
            select(Room.code)
            .where(or_(Room.code == code.upper(), (Room.status == "open") & member))
            .order_by(Room.code)
            .with_for_update()
        )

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
            room.guest_id = room.guest_network = None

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
        status = room.status
        if status == "open" and room.expires_at <= time.time():
            status = "closed"  # or both players would wait in it forever
        return RoomResponse(
            code=room.code,
            region=room.region,
            status=status,
            players=players,
            allocation=allocation,
        )

    # --- Shared ----------------------------------------------------------------

    def _start_server(self, match_id: str) -> None:
        """Runs without any transaction open: starting a server can be slow."""
        try:
            address = self._allocator.allocate(match_id)
            with self._sessions.begin() as db:
                is_live = matches.go_live(db, self._settings, match_id, address)
            if not is_live:
                raise ApiError(503, "no_server_capacity", "The game server took too long")
        except Exception:
            self._allocator.release(match_id)
            self._undo_match(match_id)
            raise

    def _undo_match(self, match_id: str) -> None:
        """No server: the match never happened and both players wait again."""
        with self._sessions.begin() as db:
            matches.cancel(db, [match_id])
            db.execute(
                update(QueueTicket)
                .where(QueueTicket.match_id == match_id)
                .values(status="queued", match_id=None)
            )
            db.execute(
                update(Room)
                .where(Room.match_id == match_id)
                .values(status="open", match_id=None, host_ready=False, guest_ready=False)
            )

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
            .order_by(Room.code)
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
