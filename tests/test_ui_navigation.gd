extends TestCase
## App navigation and touch sizes.

const BROKEN_SCENE := "user://test_broken_scene.tscn"


func _exit_tree() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BROKEN_SCENE))


func test_scene_that_fails_to_load_does_not_lock_navigation() -> void:
	var file := FileAccess.open(BROKEN_SCENE, FileAccess.WRITE)
	file.store_string("not a scene")
	file.close()
	check(ResourceLoader.exists(BROKEN_SCENE), "the file is there, only its content is bad")
	App.goto(BROKEN_SCENE)
	await get_tree().process_frame
	check(not App._changing, "navigation is free again")


func test_buttons_are_thumb_sized() -> void:
	for path: String in ["main_menu", "shop", "settings", "arena_select", "pen_select", "locker"]:
		var screen := (load("res://game/ui/screens/%s.tscn" % path) as PackedScene).instantiate() as UiScreen
		add_child(screen)
		await get_tree().process_frame
		await get_tree().process_frame
		for node in screen.find_children("*", "BaseButton", true, false) + screen.find_children("*", "Slider", true, false):
			var control := node as Control
			if control.is_visible_in_tree() and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
				check(control.size.y >= UiKit.MIN_TOUCH, "%s: %s '%s' is only %d px high" % [path, control.get_class(), control.get("text"), control.size.y])
		screen.queue_free()
		await get_tree().process_frame


func test_shop_hides_coins_when_nothing_can_be_sold() -> void:
	Store._allow_test_purchases = false
	var screen := (load("res://game/ui/screens/shop.tscn") as PackedScene).instantiate() as UiScreen
	add_child(screen)
	screen._open_tab(screen.COINS_TAB)
	check_eq(screen._tab, 0, "falls back to the first tab")
	check_eq(screen._tab_row.get_child_count(), screen.TABS.size() - 1, "one tab fewer")
	screen.queue_free()
	Store._allow_test_purchases = OS.is_debug_build()
