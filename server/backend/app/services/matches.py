"""Match lifecycle: live -> finished (result reported) or abandoned (server died)."""

from __future__ import annotations

import time

from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session

from app.config import Settings
from app.errors import ApiError
from app.models import Match, PlayerStats, new_id
from app.schemas import JoinInfo, MatchResultRequest, MatchResultResponse
from app.security import make_join_ticket
from app.services import economy, remote_config
from app.services.allocation import GameServerAllocator
from app.services.catalog import Catalog

ELO_SCALE = 400


def create_match(
    db: Session,
    settings: Settings,
    allocator: GameServerAllocator,
    seats: tuple[str, str],
    region: str,
    ranked: bool,
) -> Match:
    now = time.time()
    match_id = new_id()
    address = allocator.allocate(match_id)
    match = Match(
        id=match_id,
        status="live",
        ranked=ranked,
        region=region,
        seat0_player_id=seats[0],
        seat1_player_id=seats[1],
        host=address.host,
        port=address.port,
        ticket_expires_at=int(now) + settings.join_ticket_ttl_s,
        created_at=now,
    )
    try:
        db.add(match)
        db.flush()
    except Exception:
        allocator.release(match_id)
        raise
    return match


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
            settings.server_secret, match.id, player_id, seat, match.ticket_expires_at
        ),
    )


def current_match_id(db: Session, player_id: str) -> str | None:
    query = select(Match.id).where(_is_live_for(player_id)).order_by(Match.created_at.desc())
    return db.scalar(query.limit(1))


def require_free_slot(db: Session, settings: Settings, player_id: str) -> None:
    """Stops one player from tying up the server fleet."""
    live = db.scalar(select(func.count()).select_from(Match).where(_is_live_for(player_id)))
    if live >= settings.max_live_matches_per_player:
        raise ApiError(409, "match_in_progress", "Finish your current match first")


def _is_live_for(player_id: str):  # noqa: ANN202 - SQL expression
    return (Match.status == "live") & or_(
        Match.seat0_player_id == player_id, Match.seat1_player_id == player_id
    )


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
    return _close(db, Match.id.in_(match_ids))


def abandon_overdue(db: Session, settings: Settings) -> int:
    return _close(db, Match.created_at < time.time() - settings.match_max_lifetime_s)


def _close(db: Session, condition) -> int:  # noqa: ANN001 - SQL expression
    return db.execute(
        update(Match)
        .where(Match.status == "live", condition)
        .values(status="abandoned", finished_at=time.time())
        .execution_options(synchronize_session=False)
    ).rowcount
