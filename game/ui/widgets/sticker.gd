class_name Sticker
extends Control
## A small tilted label on an ink-outlined box. Works inside containers (which would
## normally undo rotation) because only the inner label is tilted.

## Text on the sticker (shown in capitals).
@export var text: String = "":
	set(value):
		text = value
		_refresh()
@export var fill: Color = Style.YELLOW:
	set(value):
		fill = value
		_refresh()
@export var font_size: int = 30:
	set(value):
		font_size = value
		_refresh()
## Tilt in degrees.
@export_range(-10.0, 10.0, 0.5) var tilt_deg: float = -Style.TILT_DEG:
	set(value):
		tilt_deg = value
		_place()

var _label := Label.new()


## Makes a sticker in one line.
static func create(sticker_text: String, color: Color, tilt: float = -Style.TILT_DEG, text_size: int = 30) -> Sticker:
	var sticker := Sticker.new()
	sticker.text = sticker_text
	sticker.fill = color
	sticker.tilt_deg = tilt
	sticker.font_size = text_size
	return sticker


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.theme_type_variation = &"StickerLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)


func _ready() -> void:
	resized.connect(_place)
	_label.minimum_size_changed.connect(update_minimum_size)
	_refresh()


func _get_minimum_size() -> Vector2:
	return _label.get_combined_minimum_size()


func _refresh() -> void:
	_label.text = text.to_upper()
	_label.add_theme_font_size_override(&"font_size", font_size)
	var dark := fill.get_luminance() < 0.35
	_label.add_theme_color_override(&"font_color", Style.PAPER if dark else Style.INK)
	var box := Style.box(fill, Style.UI_SKEW, 4, Vector2(5, 5))
	box.content_margin_left = font_size * 0.6
	box.content_margin_right = font_size * 0.6
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	_label.add_theme_stylebox_override(&"normal", box)
	update_minimum_size()
	_place()


func _place() -> void:
	_label.size = size
	_label.pivot_offset = size * 0.5
	_label.rotation_degrees = tilt_deg
