extends CanvasLayer
## The live tuning drawer. Tabs and rows are generated from the resources themselves
## (TuningSpec), so new @export values appear here without touching this file.
## Opened through DevTools.toggle_panel().

const TITLE_SIZE := 34
const SLIDE_TIME := 0.18
const READOUT_INTERVAL := 0.25
const SECTION_HEIGHT := 50.0

var _targets: Array[TuningTarget] = []
var _current: TuningTarget
## Folded sections, remembered while switching tabs. Rarely tuned ones start folded.
var _collapsed: Dictionary = {"Identity": true, "Presentation": true, "Store": true}
var _readout_left: float = 0.0

@onready var _drawer: PanelContainer = %Drawer
@onready var _tabs: HBoxContainer = %Tabs
@onready var _fields: VBoxContainer = %Fields
@onready var _status: Label = %Status
@onready var _readout: Label = %Readout
@onready var _speed: HSlider = %Speed


func _ready() -> void:
	_drawer.theme = DevtoolsTheme.get_theme()
	Style.shout(%Title, TITLE_SIZE, Style.YELLOW, DevtoolsTheme.display_font())
	DevtoolsTheme.tint(%Save, Style.GREEN)
	DevtoolsTheme.tint(%Reset, Style.ORANGE)
	DevtoolsTheme.tint(%Close, Style.PAPER)
	(%Close as Button).pressed.connect(DevTools.toggle_panel)
	(%Save as Button).pressed.connect(_on_save)
	(%Reset as Button).pressed.connect(_on_reset)
	(%Diff as Button).pressed.connect(_on_diff)
	(%Copy as Button).pressed.connect(_on_copy)
	(%Restart as Button).pressed.connect(func() -> void: _say(DevTools.restart_round()))
	(%Coins as Button).pressed.connect(func() -> void: _say(DevTools.give_coins()))
	_speed.value = DevTools.time_scale
	_speed.value_changed.connect(_on_speed_changed)
	_on_speed_changed(_speed.value)
	_bind_feel_toggle(%Hitstop, &"hitstop_enabled")
	_bind_feel_toggle(%Shake, &"shake_enabled")


## Rebuilds the tabs and slides the drawer in. tab_name (optional) picks a tab by title.
func open(tab_name: String = "") -> void:
	_rebuild_tabs(tab_name)
	show()
	var hidden := _drawer.get_viewport_rect().size.y
	var slide := create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	slide.tween_method(_set_slide, hidden, 0.0, SLIDE_TIME)


## Pushes the whole drawer down by some pixels (0 = resting place).
func _set_slide(pixels: float) -> void:
	_drawer.offset_top = pixels
	_drawer.offset_bottom = pixels


func _process(delta: float) -> void:
	if not visible:
		return
	_readout_left -= delta / maxf(Engine.time_scale, 0.01)
	if _readout_left > 0.0:
		return
	_readout_left = READOUT_INTERVAL
	_readout.text = "%d FPS   physics %.1f ms" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]


func _rebuild_tabs(tab_name: String) -> void:
	var wanted := tab_name if tab_name != "" or _current == null else _current.title
	_targets = TuningTarget.collect(DevTools.running_match)
	for child in _tabs.get_children():
		child.queue_free()
	var group := ButtonGroup.new()
	var selected := 0
	for i in _targets.size():
		var tab := Button.new()
		tab.text = _targets[i].title.to_upper()
		tab.toggle_mode = true
		tab.button_group = group
		tab.pressed.connect(_show_target.bind(_targets[i]))
		_tabs.add_child(tab)
		if _targets[i].title.to_lower() == wanted.to_lower():
			selected = i
	group.get_buttons()[selected].set_pressed_no_signal(true)
	_show_target(_targets[selected])


func _show_target(target: TuningTarget) -> void:
	_current = target
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	var saved := target.load_saved()
	var sections: Dictionary = {}
	for field in TuningSpec.fields_of(target.live):
		if not sections.has(field.group):
			sections[field.group] = _add_section(field.group)
		var row := TuningRow.new()
		(sections[field.group] as VBoxContainer).add_child(row)
		row.setup(field, target.live, saved)
		row.edited.connect(_on_edited)
		row.help_requested.connect(_on_help)


func _add_section(section_name: String) -> VBoxContainer:
	var header := Button.new()
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.custom_minimum_size.y = SECTION_HEIGHT
	DevtoolsTheme.tint(header, Style.PURPLE)
	for state in DevtoolsTheme.TEXT_STATES:
		header.add_theme_color_override(state, Style.YELLOW)
	var body := VBoxContainer.new()
	var refresh := func() -> void:
		body.visible = not _collapsed.has(section_name)
		header.text = ("-  " if body.visible else "+  ") + section_name.to_upper()
	header.pressed.connect(func() -> void:
		if not _collapsed.erase(section_name):
			_collapsed[section_name] = true
		refresh.call())
	refresh.call()
	_fields.add_child(header)
	_fields.add_child(body)
	return body


func _bind_feel_toggle(button: Button, property: StringName) -> void:
	button.set_pressed_no_signal(Config.feel.get(property))
	button.toggled.connect(func(on: bool) -> void:
		Config.feel.set(property, on)
		DevTools.notify_tuning_changed()
		if _current and _current.live == Config.feel:
			_show_target(_current)
		_say("%s %s" % [String(property).trim_suffix("_enabled").capitalize(), "on" if on else "off"]))


func _on_edited(_field: TuningField) -> void:
	(%Hitstop as Button).set_pressed_no_signal(Config.feel.hitstop_enabled)
	(%Shake as Button).set_pressed_no_signal(Config.feel.shake_enabled)
	DevTools.notify_tuning_changed()


func _on_help(field: TuningField) -> void:
	_say("%s: %s" % [field.label, field.help if field.help != "" else "no description yet."])


func _on_save() -> void:
	_say(_current.save())
	_show_target(_current)


func _on_reset() -> void:
	_current.reset()
	DevTools.notify_tuning_changed()
	_show_target(_current)
	_say("%s is back to the saved file." % _current.title)


func _on_diff() -> void:
	var lines := TuningSpec.diff_lines(_current.live, _current.load_saved())
	_say("No changes in %s." % _current.title if lines.is_empty() else "\n".join(lines))


func _on_copy() -> void:
	DisplayServer.clipboard_set(JSON.stringify(_current.to_overrides(), "\t"))
	_say("%s copied as JSON." % _current.title)


func _on_speed_changed(value: float) -> void:
	DevTools.time_scale = value
	(%SpeedLabel as Label).text = "SPEED %.1fx" % value


func _say(message: String) -> void:
	_status.text = message
