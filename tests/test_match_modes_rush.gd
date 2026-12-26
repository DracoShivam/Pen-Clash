extends TestCase
## Knockout Rush: scoring, respawn, clock, overtime. Also the parts of GameMode every mode
## shares: falling back to the duel, rules, network state.

const RUSH_PATH := "res://data/modes/02_knockout_rush.tres"
const SHOT_TICKS := 2400
const BOT_MATCH_TICKS := 60000
const SHORT_CLOCK := 12.0
const SHOVE_SPEED := 15.0
const SLIDE_SPEED := 1.5

var _match: MatchController
var _mode: GameModeDef


func _config(kind: StringName) -> MatchConfig:
	_mode = (load(RUSH_PATH) as GameModeDef).duplicate() as GameModeDef
	var config := MatchConfig.new()
	config.mode = &"sim"
	config.game_mode = _mode
	config.arena = ArenaDef.new()
	config.pens = [PenDef.new(), PenDef.new()]
	config.controllers = [kind, kind]
	config.rng_seed = 7
	config.rules = config.get_rules().duplicate()
	config.rules.intro_time = 0.0
	config.rules.round_end_delay = 0.0
	config.rules.no_knockout_turns = 0
	return config


func _make(config: MatchConfig) -> void:
	_match = MatchController.new()
	add_child(_match)
	_match.setup(config)


## A rush with idle seats, waiting for player 1's first move.
func _start_idle() -> void:
	_make(_config(MatchConfig.CONTROLLER_REMOTE))
	for i in _match.controllers.size():
		_match.controllers[i].queue_free()
		_match.controllers[i] = PlayerController.new()
		_match.controllers[i].bind(_match, i)
		_match.add_child(_match.controllers[i])
	_match.start()
	await _wait_for_aiming()


func _wait_for_aiming() -> bool:
	return await wait_until(func() -> bool: return _match.phase == MatchController.Phase.AIMING, SHOT_TICKS)


func _wait_for_end() -> bool:
	return await wait_until(func() -> bool: return _match.phase == MatchController.Phase.MATCH_END, SHOT_TICKS)


## The current player taps and the other pen flies off the far edge. Shoved by hand instead
## of hit, so that tuning the physics can never change who falls in these tests.
func _fire_knockout() -> void:
	var shooter := _match.current_player
	var victim := _match.pens[1 - shooter]
	victim.place(Vector3(0, 0, -_match.arena.def.table_size.y * 0.5 + 0.5), PI * 0.5)
	_match.pens[shooter].place(Vector3.ZERO, PI * 0.5)
	await wait_physics(2)
	_tap()
	victim.linear_velocity = Vector3.FORWARD * SHOVE_SPEED


func _tap() -> void:
	_match.submit_command(TurnCommand.attack(_match.current_player, _match.get_yaw_to_opponent(_match.current_player), 0.0))


func _run_out_the_clock() -> void:
	_match.game_mode.tick(_mode.time_limit)


func test_knockout_scores_and_pen_comes_back() -> void:
	await _start_idle()
	var seen: Array[int] = []
	var score_events: Array[int] = [0]
	var on_respawn := func(index: int, _spot: Vector3) -> void: seen.append(index)
	var on_score := func(_scores: PackedInt32Array) -> void: score_events[0] += 1
	Events.pen_respawned.connect(on_respawn)
	Events.score_changed.connect(on_score)
	await _fire_knockout()
	check(await wait_until(func() -> bool: return _match.is_any_pen_out(), SHOT_TICKS), "pen goes out")
	check_eq(_match.scores, PackedInt32Array([1, 0]), "scores at once")
	check(await _wait_for_aiming(), "play goes on")
	Events.pen_respawned.disconnect(on_respawn)
	Events.score_changed.disconnect(on_score)
	check_eq(seen, [1] as Array[int], "only the victim respawns")
	check_eq(score_events[0], 1)
	check_eq(_match.round_index, 0, "same round")
	check_eq(_match.turn_number, 2)
	check_eq(_match.current_player, 1)
	var spawn := _match.arena.get_spawn_position(1)
	var pen := _match.pens[1]
	check(not pen.is_out and Vector2(pen.global_position.x - spawn.x, pen.global_position.z - spawn.z).length() < 0.1, "back at the spawn")
	check_near(angle_difference(pen.get_yaw(), _match.arena.get_spawn_yaw(1)), 0.0, 0.01, "spawn facing")


func test_respawn_waits_for_the_delay() -> void:
	await _start_idle()
	_mode.respawn_delay = 3.0
	await _fire_knockout()
	await wait_until(func() -> bool: return _match.is_any_pen_out(), SHOT_TICKS)
	var out_tick := Engine.get_physics_frames()
	await wait_until(func() -> bool: return not _match.is_any_pen_out(), SHOT_TICKS)
	var waited := float(Engine.get_physics_frames() - out_tick) * get_physics_process_delta_time()
	check(waited >= _mode.respawn_delay - 0.05, "waited %.2f s" % waited)


func test_respawn_avoids_a_pen_on_the_spawn() -> void:
	await _start_idle()
	await _fire_knockout()
	await wait_until(func() -> bool: return _match.is_any_pen_out(), SHOT_TICKS)
	_match.pens[0].place(_match.arena.get_spawn_position(1), _match.arena.get_spawn_yaw(1))
	check(await _wait_for_aiming())
	check(PenSeparation.surface_gap(_match.pens[0], _match.pens[1]) > 0.0, "not on top of each other")


