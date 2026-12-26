class_name OverlayPanel
extends Control
## Full-screen overlay with a title, lines of text and stacked buttons. Used for pause,
## match result and "pass the phone". Works while the game is paused.

var _backdrop := HudBackdrop.new()
var _column := VBoxContainer.new()
## item -> lean in radians
var _tilts: Dictionary[Control, float] = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override(&"separation", 34)
	center.add_child(_column)
	# Containers straighten their children on every layout pass, so lean them again after it.
	_column.sort_children.connect(_apply_tilts)


## Empties the panel and shows it over calm stripes. Follow with add_* calls.
func open() -> void:
	_clear()
	_backdrop.show_stripes()


## Same, over a spinning starburst in `color` (big moments).
func open_burst(color: Color) -> void:
	_clear()
	_backdrop.show_burst(color)


func _clear() -> void:
	_tilts.clear()
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	visible = true


func close() -> void:
	visible = false


## A big line of text on a tilted coloured sticker.
func add_title(text: String, fill: Color, font_size: int = 64) -> void:
	var sticker := PanelContainer.new()
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sticker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := Style.box(fill)
	box.set_content_margin_all(30)
	sticker.add_theme_stylebox_override(&"panel", box)
	var text_color := Style.text_on(fill)
	sticker.add_child(HudKit.label(text, font_size, text_color, text_color == Style.PAPER))
	_add(sticker, true)


func add_line(text: String, color: Color = Style.PAPER, font_size: int = 40) -> void:
	_add(HudKit.label(text, font_size, color), false)


func add_button(text: String, fill: Color, on_pressed: Callable) -> void:
	var b := HudKit.button(text, fill, 44, Vector2(400, 104))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_pressed)
	_add(b, false)


func _add(item: Control, tilted: bool) -> void:
	_column.add_child(item)
	# Containers size their children next frame, so centre the pivot once that happens.
	item.resized.connect(func() -> void: Style.center_pivot(item))
	if tilted:
		_tilts[item] = deg_to_rad(Style.random_tilt())
	Style.pop_in(item, 0.05 * _column.get_child_count())


func _apply_tilts() -> void:
	for item: Control in _tilts:
		item.rotation = _tilts[item]
