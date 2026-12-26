class_name GameModeDef
extends Resource
## One way to play (duel, knockout rush, ...). One file per mode in res://data/modes/.
## The behaviour lives in a GameMode script; the numbers a designer tunes live here.
## How to add one: docs/kb/game-modes.md.

@export var id: StringName = &"duel"
@export var display_name: String = "Duel"
@export_multiline var description: String = ""
## The GameMode script that decides who scores and when it is over.
@export_file("*.gd") var script_path: String = "res://game/core/match/modes/duel_mode.gd"

@export_group("Rules")
## Turn time, sudden death, rewards etc. for this mode only. Empty = the normal match rules.
## A filled-in copy replaces ALL normal rules, so later changes to those do not reach this mode.
@export var rules_override: MatchRules

@export_group("Timed Modes")
## Seconds of play in one round, shared by both players. It runs while someone aims and while
## pens move, and stands still during intros. 0 = no clock. Only timed modes use it.
@export_range(0.0, 600.0, 5.0) var time_limit: float = 0.0
## Safety net: a timed round ends after this many turns, even with time left or a tie. 0 = no limit.
## Never leave both this and time_limit at 0 in a timed mode: the round would not end.
@export_range(0, 200, 1) var max_turns: int = 0

@export_group("Respawn")
## Seconds between a pen going over the edge and it being put back, in modes where
## a knockout does not end the round.
@export_range(0.0, 5.0, 0.1) var respawn_delay: float = 1.0
