extends EdgeCase
## Designer and live-ops mistakes: broken overrides, missing data.
## Extreme tuning values are tried in tests/slow/.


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
