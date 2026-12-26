"""Request and response bodies. Unknown request fields are rejected."""

from __future__ import annotations

from typing import Annotated, Any, Literal

from pydantic import BaseModel, ConfigDict, Field

ItemId = Annotated[str, Field(min_length=1, max_length=64, pattern=r"^[A-Za-z0-9_.-]+$")]
Currency = Literal["coins", "gems"]
Seat = Literal[0, 1]


class Request(BaseModel):
    model_config = ConfigDict(extra="forbid")


# --- Auth ---
class GuestLoginRequest(Request):
    device_id: str = Field(
        min_length=16,
        max_length=128,
        description="Random secret generated on first launch and kept in secure storage. "
        "Whoever holds it owns the guest account, so never use a hardware id.",
    )


class RefreshRequest(Request):
    refresh_token: str = Field(min_length=16, max_length=128)


class LinkRequest(Request):
    id_token: str = Field(min_length=1, max_length=8192)


class TokenResponse(BaseModel):
    player_id: str
    access_token: str
    refresh_token: str
    token_type: Literal["Bearer"] = "Bearer"
    expires_in: int
    is_new_player: bool = False


# --- Players ---
class StatsResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    rating: int
    ranked_matches: int
    matches: int
    wins: int
    losses: int
    draws: int
    ring_outs: int


class ProfileResponse(BaseModel):
    player_id: str
    name: str
    selected_pen_id: str | None
    selected_skin_id: str | None
    stats: StatsResponse


class ProfileUpdateRequest(Request):
    name: str | None = Field(default=None, max_length=64)
    selected_pen_id: ItemId | None = None
    selected_skin_id: ItemId | None = None


class LeaderboardRow(BaseModel):
    rank: int
    player_id: str
    name: str
    rating: int
    wins: int


class LeaderboardResponse(BaseModel):
    top: list[LeaderboardRow]
    me: LeaderboardRow | None = Field(description="null until the first ranked match")


# --- Economy ---
class WalletResponse(BaseModel):
    coins: int
    gems: int


class InventoryResponse(BaseModel):
    item_ids: list[str] = Field(description="Everything usable: free items plus owned ones")


class LedgerRow(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    currency: str
    delta: int
    balance_after: int
    reason: str
    reference: str
    created_at: float


class PurchaseRequest(Request):
    item_id: ItemId
    currency: Currency
    expected_price: int | None = Field(
        default=None, ge=0, description="Price shown to the player; 409 if it changed"
    )


class PurchaseResponse(BaseModel):
    item_id: str
    currency: Currency
    price: int
    wallet: WalletResponse


class IapValidateRequest(Request):
    platform: Literal["google_play", "app_store", "fake"]
    product_id: ItemId
    receipt: str = Field(min_length=1, max_length=48 * 1024)


class IapValidateResponse(BaseModel):
    product_id: str
    transaction_id: str
    already_granted: bool
    wallet: WalletResponse


# --- Matchmaking ---
class RegionRequest(Request):
    region: str = Field(default="local", max_length=16)


class ReadyRequest(Request):
    ready: bool = True


class JoinInfo(BaseModel):
    """What a client needs to connect to its game server."""

    host: str
    port: int
    match_id: str
    seat: Seat
    ticket: str


class RoomPlayer(BaseModel):
    player_id: str
    name: str
    seat: Seat
    ready: bool


class RoomResponse(BaseModel):
    code: str
    region: str
    status: Literal["open", "matched", "closed"]
    players: list[RoomPlayer]
    allocation: JoinInfo | None = None


class QueueTicketResponse(BaseModel):
    ticket_id: str
    region: str
    status: Literal["queued", "matched", "cancelled"]
    waited_s: float
    rating_window: int
    allocation: JoinInfo | None = None


class CurrentMatchResponse(BaseModel):
    allocation: JoinInfo | None


# --- Game server -> backend ---
class MatchResultRequest(Request):
    winner_seat: Literal[-1, 0, 1]
    scores: tuple[Annotated[int, Field(ge=0, le=99)], Annotated[int, Field(ge=0, le=99)]]
    rounds: int = Field(ge=0, le=99)
    duration_s: float = Field(ge=0, le=24 * 3600, allow_inf_nan=False)
    forfeit: bool


class MatchResultResponse(BaseModel):
    match_id: str
    duplicate: bool
    coins_awarded: tuple[int, int]
    ratings: tuple[int, int]


# --- Remote config ---
# NaN and infinity are not JSON, and one of them would break /v1/config for everyone.
ConfigNumber = Annotated[float, Field(allow_inf_nan=False)]
ConfigInteger = Annotated[int, Field(ge=-(2**53), le=2**53)]  # exact in the game's JSON
ConfigValue = bool | ConfigInteger | ConfigNumber | Annotated[str, Field(max_length=1000)]
# Travels in a response header, so plain characters only.
ExperimentName = Annotated[str, Field(pattern=r"^[A-Za-z0-9_-]{1,40}$")]
ConfigSection = dict[Annotated[str, Field(pattern=r"^[a-z][a-z0-9_]{0,63}$")], ConfigValue]


class ConfigOverrides(Request):
    """Exactly what Config.apply_overrides() in the game consumes."""

    rules: ConfigSection = {}
    physics: ConfigSection = {}
    feel: ConfigSection = {}


class ExperimentVariant(Request):
    name: ExperimentName
    weight: int = Field(ge=0, le=100)
    overrides: ConfigOverrides = ConfigOverrides()


class Experiment(Request):
    name: ExperimentName
    variants: list[ExperimentVariant] = Field(min_length=1, max_length=10)


class RemoteConfigUpdate(Request):
    expected_version: int = Field(ge=0, description="Version being replaced; 409 if stale")
    overrides: ConfigOverrides
    experiments: list[Experiment] = Field(default=[], max_length=20)
    note: str = Field(default="", max_length=200)


class RemoteConfigAdminResponse(BaseModel):
    version: int
    overrides: dict[str, Any]
    experiments: list[Any]
    note: str


class ErrorBody(BaseModel):
    code: str
    message: str


class ErrorResponse(BaseModel):
    error: ErrorBody
