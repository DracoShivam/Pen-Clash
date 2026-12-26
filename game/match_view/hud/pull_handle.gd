class_name PullHandle
extends Control
## The bow: a fat elastic band with a grab knob, plus a chunky power meter above it.
## Purely visual; TurnInput asks is_grabbed_at() and the HUD feeds it the power.

@export_range(20.0, 120.0, 1.0) var knob_radius: float = 54.0
## Extra pixels around the knob that still count as grabbing it.
@export_range(0.0, 120.0, 1.0) var grab_padding: float = 36.0
@export_range(4.0, 60.0, 1.0) var band_width: float = 20.0
## Knob travel on screen at full pull (matches the finger when equal to the pull distance).
@export_range(40.0, 400.0, 1.0) var knob_travel: float = 140.0
## Sideways knob travel at full spin.
@export_range(0.0, 250.0, 1.0) var spin_travel: float = 95.0
@export_group("Meter")
@export_range(3, 24, 1) var segments: int = 10
@export var meter_size: Vector2 = Vector2(380, 46)
@export_range(0.0, 1.0, 0.01) var orange_from: float = 0.6
@export_range(0.0, 1.0, 0.01) var red_from: float = 0.85
@export_range(0.0, 30.0, 0.5) var max_shake: float = 7.0

const KNOB_Y := 112.0
const CIRCLE_POINTS := 10

var power01: float = 0.0
## -1..1, moves the knob sideways.
var spin: float = 0.0
var held: bool = false
var _time: float = 0.0
var _hint := HudKit.label("PULL!", 30, Style.INK, false)
var _caption := HudKit.label("POWER", 32)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_hint.size = Vector2(knob_radius, knob_radius) * 2.0
	add_child(_caption)
	_caption.size = meter_size


func is_grabbed_at(screen_point: Vector2) -> bool:
	return visible and screen_point.distance_to(global_position + _knob_rest()) <= knob_radius + grab_padding


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _knob_rest() -> Vector2:
	return Vector2(size.x * 0.5, KNOB_Y)


func _power_color(at: float) -> Color:
	if at >= red_from:
		return Style.RED
	return Style.ORANGE if at >= orange_from else Style.YELLOW


func _draw() -> void:
	var shake := Vector2.ZERO
	if power01 >= red_from:
		shake = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * max_shake * power01
	var bob := 0.0 if held else sin(_time * 5.0) * 6.0
	var knob := _knob_rest() + Vector2(spin * spin_travel, power01 * knob_travel + bob) + shake
	_draw_band(knob)
	_draw_knob(knob)
	_draw_meter(Vector2((size.x - meter_size.x) * 0.5, 0.0) + shake)


func _draw_band(knob: Vector2) -> void:
	var left := Vector2(size.x * 0.5 - meter_size.x * 0.5, meter_size.y + band_width + Style.UI_OUTLINE)
	var right := Vector2(size.x * 0.5 + meter_size.x * 0.5, meter_size.y + band_width + Style.UI_OUTLINE)
	var color := _power_color(power01)
	# The band thins as it stretches.
	var width := band_width * lerpf(1.0, 0.65, power01)
	for pass_index in 2:
		var ink := pass_index == 0
		for anchor: Vector2 in [left, right]:
			draw_line(anchor, knob, Style.INK if ink else color, width + (Style.UI_OUTLINE * 2.0 if ink else 0.0), true)
	for anchor: Vector2 in [left, right]:
		draw_circle(anchor, band_width + Style.UI_OUTLINE, Style.INK)
		draw_circle(anchor, band_width, Style.PURPLE)


func _draw_knob(knob: Vector2) -> void:
	var r := knob_radius * (1.12 if held else 1.0)
	_draw_blob(knob + Style.UI_SHADOW, r + Style.UI_OUTLINE, Style.INK)
	_draw_blob(knob, r + Style.UI_OUTLINE, Style.INK)
	_draw_blob(knob, r, _power_color(power01))
	_hint.position = knob - _hint.size * 0.5 + Vector2(0.0, -10.0)
	_hint.text = "%d" % roundi(power01 * 100.0) if held else "PULL!"
	# Side arrows say "you can also slide sideways"; the active one lights up.
	for side: float in [-1.0, 1.0]:
		var base := knob + Vector2(side * (r + 24.0), 0.0)
		_draw_side_arrow(base, side, 28.0, Style.INK)
		_draw_side_arrow(base + Vector2(side * 2.0, 0.0), side, 15.0, Style.YELLOW if spin * side > 0.0 else Style.PAPER)
	var arrow := knob + Vector2(0.0, r * 0.45)
	draw_colored_polygon(PackedVector2Array([
		arrow + Vector2(-18.0, -8.0), arrow + Vector2(18.0, -8.0), arrow + Vector2(0.0, 14.0)]), Style.INK)


func _draw_side_arrow(base: Vector2, side: float, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-side * radius * 0.5, -radius), base + Vector2(side * radius, 0.0),
		base + Vector2(-side * radius * 0.5, radius)]), color)


## Slightly crooked polygon: rounder than a box, sharper than a mobile-app pill.
func _draw_blob(center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in CIRCLE_POINTS:
		points.append(center + Vector2.from_angle(TAU * i / CIRCLE_POINTS + 0.12) * radius)
	draw_colored_polygon(points, color)


func _draw_meter(origin: Vector2) -> void:
	var lean := meter_size.y * Style.UI_SKEW * 2.0
	_draw_slab(origin + Style.UI_SHADOW, meter_size, lean, Style.UI_OUTLINE, Style.INK)
	_draw_slab(origin, meter_size, lean, Style.UI_OUTLINE, Style.INK)
	_draw_slab(origin, meter_size, lean, 0.0, Style.PURPLE_DEEP)
	var step := meter_size.x / segments
	var filled := power01 * segments
	for i in segments:
		var amount := clampf(filled - i, 0.0, 1.0)
		if amount <= 0.0:
			break
		_draw_slab(origin + Vector2(step * i, 0.0), Vector2(step * amount, meter_size.y), lean, 0.0,
			_power_color(float(i + 1) / segments - 0.01))
	for i in range(1, segments):
		_draw_slab(origin + Vector2(step * i - 4.0, 0.0), Vector2(4.0, meter_size.y), lean, 0.0, Style.INK)
	_caption.position = origin + Vector2(lean * 0.5, 0.0)
	_caption.text = "MAX!" if power01 >= 1.0 else "POWER"
	_caption.visible = power01 <= 0.0 or power01 >= 1.0


func _draw_slab(origin: Vector2, slab: Vector2, lean: float, grow: float, color: Color) -> void:
	if slab.x < 1.0:
		return
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(lean - grow, -grow), origin + Vector2(slab.x + lean + grow, -grow),
		origin + Vector2(slab.x + grow, slab.y + grow), origin + Vector2(-grow, slab.y + grow)]), color)
