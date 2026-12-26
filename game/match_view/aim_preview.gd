class_name AimPreview
extends Node3D
## In-world flick help, painted flat on the table: a lane as wide as the pen will sweep
## and as long as it will slide (RED once the pen leaves the table), a star where it
## first touches the opponent, and for spinning flicks a curved arrow plus pen
## silhouettes showing how the pen turns along the way.

@export_group("Lane")
## Chevrons fill this share of the lane width.
@export_range(0.2, 1.0, 0.05) var chevron_fill: float = 0.62
@export_range(0.05, 1.0, 0.01) var chevron_thickness: float = 0.16
## How far a chevron's nose sticks out, at most.
@export_range(0.05, 1.0, 0.01) var chevron_nose: float = 0.32
@export_range(0.2, 3.0, 0.05) var chevron_spacing: float = 0.8
## Speed the chevrons crawl forward (units/s).
@export_range(0.0, 5.0, 0.1) var chevron_scroll_speed: float = 1.4
## Empty space between the pen and the start of the lane.
@export_range(0.0, 2.0, 0.05) var start_gap: float = 0.45

@export_group("Spin")
## Gap between the pen's ends and the curved arrow.
@export_range(0.0, 2.0, 0.05) var spin_gap: float = 0.38
@export_range(0.02, 0.6, 0.01) var spin_width: float = 0.34
## Below this much twist (0..1) no spin is shown.
@export_range(0.0, 0.5, 0.01) var min_lever: float = 0.08
## Spin speed (radians/second) that gives the longest arrow.
@export_range(1.0, 80.0, 0.5) var full_arrow_spin: float = 26.0
## Pull amount assumed for spin and lane width before the bow is pulled.
@export_range(0.1, 1.0, 0.05) var idle_hint_power: float = 0.5
## Degrees the curved arrow covers at that speed.
@export_range(20.0, 330.0, 5.0) var spin_sweep_deg: float = 240.0
@export_range(4, 48, 1) var spin_segments: int = 28
## Pen silhouettes drawn along the lane.
@export_range(0, 6, 1) var silhouette_count: int = 3

@export_group("Hit marker")
@export_range(0.1, 2.0, 0.05) var star_size: float = 0.55
@export_range(0.0, 10.0, 0.1) var star_spin_speed: float = 2.5

@export_group("Drawing")
## Ink border around every shape.
@export_range(0.0, 0.2, 0.005) var ink_width: float = 0.05
## Height step between drawn layers, so shapes do not flicker into each other.
@export_range(0.001, 0.1, 0.001) var lift: float = 0.012

## Lane colours. Navy with paper chevrons sets off every pen and table; YELLOW is kept
## for power, RED for "you will fly off".
const LANE_COLOR := Style.PURPLE_DEEP
const LANE_CHEVRON_COLOR := Style.PAPER

const SWEEP_STEP := 0.06
const NO_HIT := -1.0
const WIDTH_SAMPLES := 24
## Shortest spin arrow, as a share of the longest, so its direction always reads.
const MIN_ARROW := 0.2
## Draw order, in lift steps above the table (owner rings lie below 2).
const LAYER_LANE := 2.0
const LAYER_SILHOUETTE := 4.0
const LAYER_SPIN := 6.0
const LAYER_STAR := 8.0


## Everything about the flick being drawn, so helpers do not need long argument lists.
class Flick:
	var pen: PenBody
	var origin: Vector3
	var yaw: float
	var forward: Vector3
	var power01: float
	## Signed twist, see FlickMath.lever().
	var lever: float
	var glide_mult: float
	## Slide distance of the pen centre.
	var travel: float
	## Distance at which the pen centre leaves the table.
	var edge: float
	var half_width: float
	## Where the lane starts, ahead of the pen.
	var start: float


