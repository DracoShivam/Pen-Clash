class_name ComicPopup
extends Node2D
## A shouted comic word on a spiky starburst. Pooled; call shout() to play it.

const SPIKES := 14
const POP_TIME := 0.14
const OVERSHOOT := 1.25
const EXIT_TIME := 0.09
const MIN_TILT_DEG := 3.0
const MAX_TILT_DEG := 12.0
const SHADOW_OFFSET := Vector2(10, 12)

var _label := Label.new()
var _outer: PackedVector2Array
var _inner: PackedVector2Array
var _ink_shape: PackedVector2Array
var _outer_color: Color = Style.YELLOW
var _inner_color: Color = Style.PAPER
var _tween: Tween


func _init() -> void:
	visible = false
	add_child(_label)


## Sizes are pixels on the 720 wide base screen; a burst wider than max_width is shrunk to fit.
func shout(word: String, at: Vector2, font_size: int, word_color: Color, burst_color: Color, burst_inner: Color, duration: float, max_width: float, font: Font) -> void:
	stop()
	position = at
	rotation_degrees = randf_range(-MAX_TILT_DEG, -MIN_TILT_DEG)  # always rises to the right
	Style.shout(_label, font_size, word_color, font)
	_label.text = word
	_label.reset_size()
	var word_size := _label.get_minimum_size()
	_label.position = -word_size * 0.5
	_outer_color = burst_color
	_inner_color = burst_inner
	_build_burst(word_size)
	var full := Vector2.ONE * minf(1.0, max_width / (_burst_reach(word_size).x * 2.0))
	visible = true
	scale = Vector2.ZERO
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "scale", full * OVERSHOOT, POP_TIME * 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "scale", full, POP_TIME * 0.4)
	_tween.tween_interval(maxf(0.0, duration - POP_TIME - EXIT_TIME))
	_tween.tween_property(self, "scale", full * Vector2(1.3, 0.0), EXIT_TIME)
	_tween.tween_callback(stop)


func stop() -> void:
	if _tween != null:
		_tween.kill()
	visible = false


## Half size of the starburst around a word.
static func _burst_reach(word_size: Vector2) -> Vector2:
	return Vector2(word_size.x * 0.64, maxf(word_size.y * 0.85, word_size.x * 0.34))


func _build_burst(word_size: Vector2) -> void:
	var reach := _burst_reach(word_size)
	var unit := VfxShapes.star(SPIKES, 0.68, 0.22, randi())
	_outer = Transform2D().scaled(reach) * unit
	_inner = Transform2D().scaled(reach * 0.78) * unit
	_ink_shape = VfxShapes.grow(_outer, Style.OUTLINE_HERO)
	queue_redraw()


func _draw() -> void:
	if _outer.is_empty():
		return
	draw_colored_polygon(Transform2D(0.0, SHADOW_OFFSET) * _ink_shape, Style.INK)
	draw_colored_polygon(_ink_shape, Style.INK)
	draw_colored_polygon(_outer, _outer_color)
	draw_colored_polygon(_inner, _inner_color)
