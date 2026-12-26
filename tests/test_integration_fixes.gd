extends TestCase
## Regression tests for bugs found when the finished modules were first run together.

const TEMP_PATH := "user://test_integration_save.json"
const MATCH_SCENE := "res://game/match_view/match.tscn"


func test_wrong_typed_save_values_fall_back_to_defaults() -> void:
	var save := _new_save('{"coins": {"a": 1}, "gems": null, "owned": "x", "selected_pen": 7, "settings": {"shake": null, "custom": 3}, "stats": {"wins": []}, "skins": 4}')
	check_eq(save.get_coins(), 300, "coins")
	check_eq(save.get_gems(), 0, "gems")
	check_eq(save.selected_pen_id, &"", "selected pen")
	check_near(float(save.get_setting("shake", 0.0)), 1.0, 0.001, "shake")
	check_eq(int(save.get_setting("custom", 0)), 3, "unknown settings are kept")
	check_eq(save.get_stat(&"wins"), 0, "wins")
	check(not save.owns(&"nothing"), "owned list still works")
	_drop_save(save)


func test_damaged_save_is_kept_aside() -> void:
	var save := _new_save("{ not json")
	check_eq(save.get_coins(), 300, "fresh profile")
	check(FileAccess.file_exists(TEMP_PATH + save.DAMAGED_SUFFIX), "damaged file kept")
	_drop_save(save)


func test_server_state_replaces_wallet_and_items() -> void:
	var save := _new_save('{"coins": 5, "owned": ["old"]}')
	save.apply_server_state(120, 7, ["lancer", &"extra"])
	check_eq(save.get_coins(), 120, "coins")
	check_eq(save.get_gems(), 7, "gems")
	check(save.owns(&"lancer") and save.owns(&"extra") and not save.owns(&"old"), "items replaced")
	_drop_save(save)


func test_match_ends_when_rounds_to_win_is_lowered_mid_match() -> void:
	var controller := MatchController.new()
	var config := MatchConfig.new()
	config.arena = Catalog.default_arena()
	config.pens = [Catalog.default_pen(), Catalog.default_pen()]
	config.rules = Config.rules.duplicate(true)
	add_child(controller)
	controller.setup(config)
	controller.scores = PackedInt32Array([0, 2])
	controller.rules.rounds_to_win = 1
	controller._after_round()
	check_eq(controller.phase, MatchController.Phase.MATCH_END, "match is over")
	controller.queue_free()


func test_pausing_lets_go_of_the_bow() -> void:
	var view := (load(MATCH_SCENE) as PackedScene).instantiate() as MatchView
	add_child(view)
	var input: TurnInput = view.get_node("TurnInput")
	check(await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 600), "human turn")
	input._pull_finger = 0
	input._set_pull(0.8)
	get_tree().paused = true
	check(not input.is_pulling() and input.power01 == 0.0, "pull released by the pause")
	get_tree().paused = false
	check_eq(input.mode, TurnInput.Mode.AIM, "still this player's turn")
	view.queue_free()
	await wait_physics(2)


func test_backend_matches_do_not_pay_locally() -> void:
	var view := (load(MATCH_SCENE) as PackedScene).instantiate() as MatchView
	add_child(view)
	var before: int = SaveGame.get_coins()
	view.config.mode = &"lan_client"
	Net.join_auth = {"player_id": "p"}
	check_eq(view._pay_coins(0, PackedInt32Array([2, 0])), -1, "no coin line")
	check_eq(SaveGame.get_coins(), before, "wallet untouched")
	Net.join_auth = {}
	view.queue_free()
	await wait_physics(2)


## A reposition confirmed by a real tap used to snap straight back to the old spot.
func test_placing_a_pen_reaches_the_physics_engine_at_once() -> void:
	var arena := Arena.build(Catalog.default_arena())
	add_child(arena)
	var pen := PenBody.new()
	pen.setup(Catalog.default_pen(), 0, null, Config.physics, arena)
	add_child(pen)
	await wait_physics(3)
	pen.place(Vector3(1.0, 0.0, 2.0), 0.5)
	var known: Transform3D = PhysicsServer3D.body_get_state(pen.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
	check_near(known.origin.x, 1.0, 0.001, "x known to physics")
	check_near(known.origin.z, 2.0, 0.001, "z known to physics")
	pen.queue_free()
	arena.queue_free()


## The MENU button used to hang below the screen when the winner's name took two lines.
func test_tall_overlays_shrink_to_fit_the_screen() -> void:
	var overlay := OverlayPanel.new()
	add_child(overlay)
	overlay.open()
	for i in 14:
		overlay.add_button("BUTTON", Style.YELLOW, func() -> void: pass)
	for i in 3:
		await get_tree().process_frame
	var bounds: Rect2 = overlay._column.get_global_transform() * Rect2(Vector2.ZERO, overlay._column.size)
	check(overlay.size.y > 0.0 and bounds.end.y <= overlay.size.y and bounds.position.y >= 0.0, "%s in %s" % [bounds, overlay.size])
	overlay.queue_free()


func _new_save(text: String) -> Node:
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var save: Node = load("res://game/meta/save_game.gd").new()
	save.path_override = TEMP_PATH
	add_child(save)
	return save


func _drop_save(save: Node) -> void:
	save._dirty = false
	save.queue_free()
	for path: String in [TEMP_PATH, TEMP_PATH + save.DAMAGED_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Both configs are null here: that must not count as "our online match" and open the lobby.
func test_offline_match_without_config_does_not_open_the_lobby() -> void:
	var scene := get_tree().current_scene
	var game := MatchController.new()
	add_child(game)
	Events.match_started.emit(game)
	game.free()
	for i in 3:
		await get_tree().process_frame
	check_eq(get_tree().current_scene, scene, "still on the same screen")
