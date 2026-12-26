class_name MatchController
extends Node3D
## Owns one match: builds the arena and pens, runs the turn state machine, applies
## TurnCommands. Works headless (no camera/UI needed).
##
##   IDLE -> INTRO -> AIMING -> RESOLVING -> (AIMING | ROUND_END) -> INTRO ... -> MATCH_END
##
## All timing runs in _physics_process, so results do not depend on the frame rate.
## The GameMode decides who scores and when it is over, TurnRules what is a legal move;
## this class only sequences them.

enum Phase { IDLE, INTRO, AIMING, RESOLVING, ROUND_END, MATCH_END }

signal phase_changed(phase: Phase)
## Non-authoritative (network client) only: a local command that must be sent to the host.
signal command_requested(cmd: TurnCommand)
## A validated command was applied.
signal command_executed(cmd: TurnCommand)
## The player ran out of time and a weak shot is about to be fired for them.
signal turn_timed_out(player_index: int)
## A shot hit MatchRules.max_resolve_time and was cut short.
signal resolve_timed_out()

const HUMAN_CONTROLLER_PATH := "res://game/match_view/human_controller.gd"
const REMOTE_CONTROLLER_PATH := "res://game/net/remote_controller.gd"
## A rescued pen is moved inward in steps this long (units) until it touches nothing.
const RESCUE_STEP := 0.25
const PEN_SEPARATION_PATH := "res://game/core/physics/pen_separation.gd"

var config: MatchConfig
var rules: MatchRules
## Decides scoring, round ends and winners (MatchConfig.game_mode).
var game_mode: GameMode
var physics: PhysicsTuning
var arena: Arena
var pens: Array[PenBody] = []
var controllers: Array[PlayerController] = []
var scores: PackedInt32Array = []
var phase: Phase = Phase.IDLE
var round_index: int = 0
## 1-based, counts turns within the current round.
var turn_number: int = 0
var current_player: int = 0
var turn_time_left: float = 0.0
var authoritative: bool = true
## true during the opening turns in which nobody can be knocked out (MatchRules.no_knockout_turns).
var is_knockout_protected: bool = false
## Stops the clock of timed game modes, e.g. while a dropped opponent may still come back.
var is_mode_clock_held: bool = false

var _attacks_since_reposition: PackedInt32Array = []
## Physics tick each pen went out on, -1 while it is on the table.
var _out_ticks: PackedInt64Array = []
var _has_fallen: Array[bool] = []
## Where each pen was, and how it was turned, when it went over the edge.
var _exit_spots: PackedVector3Array = []
var _exit_yaws: PackedFloat64Array = []
## What the current player is aiming; fired for them if their time runs out.
var _live_aim_yaw: float = 0.0
var _live_aim_spin: float = 0.0
var _phase_time: float = 0.0
var _settled_time: float = 0.0
var _out_time: float = 0.0
var _unstick_passes: int = 0
var _sudden_death_announced: bool = false
## Network client only: true while a controller has been told it is its turn.
var _client_turn_open: bool = false
var _separation: GDScript
## Props that can be pushed around. A turn only ends once these have stopped too.
var _loose_props: Array[RigidBody3D] = []


# --- Setup ----------------------------------------------------------------------

## Builds arena, pens and controllers as children. Does not start play.
## Gravity is not set here: each PenBody already scales itself to PhysicsTuning.gravity,
## so changing the world's gravity as well would apply it twice.
func setup(p_config: MatchConfig) -> void:
	config = p_config
	rules = config.get_rules()
	physics = config.physics if config.physics else Config.physics
	authoritative = config.authoritative
	_size_player_lists(MatchConfig.PLAYER_COUNT)
	game_mode = GameMode.create(config.game_mode if config.game_mode else Catalog.default_mode(), self)
	if ResourceLoader.exists(PEN_SEPARATION_PATH):
		_separation = load(PEN_SEPARATION_PATH)
	arena = Arena.build(config.arena if config.arena else Catalog.default_arena())
	add_child(arena)
	_find_loose_props()
	for i in scores.size():
		_add_pen(i)
	for i in pens.size():
		var controller := _create_controller(config.controllers[i])
		controllers.append(controller)
		controller.bind(self, i)
		add_child(controller)
	Events.aim_changed.connect(_on_aim_changed)
	_reset_table()


