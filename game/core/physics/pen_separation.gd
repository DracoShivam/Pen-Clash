class_name PenSeparation
extends RefCounted
## Un-stick safety net: after a shot has settled, pens lying against each other get a
## small push apart so no turn ever starts with pens glued together.


## Pushes apart every pair of resting pens closer than tuning.unstick_gap (surface to surface).
## Avoids pushing a pen over the edge when it can. Returns true if anything was pushed.
static func nudge_apart(pens: Array[PenBody], tuning: PhysicsTuning) -> bool:
	var nudged := false
	for i in pens.size():
		for j in range(i + 1, pens.size()):
			if pens[i].is_out or pens[j].is_out:
				continue
			if surface_gap(pens[i], pens[j]) < tuning.unstick_gap:
				_push_pair(pens[i], pens[j], tuning)
				nudged = true
	return nudged


## Empty space between two pens' bodies (negative when they overlap).
static func surface_gap(pen_a: PenBody, pen_b: PenBody) -> float:
	var points := _closest_points(pen_a, pen_b)
	return points[0].distance_to(points[1]) - pen_a.def.radius - pen_b.def.radius


static func _push_pair(pen_a: PenBody, pen_b: PenBody, tuning: PhysicsTuning) -> void:
	var dir := ImpactSolver.direction_between(pen_a, pen_b, _closest_points(pen_a, pen_b))
	var speed := tuning.unstick_push_speed
	var room_a := _spare_room(pen_a, -dir, speed)
	var room_b := _spare_room(pen_b, dir, speed)
	# If one side would go over the edge, only the pen with more room moves.
	if room_a > 0.0 or room_a >= room_b:
		pen_a.linear_velocity -= dir * speed
	if room_b > 0.0 or room_b > room_a:
		pen_b.linear_velocity += dir * speed


## Table left over after the push has played out (negative = it would fall off).
static func _spare_room(pen: PenBody, dir: Vector3, speed: float) -> float:
	if pen.arena == null:
		return INF
	return pen.arena.distance_to_edge(pen.global_position, dir) - pen.slide_distance(speed)


static func _closest_points(pen_a: PenBody, pen_b: PenBody) -> PackedVector3Array:
	var a := pen_a.get_core_segment()
	var b := pen_b.get_core_segment()
	return Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
