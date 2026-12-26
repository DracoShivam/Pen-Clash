class_name AimPreview
extends Node3D
## In-world aiming help, painted flat on the table: the allowed turn arc, the path the
## shot will take (RED once it leaves the table) and a star where it meets the opponent.

@export_group("Turn arc")
## Gap between the pen's ends and the arc.
@export_range(0.0, 2.0, 0.05) var arc_gap: float = 0.5
@export_range(0.02, 0.6, 0.01) var arc_width: float = 0.13
## Length of the end stops across the arc.
@export_range(0.1, 1.5, 0.05) var stop_length: float = 0.5
@export_range(4, 96, 1) var arc_segments: int = 40

@export_group("Trajectory")
## Chevron size across and along the path.
@export_range(0.1, 1.5, 0.01) var chevron_width: float = 0.42
@export_range(0.05, 1.0, 0.01) var chevron_length: float = 0.24
@export_range(0.2, 3.0, 0.05) var chevron_spacing: float = 0.7
## Speed the chevrons crawl forward (units/s).
@export_range(0.0, 5.0, 0.1) var chevron_scroll_speed: float = 1.4
## Thin dots that extend the aim line to the edge, even with no pull.
@export_range(0.02, 0.4, 0.01) var guide_width: float = 0.08
@export_range(0.1, 2.0, 0.05) var guide_spacing: float = 0.45
@export_range(0.1, 2.0, 0.05) var arrow_size: float = 0.6

@export_group("Hit marker")
@export_range(0.1, 2.0, 0.05) var star_size: float = 0.55
@export_range(0.0, 10.0, 0.1) var star_spin_speed: float = 2.5

@export_group("Drawing")
## Ink border around every shape.
@export_range(0.0, 0.2, 0.005) var ink_width: float = 0.05
## Height above the table, so shapes do not flicker into it.
@export_range(0.001, 0.1, 0.001) var lift: float = 0.015

const SWEEP_STEP := 0.05

var _shapes := FlatShapeMesh.new()
var _time: float = 0.0


func _ready() -> void:
	add_child(_shapes)
	visible = false


func _process(delta: float) -> void:
	_time += delta


## Redraws everything for the current aim. power01 is 0 when the bow is not pulled.
func show_aim(match_controller: MatchController, player_index: int, yaw: float, power01: float) -> void:
	var pen := match_controller.get_pen(player_index)
	if pen == null or pen.def == null or Config.is_headless():
		return
	visible = true
	var origin := pen.global_position
	origin.y = lift
	_shapes.begin()
	_draw_arc(match_controller, player_index, pen, origin)
	_draw_path(match_controller, player_index, pen, origin, yaw, power01)
	_shapes.finish()


func hide_aim() -> void:
	visible = false


func _draw_arc(match_controller: MatchController, player_index: int, pen: PenBody, origin: Vector3) -> void:
	var half_arc := deg_to_rad(pen.def.turn_arc_deg)
	var base := match_controller.get_turn_base_yaw(player_index)
	var left := base + half_arc
	var right := base - half_arc
	var inner := pen.def.length * 0.5 + arc_gap
	var outer := inner + arc_width
	var ink_pad := ink_width / inner
	var up := Vector3.UP * lift
	_shapes.arc(origin, inner - ink_width, outer + ink_width, right - ink_pad, left + ink_pad, arc_segments, Style.INK)
	_shapes.arc(origin + up, inner, outer, right, left, arc_segments, Style.player_color(player_index))
	for stop_yaw: float in [left, right]:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, stop_yaw)
		var from := origin + dir * (inner + arc_width * 0.5 - stop_length * 0.5)
		_inked_strip(from, from + dir * stop_length, arc_width, Style.PAPER, 2.0)


