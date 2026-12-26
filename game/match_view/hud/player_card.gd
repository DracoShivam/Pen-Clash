class_name PlayerCard
extends PanelContainer
## One player's corner of the top bar: name, pen, round pips. Lights up on their turn.

@export_range(0.0, 0.2, 0.005) var active_bob: float = 0.025
@export_range(0.0, 20.0, 0.5) var active_bob_speed: float = 6.0

var _color: Color = Style.PINK
var _active: bool = false
var _time: float = 0.0
var _name_label := HudKit.label("", 26)
var _pen_label := HudKit.label("", 22)
var _pips := RoundPips.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 2)
	add_child(column)
	for label: Label in [_name_label, _pen_label]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		column.add_child(label)
	column.add_child(_pips)
	_restyle()


func setup(player_name: String, pen_name: String, color: Color) -> void:
	_name_label.text = player_name.to_upper()
	_pen_label.text = pen_name.to_upper()
	_color = color
	_restyle()


func set_score(won: int, needed: int) -> void:
	_pips.set_score(won, needed)


func set_active(active: bool) -> void:
	_active = active
	_restyle()


func _process(delta: float) -> void:
	_time += delta
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (1.0 + sin(_time * active_bob_speed) * active_bob if _active else 0.94)


func _restyle() -> void:
	var box := Style.box(_color if _active else Style.shade(_color, 0.35))
	box.set_content_margin_all(12)
	if _active:
		box.border_color = Style.YELLOW
	add_theme_stylebox_override(&"panel", box)
