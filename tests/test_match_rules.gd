extends TestCase
## TurnRules and MatchRules: pure logic, no physics.


func _rules() -> MatchRules:
	return MatchRules.new()


func test_clamp_yaw_inside_arc_is_untouched() -> void:
	check_near(TurnRules.clamp_yaw(0.0, 0.5, 60.0), 0.5)
	check_near(TurnRules.clamp_yaw(0.0, -0.5, 60.0), -0.5)


func test_clamp_yaw_limits_both_sides() -> void:
	check_near(TurnRules.clamp_yaw(0.0, 2.0, 60.0), deg_to_rad(60.0))
	check_near(TurnRules.clamp_yaw(0.0, -2.0, 60.0), deg_to_rad(-60.0))
	check_near(TurnRules.clamp_yaw(1.0, 1.4, 0.0), 1.0)


func test_clamp_yaw_wraps() -> void:
	var base := deg_to_rad(170.0)
	check_near(TurnRules.clamp_yaw(base, deg_to_rad(-170.0), 30.0), deg_to_rad(-170.0), 0.001, "inside across wrap")
	check_near(TurnRules.clamp_yaw(base, deg_to_rad(-100.0), 30.0), deg_to_rad(-160.0), 0.001, "clamped across wrap")
	check_near(TurnRules.clamp_yaw(-base, deg_to_rad(100.0), 30.0), deg_to_rad(160.0), 0.001, "clamped other way")
	check_near(TurnRules.clamp_yaw(0.0, TAU * 3.0 + 0.2, 60.0), 0.2, 0.001, "many turns")
	check_near(TurnRules.clamp_yaw(TAU * 2.0, 0.2, 60.0), 0.2, 0.001, "unwrapped base")


func test_clamp_yaw_always_lands_in_arc() -> void:
	for base in range(-360, 361, 45):
		for wanted in range(-540, 541, 35):
			for arc: float in [10.0, 60.0, 180.0]:
				var out := TurnRules.clamp_yaw(deg_to_rad(base), deg_to_rad(wanted), arc)
				check(TurnRules.is_yaw_in_arc(deg_to_rad(base), out, arc), "base %d wanted %d arc %d" % [base, wanted, arc])


func test_reposition_cooldown() -> void:
	var rules := _rules()
	check(not TurnRules.can_reposition(rules, 0), "never twice in a row")
	check(TurnRules.can_reposition(rules, 1))
	rules.attacks_between_repositions = 3
	check(not TurnRules.can_reposition(rules, 2))
	check(TurnRules.can_reposition(rules, 3))
	rules.reposition_enabled = false
	check(not TurnRules.can_reposition(rules, 9))


func test_validate() -> void:
	var rules := _rules()
	var attack := TurnCommand.attack(0, 0.0, 1.0)
	var move := TurnCommand.reposition(0, Vector3.ZERO)
	check_eq(TurnRules.validate(attack, rules, true, 0, 0), "")
	check_eq(TurnRules.validate(move, rules, true, 0, 1), "")
	check(TurnRules.validate(null, rules, true, 0, 1) != "", "null")
	check(TurnRules.validate(attack, rules, false, 0, 1) != "", "wrong phase")
	check(TurnRules.validate(attack, rules, true, 1, 1) != "", "wrong player")
	check(TurnRules.validate(move, rules, true, 0, 0) != "", "cooldown")
	check(TurnRules.validate(TurnCommand.attack(0, NAN, 1.0), rules, true, 0, 1) != "", "nan yaw")
	check(TurnRules.validate(TurnCommand.reposition(0, Vector3(INF, 0, 0)), rules, true, 0, 1) != "", "inf position")


func test_round_winner() -> void:
	check_eq(TurnRules.round_winner(PackedInt64Array([-1, 50])), 0, "p2 out")
	check_eq(TurnRules.round_winner(PackedInt64Array([50, -1])), 1, "p1 out")
	check_eq(TurnRules.round_winner(PackedInt64Array([60, 50])), 0, "both out, p1 last")
	check_eq(TurnRules.round_winner(PackedInt64Array([50, 60])), 1, "both out, p2 last")
	check_eq(TurnRules.round_winner(PackedInt64Array([50, 50])), -1, "simultaneous")


func test_first_player_alternates() -> void:
	check_eq(TurnRules.first_player(0), 0)
	check_eq(TurnRules.first_player(1), 1)
	check_eq(TurnRules.first_player(2), 0)


func test_rage_for_turn() -> void:
	var rules := _rules()
	check_near(rules.rage_for_turn(1), 1.0)
	check_near(rules.rage_for_turn(rules.sudden_death_turn - 1), 1.0)
	check_near(rules.rage_for_turn(rules.sudden_death_turn), 1.0 + rules.rage_per_turn)
	check_near(rules.rage_for_turn(rules.sudden_death_turn + 2), 1.0 + rules.rage_per_turn * 3.0)
	check_near(rules.rage_for_turn(1000), rules.rage_max)
