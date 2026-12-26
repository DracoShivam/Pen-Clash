class_name NetSettings
extends Resource
## Every network number in one place (res://game/net/net_settings.tres).

@export_group("Position stream")
## Position updates per second the host sends while something moves.
@export_range(10.0, 60.0, 1.0) var snapshot_rate_hz: float = 30.0
## Clients draw the match this far in the past, so there are always two updates to blend
## between. Higher = smoother on bad connections, lower = more immediate.
@export_range(0.0, 400.0, 5.0) var interpolation_delay_ms: float = 100.0
## How often a player's live aim is shared so the opponent can watch it.
@export_range(1.0, 30.0, 1.0) var aim_rate_hz: float = 15.0

@export_group("Turns")
## Extra seconds the host silently gives a remote player's turn timer, so a shot released
## at 0.1 s on their screen still counts after travelling over the network.
@export_range(0.0, 2.0, 0.05) var latency_grace: float = 0.35
## Turns in a row a remote player may let time out before losing by forfeit. 0 = never.
@export_range(0, 10, 1) var afk_timeouts_to_forfeit: int = 3

@export_group("Connection")
## Give up connecting after this many seconds.
@export_range(1.0, 30.0, 0.5) var connect_timeout: float = 6.0
## A new connection must introduce itself within this many seconds or is dropped.
@export_range(1.0, 30.0, 0.5) var hello_timeout: float = 5.0
## Seconds between pings.
@export_range(0.2, 5.0, 0.1) var ping_interval: float = 1.0
## No word from the other side for this long = connection lost.
@export_range(2.0, 60.0, 0.5) var silence_timeout: float = 8.0
## A player who drops mid-match has this long to come back before losing by forfeit.
@export_range(0.0, 120.0, 1.0) var reconnect_grace: float = 20.0
## Seconds between a dropped player's automatic reconnect attempts.
@export_range(0.5, 10.0, 0.5) var reconnect_interval: float = 2.0

@export_group("Abuse protection")
## Messages per second one client may send in the long run.
@export_range(10.0, 200.0, 1.0) var rate_limit_per_second: float = 40.0
## Messages one client may send in a sudden burst.
@export_range(10.0, 400.0, 1.0) var rate_limit_burst: float = 80.0
## Rejected messages (flooding, malformed, too big) before a client is kicked.
@export_range(1, 500, 1) var strikes_to_kick: int = 40
## Largest message (bytes) the host accepts from a client.
@export_range(128, 8192, 64) var max_client_message_bytes: int = 1024
