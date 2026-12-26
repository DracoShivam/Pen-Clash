extends EdgeCase
## MatchController edge cases: opening protection, both pens out, garbage commands, a command
## fuzzer, repositioning limits, timers and determinism.

const P := MatchController.Phase


func _plain(size: Vector2 = Vector2(7.0, 10.0)) -> ArenaDef:
	var def := ArenaDef.new()
	def.table_size = size
	return def


func _duel(rules: MatchRules = null, arena_def: ArenaDef = null) -> MatchController:
	return make_match(arena_def if arena_def else _plain(), [PenDef.new(), PenDef.new()], &"idle", 5, 0, rules)


## Sends a pen over the edge at speed; ring-out rules see a perfectly normal moving pen.
func _throw(game: MatchController, player: int, direction: Vector3) -> void:
	var edge := game.arena.clamp_to_table(game.arena.global_position + direction * 100.0, 0.3)
	game.pens[player].place(edge, player * 1.3)
	game.pens[player].linear_velocity = direction * 12.0


# --- Opening protection -----------------------------------------------------------

func test_protected_knockouts_are_always_undone() -> void:
	var directions: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3(1, 0, 1).normalized(), Vector3(-0.8, 0, -0.6)]
	for protected_turns: int in [0, 1, 2]:
		var games: Array[MatchController] = []
		var labels: Array[String] = []
		for arena_def in Catalog.arenas:
			for victims: Array in [[0], [1], [0, 1]]:
				for d in directions.size():
					var rules := fast_rules()
					rules.no_knockout_turns = protected_turns
					var pens: Array[PenDef] = [Catalog.pens[games.size() % 6], Catalog.pens[(games.size() * 5 + 1) % 6]]
					var game := make_match(arena_def, pens, &"idle", 3, games.size(), rules)
					games.append(game)
					labels.append("%d protected, %s, pens %s out, way %d" % [protected_turns, arena_def.id, victims, d])
					game.set_meta(&"victims", victims)
					game.set_meta(&"way", directions[d])
					game.start()
		check(await wait_until(func() -> bool: return games.all(func(g: MatchController) -> bool: return g.phase == P.AIMING), 30))
		for turn in range(1, protected_turns + 1):
			for game in games:
				check(game.is_knockout_protected, "turn %d is protected" % turn)
				_knock_out(game)
			var done := await wait_until(func() -> bool: return games.all(func(g: MatchController) -> bool: return g.turn_number > turn and g.phase == P.AIMING), ticks(25.0))
			for i in games.size():
				_check_rescued(games[i], turn, "%s, turn %d" % [labels[i], turn])
			if not done:
				fail("%d protected: not every match went on" % protected_turns)
				break
		for game in games:
			_knock_out(game)
		await wait_until(func() -> bool: return games.all(func(g: MatchController) -> bool: return g.scores[0] + g.scores[1] > 0 or g.phase == P.INTRO), ticks(12.0))
		for i in games.size():
			var victims: Array = games[i].get_meta(&"victims")
			if victims.size() == 1 and games[i].scores[1 - int(victims[0])] != 1:
				fail(labels[i] + ": the first unprotected knockout must score, got %s" % games[i].scores)
			games[i].free()


func _knock_out(game: MatchController) -> void:
	var way: Vector3 = game.get_meta(&"way")
	if not game.submit_command(TurnCommand.attack(game.current_player, 0.0, 0.0)):
		fail("attack refused")
	for victim: int in game.get_meta(&"victims"):
		_throw(game, victim, way if victim == 0 else -way)


func _check_rescued(game: MatchController, turn: int, label: String) -> void:
	if game.turn_number != turn + 1 or game.phase != P.AIMING:
		fail("%s: stuck on turn %d phase %d" % [label, game.turn_number, game.phase])
		return
	if game.scores != PackedInt32Array([0, 0]):
		fail(label + ": scores changed")
	for pen in game.pens:
		var problem := pen_problem(pen, game.arena)
		if pen.is_out:
			problem = "is still out"
		elif is_inside(pen, PenBody.LAYER_PROPS, 0.04):
			problem = "was put inside a prop"
		if problem != "":
			fail("%s: pen %d %s" % [label, pen.player_index, problem])
	if PenSeparation.surface_gap(game.pens[0], game.pens[1]) <= 0.0:
		fail(label + ": pens overlap")


# --- Both pens out ----------------------------------------------------------------