## Lane, spin arrow and silhouettes: rebuilt only when the flick changes.
var _shapes := FlatShapeMesh.new()
## Built with the lane, then only slid forward every frame.
var _chevrons := FlatShapeMesh.new()
## Built with the lane, then only turned every frame.
var _star := FlatShapeMesh.new()
var _forward: Vector3 = Vector3.FORWARD
## What the current drawing was made from.
var _drawn_from: Array = []
var _time: float = 0.0
var _hit_point: Vector3


func _ready() -> void:
	add_child(_shapes)
	add_child(_chevrons)
	add_child(_star)
	visible = false
	Events.tuning_changed.connect(_forget_drawing)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_chevrons.position = _forward * fmod(_time * chevron_scroll_speed, chevron_spacing)
	_star.rotation.y = _time * star_spin_speed


## Shows the current flick, redrawing only when something about it changed. power01 is 0 when the bow is not pulled.
func show_flick(match_controller: MatchController, player_index: int, yaw: float, power01: float, flick_point: float) -> void:
	var pen := match_controller.get_pen(player_index)
	if pen == null or pen.def == null or Config.is_headless():
		return
	visible = true
	var opponent := match_controller.get_pen(match_controller.get_opponent_index(player_index))
	if not needs_redraw(pen, opponent, yaw, power01, flick_point):
		return
	var flick := _describe(match_controller, pen, yaw, power01, flick_point)
	_forward = flick.forward
	var hit := _first_contact(flick, opponent)
	_shapes.begin()
	_chevrons.begin()
	if flick.travel > 0.0:
		_draw_lane(flick)
	else:
		_draw_guide(flick, hit)
	if _is_spinning(flick):
		_draw_spin_arrow(flick)
		_draw_silhouettes(flick)
	_shapes.finish()
	_chevrons.finish()
	_star.visible = hit != NO_HIT and hit <= flick.edge
	if _star.visible:
		_draw_star(flick.travel >= hit and flick.travel > 0.0)


## Forces a redraw, e.g. after a designer changed a value live.
func _forget_drawing() -> void:
	_drawn_from.clear()


## Is this flick different from the one asked about last time? Remembers the new one.
func needs_redraw(pen: PenBody, opponent: PenBody, yaw: float, power01: float, flick_point: float) -> bool:
	var now := [pen, pen.global_transform, yaw, power01, flick_point]
	if opponent:
		now.append_array([opponent, opponent.global_transform, opponent.is_out])
	if now == _drawn_from:
		return false
	_drawn_from.assign(now)
	return true


func hide_flick() -> void:
	visible = false


func _describe(match_controller: MatchController, pen: PenBody, yaw: float, power01: float, flick_point: float) -> Flick:
	var f := Flick.new()
	f.pen = pen
	f.origin = Vector3(pen.global_position.x, 0.0, pen.global_position.z)
	f.yaw = yaw
	f.forward = FlickMath.direction(yaw)
	f.power01 = power01
	f.lever = FlickMath.lever(flick_point, pen.get_yaw(), yaw)
	f.glide_mult = match_controller.arena.def.glide_mult
	f.travel = FlickMath.travel(pen, power01, f.lever)
	f.edge = match_controller.arena.distance_to_edge(pen.global_position, f.forward)
	if is_inf(f.edge):
		f.edge = 0.0
	f.half_width = _swept_half_width(f)
	f.start = FlickMath.half_depth(pen.def, pen.get_yaw(), yaw) + start_gap
	if _is_spinning(f):
		# Leave room for the curved arrow.
		f.start = maxf(f.start, pen.def.length * 0.5 + spin_gap + spin_width + ink_width * 2.0)
	return f


func _is_spinning(f: Flick) -> bool:
	return absf(f.lever) >= min_lever


## Pull amount used for spin hints: the real one, or a typical one before pulling.
func _hint_power(f: Flick) -> float:
	return f.power01 if f.power01 > 0.0 else idle_hint_power