## Begins round 1. On a network client this only announces the match: play is driven
## by apply_sync_state().
func start() -> void:
	game_mode.on_match_start()
	Events.match_started.emit(self)
	if authoritative:
		_start_round()


## Replays the current round from the spawns without changing the score (dev tools, sandbox).
func restart_round() -> void:
	if not authoritative or phase == Phase.IDLE or phase == Phase.MATCH_END:
		return
	if phase == Phase.AIMING:
		controllers[current_player].end_turn()
	_start_round()


func _size_player_lists(player_count: int) -> void:
	scores.resize(player_count)
	_attacks_since_reposition.resize(player_count)
	_out_ticks.resize(player_count)
	_out_ticks.fill(-1)
	_has_fallen.resize(player_count)
	_exit_spots.resize(player_count)
	_exit_yaws.resize(player_count)


func _find_loose_props() -> void:
	for node in arena.find_children("*", "RigidBody3D", true, false):
		var prop := node as RigidBody3D
		if prop.collision_layer & PenBody.LAYER_PROPS and not prop.freeze:
			_loose_props.append(prop)


func _add_pen(index: int) -> void:
	var def: PenDef = config.pens[index] if index < config.pens.size() else null
	if def == null:
		def = Catalog.default_pen()
	var skin: SkinDef = config.skins[index] if index < config.skins.size() else null
	var pen := PenBody.new()
	pen.name = "Pen%d" % index
	pen.setup(def, index, skin if skin else def.default_skin, physics, arena, rules)
	pens.append(pen)
	add_child(pen)
	pen.ring_out.connect(_on_pen_out)
	pen.fell.connect(_on_pen_fell)
	if not authoritative:
		pen.set_puppet(true)


func _create_controller(kind: StringName) -> PlayerController:
	if kind == MatchConfig.CONTROLLER_HUMAN and ResourceLoader.exists(HUMAN_CONTROLLER_PATH):
		return (load(HUMAN_CONTROLLER_PATH) as GDScript).new() as PlayerController
	if kind == MatchConfig.CONTROLLER_REMOTE:
		if ResourceLoader.exists(REMOTE_CONTROLLER_PATH):
			return (load(REMOTE_CONTROLLER_PATH) as GDScript).new() as PlayerController
		return PlayerController.new()
	var bot := BotController.new()
	bot.profile = config.bot_profile if config.bot_profile else Catalog.default_bot()
	return bot


# --- Public API -----------------------------------------------------------------

## Entry point for every controller. Returns false (and does nothing) if illegal.
func submit_command(cmd: TurnCommand) -> bool:
	if not authoritative:
		# The host decides; it answers through apply_sync_state().
		command_requested.emit(cmd)
		return true
	if validate_command(cmd) != "":
		return false
	_execute(cmd)
	return true


## Empty string = legal, otherwise a human-readable reason.
func validate_command(cmd: TurnCommand) -> String:
	var attacks := _attacks_since_reposition[current_player]
	var reason := TurnRules.validate(cmd, rules, phase == Phase.AIMING, current_player, attacks)
	if reason != "" or cmd.type != TurnCommand.Type.REPOSITION:
		return reason
	if not arena.is_over_table(cmd.position, rules.reposition_edge_margin):
		return "Too close to the edge"
	var pen := pens[current_player]
	if not arena.is_spot_free(cmd.position, pen.get_yaw(), pen, rules.reposition_min_pen_gap):
		return "Something is in the way"
	return ""


## Is this player's reposition off cooldown? (Does not check whose turn it is.)
func can_reposition(player_index: int) -> bool:
	return TurnRules.can_reposition(rules, _attacks_since_reposition[player_index])


## Yaw (radians) of a flick from this player's pen straight at the opponent's.
func get_yaw_to_opponent(player_index: int) -> float:
	var to_foe := pens[get_opponent_index(player_index)].global_position - pens[player_index].global_position
	return atan2(-to_foe.x, -to_foe.z)


func get_pen(player_index: int) -> PenBody:
	return pens[player_index] if player_index >= 0 and player_index < pens.size() else null


func get_opponent_index(player_index: int) -> int:
	return 1 - player_index