func _draw_path(match_controller: MatchController, player_index: int, pen: PenBody, origin: Vector3, yaw: float, power01: float) -> void:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var tip := pen.def.length * 0.5
	var start := tip + arc_gap + arc_width * 2.0
	var edge := match_controller.arena.distance_to_edge(pen.global_position, dir)
	if is_inf(edge):
		edge = 0.0
	var hit := _first_contact(match_controller, player_index, pen, dir)
	var guide_end := minf(edge, hit) if hit >= 0.0 else edge
	var travel := pen.predicted_travel_distance(power01) if power01 > 0.0 else 0.0
	var reach := tip + travel
	var s := start if travel == 0.0 else maxf(start, reach + arrow_size + guide_spacing)
	while s < guide_end:
		_inked_strip(origin + dir * s, origin + dir * (s + guide_width * 2.0), guide_width, Style.PAPER, 0.0)
		s += guide_spacing
	if travel > 0.0:
		_draw_chevrons(origin, dir, start, reach, edge)
	if hit >= 0.0 and hit <= edge:
		var reached := travel > 0.0 and reach >= hit
		var size := star_size * (1.0 if reached else 0.6)
		var spin := _time * star_spin_speed
		var center := origin + dir * hit + Vector3.UP * lift * 6.0
		_shapes.star(center, size * 0.5 + ink_width, size + ink_width * 2.0, 8, spin, Style.INK)
		_shapes.star(center + Vector3.UP * lift, size * 0.5, size, 8, spin,
			Style.YELLOW if reached else Style.PAPER)


## Chevrons crawling forward from the tip to where the pen will stop.
func _draw_chevrons(origin: Vector3, dir: Vector3, start: float, reach: float, edge: float) -> void:
	var s := start + fmod(_time * chevron_scroll_speed, chevron_spacing)
	while s < reach - arrow_size:
		_inked_chevron(origin + dir * s, dir, Style.RED if s > edge else Style.YELLOW)
		s += chevron_spacing
	var end_color := Style.RED if reach > edge else Style.YELLOW
	_inked_arrow(origin + dir * maxf(reach - arrow_size, start), dir, arrow_size, arrow_size, end_color, 1.0)


func _inked_chevron(at: Vector3, dir: Vector3, color: Color) -> void:
	var up := Vector3.UP * lift
	_shapes.chevron(at - dir * ink_width * 1.5 + up, dir, chevron_width + ink_width * 3.0, chevron_length + ink_width * 3.0, Style.INK)
	_shapes.chevron(at + up * 2.0, dir, chevron_width, chevron_length, color)


func _inked_strip(from: Vector3, to: Vector3, width: float, color: Color, layer: float) -> void:
	var dir := (to - from).normalized()
	var base := Vector3.UP * lift * layer
	_shapes.strip(from - dir * ink_width + base, to + dir * ink_width + base, width + ink_width * 2.0, Style.INK)
	_shapes.strip(from + base + Vector3.UP * lift, to + base + Vector3.UP * lift, width, color)


func _inked_arrow(base: Vector3, dir: Vector3, length: float, width: float, color: Color, layer: float) -> void:
	var up := Vector3.UP * lift * layer
	_shapes.arrow_head(base - dir * ink_width + up, dir, length + ink_width * 3.0, width + ink_width * 4.0, Style.INK)
	_shapes.arrow_head(base + up + Vector3.UP * lift, dir, length, width, color)


## Distance from the pen centre, along the aim, where the tip first touches the opponent. -1 = never.
func _first_contact(match_controller: MatchController, player_index: int, pen: PenBody, dir: Vector3) -> float:
	var other := match_controller.get_pen(match_controller.get_opponent_index(player_index))
	if other == null or other.def == null or other.is_out:
		return -1.0
	var from := _flat(pen.global_position)
	var flat_dir := Vector2(dir.x, dir.z)
	var half := _flat(other.get_forward()) * other.def.length * 0.5
	var center := _flat(other.global_position)
	var touch := pen.def.radius + other.def.radius
	var s := pen.def.length * 0.5
	var limit := from.distance_to(center) + other.def.length
	while s < limit:
		var p := from + flat_dir * s
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, center - half, center + half)) <= touch:
			return s
		s += SWEEP_STEP
	return -1.0


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
