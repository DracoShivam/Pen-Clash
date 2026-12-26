class_name TurnBadge
extends VBoxContainer
## Middle of the top bar: seconds left, turn number and the sudden-death sticker.

## Below this many seconds the timer turns red and pulses.
@export_range(1.0, 15.0, 0.5) var hurry_seconds: float = 5.0
@export_range(0.0, 0.6, 0.01) var hurry_pulse: float = 0.22

var _timer_box := PanelContainer.new()
var _timer := HudKit.label("", 46)
var _turn := HudKit.label("", 28)
var _shown_second: int = 0
var _turn_number: int = 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 10)
	_timer_box.custom_minimum_size = Vector2(104, 84)
	_timer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_timer_box.add_child(_timer)
	add_child(_timer_box)
	var sticker := PanelContainer.new()
	var box := Style.box(Style.PURPLE_DEEP)
	box.set_content_margin_all(5)
	box.content_margin_left = 16
	box.content_margin_right = 16
	sticker.add_theme_stylebox_override(&"panel", box)
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sticker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sticker.add_child(_turn)
	add_child(sticker)
	# Containers straighten their children on every layout pass, so lean it again after it.
	var lean := deg_to_rad(Style.TILT_DEG)
	sort_children.connect(func() -> void:
		Style.center_pivot(sticker)
		sticker.rotation = lean)
	set_turn(1)
	_paint(Style.PURPLE_DEEP)


func set_turn(turn_number: int) -> void:
	_turn_number = turn_number
	set_status("")


## Text of the sticker, e.g. a match clock. Empty shows the turn number.
func set_status(status: String) -> void:
	_turn.text = status if status != "" else "TURN %d" % _turn_number


## Seconds left. Pass a negative number when nobody is on the clock.
func set_time(seconds: float) -> void:
	if seconds < 0.0:
		if _shown_second != -1:
			_shown_second = -1
			_timer.text = "VS"
			_paint(Style.PURPLE_DEEP)
		_timer_box.scale = Vector2.ONE
		return
	var second := ceili(seconds)
	var hurry := seconds <= hurry_seconds
	if second != _shown_second:
		_shown_second = second
		_timer.text = str(second)
		_paint(Style.RED if hurry else Style.PURPLE_DEEP)
		if hurry and second > 0:
			_beep()
	_timer_box.pivot_offset = _timer_box.size * 0.5
	var beat := fposmod(seconds, 1.0)
	_timer_box.scale = Vector2.ONE * (1.0 + hurry_pulse * beat * beat if hurry else 1.0)


func _beep() -> void:
	if Audio.has_method(&"play_sfx"):
		Audio.call(&"play_sfx", &"countdown_beep")


func _paint(fill: Color) -> void:
	var box := Style.box(fill)
	box.set_content_margin_all(6)
	_timer_box.add_theme_stylebox_override(&"panel", box)