## Winner of the round that just ended: player index, or -1 for a draw / still playing.
func get_round_winner() -> int:
	return game_mode.round_winner()


## Physics tick each pen went over the edge on, -1 = on the table.
func get_out_ticks() -> PackedInt64Array:
	return _out_ticks


func is_any_pen_out() -> bool:
	return _out_ticks.count(-1) < _out_ticks.size()


## For game modes: gives a player points and tells everyone.
func award_points(player_index: int, points: int = 1) -> void:
	scores[player_index] += points
	Events.score_changed.emit(scores)


## Current sudden-death knockback multiplier.
func rage_multiplier() -> float:
	return game_mode.knockback_multiplier(turn_number)


# --- State machine ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not authoritative:
		# Only keeps the HUD countdowns smooth between host updates.
		if phase == Phase.AIMING:
			turn_time_left = maxf(turn_time_left - delta, 0.0)
		_tick_mode(delta)
		return
	_phase_time += delta
	_tick_mode(delta)
	match phase:
		Phase.INTRO:
			if _phase_time >= rules.intro_time:
				_begin_turn(game_mode.first_player(round_index))
		Phase.AIMING:
			_tick_aiming(delta)
		Phase.RESOLVING:
			_tick_resolving(delta)
		Phase.ROUND_END:
			if _phase_time >= rules.round_end_delay:
				_after_round()


func _tick_mode(delta: float) -> void:
	if not is_mode_clock_held and (phase == Phase.AIMING or phase == Phase.RESOLVING):
		game_mode.tick(delta)


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	_phase_time = 0.0
	phase_changed.emit(phase)


func _start_round() -> void:
	turn_number = 0
	_sudden_death_announced = false
	_out_ticks.fill(-1)
	_has_fallen.fill(false)
	# Everyone may reposition on their very first turn.
	_attacks_since_reposition.fill(rules.attacks_between_repositions)
	_reset_table()
	game_mode.on_round_start()
	_set_phase(Phase.INTRO)
	Events.round_started.emit(round_index)


func _reset_table() -> void:
	arena.reset_props()
	for i in pens.size():
		pens[i].place(arena.get_spawn_position(i), arena.get_spawn_yaw(i))


func _begin_turn(player_index: int) -> void:
	turn_number += 1
	current_player = player_index
	is_knockout_protected = game_mode.is_protected_turn(turn_number)
	_live_aim_yaw = get_yaw_to_opponent(player_index)
	_live_aim_spin = 0.0
	turn_time_left = game_mode.turn_time(player_index)
	game_mode.on_turn_start(player_index)
	_set_phase(Phase.AIMING)
	Events.turn_started.emit(player_index, turn_number)
	if rage_multiplier() > 1.0 and not _sudden_death_announced:
		_sudden_death_announced = true
		Events.sudden_death_started.emit()
	controllers[player_index].begin_turn()


func _tick_aiming(delta: float) -> void:
	if game_mode.is_round_over():
		controllers[current_player].end_turn()
		_end_round()
		return
	if game_mode.turn_time(current_player) <= 0.0:
		return
	turn_time_left = maxf(turn_time_left - delta, 0.0)
	if turn_time_left == 0.0:
		turn_timed_out.emit(current_player)
		_execute(TurnCommand.attack(current_player, _live_aim_yaw, rules.timeout_shot_power, _live_aim_spin))


## Applies an already validated command.
func _execute(cmd: TurnCommand) -> void:
	controllers[current_player].end_turn()
	if cmd.type == TurnCommand.Type.ATTACK:
		_execute_attack(cmd)
	else:
		_execute_reposition(cmd)


func _execute_attack(cmd: TurnCommand) -> void:
	cmd.yaw = wrapf(cmd.yaw, -PI, PI)
	_attacks_since_reposition[current_player] += 1
	_unstick_passes = 0
	_begin_settling()
	_set_phase(Phase.RESOLVING)
	pens[current_player].launch(cmd.yaw, cmd.power01, rage_multiplier(), cmd.spin)
	Events.pen_launched.emit(current_player, cmd.power01)
	command_executed.emit(cmd)