## Widest the pen gets on its way: a spinning pen soon sweeps its full length.
func _swept_half_width(f: Flick) -> float:
	var distance := f.travel if f.travel > 0.0 else FlickMath.travel(f.pen, idle_hint_power, f.lever)
	var widest := 0.0
	for i in WIDTH_SAMPLES + 1:
		var turned := FlickMath.turned_after(f.pen.def, distance * i / WIDTH_SAMPLES, _hint_power(f), f.lever, f.glide_mult)
		widest = maxf(widest, FlickMath.half_width(f.pen.def, f.pen.get_yaw() + turned, f.yaw))
	return widest


## A flat inked band with chevrons marching along it and an arrowhead where the pen stops.
func _draw_lane(f: Flick) -> void:
	var end := maxf(f.travel, f.start)
	var safe_end := clampf(f.edge, f.start, end)
	var end_color := Style.RED if end > f.edge else LANE_COLOR
	_inked_arrow(f.origin + f.forward * end, f.forward, minf(f.half_width, chevron_nose * 2.0), f.half_width * 2.0, end_color, LAYER_LANE)
	_draw_band(f, f.start, end, f.half_width * 2.0 + ink_width * 2.0, Style.INK, LAYER_LANE)
	_draw_band(f, f.start + ink_width, safe_end, f.half_width * 2.0, LANE_COLOR, LAYER_LANE + 1.0)
	_draw_band(f, safe_end, end + ink_width, f.half_width * 2.0, Style.RED, LAYER_LANE + 1.0)
	_draw_chevrons(f, end - chevron_nose, LANE_CHEVRON_COLOR, false)


func _draw_band(f: Flick, from: float, to: float, width: float, color: Color, layer: float) -> void:
	if to > from:
		_shapes.strip(f.origin + f.forward * from + _layer(layer), f.origin + f.forward * to + _layer(layer), width, color)


## Before pulling: open chevrons as wide as the sweep, all the way to the target.
func _draw_guide(f: Flick, hit: float) -> void:
	_draw_chevrons(f, minf(f.edge, hit) if hit != NO_HIT else f.edge, Style.PAPER, true)


func _draw_chevrons(f: Flick, end: float, color: Color, inked: bool) -> void:
	var width := maxf(f.half_width * 2.0 * chevron_fill, chevron_thickness)
	var nose := minf(width * 0.5, chevron_nose)
	var pad := ink_width * 2.0
	# Built at their rearmost position; _process() slides them forward by up to one spacing.
	var s := f.start
	while s + chevron_spacing <= end:
		var at := f.origin + f.forward * s + _layer(LAYER_LANE + 1.0)
		if inked:
			_chevrons.chevron(at - f.forward * ink_width, f.forward, width + pad * 2.0, nose * (1.0 + pad * 2.0 / width), chevron_thickness + pad, Style.INK)
		_chevrons.chevron(at + _layer(1.0), f.forward, width, nose, chevron_thickness, color)
		s += chevron_spacing


## One fat curved arrow around the pen with a tapered tail, longer with more spin.
func _draw_spin_arrow(f: Flick) -> void:
	var middle := f.pen.def.length * 0.5 + spin_gap + spin_width * 0.5
	var speed := f.pen.def.launch_spin(_hint_power(f), f.lever)
	var strength := clampf(absf(speed) / full_arrow_spin, MIN_ARROW, 1.0) * signf(speed)
	var sweep := deg_to_rad(spin_sweep_deg) * strength
	# Centred on the far side of the pen, so the finger never covers it.
	var from := f.yaw - sweep * 0.5
	var center := f.origin + _layer(LAYER_SPIN)
	var head_length := spin_width * 1.8
	var head := FlickMath.direction(from + sweep)
	var tangent := FlickMath.direction(from + sweep + PI * 0.5 * signf(strength))
	_shapes.tapered_arc(center, middle, ink_width * 4.0, spin_width + ink_width * 2.0, from, from + sweep, spin_segments, Style.INK)
	_inked_arrow(f.origin + head * middle, tangent, head_length, spin_width * 2.4, Style.PAPER, LAYER_SPIN)
	_shapes.tapered_arc(center + _layer(1.0), middle, ink_width * 2.0, spin_width, from, from + sweep, spin_segments, Style.PAPER)