func test_both_out_on_the_same_tick_replays_the_round() -> void:
	var rules := fast_rules()
	rules.no_knockout_turns = 0
	var game := _duel(rules)
	await start_aiming(game)
	game.submit_command(TurnCommand.attack(0, 0.0, 0.0))
	game.pens[0].place(game.arena.global_position + Vector3(3.6, 0, 1), 0.0)
	game.pens[1].place(game.arena.global_position + Vector3(-3.6, 0, 1), 0.0)
	var winners: Array[int] = []
	var on_end := func(winner: int, _scores: PackedInt32Array) -> void: winners.append(winner)
	Events.round_ended.connect(on_end)
	check(await wait_until(func() -> bool: return game.turn_number == 1 and game.phase == P.AIMING and not winners.is_empty(), ticks(8.0)), "round is replayed")
	Events.round_ended.disconnect(on_end)
	check_eq(winners, [-1] as Array[int], "a draw")
	check_eq(game.scores, PackedInt32Array([0, 0]))
	check_eq(game.round_index, 0, "same round number")
	check_eq(game.current_player, 0, "same opener")
	check(not game.pens[0].is_out and not game.pens[1].is_out)


func test_last_pen_out_wins() -> void:
	for first: int in [0, 1]:
		var rules := fast_rules()
		rules.no_knockout_turns = 0
		var game := _duel(rules)
		await start_aiming(game)
		game.submit_command(TurnCommand.attack(0, 0.0, 0.0))
		# Both leave in one shot (e.g. the attacker flies on after its hit), `first` a bit earlier.
		game.pens[first].place(game.arena.global_position + Vector3(3.4, 0, 1), 0.0)
		game.pens[1 - first].place(game.arena.global_position + Vector3(-3.0, 0, 1), 0.0)
		game.pens[first].linear_velocity = Vector3(10, 0, 0)
		game.pens[1 - first].linear_velocity = Vector3(-10, 0, 0)
		await wait_until(func() -> bool: return game.scores[0] + game.scores[1] > 0, ticks(8.0))
		check_eq(game.scores[1 - first], 1, "pen %d went first and loses" % first)
		check_eq(game.scores[first], 0)
		game.free()


func test_prop_off_the_table_changes_nothing() -> void:
	var def := _plain()
	var placement := ObstaclePlacement.new()
	placement.position = Vector2(3.0, 0.0)
	placement.pushable = true
	def.obstacles.append(placement)
	var game := _duel(null, def)
	await start_aiming(game)
	var prop: RigidBody3D = game.arena.find_children("*", "RigidBody3D", true, false)[0]
	prop.linear_velocity = Vector3(15, 0, 0)
	game.submit_command(TurnCommand.attack(0, 0.0, 0.0))
	check(await wait_until(func() -> bool: return game.turn_number == 2, ticks(10.0)), "play goes on")
	check(prop.global_position.y < -1.0, "the prop did fall")
	check_eq(game.scores, PackedInt32Array([0, 0]))
	game.restart_round()
	await wait_physics(5)
	check(prop.global_position.y > -0.1, "the prop is back next round")


# --- Commands ---------------------------------------------------------------------

func test_garbage_commands_never_reach_physics() -> void:
	var game := _duel()
	await start_aiming(game)
	var before := game.pens[0].global_transform
	check(not game.submit_command(null), "null")
	for bad: float in [NAN, INF, -INF]:
		check(not game.submit_command(TurnCommand.attack(0, bad, 0.5)), "yaw %s" % bad)
		check(not game.submit_command(TurnCommand.reposition(0, Vector3(bad, 0, 0))), "x %s" % bad)
		check(not game.submit_command(TurnCommand.reposition(0, Vector3(0, bad, 0))), "y %s" % bad)
		var raw := TurnCommand.new()
		raw.power01 = bad
		check(not game.submit_command(raw), "power %s" % bad)
		raw = TurnCommand.new()
		raw.spin = bad
		check(not game.submit_command(raw), "spin %s" % bad)
	check(not game.submit_command(TurnCommand.attack(0, 0.0, NAN)), "clamped NaN power")
	var unknown := TurnCommand.new()
	unknown.type = 7 as TurnCommand.Type
	check(not game.submit_command(unknown), "unknown type")
	for player: int in [-1, 1, 2, 99999]:
		check(not game.submit_command(TurnCommand.attack(player, 0.0, 0.5)), "player %d" % player)
	check_eq(game.phase, P.AIMING, "still the same turn")
	check(game.pens[0].global_transform.is_equal_approx(before), "nothing moved")
	var wild := TurnCommand.new()
	wild.yaw = 1.0e12
	wild.power01 = 400.0
	wild.spin = -900.0
	check(game.submit_command(wild), "finite but silly numbers are clamped, not refused")
	check(game.pens[0].linear_velocity.length() <= game.pens[0].def.max_launch_speed + 0.01, "speed")
	check(absf(game.pens[0].angular_velocity.y) <= game.pens[0].def.flick_spin + 0.01, "spin")


