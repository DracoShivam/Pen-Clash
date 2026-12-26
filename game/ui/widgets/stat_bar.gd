class_name StatBar
extends Control
## One pen stat as a row of slanted ink blocks, e.g. SPEED [#####  ].

const SEGMENTS := 8
const LABEL_WIDTH := 128.0
const ROW_HEIGHT := 34.0
const GAP := 5.0
const FONT_SIZE := 28
## Seconds the blocks take to fill up.
const FILL_TIME := 0.22

@export var caption: String = "SPEED"
## 0..1.
@export_range(0.0, 1.0, 0.01) var value: float = 0.5
@export var color: Color = Style.YELLOW

var _shown: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(240.0, ROW_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Animates to a new value.
func set_value(new_value: float) -> void:
	value = new_value
	if not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_method(_set_shown, _shown, value, FILL_TIME)


func _ready() -> void:
	set_value(value)


func _set_shown(amount: float) -> void:
	_shown = amount
	queue_redraw()


func _draw() -> void:
	var font := UiKit.display_font()
	var baseline := size.y * 0.5 + FONT_SIZE * 0.36
	draw_string_outline(font, Vector2(0, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 9, Style.INK)
	draw_string(font, Vector2(0, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Style.PAPER)
	var slant := size.y * Style.UI_SKEW
	var block := (size.x - LABEL_WIDTH - slant) / SEGMENTS
	var filled := _shown * SEGMENTS
	for i in SEGMENTS:
		var left := LABEL_WIDTH + i * block
		var top := 4.0
		var bottom := size.y - 4.0
		var on := filled > i + 0.25
		var points := PackedVector2Array([
			Vector2(left + slant, top), Vector2(left + block - GAP + slant, top),
			Vector2(left + block - GAP, bottom), Vector2(left, bottom)])
		UiKit.draw_inked_polygon(self, points, color if on else Style.shade(Style.PURPLE, 0.5), 4.0)
