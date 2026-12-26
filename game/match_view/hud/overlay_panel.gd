class_name OverlayPanel
extends Control
## Full-screen overlay with a title, lines of text and stacked buttons. Used for pause,
## match result and "pass the phone". Works while the game is paused.

## Width in pixels a headline's text may take (of 720).
@export_range(200.0, 680.0, 1.0) var hero_text_width: float = 520.0
## How far a corner sticker is moved from its place in the column.
@export var corner_nudge: Vector2 = Vector2(170.0, -74.0)
## Space kept free above and below the content; taller content is scaled down to fit.
@export_range(0.0, 200.0, 1.0) var fit_margin: float = 44.0

## Room for the winning pen on the result screen.
@export var pen_stage_size: Vector2 = Vector2(600.0, 340.0)
## How wildly it swings while it celebrates.
@export_range(0.0, 90.0, 1.0) var pen_sway_deg: float = 34.0

const HERO_FONT_SIZE := 170
const PEN_OVERHANG := 60.0
const PEN_FILL := 0.8

var _backdrop := HudBackdrop.new()
var _column := VBoxContainer.new()
## item -> lean in radians
var _tilts: Dictionary[Control, float] = {}
## item -> offset from its place in the column
var _nudges: Dictionary[Control, Vector2] = {}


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
	center.sort_children.connect(_shrink_to_fit)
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
	_nudges.clear()
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	visible = true


func close() -> void:
	visible = false


## A big line of text on a tilted coloured sticker.
func add_title(text: String, fill: Color, font_size: int = 64, outline: int = Style.OUTLINE_NORMAL) -> void:
	var sticker := PanelContainer.new()
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sticker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := Style.box(fill, Style.UI_SKEW, outline)
	box.set_content_margin_all(minf(font_size * 0.4, 36.0))
	sticker.add_theme_stylebox_override(&"panel", box)
	var text_color := Style.text_on(fill)
	sticker.add_child(HudKit.label(text, font_size, text_color, text_color == Style.PAPER))
	_add(sticker, true)


## The one headline of the screen: as big as fits, with the heavy outline. May have line breaks.
func add_hero(text: String, fill: Color) -> void:
	var width := HudKit.display_font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, HERO_FONT_SIZE).x
	var font_size := mini(HERO_FONT_SIZE, int(HERO_FONT_SIZE * hero_text_width / maxf(width, 1.0)))
	add_title(text, fill, font_size, Style.OUTLINE_HERO)


## A small sticker slapped over the lower right corner of the item above it.
func add_corner_sticker(text: String, fill: Color, font_size: int) -> void:
	add_title(text, fill, font_size)
	_nudges[_column.get_child(-1) as Control] = corner_nudge


## A pen in 3D on a boiling starburst: the star of the result screen.
func add_pen(pen: PenDef, skin: SkinDef) -> void:
	var stage := Control.new()
	stage.custom_minimum_size = pen_stage_size
	stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var burst := InkBurst.new()
	burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(burst)
	var preview := PenPreview.new()
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Taller than the burst, so the pen pokes out of it without being cut off.
	preview.offset_top = -PEN_OVERHANG
	preview.offset_bottom = PEN_OVERHANG
	preview.fill = PEN_FILL
	preview.sway_deg = pen_sway_deg
	stage.add_child(preview)
	preview.show_pen(pen, skin)
	_add(stage, false)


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
	for item: Control in _nudges:
		item.position += _nudges[item]


## Long headlines on short screens must not push the buttons out of reach.
func _shrink_to_fit() -> void:
	var room := size.y - fit_margin * 2.0
	_column.pivot_offset = _column.size * 0.5
	# The container grows downwards with its content, so centre on the screen instead.
	_column.position = (size - _column.size) * 0.5
	_column.scale = Vector2.ONE * clampf(room / maxf(_column.size.y, 1.0), 0.1, 1.0)
