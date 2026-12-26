"""Match lifecycle: live -> finished (result reported) or abandoned (server died)."""

from __future__ import annotations

import time

from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session

from app.config import Settings
from app.errors import ApiError
from app.models import Match, PlayerStats, new_id
from app.schemas import JoinInfo, MatchResultRequest, MatchResultResponse
from app.security import make_join_ticket, match_secret
from app.services import economy, remote_config
from app.services.allocation import ServerAddress
from app.services.catalog import Catalog

ELO_SCALE = 400
OPEN = ("allocating", "live")


def open_match(
    db: Session,
    seats: tuple[tuple[str, str], tuple[str, str]],
    region: str,
    ranked: bool,
) -> Match:
    """Reserves a match for two (player id, network) seats. It has no server yet."""
    match = Match(
        id=new_id(),
        status="allocating",
        ranked=ranked,
        region=region,
        seat0_player_id=seats[0][0],
        seat1_player_id=seats[1][0],
        seat0_network=seats[0][1],
        seat1_network=seats[1][1],
        ticket_expires_at=0,
        created_at=time.time(),
    )
    db.add(match)
    db.flush()
    return match


def go_live(db: Session, settings: Settings, match_id: str, address: ServerAddress) -> bool:
    """False when housekeeping gave up on the match in the meantime."""
    now = time.time()
    return bool(
        db.execute(
            update(Match)
            .where(Match.id == match_id, Match.status == "allocating")
            .values(
                status="live",
                host=address.host,
                port=address.port,
                created_at=now,
                ticket_expires_at=int(now) + settings.join_ticket_ttl_s,
            )
            .execution_options(synchronize_session=False)
        ).rowcount
    )


def join_info(db: Session, settings: Settings, match_id: str, player_id: str) -> JoinInfo | None:
    """Connection details for one player, or None when the match is no longer live.

    Repeated calls return the same ticket until half its lifetime is gone, then a
    fresh one, so a player who dropped out can always reconnect.
    """
    match = db.scalars(select(Match).where(Match.id == match_id).with_for_update()).one()
    if match.status != "live":
        return None
    now = time.time()
    if match.ticket_expires_at - now < settings.join_ticket_ttl_s / 2:
        match.ticket_expires_at = int(now) + settings.join_ticket_ttl_s
        db.flush()
    seat = 0 if match.seat0_player_id == player_id else 1
    return JoinInfo(
        host=match.host,
        port=match.port,
        match_id=match.id,
        seat=seat,
        ticket=make_join_ticket(
            match_secret(settings.server_secret, match.id),
            match.id,
            player_id,
            seat,
            match.ticket_expires_at,
        ),
    )


def current_match_id(db: Session, player_id: str) -> str | None:
    query = select(Match.id).where(Match.status == "live", _plays(player_id)).order_by(Match.created_at.desc())
    return db.scalar(query.limit(1))


def require_may_play(db: Session, settings: Settings, player_id: str, network: str) -> None:
    """Stops one player, or one address with many accounts, from tying up the fleet.
    Exact only while the caller holds the player's lock."""
    if _count_open(db, _plays(player_id)) >= settings.max_live_matches_per_player:
        raise ApiError(409, "match_in_progress", "Finish your current match first")
    if not network_has_room(db, settings, network):
        raise ApiError(409, "too_many_matches", "Too many matches from this network; try later")
    wait = _cooldown_left(db, settings, player_id)
    if wait > 0:
        headers = {"Retry-After": str(int(wait) + 1)}
        raise ApiError(409, "matchmaking_cooldown", f"Try again in {int(wait) + 1} s", headers)


def network_has_room(db: Session, settings: Settings, network: str) -> bool:
    uses = or_(Match.seat0_network == network, Match.seat1_network == network)
    return _count_open(db, uses) < settings.max_live_matches_per_address


def _count_open(db: Session, condition) -> int:  # noqa: ANN001 - SQL expression
    query = select(func.count()).select_from(Match).where(Match.status.in_(OPEN), condition)
    return db.scalar(query) or 0


def _cooldown_left(db: Session, settings: Settings, player_id: str) -> float:
    """Seconds to wait after several matches that nobody played to the end. We cannot tell
    who did not show up, so the first one is free."""
    now = time.time()
    count, last = db.execute(
        select(func.count(), func.max(Match.finished_at)).where(
            Match.status == "abandoned",
            Match.finished_at > now - settings.abandon_window_s,
            _plays(player_id),
        )
    ).one()
    if count < 2:
        return 0.0
    cooldown = min(settings.abandon_window_s, settings.abandon_cooldown_s * 2.0 ** (count - 2))
    return last + cooldown - now


def _plays(player_id: str):  # noqa: ANN202 - SQL expression
    return or_(Match.seat0_player_id == player_id, Match.seat1_player_id == player_id)