func test_reposition_limits() -> void:
	for round_table: bool in [false, true]:
		var def := _plain(Vector2(8.0, 8.0))
		if round_table:
			def.table_shape = ArenaDef.TableShape.ROUND
		var placement := ObstaclePlacement.new()
		placement.position = Vector2(1.5, 0.0)
		def.obstacles.append(placement)
		var game := _duel(null, def)
		await start_aiming(game)
		var margin := game.rules.reposition_edge_margin
		var rim := 4.0 - margin
		var no := func(spot: Vector3, why: String) -> void:
			check(game.validate_command(TurnCommand.reposition(0, spot)) != "", "refused: " + why)
		no.call(Vector3(0, 0, rim + 0.01), "just past the margin")
		no.call(Vector3(1.5, 0, 0), "inside the prop")
		# Fallback box is 0.8 wide; the pen lies along Z.
		no.call(Vector3(1.5 - 0.4 - game.pens[0].def.radius + 0.03, 0, 0), "touching the prop")
		no.call(game.pens[1].global_position, "on the opponent")
		no.call(game.pens[1].global_position + Vector3(game.rules.reposition_min_pen_gap, 0, 0), "too close to the opponent")
		no.call(Vector3(0, 0, 1000), "far away")
		check_eq(game.validate_command(TurnCommand.reposition(0, Vector3(1.5 - 0.4 - game.pens[0].def.radius - 0.03, 0, 0))), "", "right beside the prop")
		var corner := Vector3(rim, 0, rim) if not round_table else Vector3(rim, 0, 0)
		if round_table:
			no.call(Vector3(rim, 0, rim), "corner of a round table")
		game.pens[0].place(game.pens[0].global_position, 0.777)
		await wait_physics(2)
		check(game.submit_command(TurnCommand.reposition(0, corner)), "exactly on the margin")
		check_near(angle_difference(game.pens[0].get_yaw(), 0.777), 0.0, 0.0001, "facing kept")
		await wait_physics(120)
		check_eq(pen_problem(game.pens[0], game.arena), "", "stays put in the corner")
		# Cooldown: one attack each between two moves, over and over.
		for i in 3:
			check(game.submit_command(TurnCommand.attack(1, PI * 0.5, 0.0)), "player 1 attacks")
			await wait_phase(game, P.AIMING)
			check(not game.submit_command(TurnCommand.reposition(0, Vector3(-1, 0, 0))), "no second move in a row")
			game.submit_command(TurnCommand.attack(0, atan2(corner.x, corner.z), 0.0))
			await wait_phase(game, P.AIMING)
			game.submit_command(TurnCommand.attack(1, -PI * 0.5, 0.0))
			await wait_phase(game, P.AIMING)
			check(game.can_reposition(0), "allowed again after an attack")
			game.submit_command(TurnCommand.reposition(0, corner))
		game.free()


## Random commands of every kind, from anyone, at any time, on many tables at once.
func test_command_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var games: Array[MatchController] = []
	for i in 20:
		games.append(make_match(Catalog.arenas[i % Catalog.arenas.size()], [Catalog.pens[i % 6], Catalog.pens[(i * 5 + 2) % 6]], &"idle", i, i))
		games[i].start()
	var sent := 0
	var accepted := 0
	var last_totals := PackedInt32Array()
	last_totals.resize(games.size())
	for step in ticks(400.0):
		var playing := false
		for i in games.size():
			var game := games[i]
			_check_state(game, last_totals[i])
			last_totals[i] = game.scores[0] + game.scores[1]
			if game.phase == P.MATCH_END and sent >= 2000:
				continue
			playing = playing or game.phase != P.MATCH_END
			if rng.randf() < 0.05 or (game.phase == P.AIMING and rng.randf() < 0.3):
				sent += 1
				var cmd := _random_command(game, rng)
				var legal := game.validate_command(cmd) == ""
				if game.submit_command(cmd) != legal:
					fail("submit and validate disagree")
				accepted += 1 if legal else 0
		if not playing and sent >= 2000:
			break
		await get_tree().physics_frame
	print("   %d commands sent, %d legal" % [sent, accepted])
	check(sent >= 2000, "enough commands")
	for i in games.size():
		if games[i].phase != P.MATCH_END:
			fail("match %d never ended: turn %d, scores %s" % [i, games[i].turn_number, games[i].scores])


func _random_command(game: MatchController, rng: RandomNumberGenerator) -> TurnCommand:
	var player := game.current_player if rng.randf() < 0.7 else rng.randi_range(-1, 2)
	var roll := rng.randf()
	if roll < 0.45 and player in [0, 1]:
		return TurnCommand.attack(player, game.get_yaw_to_opponent(player) + rng.randf_range(-0.2, 0.2), rng.randf(), rng.randf_range(-1, 1))
	if roll < 0.6:
		return TurnCommand.attack(player, rng.randf_range(-100, 100), rng.randf_range(-3, 3), rng.randf_range(-3, 3))
	if roll < 0.7:
		return TurnCommand.attack(player, [NAN, INF, -INF][rng.randi() % 3], rng.randf())
	if roll < 0.73:
		return null
	var half := game.arena.def.table_size * 0.6
	return TurnCommand.reposition(player, game.arena.global_position + Vector3(rng.randf_range(-half.x, half.x), rng.randf_range(-5, 5), rng.randf_range(-half.y, half.y)))


