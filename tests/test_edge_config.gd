extends EdgeCase
## Designer and live-ops mistakes: extreme tuning values, broken overrides, missing data.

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


func test_overrides_survive_nonsense() -> void:
	var saved: Array[Resource] = [Config.rules, Config.physics, Config.feel]
	Config.rules = Config.rules.duplicate()
	Config.physics = Config.physics.duplicate()
	Config.feel = Config.feel.duplicate()
	var turn_time := Config.rules.turn_time
	Config.apply_overrides({})
	Config.apply_overrides({"nope": {"x": 1}, "rules": 5, "physics": null, "feel": [1, 2]})
	Config.apply_overrides({"rules": {"no_such_field": 1, "turn_time": {"a": 1}, "intro_time": null}})
	check_eq(typeof(Config.rules.turn_time), TYPE_FLOAT)
	check_near(Config.rules.turn_time, turn_time, 0.001, "wrong type is ignored")
	# JSON has no whole numbers: 3 arrives as 3.0.
	Config.apply_overrides(JSON.parse_string('{"rules": {"rounds_to_win": 3, "turn_time": 15}, "physics": {"gravity": 20}}'))
	check_eq(Config.rules.rounds_to_win, 3)
	check_near(Config.rules.turn_time, 15.0)
	check_near(Config.physics.gravity, 20.0)
	Config.rules = saved[0]
	Config.physics = saved[1]
	Config.feel = saved[2]
	Events.tuning_changed.emit()


func test_overrides_file_missing_or_broken() -> void:
	Config.apply_overrides_file("user://edge_does_not_exist.json")
	var path := "user://edge_broken.json"
	for text: String in ["", "[1, 2]", "42", "null"]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var before := Config.rules.turn_time
		Config.apply_overrides_file(path)
		check_near(Config.rules.turn_time, before)
	DirAccess.remove_absolute(path)


func test_empty_catalog_still_plays() -> void:
	check(Catalog._load_dir("res://data/no_such_folder").is_empty(), "missing folder")
	var pens := Catalog.pens
	var arenas := Catalog.arenas
	var bots := Catalog.bots
	Catalog.pens = []
	Catalog.arenas = []
	Catalog.bots = []
	check(Catalog.get_pen(&"classic") == null)
	var game := make_match(null, [], MatchConfig.CONTROLLER_BOT, 2)
	game.start()
	check(await wait_phase(game, MatchController.Phase.MATCH_END, 400.0), "a match with built-in defaults")
	Catalog.pens = pens
	Catalog.arenas = arenas
	Catalog.bots = bots
