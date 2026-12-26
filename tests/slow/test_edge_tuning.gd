extends EdgeCase
## Every numeric designer field at its lowest and highest value, one at a time, in a bot match.

## A tuned match may crawl, but must keep moving: this many turns without a result is fine.
const ENOUGH_TURNS := 16
const MATCHES_AT_ONCE := 60


func test_every_tuning_field_at_its_limits() -> void:
	var cases: Array[Dictionary] = []
	for template: Resource in [Config.physics, Config.rules, Catalog.default_pen()]:
		for prop: Dictionary in template.get_property_list():
			if not int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE or prop.hint != PROPERTY_HINT_RANGE:
				continue
			var limits := String(prop.hint_string).split(",")
			for limit in 2:
				var tuned := template.duplicate() as Resource
				tuned.set(prop.name, limits[limit].to_float())
				cases.append({"res": tuned, "label": "%s=%s" % [prop.name, limits[limit]]})
	check(cases.size() > 100, "found the fields")
	var unfinished := PackedStringArray()
	for from in range(0, cases.size(), MATCHES_AT_ONCE):
		await _play_batch(cases.slice(from, from + MATCHES_AT_ONCE), unfinished)
	print("   %d extremes; still playing at turn %d: %s" % [cases.size(), ENOUGH_TURNS, ", ".join(unfinished)])


func _play_batch(cases: Array[Dictionary], unfinished: PackedStringArray) -> void:
	var games: Array[MatchController] = []
	for i in cases.size():
		var res: Resource = cases[i].res
		var rules := res as MatchRules if res is MatchRules else fast_rules()
		rules.rounds_to_win = rules.rounds_to_win if String(cases[i].label).begins_with("rounds") else 1
		var pen := res as PenDef if res is PenDef else Catalog.pens[i % 6]
		games.append(make_match(Catalog.arenas[i % Catalog.arenas.size()], [pen, Catalog.pens[(i + 3) % 6]], MatchConfig.CONTROLLER_BOT, i + 1, i, rules, res as PhysicsTuning))
		games[i].set_meta(&"turns", 0)
		games[i].command_executed.connect(func(_c: TurnCommand) -> void: games[i].set_meta(&"turns", int(games[i].get_meta(&"turns")) + 1))
		games[i].start()
	var is_done := func(g: MatchController) -> bool:
		return g.phase == MatchController.Phase.MATCH_END or int(g.get_meta(&"turns")) >= ENOUGH_TURNS
	for step in ticks(200.0):
		var playing := false
		for i in games.size():
			if games[i].process_mode == Node.PROCESS_MODE_DISABLED:
				continue
			playing = true
			for pen in games[i].pens:
				if not pen.global_transform.is_finite():
					fail("%s: NaN" % cases[i].label)
			if is_done.call(games[i]):
				games[i].process_mode = Node.PROCESS_MODE_DISABLED
		if not playing:
			break
		await get_tree().physics_frame
	for i in games.size():
		if not is_done.call(games[i]):
			fail("%s: stuck on turn %d in phase %d" % [cases[i].label, games[i].turn_number, games[i].phase])
		elif games[i].phase != MatchController.Phase.MATCH_END:
			unfinished.append(cases[i].label)
		games[i].free()


## Settle speeds are read from the live rules by every pen, so they are tried one by one.
func test_settle_speed_limits() -> void:
	var live := Config.rules
	for values: Vector2 in [Vector2(0.01, 0.01), Vector2(1.0, 2.0)]:
		Config.rules = live.duplicate()
		Config.rules.settle_linear_speed = values.x
		Config.rules.settle_angular_speed = values.y
		var game := make_match(Catalog.default_arena(), [Catalog.pens[0], Catalog.pens[5]], MatchConfig.CONTROLLER_BOT, 4)
		var cuts: Array[int] = [0]
		game.resolve_timed_out.connect(func() -> void: cuts[0] += 1)
		game.start()
		check(await wait_phase(game, MatchController.Phase.MATCH_END, 400.0), "match ends with settle speeds %s" % values)
		check_eq(cuts[0], 0, "no shot runs into the time limit with settle speeds %s" % values)
		game.free()
	Config.rules = live