def elo_change(rating: int, opponent: int, score: float, k: int) -> int:
    expected = 1 / (1 + 10 ** ((opponent - rating) / ELO_SCALE))
    return round(k * (score - expected))


def report_result(
    db: Session,
    settings: Settings,
    catalog: Catalog,
    match_id: str,
    report: MatchResultRequest,
) -> MatchResultResponse:
    """Applies a verified result once. An identical retry returns the first outcome;
    a different result for a finished match is refused."""
    match = db.scalar(select(Match).where(Match.id == match_id).with_for_update())
    if match is None:
        raise ApiError(404, "unknown_match", "No such match")
    report_data = report.model_dump(mode="json")
    if match.status == "finished" and match.result["report"] == report_data:
        return MatchResultResponse.model_validate({**match.result["outcome"], "duplicate": True})
    if match.status != "live":
        raise ApiError(409, "match_closed", f"This match is already {match.status}")

    seats = (match.seat0_player_id, match.seat1_player_id)
    ratings = _update_stats(db, settings, match, seats, report)
    coins = _pay_rewards(db, catalog, match_id, seats, report)
    outcome = MatchResultResponse(
        match_id=match_id, duplicate=False, coins_awarded=coins, ratings=ratings
    )
    match.status = "finished"
    match.finished_at = time.time()
    match.result = {"report": report_data, "outcome": outcome.model_dump(mode="json")}
    db.flush()
    return outcome


def _update_stats(
    db: Session,
    settings: Settings,
    match: Match,
    seats: tuple[str, str],
    report: MatchResultRequest,
) -> tuple[int, int]:
    # Always lock in id order so two results can never deadlock each other.
    query = select(PlayerStats).where(PlayerStats.player_id.in_(seats))
    rows = {
        row.player_id: row
        for row in db.scalars(query.order_by(PlayerStats.player_id).with_for_update())
    }
    stats = (rows[seats[0]], rows[seats[1]])
    if match.ranked:
        seat0_score = {0: 1.0, 1: 0.0, -1: 0.5}[report.winner_seat]
        change = elo_change(stats[0].rating, stats[1].rating, seat0_score, settings.elo_k)
        stats[0].rating = max(0, stats[0].rating + change)
        stats[1].rating = max(0, stats[1].rating - change)
    for seat, row in enumerate(stats):
        row.matches += 1
        row.ranked_matches += int(match.ranked)
        row.wins += int(report.winner_seat == seat)
        row.losses += int(report.winner_seat == 1 - seat)
        row.draws += int(report.winner_seat == -1)
        row.ring_outs += report.scores[seat]
    db.flush()
    return stats[0].rating, stats[1].rating


def _pay_rewards(
    db: Session,
    catalog: Catalog,
    match_id: str,
    seats: tuple[str, str],
    report: MatchResultRequest,
) -> tuple[int, int]:
    rewards = remote_config.match_rewards(db, catalog.rewards)
    coins = [0, 0]
    for seat in (0, 1):
        won = report.winner_seat == seat
        if report.forfeit and not won:
            continue  # leaving a match pays nothing
        coins[seat] = rewards["coins_win"] if won else rewards["coins_loss"]
        coins[seat] += rewards["coins_per_ring_out"] * report.scores[seat]
    for seat in sorted((0, 1), key=lambda index: seats[index]):
        economy.change_balance(db, seats[seat], "coins", coins[seat], "match_reward", match_id)
    return coins[0], coins[1]


def abandon(db: Session, match_ids: list[str]) -> int:
    """Closes live matches whose server is gone. Nobody gains or loses anything."""
    if not match_ids:
        return 0
    return _close(db, "abandoned", Match.id.in_(match_ids), Match.status == "live")


def cancel(db: Session, match_ids: list[str]) -> int:
    """Closes matches for a reason on our side, which no player is blamed for."""
    return _close(db, "cancelled", Match.id.in_(match_ids)) if match_ids else 0


def cancel_all_open(db: Session) -> int:
    return _close(db, "cancelled")


def abandon_overdue(db: Session, settings: Settings) -> int:
    now = time.time()
    stuck = Match.created_at < now - settings.allocation_timeout_s
    _close(db, "cancelled", Match.status == "allocating", stuck)
    overdue = Match.created_at < now - settings.match_max_lifetime_s
    return _close(db, "abandoned", Match.status == "live", overdue)


def _close(db: Session, status: str, *conditions) -> int:  # noqa: ANN002 - SQL expressions
    return db.execute(
        update(Match)
        .where(Match.status.in_(OPEN), *conditions)
        .values(status=status, finished_at=time.time())
        .execution_options(synchronize_session=False)
    ).rowcount
