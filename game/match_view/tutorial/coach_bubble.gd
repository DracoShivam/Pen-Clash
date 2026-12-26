class_name CoachBubble
extends PanelContainer
## The tutorial's speech bubble: one shouted line, one small explanation, a tail below.

const TEXT_WIDTH := 500.0
const TITLE_SIZE := 44
const DETAIL_SIZE := 28
const SKEW := 0.05
const TAIL := Vector2(34, 26)
## Where the tail sits along the bottom, 0..1. Off-centre: the opponent stands in the middle.
const TAIL_AT := 0.2

var _title := HudKit.label("", TITLE_SIZE, Style.INK, false)
var _detail := HudKit.label("", DETAIL_SIZE, Style.INK, false)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", Style.box(Style.PAPER, SKEW))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 2)
	for line: Label in [_title, _detail]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = TEXT_WIDTH
		column.add_child(line)
	add_child(column)


func say(title: String, detail: String) -> void:
	_title.text = title
	_detail.text = detail
	_detail.visible = detail != ""
	reset_size()


func _draw() -> void:
	var root := Vector2(size.x * TAIL_AT, size.y)
	var ink := float(Style.UI_OUTLINE)
	_draw_tail(root + Style.UI_SHADOW, ink, Style.INK)
	_draw_tail(root, ink, Style.INK)
	_draw_tail(root - Vector2(0.0, ink + 1.0), 0.0, Style.PAPER)


func _draw_tail(root: Vector2, grow: float, fill: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		root + Vector2(-TAIL.x * 0.5 - grow, 0.0), root + Vector2(TAIL.x * 0.5 + grow, 0.0),
		root + Vector2(-TAIL.x * 0.4, TAIL.y + grow)]), fill)