func _execute_reposition(cmd: TurnCommand) -> void:
	_attacks_since_reposition[current_player] = 0
	pens[current_player].place(cmd.position, pens[current_player].get_yaw())
	Events.pen_repositioned.emit(current_player, cmd.position)
	command_executed.emit(cmd)
	_finish_turn()


## Hands over to the next player, unless the game mode says that was the last turn.
func _finish_turn() -> void:
	game_mode.on_turn_end(current_player)
	if game_mode.is_round_over():
		_end_round()
	else:
		_begin_turn(game_mode.next_player(current_player))


func _begin_settling() -> void:
	_phase_time = 0.0
	_settled_time = 0.0
	_out_time = 0.0


func _tick_resolving(delta: float) -> void:
	if is_any_pen_out():
		_tick_pens_out(delta)
		return
	_settled_time = _settled_time + delta if _is_table_settled() else 0.0
	var timed_out := _phase_time >= rules.max_resolve_time
	if _settled_time < rules.settle_hold_time and not timed_out:
		return
	if timed_out:
		resolve_timed_out.emit()
		_stop_everything()
	if _nudge_stuck_pens():
		_begin_settling()
		return
	Events.resolve_finished.emit()
	_finish_turn()


## Someone went over the edge: let the pen fall, then either the round is decided or the
## pen comes back and the shot settles as usual.
func _tick_pens_out(delta: float) -> void:
	_out_time += delta
	if not _have_out_pens_fallen() and _out_time < rules.fall_wait_time:
		return
	var is_shot_over := _is_table_settled() or _phase_time >= rules.max_resolve_time
	var can_decide := is_shot_over or not game_mode.waits_for_all_pens()
	if not is_knockout_protected and can_decide and game_mode.is_round_over():
		Events.resolve_finished.emit()
		_end_round()
		return
	if not is_shot_over:
		return
	if is_knockout_protected:
		_rescue_pens()
	elif _out_time >= game_mode.respawn_delay():
		_respawn_pens()


## Opening protection: puts every pen that went over back inside the edge it left by.
## The shot then settles as usual and the next turn begins.
func _rescue_pens() -> void:
	for i in pens.size():
		if _out_ticks[i] < 0:
			continue
		var edge_spot := arena.clamp_to_table(_exit_spots[i], rules.no_knockout_edge_margin)
		var spot := _find_free_spot(pens[i], edge_spot, _exit_yaws[i], physics.unstick_gap)
		_put_back(i, spot, _exit_yaws[i])
		Events.pen_rescued.emit(i, spot)
	_begin_settling()


## The game mode plays on after a knockout: puts every pen that went over back at its spawn.
func _respawn_pens() -> void:
	for i in pens.size():
		if _out_ticks[i] < 0:
			continue
		var yaw := arena.get_spawn_yaw(i)
		var spot := _find_free_spot(pens[i], arena.get_spawn_position(i), yaw, rules.reposition_min_pen_gap)
		_put_back(i, spot, yaw)
		Events.pen_respawned.emit(i, spot)
	_begin_settling()


func _put_back(player_index: int, spot: Vector3, yaw: float) -> void:
	_out_ticks[player_index] = -1
	_has_fallen[player_index] = false
	pens[player_index].place(spot, yaw)


## This spot, or the first free one on the way from it to the middle of the table.
func _find_free_spot(pen: PenBody, wanted: Vector3, yaw: float, pen_gap: float) -> Vector3:
	var spot := wanted
	var middle := Vector3(arena.global_position.x, spot.y, arena.global_position.z)
	while not arena.is_spot_free(spot, yaw, pen, pen_gap) and not spot.is_equal_approx(middle):
		spot = spot.move_toward(middle, RESCUE_STEP)
	return spot


## Pushes pens that came to rest touching each other apart. true = wait for them to settle again.
func _nudge_stuck_pens() -> bool:
	if _separation == null or _unstick_passes >= rules.max_unstick_passes:
		return false
	_unstick_passes += 1
	return _separation.call(&"nudge_apart", pens, physics)


func _stop_everything() -> void:
	for body: RigidBody3D in pens + _loose_props:
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO


func _end_round() -> void:
	var winner := get_round_winner()
	game_mode.on_round_end(winner)
	_set_phase(Phase.ROUND_END)
	Events.round_ended.emit(winner, scores)


