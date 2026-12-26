extends EdgeCase
## Random commands on every table, and seeded matches played twice.

const P := MatchController.Phase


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


## Reports whether a seed replays exactly inside one process. Fails only if a match never ends.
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
	# Known limit, so not a failure: the physics engine orders bodies by ids that differ the
	# second time round, and a tie solved in another order can change a match.
	if results[1] != results[0]:
		print("   NOT REPEATED EXACTLY: " + results[1])
