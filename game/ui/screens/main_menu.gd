extends UiScreen
## Title screen: logo, the equipped pen in 3D and the mode buttons.

const PREVIEW_MIN_HEIGHT := 300.0
## Where the hero pen flies in from, when, and how fast (pixels, seconds).
const ENTRY_OFFSET := Vector2(-760.0, 470.0)
const ENTRY_DELAY := 0.12
const ENTRY_TIME := 0.25


func _build() -> void:
	body.add_child(Logo.new())
	body.add_child(_make_showcase())
	body.add_child(_make_buttons())
	var notice: String = SaveGame.take_notice()
	if notice != "":
		App.toast(notice)


## Nothing behind the main menu: back leaves the game (as Android expects).
## In a browser quitting would only freeze the page, so back does nothing there.
func on_back() -> void:
	SaveGame.save()
	if not OS.has_feature("web"):
		get_tree().quit()


func _make_header_button() -> PunkButton:
	return PunkButton.create_icon(&"help", &"GhostButton", App.goto.bind("res://game/ui/screens/how_to_play.tscn"))


func _make_showcase() -> Control:
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size.y = PREVIEW_MIN_HEIGHT
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var burst := InkBurst.new()
	burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(burst)
	var pen := SaveGame.get_selected_pen()
	var preview := PenPreview.new()
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Let the pen poke out of its stage, into the logo and buttons.
	preview.offset_top = -50.0
	preview.offset_bottom = 40.0
	preview.fill = 0.95
	stage.add_child(preview)
	stage.resized.connect(_launch_in.bind(preview), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	preview.show_pen(pen, SaveGame.get_skin_for(pen))
	var tag := Sticker.create(pen.display_name, Style.PAPER, -5.0, 38)
	tag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stage.add_child(tag)
	return stage


## The hero shot: the pen shoots in from the lower left and overshoots.
func _launch_in(preview: Control) -> void:
	var home := preview.position
	preview.position = home + ENTRY_OFFSET
	var tween := preview.create_tween()
	tween.tween_interval(ENTRY_DELAY)
	tween.tween_property(preview, "position", home, ENTRY_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _make_buttons() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 20)
	var versus := PunkButton.create("VS BOT", &"EnergyButton", _start.bind(App.MODE_BOT), 84)
	versus.custom_minimum_size.y = 126
	versus.tilt_deg = -1.5
	column.add_child(versus)
	var modes := HBoxContainer.new()
	modes.add_child(_mode_button("PASS & PLAY", &"PaperButton", _start.bind(App.MODE_HOTSEAT), 0.06, -1.5))
	# Browsers cannot host a game or use UDP, so the web build has no LAN mode.
	if not OS.has_feature("web"):
		modes.add_child(_mode_button("LAN BATTLE", &"GhostButton", App.goto.bind(App.LOBBY_SCENE), 0.1, -1.0))
	column.add_child(modes)
	var extras := HBoxContainer.new()
	extras.add_child(_small_button("LOCKER", "locker", 0.14, -1.0))
	extras.add_child(_small_button("SHOP", "shop", 0.18, -0.5))
	extras.add_child(_small_button("SETTINGS", "settings", 0.22, -1.5))
	column.add_child(extras)
	return column


func _mode_button(caption: String, variation: StringName, action: Callable, delay: float, tilt: float) -> PunkButton:
	var button := PunkButton.create(caption, variation, action, 46)
	button.custom_minimum_size.y = 92
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pop_delay = delay
	button.tilt_deg = tilt
	return button


func _small_button(caption: String, screen: String, delay: float, tilt: float) -> PunkButton:
	var button := _mode_button(caption, &"GhostButton", App.goto.bind("res://game/ui/screens/%s.tscn" % screen), delay, tilt)
	button.add_theme_font_size_override(&"font_size", 36)
	button.custom_minimum_size.y = UiKit.MIN_TOUCH
	return button


func _start(mode: StringName) -> void:
	App.draft_mode = mode
	App.draft_pens.clear()
	App.goto("res://game/ui/screens/pen_select.tscn")