func _after_round() -> void:
	if game_mode.is_match_over():
		_set_phase(Phase.MATCH_END)
		Events.match_ended.emit(game_mode.match_winner(), scores)
		return
	# A draw replays the same round number, so the same player opens it again.
	if get_round_winner() >= 0:
		round_index += 1
	_start_round()


## Has everything still on the table stopped? A prop left rolling could push a pen off
## during the next player's turn, so those count too.
func _is_table_settled() -> bool:
	return pens.all(func(pen: PenBody) -> bool: return _out_ticks[pen.player_index] >= 0 or pen.is_settled()) \
		and not _loose_props.any(_is_prop_rolling)


func _is_prop_rolling(prop: RigidBody3D) -> bool:
	return arena.is_over_table(prop.global_position) \
		and (prop.linear_velocity.length() >= rules.settle_linear_speed or prop.angular_velocity.length() >= rules.settle_angular_speed)


func _have_out_pens_fallen() -> bool:
	for i in pens.size():
		if _out_ticks[i] >= 0 and not _has_fallen[i]:
			return false
	return true


func _on_pen_out(pen: PenBody) -> void:
	if not authoritative or not (phase == Phase.AIMING or phase == Phase.RESOLVING):
		return
	if _out_ticks[pen.player_index] < 0:
		_out_ticks[pen.player_index] = Engine.get_physics_frames()
		_exit_spots[pen.player_index] = Vector3(pen.global_position.x, 0.0, pen.global_position.z)
		_exit_yaws[pen.player_index] = pen.get_yaw()
		if not is_knockout_protected:
			game_mode.on_pen_out(pen.player_index)
	if phase == Phase.AIMING:
		# Something (e.g. a rolling prop) pushed a pen off between shots.
		controllers[current_player].end_turn()
		_begin_settling()
		_set_phase(Phase.RESOLVING)


func _on_pen_fell(pen: PenBody) -> void:
	_on_pen_out(pen)
	_has_fallen[pen.player_index] = true


func _on_aim_changed(player_index: int, yaw: float, _power01: float, spin: float) -> void:
	if phase == Phase.AIMING and player_index == current_player and is_finite(yaw) and is_finite(spin):
		_live_aim_yaw = yaw
		_live_aim_spin = spin


# --- Network mirror ---------------------------------------------------------------
# Host: send get_sync_state() whenever phase_changed fires (plus occasionally for the timer).
# Client: feed it to apply_sync_state(). It sets the numbers, emits phase_changed and opens
# or closes the local player's turn. It does NOT emit anything on the Events bus: the net
# layer forwards those from the host. Pen transforms travel via PenBody.apply_net_state().

## Compact state for network sync (phase, turn, scores, timers, reposition flags, and what
## the game mode adds).
func get_sync_state() -> Dictionary:
	return {
		"phase": int(phase), "round": round_index, "turn": turn_number, "player": current_player,
		"time": turn_time_left, "scores": Array(scores),
		"attacks": Array(_attacks_since_reposition), "protected": is_knockout_protected,
		"mode": game_mode.get_sync_state(),
	}


func apply_sync_state(state: Dictionary) -> void:
	var new_phase := int(state.get("phase", phase)) as Phase
	var new_round := int(state.get("round", round_index))
	var new_turn := int(state.get("turn", turn_number))
	var new_player := clampi(int(state.get("player", current_player)), 0, pens.size() - 1)
	var same_turn := new_round == round_index and new_turn == turn_number and new_player == current_player
	if _client_turn_open and not (new_phase == Phase.AIMING and same_turn):
		_client_turn_open = false
		controllers[current_player].end_turn()

	round_index = new_round
	turn_number = new_turn
	current_player = new_player
	is_knockout_protected = bool(state.get("protected", is_knockout_protected))
	turn_time_left = float(state.get("time", turn_time_left))
	scores = PackedInt32Array(state.get("scores", scores))
	_attacks_since_reposition = PackedInt32Array(state.get("attacks", _attacks_since_reposition))
	game_mode.apply_sync_state(state.get("mode", {}))

	if new_phase != phase or not same_turn:
		_set_phase(new_phase)
	if phase == Phase.AIMING and not _client_turn_open:
		_client_turn_open = true
		controllers[current_player].begin_turn()
