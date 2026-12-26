class_name MatchController
extends Node3D
## CONTRACT STUB - the match-flow owner replaces the bodies, the signatures stay.
## Owns one match: builds the arena and pens, runs the turn state machine, applies
## TurnCommands, decides round and match winners. Works headless (no camera/UI needed).

enum Phase { IDLE, INTRO, AIMING, RESOLVING, ROUND_END, MATCH_END }

signal phase_changed(phase: Phase)
## Non-authoritative (network client) only: a local command that must be sent to the host.
signal command_requested(cmd: TurnCommand)
## A validated command was applied.
signal command_executed(cmd: TurnCommand)

var config: MatchConfig
var rules: MatchRules
var physics: PhysicsTuning
var arena: Arena
var pens: Array[PenBody] = []
var controllers: Array[PlayerController] = []
var scores: PackedInt32Array = PackedInt32Array([0, 0])
var phase: Phase = Phase.IDLE
var round_index: int = 0
## 1-based, counts turns within the current round.
var turn_number: int = 0
var current_player: int = 0
var turn_time_left: float = 0.0
var authoritative: bool = true


## Builds arena, pens and controllers as children. Does not start play.
func setup(_config: MatchConfig) -> void:
	pass


func start() -> void:
	pass


## Entry point for every controller. Returns false (and does nothing) if illegal.
func submit_command(_cmd: TurnCommand) -> bool:
	return false


## Empty string = legal, otherwise a human-readable reason.
func validate_command(_cmd: TurnCommand) -> String:
	return ""


func can_reposition(_player_index: int) -> bool:
	return true


## Yaw the pen had when its turn began: the centre of the allowed aim arc.
func get_turn_base_yaw(_player_index: int) -> float:
	return 0.0


## Clamp a wanted yaw into the current player's allowed arc.
func clamp_aim_yaw(_player_index: int, wanted_yaw: float) -> float:
	return wanted_yaw


func get_pen(player_index: int) -> PenBody:
	return pens[player_index] if player_index >= 0 and player_index < pens.size() else null


func get_opponent_index(player_index: int) -> int:
	return 1 - player_index


## Current sudden-death knockback multiplier.
func rage_multiplier() -> float:
	return 1.0


## Compact state for network sync (phase, turn, scores, timers, reposition flags).
func get_sync_state() -> Dictionary:
	return {}


func apply_sync_state(_state: Dictionary) -> void:
	pass
