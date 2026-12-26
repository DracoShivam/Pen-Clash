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