func _check_state(game: MatchController, last_total: int) -> void:
	var total := game.scores[0] + game.scores[1]
	var target := game.rules.rounds_to_win
	if total < last_total or total > last_total + 1:
		fail("scores jumped from %d to %s" % [last_total, game.scores])
	if maxi(game.scores[0], game.scores[1]) > target or mini(game.scores[0], game.scores[1]) >= target:
		fail("impossible scores %s" % game.scores)
	if game.phase == P.MATCH_END and maxi(game.scores[0], game.scores[1]) != target:
		fail("ended at %s" % game.scores)
	if game.current_player not in [0, 1] or game.turn_number < 0 or game.round_index > total:
		fail("player %d turn %d round %d" % [game.current_player, game.turn_number, game.round_index])
	for pen in game.pens:
		if not pen.global_transform.is_finite():
			fail("NaN pen")
		elif game.phase == P.AIMING and pen.is_out:
			fail("aiming while a pen is out")


# --- Timers -----------------------------------------------------------------------

func test_timeouts_back_to_back_and_sudden_death() -> void:
	var rules := fast_rules()
	rules.turn_time = 0.1
	rules.timeout_shot_power = 0.0
	rules.sudden_death_turn = 4
	rules.rage_per_turn = 0.5
	rules.rage_max = 2.0
	# A huge table, so only the clock can move play along.
	var arena_def := _plain(Vector2(30, 30))
	arena_def.spawn_positions = [Vector2(0, 14), Vector2(0, -14)] as Array[Vector2]
	var game := _duel(rules, arena_def)
	var players: Array[int] = []
	game.command_executed.connect(func(cmd: TurnCommand) -> void: players.append(cmd.player_index))
	var starts: Array[int] = [0]
	var on_start := func() -> void: starts[0] += 1
	Events.sudden_death_started.connect(on_start)
	game.start()
	check(await wait_until(func() -> bool: return players.size() >= 8, ticks(60.0)), "eight automatic shots")
	Events.sudden_death_started.disconnect(on_start)
	for i in players.size():
		check_eq(players[i], i % 2, "players alternate")
	check_eq(starts[0], 1, "sudden death announced once")
	check_near(game.rage_multiplier(), 2.0, 0.001, "rage stops at its cap")
	check_near(rules.rage_for_turn(3), 1.0)
	check_near(rules.rage_for_turn(4), 1.5)
	check_near(rules.rage_for_turn(1000000), 2.0)


func test_no_timer_waits_forever() -> void:
	var rules := fast_rules()
	rules.turn_time = 0.0
	var game := _duel(rules)
	await start_aiming(game)
	await wait_physics(ticks(90.0))
	check_eq(game.turn_number, 1)
	check_eq(game.phase, P.AIMING)


func test_endless_shot_is_cut_short() -> void:
	var rules := fast_rules()
	rules.max_resolve_time = 2.0
	var game := _duel(rules)
	var cut: Array[int] = [0]
	game.resolve_timed_out.connect(func() -> void: cut[0] += 1)
	await start_aiming(game)
	game.submit_command(TurnCommand.attack(0, 0.0, 0.0))
	# Something keeps a pen turning for ever.
	for i in ticks(12.0):
		if game.turn_number > 1:
			break
		game.pens[1].angular_velocity = Vector3.UP * 5.0
		await get_tree().physics_frame
	check_eq(cut[0], 1, "cut once")
	check_eq(game.turn_number, 2, "the next turn starts")


func test_same_seed_same_match() -> void:
	var results: Array[String] = []
	for run in 2:
		var parts := PackedStringArray()
		for i in 6:
			var game := make_match(Catalog.arenas[i % Catalog.arenas.size()], [Catalog.pens[i % 6], Catalog.pens[(i + 1) % 6]], MatchConfig.CONTROLLER_BOT, 100 + i)
			var turns: Array[int] = [0]
			game.command_executed.connect(func(_c: TurnCommand) -> void: turns[0] += 1)
			# Start at a frame boundary, as the simulator does.
			await get_tree().process_frame
			game.start()
			if not await wait_phase(game, P.MATCH_END, 400.0):
				fail("match %d does not end" % i)
			parts.append("%s in %d turns" % [game.scores, turns[0]])
			await get_tree().process_frame
			game.free()
		results.append(", ".join(parts))
	print("   " + results[0])
	check_eq(results[1], results[0], "second run")