## The pen as it turns along the way: quiet lane-coloured ghosts, then a clear one where it stops.
func _draw_silhouettes(f: Flick) -> void:
	for i in silhouette_count:
		var distance := f.travel * float(i + 1) / silhouette_count
		if distance < f.start:
			continue
		var axis := FlickMath.direction(_yaw_at(f, distance)) * f.pen.def.length * 0.5
		var center := f.origin + f.forward * distance
		var width := f.pen.def.radius * 2.0
		if i == silhouette_count - 1:
			_inked_strip(center - axis, center + axis, width, Style.PAPER, LAYER_SILHOUETTE)
		else:
			var ghost_color := Style.shade(Style.RED) if distance > f.edge else Style.PURPLE
			_shapes.strip(center - axis + _layer(LAYER_SILHOUETTE), center + axis + _layer(LAYER_SILHOUETTE), width, ghost_color)


func _draw_star(reached: bool) -> void:
	var size := star_size * (1.0 if reached else 0.6)
	_star.position = _hit_point + _layer(LAYER_STAR)
	_star.begin()
	_star.star(Vector3.ZERO, size * 0.5 + ink_width, size + ink_width * 2.0, 8, 0.0, Style.INK)
	_star.star(_layer(1.0), size * 0.5, size, 8, 0.0, Style.YELLOW if reached else Style.PAPER)
	_star.finish()


func _layer(steps: float) -> Vector3:
	return Vector3.UP * lift * steps


func _inked_strip(from: Vector3, to: Vector3, width: float, color: Color, layer: float) -> void:
	var dir := (to - from).normalized()
	_shapes.strip(from - dir * ink_width + _layer(layer), to + dir * ink_width + _layer(layer), width + ink_width * 2.0, Style.INK)
	_shapes.strip(from + _layer(layer + 1.0), to + _layer(layer + 1.0), width, color)


func _inked_arrow(base: Vector3, dir: Vector3, length: float, width: float, color: Color, layer: float) -> void:
	_shapes.arrow_head(base - dir * ink_width + _layer(layer), dir, length + ink_width * 3.0, width + ink_width * 4.0, Style.INK)
	_shapes.arrow_head(base + _layer(layer + 1.0), dir, length, width, color)


func _yaw_at(f: Flick, distance: float) -> float:
	return f.pen.get_yaw() + FlickMath.turned_after(f.pen.def, distance, f.power01, f.lever, f.glide_mult)


## How far the pen centre slides before any part of it touches the opponent, or NO_HIT.
## Also remembers the touching point for the star.
func _first_contact(f: Flick, other: PenBody) -> float:
	if other == null or other.def == null or other.is_out:
		return NO_HIT
	var other_center := _flat(other.global_position)
	var other_half := _flat(other.get_forward()) * other.def.length * 0.5
	var touch := f.pen.def.radius + other.def.radius
	var limit := _flat(f.origin).distance_to(other_center) + other.def.length
	var s := 0.0
	while s < limit:
		var center := _flat(f.origin + f.forward * s)
		var half := _flat(FlickMath.direction(_yaw_at(f, minf(s, f.travel)))) * f.pen.def.length * 0.5
		var near := Geometry2D.get_closest_points_between_segments(
			center - half, center + half, other_center - other_half, other_center + other_half)
		if near[0].distance_to(near[1]) <= touch:
			var middle := (near[0] + near[1]) * 0.5
			_hit_point = Vector3(middle.x, 0.0, middle.y)
			return s
		s += SWEEP_STEP
	return NO_HIT


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
