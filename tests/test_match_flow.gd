extends TestCase
## MatchController state machine. Seats are idle "remote" stand-ins unless a test needs bots,
## so the tests submit commands themselves.

const FULL_MATCH_TICK_BUDGET := 60000

var _match: MatchController


func _make(kind: StringName, authoritative: bool = true) -> MatchController:
	var config := MatchConfig.new()
	config.mode = &"sim"
	config.arena = Catalog.default_arena()
	config.pens = [Catalog.default_pen(), Catalog.default_pen()]
	config.controllers = [kind, kind]
	config.rng_seed = 7
	config.authoritative = authoritative
	config.rules = Config.rules.duplicate()
	config.rules.intro_time = 0.0
	config.rules.round_end_delay = 0.0
	_match = MatchController.new()
	add_child(_match)
	_match.setup(config)
	if kind != MatchConfig.CONTROLLER_BOT:
		for i in 2:
			_match.controllers[i].queue_free()
			_match.controllers[i] = PlayerController.new()
			_match.controllers[i].bind(_match, i)
			_match.add_child(_match.controllers[i])
	return _match


func _start_aiming() -> void:
	_match.start()
	await wait_until(func() -> bool: return _match.phase == MatchController.Phase.AIMING, 30)


func _centre_side() -> Vector3:
	return Vector3(_match.arena.def.table_size.x * 0.3, _match.pens[0].global_position.y, 0.0)


func test_wrong_player_and_phase_rejected() -> void:
	_make(&"remote")
	check(not _match.submit_command(TurnCommand.attack(0, 0.0, 0.5)), "not started yet")
	await _start_aiming()
	check_eq(_match.current_player, 0, "round 0 opens with player 0")
	check(not _match.submit_command(TurnCommand.attack(1, 0.0, 0.5)), "wrong player")
	check_eq(_match.phase, MatchController.Phase.AIMING)
	check(_match.submit_command(TurnCommand.attack(0, 0.0, 0.1)), "right player")
	check_eq(_match.phase, MatchController.Phase.RESOLVING)
	check(not _match.submit_command(TurnCommand.attack(0, 0.0, 0.5)), "already fired")


func test_any_direction_and_spin_are_passed_through() -> void:
	_make(&"remote")
	await _start_aiming()
	var executed: Array[TurnCommand] = []
	_match.command_executed.connect(func(c: TurnCommand) -> void: executed.append(c))
	var backwards := _match.get_yaw_to_opponent(0) + PI
	check(_match.submit_command(TurnCommand.attack(0, backwards, 0.1, 0.75)))
	check_near(angle_difference(executed[0].yaw, backwards), 0.0, 0.001, "direction is free")
	check_near(executed[0].spin, 0.75)
	await wait_physics(2)
	check(_match.pens[0].angular_velocity.y > 0.5, "positive spin turns counter-clockwise")


func test_cannot_reposition_twice_in_a_row() -> void:
	_make(&"remote")
	await _start_aiming()
	var yaw := _match.pens[0].get_yaw()
	var spot := _centre_side()
	check_eq(_match.validate_command(TurnCommand.reposition(0, spot)), "")
	check(_match.submit_command(TurnCommand.reposition(0, spot)))
	check_eq(_match.current_player, 1, "turn passes at once")
	check_near(angle_difference(yaw, _match.pens[0].get_yaw()), 0.0, 0.001, "facing kept")
	check(_match.submit_command(TurnCommand.attack(1, _match.get_yaw_to_opponent(1), 0.0)))
	check(await wait_until(func() -> bool: return _match.current_player == 0 and _match.phase == MatchController.Phase.AIMING, 1200), "back to player 0")
	check(not _match.can_reposition(0))
	spot.x = -spot.x
	check(not _match.submit_command(TurnCommand.reposition(0, spot)), "second reposition refused")


func test_reposition_off_table_refused() -> void:
	_make(&"remote")
	await _start_aiming()
	check(not _match.submit_command(TurnCommand.reposition(0, Vector3(50, 0, 0))), "off the table")
	check(not _match.submit_command(TurnCommand.reposition(0, _match.pens[1].global_position)), "on top of the opponent")


func test_timeout_auto_fires() -> void:
	_make(&"remote")
	_match.rules.turn_time = 0.2
	var fired: Array[TurnCommand] = []
	_match.command_executed.connect(func(c: TurnCommand) -> void: fired.append(c))
	await _start_aiming()
	var straight := _match.get_yaw_to_opponent(0)
	await wait_until(func() -> bool: return not fired.is_empty(), 60)
	check_eq(fired.size(), 1, "one auto shot")
	if not fired.is_empty():
		check_eq(fired[0].type, TurnCommand.Type.ATTACK)
		check_near(fired[0].power01, _match.rules.timeout_shot_power)
		check_near(angle_difference(fired[0].yaw, straight), 0.0, 0.01, "towards the opponent")
		check_near(fired[0].spin, 0.0)


func test_sudden_death_announced_once() -> void:
	_make(&"remote")
	_match.rules.sudden_death_turn = 2
	var count: Array[int] = [0]
	var on_start := func() -> void: count[0] += 1
	Events.sudden_death_started.connect(on_start)
	await _start_aiming()
	check_eq(count[0], 0)
	for turn in 3:
		var player := _match.current_player
		_match.submit_command(TurnCommand.attack(player, _match.get_yaw_to_opponent(player), 0.0))
		await wait_until(func() -> bool: return _match.phase == MatchController.Phase.AIMING, 1200)
	Events.sudden_death_started.disconnect(on_start)
	check_eq(count[0], 1)


func test_client_mirrors_host_state() -> void:
	_make(&"remote", false)
	_match.start()
	check_eq(_match.phase, MatchController.Phase.IDLE, "client never runs rules")
	var sent: Array[TurnCommand] = []
	_match.command_requested.connect(func(c: TurnCommand) -> void: sent.append(c))
	check(_match.submit_command(TurnCommand.attack(0, 0.0, 1.0)))
	check_eq(sent.size(), 1, "forwarded to host")
	var state := _match.get_sync_state()
	state["phase"] = MatchController.Phase.AIMING
	state["player"] = 1
	state["turn"] = 4
	state["scores"] = [1, 0]
	_match.apply_sync_state(JSON.parse_string(JSON.stringify(state)))
	check_eq(_match.phase, MatchController.Phase.AIMING)
	check_eq(_match.current_player, 1)
	check_eq(_match.turn_number, 4)
	check_eq(_match.scores, PackedInt32Array([1, 0]))


func test_bot_match_reaches_the_end() -> void:
	_make(MatchConfig.CONTROLLER_BOT)
	for controller: BotController in _match.controllers:
		controller.instant = true
	_match.start()
	check(await wait_until(func() -> bool: return _match.phase == MatchController.Phase.MATCH_END, FULL_MATCH_TICK_BUDGET), "match finished")
	check_eq(maxi(_match.scores[0], _match.scores[1]), _match.rules.rounds_to_win, "valid winner")
	check(mini(_match.scores[0], _match.scores[1]) < _match.rules.rounds_to_win, "only one winner")
