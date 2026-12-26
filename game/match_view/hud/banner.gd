class_name MatchBanner
extends Control
## Big skewed band that slams across the screen with a shouted line of text.

@export_range(80.0, 400.0, 1.0) var band_height: float = 150.0
## How much the band leans (pixels from one side of the screen to the other).
@export_range(0.0, 200.0, 1.0) var band_slant: float = 54.0
@export_range(20, 160, 1) var font_size: int = 92
@export_range(20, 80, 1) var sub_font_size: int = 38
@export_range(0.05, 0.5, 0.01) var slam_time: float = 0.16

var _label := HudKit.label("", 92)
var _sub := HudKit.label("", 38, Style.YELLOW)
var _color: Color = Style.PINK
var _reveal: float = 0.0
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_child(_label)
	add_child(_sub)


## Slams the banner in, holds it, then whips it away.
func shout(text: String, color: Color, hold_seconds: float, sub_text: String = "") -> void:
	_color = color
	_label.text = text
	_sub.text = sub_text
	_label.add_theme_font_size_override(&"font_size", _fitting_font_size(text))
	visible = true
	_layout()
	if _tween:
		_tween.kill()
	_set_reveal(0.0)
	_label.pivot_offset = _label.size * 0.5
	_label.rotation = -atan2(band_slant, maxf(size.x, 1.0))
	_label.scale = Vector2.ONE * 1.8
	_sub.rotation = _label.rotation
	_tween = create_tween()
	_tween.tween_method(_set_reveal, 0.0, 1.0, slam_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_label, "scale", Vector2.ONE, slam_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(hold_seconds)
	_tween.tween_method(_set_reveal, 1.0, 2.0, slam_time)
	_tween.tween_callback(hide)


func _set_reveal(value: float) -> void:
	_reveal = value
	var travel := (value - 1.0) * size.x
	_label.position.x = travel
	_sub.position.x = travel
	queue_redraw()


func _layout() -> void:
	_label.size = Vector2(size.x, band_height)
	_label.position.y = (size.y - band_height) * 0.5
	_sub.size = Vector2(size.x, sub_font_size * 1.6)
	_sub.position.y = (size.y + band_height) * 0.5 + 22.0


func _fitting_font_size(text: String) -> int:
	var width := HudKit.display_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return mini(font_size, int(font_size * size.x * 0.86 / maxf(width, 1.0)))


func _draw() -> void:
	_band(Style.UI_SHADOW.y * 3.0, band_height + Style.UI_OUTLINE * 2.0, Style.INK)
	_band(0.0, band_height, _color)
	_band(-band_height * 0.42, band_height * 0.07, Style.PAPER)
	_band(band_height * 0.42, band_height * 0.07, Style.PAPER)


func _band(offset_y: float, height: float, color: Color) -> void:
	# Enters from the left, leaves to the right.
	var left := size.x * maxf(_reveal - 1.0, 0.0)
	var right := size.x * minf(_reveal, 1.0)
	if right - left < 1.0:
		return
	var y_left := _slant_y(left) + offset_y
	var y_right := _slant_y(right) + offset_y
	draw_colored_polygon(PackedVector2Array([
		Vector2(left, y_left - height * 0.5), Vector2(right, y_right - height * 0.5),
		Vector2(right, y_right + height * 0.5), Vector2(left, y_left + height * 0.5)]), color)


func _slant_y(x: float) -> float:
	return size.y * 0.5 + band_slant * (0.5 - x / maxf(size.x, 1.0))
