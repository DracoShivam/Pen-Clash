extends UiScreen
## Volume, shake, haptics, player name, reset and credits. Values live in SaveGame settings.

const HOW_TO_PLAY := "res://game/ui/screens/how_to_play.tscn"
const MAX_NAME_LENGTH := 12
## Most shake a player may choose (1 = as designed, 0 = off).
const MAX_SHAKE := 1.5

## Credits and licence notes shown at the bottom of the screen.
@export_multiline var credits: String = """Made with Godot Engine (MIT licence, godotengine.org/license).
Fonts: Bangers by Vernon Adams and Kanit by Cadson Demak, both under the SIL Open Font License 1.1.
All models, sounds and art made for Pen Fight."""

var _reset_button: PunkButton
var _reset_armed: bool = false


func _build() -> void:
	set_title("SETTINGS")
	var column := add_scroll_column(24)
	column.add_child(_make_sliders())
	column.add_child(_make_player_block())
	column.add_child(PunkButton.create("HOW TO PLAY", &"", App.goto.bind(HOW_TO_PLAY), 46))
	column.add_child(PunkButton.create("REPLAY TUTORIAL", &"", _on_replay_tutorial_pressed, 40))
	_reset_button = PunkButton.create("RESET SAVE", &"DangerButton", _on_reset_pressed, 40)
	column.add_child(_reset_button)
	column.add_child(_make_credits())


func _make_sliders() -> Control:
	var card := UiKit.card(Style.PURPLE_DEEP, 28)
	var column := VBoxContainer.new()
	card.add_child(column)
	_add_slider(column, "SOUND FX", "sfx_volume", 1.0, func(value: float) -> void: _set_bus(&"SFX", value))
	_add_slider(column, "MUSIC", "music_volume", 1.0, func(value: float) -> void: _set_bus(&"Music", value))
	_add_slider(column, "SCREEN SHAKE", "shake", MAX_SHAKE, Callable())
	var haptics := CheckButton.new()
	haptics.text = "VIBRATION"
	haptics.button_pressed = bool(SaveGame.get_setting("haptics", true))
	haptics.toggled.connect(func(on: bool) -> void:
		Events.ui_sound.emit(&"click")
		SaveGame.set_setting("haptics", on))
	haptics.custom_minimum_size.y = UiKit.MIN_TOUCH
	column.add_child(haptics)
	return card


func _add_slider(column: VBoxContainer, caption: String, key: String, maximum: float, on_changed: Callable) -> void:
	column.add_child(UiKit.label(caption, &"HeaderLabel", 38))
	var slider := HSlider.new()
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = float(SaveGame.get_setting(key, SaveGame.DEFAULT_SETTINGS[key]))
	slider.custom_minimum_size.y = UiKit.MIN_TOUCH
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(value: float) -> void:
		SaveGame.set_setting(key, value)
		Events.ui_sound.emit(&"tick")
		if on_changed.is_valid():
			on_changed.call(value))
	column.add_child(slider)


func _make_player_block() -> Control:
	var card := UiKit.card(Style.PURPLE_DEEP, 28)
	var column := VBoxContainer.new()
	card.add_child(column)
	column.add_child(UiKit.label("YOUR NAME", &"HeaderLabel", 38))
	var edit := LineEdit.new()
	edit.text = str(SaveGame.get_setting("player_name", SaveGame.DEFAULT_SETTINGS["player_name"]))
	edit.max_length = MAX_NAME_LENGTH
	edit.text_changed.connect(func(text: String) -> void:
		var clean := text.strip_edges().to_upper()
		SaveGame.set_setting("player_name", clean if clean != "" else SaveGame.DEFAULT_SETTINGS["player_name"]))
	column.add_child(edit)
	var stats := "%d MATCHES    %d WINS" % [SaveGame.get_stat(&"matches"), SaveGame.get_stat(&"wins")]
	var sticker := Sticker.create(stats, Style.PAPER, -2.0, 30)
	sticker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(sticker)
	return card


func _make_credits() -> Control:
	var card := UiKit.card(Style.PAPER, 28)
	var column := VBoxContainer.new()
	card.add_child(column)
	column.add_child(UiKit.label("CREDITS", &"HeaderLabel", 38, Style.YELLOW))
	column.add_child(UiKit.paragraph(credits, 20, Style.INK))
	return card


func _set_bus(bus: StringName, value: float) -> void:
	if Audio.has_method(&"set_bus_volume"):
		Audio.call(&"set_bus_volume", bus, value)


func _on_replay_tutorial_pressed() -> void:
	CoachMarks.forget(SaveGame)
	App.toast("SEE YOU IN YOUR NEXT BOT MATCH!")


## Needs two taps so nobody wipes their save by accident.
func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_button.text = "SURE? TAP AGAIN TO WIPE"
		UiKit.shake(_reset_button)
		return
	SaveGame.reset()
	_set_bus(&"SFX", float(SaveGame.get_setting("sfx_volume", 1.0)))
	_set_bus(&"Music", float(SaveGame.get_setting("music_volume", 1.0)))
	App.toast("FRESH START!")
	App.goto("res://game/ui/screens/settings.tscn")
