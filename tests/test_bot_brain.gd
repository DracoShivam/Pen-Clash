extends TestCase
## Bot decisions on real tables. Positions are set by hand, then the bot is asked for a move.

const PLAYER := 0

var _match: MatchController
var _rng := RandomNumberGenerator.new()


func _make(my_spot: Vector3, my_yaw: float, foe_spot: Vector3) -> bool:
	_rng.seed = 11
	var config := MatchConfig.new()
	config.arena = ArenaDef.new()
	config.pens = [PenDef.new(), PenDef.new()]
	config.controllers = [MatchConfig.CONTROLLER_BOT, MatchConfig.CONTROLLER_BOT]
	config.rules = MatchRules.new()
	config.rules.intro_time = 0.0
	_match = MatchController.new()
	add_child(_match)
	_match.setup(config)
	for controller: BotController in _match.controllers:
		controller.profile = _perfect()
	if _match.pens[0].predicted_travel_distance(1.0) <= 0.0:
		print("SKIP  PenBody is still a stub")
		return false
	_match.pens[0].place(my_spot, my_yaw)
	_match.pens[1].place(foe_spot, PI * 0.5)
	await wait_physics(1)
	_match.phase = MatchController.Phase.IDLE
	_match._base_yaws[PLAYER] = my_yaw
	return true


func _perfect() -> BotProfile:
	var profile := BotProfile.new()
	profile.aim_error_deg = 0.0
	profile.power_error = 0.0
	profile.reposition_willingness = 1.0
	profile.caution = 1.0
	profile.think_time_min = 5.0
	profile.think_time_max = 5.0
	return profile


func test_shoots_opponent_near_edge() -> void:
	if not await _make(Vector3(0, 0, -1), 0.0, Vector3(0, 0, -4)):
		return
	var cmd := BotBrain.decide(_match, PLAYER, _perfect(), _rng)
	check_eq(cmd.type, TurnCommand.Type.ATTACK)
	check(absf(cmd.yaw) < 0.25, "aims at the opponent, got %f" % cmd.yaw)
	_match.pens[PLAYER].launch(cmd.yaw, cmd.power01)
	check(await wait_until(func() -> bool: return _match.pens[1].is_out, 360), "and knocks it off (power %.2f)" % cmd.power01)
	check(not _match.pens[PLAYER].is_out, "without following it")


func test_same_seed_same_decision() -> void:
	if not await _make(Vector3(0, 0, 2), 0.0, Vector3(1, 0, -2)):
		return
	var profile := _perfect()
	profile.aim_error_deg = 10.0
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 3
	b.seed = 3
	check_eq(BotBrain.decide(_match, PLAYER, profile, a).to_dict(), BotBrain.decide(_match, PLAYER, profile, b).to_dict())


func test_opponent_behind_does_not_shoot_off_the_table() -> void:
	# Facing the near edge with the opponent behind: any strong shot is suicide.
	if not await _make(Vector3(0, 0, 4), PI, Vector3(0, 0, -3)):
		return
	var cmd := BotBrain.decide_attack(_match, PLAYER, _perfect(), _rng)
	var dir := Vector3.FORWARD.rotated(Vector3.UP, cmd.yaw)
	var travel := _match.pens[PLAYER].predicted_travel_distance(cmd.power01)
	check(travel < _match.arena.distance_to_edge(_match.pens[PLAYER].global_position, dir), "stays on the table")


func test_easy_error_stays_within_limit() -> void:
	if not await _make(Vector3(0, 0, -1), 0.0, Vector3(0, 0, -4)):
		return
	var exact := BotBrain.decide_attack(_match, PLAYER, _perfect(), _rng)
	var sloppy := _perfect()
	sloppy.aim_error_deg = 10.0
	for i in 50:
		var cmd := BotBrain.decide_attack(_match, PLAYER, sloppy, _rng)
		check(absf(angle_difference(exact.yaw, cmd.yaw)) <= deg_to_rad(10.01), "error within aim_error_deg")


func test_repositions_when_opponent_is_behind() -> void:
	if not await _make(Vector3(0, 0, 0), PI, Vector3(0, 0, -3)):
		return
	_match.start()
	await wait_until(func() -> bool: return _match.phase == MatchController.Phase.AIMING, 30)
	# Rebuild the awkward position now that it is officially this player's turn.
	_match.pens[0].place(Vector3(0, 0, -1), PI)
	_match.pens[1].place(Vector3(0, 0, -2.5), PI * 0.5)
	_match._base_yaws[PLAYER] = PI
	await wait_physics(2)
	var cmd := BotBrain.decide(_match, PLAYER, _perfect(), _rng)
	check_eq(cmd.type, TurnCommand.Type.REPOSITION, "no shot available, so move")
	check_eq(_match.validate_command(cmd), "", "the spot is legal")
