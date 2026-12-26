class_name PenStrip
extends Control
## Side view of the player's pen with a finger knob: tap or drag to choose which part of
## the pen gets flicked. Drawn the same way round as the pen lies on screen.
## Purely visual; TurnInput asks point_at() and the HUD feeds the current choice.

## Share of the strip's width taken by the pen; the rest holds the TAIL and TIP labels.
@export_range(0.3, 0.9, 0.01) var pen_share: float = 0.66
@export_range(10.0, 60.0, 1.0) var barrel_height: float = 32.0
@export_range(8.0, 40.0, 1.0) var knob_radius: float = 21.0
## Extra pixels above and below that still count as touching the strip.
@export_range(0.0, 60.0, 1.0) var grab_padding: float = 12.0
## The knob sticks to the tail, middle and tip when it is this close (flick point units).
@export_range(0.0, 0.3, 0.01) var snap_distance: float = 0.09
## How far the pen must swing past "pointing straight away" before the drawing turns round.
@export_range(0.0, 0.5, 0.01) var flip_margin: float = 0.12

const STOPS: Array[float] = [-1.0, 0.0, 1.0]
const PEN_Y := 24.0
const LABEL_SIZE := 28

## -1 = tail end, 0 = middle, 1 = tip end.
var flick_point: float = 0.0
var held: bool = false
var color: Color = Style.PINK

var _tip_is_right: bool = true
var _tail := HudKit.label("TAIL", LABEL_SIZE)
var _middle := HudKit.label("MID", 22, Style.PAPER)
var _tip := HudKit.label("TIP", LABEL_SIZE)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label: Label in [_tail, _middle, _tip]:
		add_child(label)


func is_touched_at(screen_point: Vector2) -> bool:
	return visible and get_global_rect().grow(grab_padding).has_point(screen_point)


## Flick point for a screen position, sticking to the three stops.
func point_at(screen_point: Vector2) -> float:
	var along := (screen_point.x - global_position.x - size.x * 0.5) / (_pen_length() * 0.5)
	var wanted := clampf(along * _side(), -1.0, 1.0)
	for stop in STOPS:
		if absf(wanted - stop) <= snap_distance:
			return stop
	return wanted


## tip_side: -1..1, how far the pen's tip points to the right of the screen.
func show_point(point: float, tip_side: float, is_held: bool, player_color: Color) -> void:
	var before := [flick_point, held, color, _tip_is_right]
	flick_point = point
	held = is_held
	color = player_color
	# Never turn round under a finger.
	if not held and absf(tip_side) > flip_margin:
		_tip_is_right = tip_side > 0.0
	if before != [flick_point, held, color, _tip_is_right]:
		queue_redraw()


func _pen_length() -> float:
	return size.x * pen_share


func _side() -> float:
	return 1.0 if _tip_is_right else -1.0


func _draw() -> void:
	var center := Vector2(size.x * 0.5, PEN_Y)
	_draw_pen(center, true)
	_draw_pen(center, false)
	var end_width := (size.x - _pen_length()) * 0.5
	_place(_tail, center.x - _side() * (_pen_length() + end_width) * 0.5, end_width)
	_place(_tip, center.x + _side() * (_pen_length() + end_width) * 0.5, end_width)
	_place(_middle, center.x, end_width)
	_tint(_tail, Style.YELLOW if flick_point <= STOPS[0] else Style.PAPER)
	_tint(_tip, Style.YELLOW if flick_point >= STOPS[2] else Style.PAPER)
	_draw_knob(Vector2(center.x + _side() * flick_point * _pen_length() * 0.5, PEN_Y + barrel_height * 0.5 + knob_radius + 8.0))


## Theme overrides re-layout the label, so only touch them on a real change.
func _tint(label: Label, tint: Color) -> void:
	if label.get_theme_color(&"font_color") != tint:
		label.add_theme_color_override(&"font_color", tint)


func _place(label: Label, x: float, width: float) -> void:
	label.size = Vector2(width, barrel_height)
	label.position = Vector2(x - width * 0.5, PEN_Y - label.size.y * 0.5)


## Barrel, cap and nib, drawn once fat in ink and once in colour.
func _draw_pen(center: Vector2, ink: bool) -> void:
	var grow := float(Style.UI_OUTLINE) if ink else 0.0
	var half := _pen_length() * 0.5
	var h := barrel_height * 0.5
	var nib_start := half * 0.76
	_draw_part(center, [Vector2(-half - grow, -h - grow), Vector2(nib_start, -h - grow),
		Vector2(nib_start, h + grow), Vector2(-half - grow, h + grow)], Style.INK if ink else color)
	_draw_part(center, [Vector2(nib_start - 1.0, -h - grow), Vector2(half + grow * 1.5, -h * 0.2 - grow * 0.5),
		Vector2(half + grow * 1.5, h * 0.2 + grow * 0.5), Vector2(nib_start - 1.0, h + grow)], Style.INK if ink else Style.PAPER)
	if not ink:
		_draw_part(center, [Vector2(-half, -h), Vector2(-half * 0.8, -h), Vector2(-half * 0.8, h), Vector2(-half, h)], Style.PAPER)


## Points are given with the tip to the right and mirrored when it points left.
func _draw_part(center: Vector2, points: Array[Vector2], fill: Color) -> void:
	var placed := PackedVector2Array()
	for p in points:
		placed.append(center + Vector2(p.x * _side(), p.y))
	draw_colored_polygon(placed, fill)


## Fingertip pushing up against the pen.
func _draw_knob(center: Vector2) -> void:
	var r := knob_radius * (1.2 if held else 1.0)
	for ink: bool in [true, false]:
		var grow := float(Style.UI_OUTLINE) if ink else 0.0
		var fill := Style.INK if ink else Style.YELLOW
		draw_circle(center, r + grow, fill)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-r * 0.8 - grow, -r * 0.5), center + Vector2(0.0, -r * 1.5 - grow),
			center + Vector2(r * 0.8 + grow, -r * 0.5)]), fill)
