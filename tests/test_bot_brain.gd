extends TestCase
## Bot decisions on a plain table. Positions are set by hand, then the bot is asked for a move.

const PLAYER := 0

var _match: MatchController
var _rng := RandomNumberGenerator.new()


## Starts a match with idle seats and puts both pens where the test wants them.
func _make(my_spot: Vector3, my_yaw: float, foe_spot: Vector3, foe_yaw: float = PI * 0.5) -> void:
	_rng.seed = 11
	var config := MatchConfig.new()
	config.arena = ArenaDef.new()
	config.pens = [PenDef.new(), PenDef.new()]
	config.controllers = [MatchConfig.CONTROLLER_BOT, MatchConfig.CONTROLLER_BOT]
	config.bot_profile = _perfect()
	config.rules = MatchRules.new()
	config.rules.intro_time = 0.0
	config.rules.no_knockout_turns = 0
	_match = MatchController.new()
	add_child(_match)
	_match.setup(config)
	_match.start()
	await wait_until(func() -> bool: return _match.phase == MatchController.Phase.AIMING, 30)
	_match.pens[0].place(my_spot, my_yaw)
	_match.pens[1].place(foe_spot, foe_yaw)
	await wait_physics(2)


## Exact aim, and a think time long enough that it never acts during a test.
func _perfect() -> BotProfile:
	var profile := BotProfile.new()
	profile.aim_error_deg = 0.0
	profile.power_error = 0.0
	profile.reposition_willingness = 1.0
	profile.caution = 1.0
	profile.think_time_min = 10.0
	profile.think_time_max = 10.0
	return profile


func test_knocks_opponent_off_the_edge() -> void:
	await _make(Vector3(0, 0, -1), PI * 0.5, Vector3(0, 0, -4))
	var cmd := BotBrain.decide(_match, PLAYER, _perfect(), _rng)
	check_eq(cmd.type, TurnCommand.Type.ATTACK)
	check(_match.submit_command(cmd))
	check(await wait_until(func() -> bool: return _match.pens[1].is_out, 360), "opponent goes over (power %.2f)" % cmd.power01)
	check(not _match.pens[PLAYER].is_out, "without following it")


func test_same_seed_same_decision() -> void:
	await _make(Vector3(0, 0, 2), 0.0, Vector3(1, 0, -2))
	var profile := _perfect()
	profile.aim_error_deg = 10.0
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 3
	b.seed = 3
	check_eq(BotBrain.decide(_match, PLAYER, profile, a).to_dict(), BotBrain.decide(_match, PLAYER, profile, b).to_dict())


func test_shoots_opponent_behind_its_back() -> void:
	await _make(Vector3(0, 0, 0), 0.0, Vector3(0, 0, 3))
	var cmd := BotBrain.decide_attack(_match, PLAYER, _perfect(), _rng)
	check(absf(angle_difference(cmd.yaw, PI)) < 0.8, "facing does not limit the flick, got %f" % cmd.yaw)


func test_aim_error_stays_within_limit() -> void:
	await _make(Vector3(0, 0, -1), 0.0, Vector3(0, 0, -4))
	var sloppy := _perfect()
	sloppy.aim_error_deg = 10.0
	# Middle flicks only, so every decision has the same exact answer before the error.
	sloppy.spin_samples = 1
	var exact := BotBrain._best_shot(_match, PLAYER, sloppy, _rng)
	for i in 50:
		var cmd := BotBrain.decide_attack(_match, PLAYER, sloppy, _rng)
		check(absf(angle_difference(exact.yaw, cmd.yaw)) <= deg_to_rad(10.01), "error within aim_error_deg")


func test_repositions_away_from_the_edge() -> void:
	# Own back to the edge, opponent safe in the middle.
	await _make(Vector3(0, 0, 4.5), PI * 0.5, Vector3(0, 0, 0))
	# No shot is ever good enough for this one, so it weighs up moving.
	var picky := _perfect()
	picky.good_shot_score = 2.0
	var cmd := BotBrain.decide(_match, PLAYER, picky, _rng)
	check_eq(cmd.type, TurnCommand.Type.REPOSITION)
	check_eq(_match.validate_command(cmd), "", "the spot is legal")
	check(_match.arena.is_over_table(cmd.position, 1.0), "well inside the table")


func test_does_not_waste_a_ring_out_on_a_protected_turn() -> void:
	await _make(Vector3(0, 0, -1), PI * 0.5, Vector3(0, 0, -4))
	var middle_only := _perfect()
	middle_only.spin_samples = 1
	var lethal := BotBrain._best_shot(_match, PLAYER, middle_only, _rng)
	_match.is_knockout_protected = true
	var gentle := BotBrain._best_shot(_match, PLAYER, middle_only, _rng)
	check(gentle.score < lethal.score, "a knockout is worth less while protected")


func test_uses_end_flicks_when_side_on() -> void:
	await _make(Vector3(0, 0, 1.5), PI * 0.5, Vector3(0, 0, -1.5))
	var normal := Catalog.get_bot(&"normal")
	var end_flicks := 0
	for i in 60:
		if absf(BotBrain.decide_attack(_match, PLAYER, normal, _rng).spin) > 0.5:
			end_flicks += 1
	check(end_flicks >= 20, "at least a third of flicks, got %d of 60" % end_flicks)
