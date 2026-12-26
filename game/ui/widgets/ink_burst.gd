class_name InkBurst
extends Control
## Comic starburst that "boils": it flips between a few slightly different drawings,
## like hand-drawn animation. Put the thing that should stand out on top of it.

## Seconds each drawing stays up.
@export_range(0.05, 2.0, 0.01) var hold_time: float = 0.22
## How much the drawings differ, in degrees of turn.
@export_range(0.0, 15.0, 0.5) var boil_deg: float = 3.0
@export_range(5, 40, 1) var spikes: int = 13
## Burst size as a share of this control.
@export var reach: Vector2 = Vector2(0.92, 1.04)
## Tallest the burst may get compared to its width, so tall phones do not stretch it.
@export_range(0.2, 3.0, 0.05) var max_aspect: float = 0.85
## How deep the notches go. 1 = no notches.
@export_range(0.2, 1.0, 0.01) var notch: float = 0.74
@export var outline: float = Style.OUTLINE_HERO
@export var has_shadow: bool = true

## Order in which the drawings are turned, as shares of boil_deg.
const POSES: Array[float] = [0.0, 1.0, -0.6, 0.4]

var fill: Color = Style.YELLOW:
	set(value):
		fill = value
		queue_redraw()

var _pose: int = 0
var _left: float = 0.0


func _init(color: Color = Style.YELLOW) -> void:
	fill = color
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 and is_visible_in_tree():
		_left = hold_time
		_pose = (_pose + 1) % POSES.size()
		queue_redraw()


func _draw() -> void:
	var outer := size * 0.5 * reach
	outer.y = minf(outer.y, outer.x * max_aspect)
	var points := UiKit.burst(size * 0.5, outer * notch, outer, spikes, deg_to_rad(boil_deg) * POSES[_pose])
	if has_shadow:
		draw_colored_polygon(UiKit.scaled(points, Style.UI_SHADOW, 1.0), Style.INK)
	UiKit.draw_inked_polygon(self, points, fill, outline)