func test_knocking_yourself_off_scores_for_the_opponent() -> void:
	await _start_idle()
	var edge := _match.arena.def.table_size.y * 0.5
	_match.pens[0].place(Vector3(0, 0, edge - 0.3), PI * 0.5)
	await wait_physics(2)
	_match.submit_command(TurnCommand.attack(0, PI, 1.0))
	check(await _wait_for_aiming())
	check_eq(_match.scores, PackedInt32Array([0, 1]))


func test_leader_wins_when_the_clock_ends() -> void:
	await _start_idle()
	_match.award_points(1, 2)
	var winners: Array[int] = []
	var on_end := func(winner: int, _scores: PackedInt32Array) -> void: winners.append(winner)
	Events.match_ended.connect(on_end)
	_run_out_the_clock()
	check(await _wait_for_end(), "ends while aiming")
	Events.match_ended.disconnect(on_end)
	check_eq(winners, [1] as Array[int])
	check_eq(_match.scores, PackedInt32Array([0, 2]))


func test_shot_under_way_still_counts() -> void:
	await _start_idle()
	_match.award_points(1)
	await _fire_knockout()
	_run_out_the_clock()
	check(await _wait_for_aiming(), "tied by the last shot: overtime")
	check_eq(_match.scores, PackedInt32Array([1, 1]))


func test_tie_goes_to_the_next_knockout() -> void:
	await _start_idle()
	check_near(_match.rage_multiplier(), 1.0)
	_run_out_the_clock()
	await wait_physics(3)
	check_eq(_match.phase, MatchController.Phase.AIMING, "a tie plays on")
	_tap()
	check(await _wait_for_aiming())
	check(_match.rage_multiplier() > 1.0, "overtime hits harder")
	check_eq(_match.game_mode.status_text(), "NEXT KO WINS")
	await _fire_knockout()
	check(await _wait_for_end(), "first knockout decides")
	check_eq(_match.game_mode.match_winner(), 1)


func test_clock_stands_still_while_held() -> void:
	await _start_idle()
	_match.is_mode_clock_held = true
	var before: float = _match.game_mode.get_sync_state()["clock"]
	await wait_physics(30)
	check_near(_match.game_mode.get_sync_state()["clock"], before)
	_match.is_mode_clock_held = false
	await wait_physics(30)
	check(_match.game_mode.get_sync_state()["clock"] < before, "runs again")


## Overtime: the victim falls first, the shooter slides off well after. Both count.
func test_round_waits_for_the_whole_shot() -> void:
	for fall_wait: float in [2.5, 0.0]:
		await _start_idle()
		_match.rules.fall_wait_time = fall_wait
		_run_out_the_clock()
		await _fire_knockout()
		var shooter := _match.pens[0]
		var victim_fell_first: Array[bool] = [false]
		var slide := func() -> bool:
			if not shooter.is_out:
				shooter.linear_velocity = Vector3.RIGHT * SLIDE_SPEED
				victim_fell_first[0] = _match.pens[1].is_settled() and _match.pens[1].is_out
			return shooter.is_out or _match.phase != MatchController.Phase.RESOLVING
		await wait_until(slide, SHOT_TICKS)
		check(victim_fell_first[0], "the victim had already landed")
		check(shooter.is_out, "round did not end while the shooter was moving")
		check(await _wait_for_aiming(), "level again: overtime goes on")
		check_eq(_match.scores, PackedInt32Array([1, 1]))
		_match.free()


func test_turn_limit_ends_even_a_tie() -> void:
	await _start_idle()
	_mode.max_turns = 2
	_tap()
	check(await _wait_for_aiming(), "turn 2 is still played")
	_tap()
	check(await _wait_for_end())
	check_eq(_match.game_mode.match_winner(), -1, "draw")


func test_opening_protection_still_applies() -> void:
	await _start_idle()
	_match.rules.no_knockout_turns = 1
	_match.restart_round()
	await _wait_for_aiming()
	await _fire_knockout()
	check(await _wait_for_aiming())
	check_eq(_match.scores, PackedInt32Array([0, 0]))


func test_client_gets_score_and_clock() -> void:
	await _start_idle()
	_match.award_points(0)
	_match.game_mode.tick(30.0)
	var state: Dictionary = bytes_to_var(var_to_bytes(_match.get_sync_state()))
	var status := _match.game_mode.status_text()
	var host := _match
	var config := _config(MatchConfig.CONTROLLER_REMOTE)
	config.authoritative = false
	_make(config)
	_match.start()
	check(_match.game_mode.status_text() != status)
	_match.apply_sync_state(state)
	check_eq(_match.game_mode.status_text(), status)
	check_eq(_match.scores, host.scores)


func test_bots_finish_a_rush() -> void:
	var config := _config(MatchConfig.CONTROLLER_BOT)
	_mode.time_limit = SHORT_CLOCK
	_make(config)
	for controller: BotController in _match.controllers:
		controller.instant = true
	_match.start()
	check(await wait_until(func() -> bool: return _match.phase == MatchController.Phase.MATCH_END, BOT_MATCH_TICKS), "match finished")
	var is_tie := _match.scores[0] == _match.scores[1]
	check_eq(_match.game_mode.match_winner() == -1, is_tie, "winner fits the score")
	check(not is_tie or _match.turn_number >= _mode.max_turns, "a draw only at the turn limit")
