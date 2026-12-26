class_name MatchRules
extends Resource
## Rules of a match. Gameplay-affecting: in online play the host's copy wins.

@export_group("Format")
@export_range(1, 5, 1) var rounds_to_win: int = 2
## Seconds a player has to act. 0 = no timer.
@export_range(0.0, 60.0, 1.0) var turn_time: float = 20.0
## What happens when the timer runs out: the pen auto-fires a weak shot.
@export_range(0.0, 1.0, 0.05) var timeout_shot_power: float = 0.15
## Pause before each round's first turn ("ROUND 1 - FIGHT!").
@export_range(0.0, 5.0, 0.1) var intro_time: float = 1.2
## Pause after a round is decided, before the next round or the results.
@export_range(0.0, 6.0, 0.1) var round_end_delay: float = 2.0

@export_group("Opening Protection")
## Turns at the start of each round during which nobody can be knocked out. A pen that goes
## over the edge is put back just inside the edge where it left. 0 = no protection.
@export_range(0, 6, 1) var no_knockout_turns: int = 1
## How far inside the edge a protected pen is put back.
@export_range(0.0, 2.0, 0.05) var no_knockout_edge_margin: float = 0.6

@export_group("Reposition")
@export var reposition_enabled: bool = true
## Attack turns a player must take before repositioning again (1 = never twice in a row).
@export_range(1, 5, 1) var attacks_between_repositions: int = 1
## Minimum gap kept between a repositioned pen and the table edge.
@export_range(0.0, 2.0, 0.05) var reposition_edge_margin: float = 0.3
## Minimum gap kept between a repositioned pen and any other pen.
@export_range(0.0, 3.0, 0.05) var reposition_min_pen_gap: float = 0.8

@export_group("Resolve")
## Below this speed (units/s) a pen counts as stopped.
@export_range(0.01, 1.0, 0.01) var settle_linear_speed: float = 0.12
@export_range(0.01, 2.0, 0.01) var settle_angular_speed: float = 0.25
## Everything must stay stopped this long before the turn ends.
@export_range(0.05, 1.5, 0.05) var settle_hold_time: float = 0.35
## Hard cap on how long one shot may take to play out.
@export_range(2.0, 20.0, 0.5) var max_resolve_time: float = 8.0
## After a pen goes over the edge, wait at most this long for it to finish falling.
@export_range(0.0, 6.0, 0.1) var fall_wait_time: float = 2.5
## How many times pens resting against each other may be nudged apart after one shot.
@export_range(0, 6, 1) var max_unstick_passes: int = 3

@export_group("Sudden Death")
## From this turn onward knockback grows every turn so matches cannot stall.
@export_range(2, 60, 1) var sudden_death_turn: int = 10
## Knockback added per turn once sudden death starts (0.15 = +15% per turn).
@export_range(0.0, 1.0, 0.01) var rage_per_turn: float = 0.15
@export_range(1.0, 6.0, 0.1) var rage_max: float = 3.0

@export_group("Rewards")
@export var coins_win: int = 50
@export var coins_loss: int = 15
@export var coins_per_ring_out: int = 10


## Is this turn number (1-based) one where nobody can be knocked out?
func is_protected_turn(turn_number: int) -> bool:
	return turn_number <= no_knockout_turns


## Knockback multiplier for a given turn number (1-based).
func rage_for_turn(turn_number: int) -> float:
	if turn_number < sudden_death_turn:
		return 1.0
	return minf(1.0 + rage_per_turn * float(turn_number - sudden_death_turn + 1), rage_max)
