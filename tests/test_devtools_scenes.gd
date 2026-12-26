extends TestCase
## The tuning panel and sandbox run without a window and do what they promise.


func test_panel_edits_reach_the_live_resource_and_reset_restores() -> void:
	var panel: Node = (load("res://game/devtools/tuning_panel.tscn") as PackedScene).instantiate()
	add_child(panel)
	panel.call("open", "physics")
	var rows := panel.find_children("*", "TuningRow", true, false)
	check_eq(rows.size(), TuningSpec.fields_of(Config.physics).size(), "one row per field")
	var before := Config.physics.knockback_bonus
	for row: TuningRow in rows:
		if row.field.name == &"knockback_bonus":
			(row.get_child(-1) as SpinBox).value = before + 0.5
	check_near(Config.physics.knockback_bonus, before + 0.5, 0.001, "edited")
	TuningTarget.collect(null)[0].reset()
	check_near(Config.physics.knockback_bonus, before, 0.001, "reset")
	panel.free()


func test_sandbox_fires_measures_and_repeats() -> void:
	var sandbox: Node = (load("res://game/devtools/sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await wait_physics(5)
	var readout: Label = sandbox.get_node("%Readout")
	sandbox.call("fire")
	check(await wait_until(func() -> bool: return readout.text.begins_with("SPEED"), 1500), "readout after a shot: " + readout.text)
	sandbox.call("repeat_last_shot")
	await wait_physics(3)
	check(await wait_until(func() -> bool: return readout.text.begins_with("SPEED"), 1500), "readout after a repeat")
	sandbox.free()


func test_sandbox_reports_a_hit() -> void:
	var sandbox: Node = (load("res://game/devtools/sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await wait_physics(5)
	# Side by side in front of the spawn, clear of any prop in the middle.
	var pens: Array = sandbox.get("_pens")
	(pens[0] as PenBody).place(Vector3(-1.5, 0.0, 3.2), 0.0)
	(pens[1] as PenBody).place(Vector3(0.5, 0.0, 3.2), 0.0)
	sandbox.call("aim_at_opponent")
	sandbox.call("fire")
	var readout: Label = sandbox.get_node("%Readout")
	await wait_until(func() -> bool: return readout.text.begins_with("SPEED"), 1500)
	check(readout.text.contains("HIT") and not readout.text.contains("KNOCKBACK 0.0"), readout.text)
	sandbox.free()


func test_flick_keeps_facing_and_reports_spin() -> void:
	var sandbox: Node = (load("res://game/devtools/sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await wait_physics(5)
	var shooter: PenBody = sandbox.get("_pens")[0]
	sandbox.call("apply_preset", 90.0, 0.0)
	var facing := shooter.get_yaw()
	sandbox.call("fire")
	check_near(angle_difference(shooter.get_yaw(), facing), 0.0, 0.01, "a sweep does not turn the pen to its aim")
	sandbox.call("reset_positions")
	sandbox.call("apply_preset", 90.0, 1.0)
	sandbox.call("fire")
	var readout: Label = sandbox.get_node("%Readout")
	await wait_until(func() -> bool: return readout.text.begins_with("SPEED"), 1500)
	check(readout.text.contains("FLICK POINT +1.00") and not readout.text.contains("ROTATIONS 0.0"), readout.text)
	sandbox.free()


func test_closing_a_match_clears_it_so_the_panel_still_opens() -> void:
	var game := MatchController.new()
	add_child(game)
	DevTools.track_match(game)
	check_eq(DevTools.running_match, game, "tracked")
	game.free()
	check(DevTools.running_match == null, "forgotten once closed")
	check(TuningTarget.collect(DevTools.running_match).size() >= Catalog.pens.size(), "tabs are built")


func test_an_old_match_closing_does_not_clear_the_new_one() -> void:
	var old_game := MatchController.new()
	var new_game := MatchController.new()
	add_child(old_game)
	add_child(new_game)
	DevTools.track_match(old_game)
	DevTools.track_match(new_game)
	old_game.free()
	check_eq(DevTools.running_match, new_game, "new match kept")
	new_game.free()


func test_feel_finds_the_sandbox_pens_and_no_turn_starts() -> void:
	var sandbox: Node = (load("res://game/devtools/sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await wait_physics(5)
	var pens: Array = sandbox.get("_pens")
	check(pens.size() == 2 and Feel.call("_get_pen", 0) == pens[0], "Feel can attach trails to the bench pens")
	sandbox.call("_rebuild")
	pens = sandbox.get("_pens")
	check(Feel.call("_get_pen", 1) == pens[1], "still true after changing a pen")
	await wait_physics(400)
	var game: MatchController = sandbox.get("_match")
	check_eq(game.phase, MatchController.Phase.IDLE, "no turns run")
	sandbox.free()
	check(Feel.call("_get_pen", 0) == null, "Feel lets go when the sandbox closes")
