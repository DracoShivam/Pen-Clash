extends TestCase
## Every menu screen must build headless without errors.

const SCREENS_DIR := "res://game/ui/screens"


func test_every_screen_builds() -> void:
	var count := 0
	for file_name in DirAccess.get_files_at(SCREENS_DIR):
		if not file_name.ends_with(".tscn"):
			continue
		var scene := load(SCREENS_DIR.path_join(file_name)) as PackedScene
		check(scene != null, "%s loads" % file_name)
		if scene == null:
			continue
		var screen := scene.instantiate() as UiScreen
		check(screen != null, "%s has a UiScreen root with a working script" % file_name)
		if screen == null:
			continue
		add_child(screen)
		await get_tree().process_frame
		check(screen.body != null and screen.body.get_child_count() > 0, "%s has content" % file_name)
		screen.queue_free()
		await get_tree().process_frame
		count += 1
	check(count >= 7, "expected at least 7 screens, found %d" % count)


func test_stat_bars_use_real_pen_fields() -> void:
	var pen := PenDef.new()
	for caption: String in PenStats.STATS:
		check(PenStats.STATS[caption] in pen, "PenDef has the field behind %s" % caption)


func test_theme_covers_shared_types() -> void:
	var theme := UiKit.theme()
	check(theme != null, "theme.tres exists")
	if theme == null:
		return
	for type: String in ["Button", "AccentButton", "DangerButton", "GhostButton", "EnergyButton", "BuyButton"]:
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			check(theme.has_stylebox(state, type), "%s/%s" % [type, state])
	for icon_owner: Array in [["checked", "CheckButton"], ["grabber", "HSlider"], ["checked", "CheckBox"]]:
		var icon := theme.get_icon(icon_owner[0], icon_owner[1])
		check(icon != null and icon.get_width() > 0, "%s icon" % icon_owner[1])


## theme.tres bakes colours in. If this fails, re-run game/ui/theme_builder.gd.
func test_theme_matches_style() -> void:
	var theme := UiKit.theme()
	var fills := {"Button": Style.PURPLE, "EnergyButton": Style.YELLOW, "GhostButton": Style.PURPLE_DEEP, "BuyButton": Style.ORANGE}
	for type: String in fills:
		var box := theme.get_stylebox("normal", type) as StyleBoxFlat
		check(box.bg_color.is_equal_approx(fills[type]), "%s fill is out of date" % type)
		check(box.border_color.is_equal_approx(Style.INK), "%s outline is out of date" % type)
