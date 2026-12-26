class_name CoachPointer
extends Control
## A cartoon hand that acts out what to do: its fingertip is at this node's position.

## Seconds for one full demonstration.
@export_range(0.3, 4.0, 0.1) var loop_time: float = 1.5

const FINGER := Vector2(26, 50)
const PALM := Vector2(58, 40)
const ARROW := 20.0

## Fingertip at the start and end of the gesture, in screen pixels.
var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2.ZERO
## Where the finger points: 0 = up, PI = down.
var facing: float = 0.0
## Back and forth (drag either way), or one way and jump back (pull).
var both_ways: bool = true
## Draws the path as a double arrow.
var show_path: bool = false

var _time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time = fmod(_time + delta, loop_time)
	queue_redraw()


func _draw() -> void:
	var t := _time / loop_time
	var at := 0.5 - 0.5 * cos(t * TAU) if both_ways else smoothstep(0.1, 0.8, t)
	if show_path:
		_draw_path(Style.UI_OUTLINE, Style.INK)
		_draw_path(0.0, Style.YELLOW)
	draw_set_transform(from.lerp(to, at), facing)
	_draw_hand(Style.UI_OUTLINE, Style.INK)
	_draw_hand(0.0, Style.PAPER)
	draw_set_transform(Vector2.ZERO)


func _draw_hand(grow: float, fill: Color) -> void:
	draw_circle(Vector2(0.0, FINGER.x * 0.5), FINGER.x * 0.5 + grow, fill)
	draw_rect(Rect2(-FINGER.x * 0.5, FINGER.x * 0.5, FINGER.x, FINGER.y).grow(grow), fill)
	draw_rect(Rect2(-FINGER.x * 0.5, FINGER.y, PALM.x, PALM.y).grow(grow), fill)
	if grow == 0.0:
		for i in 2:
			var x := FINGER.x * 0.5 + 8.0 + i * 14.0
			draw_line(Vector2(x, FINGER.y), Vector2(x, FINGER.y + PALM.y * 0.45), Style.INK, Style.OUTLINE_SMALL)


func _draw_path(grow: float, fill: Color) -> void:
	var along := (to - from).normalized()
	var side := along.orthogonal()
	draw_line(from - along * grow, to + along * grow, fill, 10.0 + grow * 2.0)
	for tip: Array in [[from, -along], [to, along]]:
		var end: Vector2 = tip[0]
		var out: Vector2 = tip[1]
		draw_colored_polygon(PackedVector2Array([end + out * (ARROW * 1.4 + grow * 2.0),
			end + side * (ARROW + grow * 1.6) - out * grow, end - side * (ARROW + grow * 1.6) - out * grow]), fill)
