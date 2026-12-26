class_name ImpactSolver
extends RefCounted
## The arcade layer on top of the physics engine: decides who hit whom, how far the
## victim flies, how it spins, and tells the rest of the game through Events.impact.
## All strengths come from PhysicsTuning (shared) and PenDef (per pen).


## Pens within this alignment (dot product) of each other touch along their sides, not at a point.
const SIDE_BY_SIDE_DOT := 0.985


## Resolves pen-vs-pen contact once per hit. Safe to call from both pens and every tick.
## Speeds are measured at the touching spot, so the whipping end of a spinning pen hits hardest.
static func resolve_pen_hit(pen_a: PenBody, pen_b: PenBody) -> void:
	var tuning := pen_a.tuning
	var points := touch_points(pen_a, pen_b)
	var contact := (points[0] + points[1]) * 0.5
	contact.y = (pen_a.global_position.y + pen_b.global_position.y) * 0.5
	var normal := direction_between(pen_a, pen_b, points)
	var speed_a := pen_a.approach_velocity_at(contact).dot(normal)
	var speed_b := -pen_b.approach_velocity_at(contact).dot(normal)
	var closing := speed_a + speed_b
	if closing <= 0.0 or not pen_a.claim_hit(pen_b):
		return
	# Whichever pen reports the hit first, start from what the engine made of it for both.
	_read_engine_velocity(pen_a)
	_read_engine_velocity(pen_b)
	var a_attacks := speed_a > speed_b or (speed_a == speed_b and pen_a.player_index < pen_b.player_index)
	var attacker := pen_a if a_attacks else pen_b
	var victim := pen_b if attacker == pen_a else pen_a
	if attacker == pen_b:
		normal = -normal
	if closing >= tuning.min_impact_speed:
		_apply_knockback(attacker, victim, normal, closing, contact)
	_force_apart(attacker, victim, normal)


## Pen bumps an obstacle: reports the impact and gives loose props a little extra shove.
static func resolve_prop_hit(pen: PenBody, prop: CollisionObject3D, contact: Vector3, contact_normal: Vector3) -> void:
	var tuning := pen.tuning
	var normal := _flat(contact_normal)
	var velocity := pen.approach_velocity_at(contact)
	var closing := absf(velocity.dot(normal))
	if closing < tuning.min_impact_speed or not pen.claim_hit(prop):
		return
	var travel := _flat(velocity)
	var body := prop as RigidBody3D
	if body and not body.freeze:
		body.apply_central_impulse(travel * closing * pen.def.mass * tuning.prop_shove_bonus)
	_report(&"prop", contact, -travel, travel, closing, pen, null, false)


## A pen that went over the edge has hit the floor.
static func report_landing(pen: PenBody, contact: Vector3) -> void:
	var speed := pen.approach_velocity.length()
	_report(&"land", contact, Vector3.UP, _flat(pen.approach_velocity), speed, pen, null, false)


## Where two pens touch (or come closest): [point on pen_a's core line, point on pen_b's].
## Pens lying side by side touch in the middle of the stretch they share.
static func touch_points(pen_a: PenBody, pen_b: PenBody) -> PackedVector3Array:
	var a := pen_a.get_core_segment()
	var b := pen_b.get_core_segment()
	var axis := pen_a.get_forward()
	if absf(axis.dot(pen_b.get_forward())) >= SIDE_BY_SIDE_DOT:
		var middle_a := (a[0] + a[1]) * 0.5
		var middle_b := (b[0] + b[1]) * 0.5
		var offset := (middle_b - middle_a).dot(axis)
		var reach_a := a[0].distance_to(a[1]) * 0.5
		var reach_b := b[0].distance_to(b[1]) * 0.5
		var shared_from := maxf(-reach_a, offset - reach_b)
		var shared_to := minf(reach_a, offset + reach_b)
		if shared_to > shared_from:
			var along := (shared_from + shared_to) * 0.5
			return PackedVector3Array([middle_a + axis * along, middle_b + axis * (along - offset)])
	return Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])


## Flat direction from pen_a to pen_b at their touching points (centre to centre when they overlap).
static func direction_between(pen_a: PenBody, pen_b: PenBody, points: PackedVector3Array) -> Vector3:
	var dir := _flat(points[1] - points[0])
	if dir == Vector3.ZERO:
		dir = _flat(pen_b.global_position - pen_a.global_position)
	return dir if dir != Vector3.ZERO else pen_a.get_forward()


## A pen's node only learns its new velocity right before its own physics callback, so the
## other pen may still show the one from before the collision.
static func _read_engine_velocity(pen: PenBody) -> void:
	pen.linear_velocity = PhysicsServer3D.body_get_direct_state(pen.get_rid()).linear_velocity


static func _apply_knockback(attacker: PenBody, victim: PenBody, normal: Vector3, closing: float, contact: Vector3) -> void:
	var tuning := attacker.tuning
	var strength := clampf(closing / tuning.impact_speed_for_max, 0.0, 1.0)
	var travel := _flat(attacker.approach_velocity_at(contact))
	var spear_hit := _is_spear_hit(attacker, contact)

	var push_dir := travel.lerp(normal, tuning.normal_vs_travel_blend).normalized()
	var matchup := attacker.def.power * sqrt(attacker.def.mass / victim.def.mass) / victim.def.resistance
	matchup *= attacker.def.tip_bonus if spear_hit else 1.0
	var push := push_dir * closing * tuning.knockback_bonus * matchup * attacker.rage
	# The engine's own bounce is already in linear_velocity; the soft cap covers both.
	var gained := victim.linear_velocity - victim.approach_velocity + push
	gained = _soften(gained, tuning.knockback_soft_cap * sqrt(matchup) * attacker.rage)
	var victim_velocity := victim.approach_velocity + gained
	victim_velocity.y = tuning.upward_pop * strength if strength > tuning.pop_threshold else 0.0
	victim.linear_velocity = victim_velocity.limit_length(tuning.max_pen_speed)

	# Off-centre hits twirl both pens.
	var twirl := closing * tuning.spin_per_speed
	var victim_spin := _off_centre(victim, contact, push_dir) * twirl * attacker.def.spin_on_hit / victim.def.resistance
	_set_spin(victim, victim.approach_spin + victim_spin)
	var recoil_spin := _off_centre(attacker, contact, -push_dir) * twirl * tuning.attacker_spin_reaction / attacker.def.resistance
	_set_spin(attacker, attacker.approach_spin * tuning.attacker_spin_keep + recoil_spin)

	# Square hits cost the attacker speed (recoil_keep); glancing hits barely slow it.
	var squareness := absf(_flat(attacker.approach_velocity).dot(normal))
	attacker.linear_velocity = attacker.approach_velocity * lerpf(1.0, attacker.def.recoil_keep, squareness)
	attacker.linear_velocity.y = 0.0

	_report(&"pen", contact, normal, travel, closing, attacker, victim, spear_hit)


## How far from a pen's middle it was pushed, as turning leverage: 0 = dead centre, +/-1 = square on an end.
static func _off_centre(pen: PenBody, contact: Vector3, push_dir: Vector3) -> float:
	var lever := contact - pen.global_position
	return clampf(lever.cross(push_dir).y / (pen.def.length * 0.5), -1.0, 1.0)


static func _set_spin(pen: PenBody, spin: float) -> void:
	pen.angular_velocity = Vector3.UP * clampf(spin, -pen.tuning.max_spin, pen.tuning.max_spin)


## Diminishing returns: small knockbacks pass unchanged, huge ones level off at `cap` (0 = no cap).
static func _soften(velocity: Vector3, cap: float) -> Vector3:
	if cap <= 0.0:
		return velocity
	return velocity.normalized() * cap * tanh(velocity.length() / cap)


## Never let two pens leave a hit slower than min_separation_speed. The lighter pen gives way more.
static func _force_apart(attacker: PenBody, victim: PenBody, normal: Vector3) -> void:
	var parting := (victim.linear_velocity - attacker.linear_velocity).dot(normal)
	var missing := attacker.tuning.min_separation_speed - parting
	if missing <= 0.0:
		return
	var victim_share := attacker.def.mass / (attacker.def.mass + victim.def.mass)
	victim.linear_velocity += normal * missing * victim_share
	attacker.linear_velocity -= normal * missing * (1.0 - victim_share)


## The rare spear: sliding along its own length (either end first) and connecting with the leading end.
static func _is_spear_hit(attacker: PenBody, contact: Vector3) -> bool:
	var heading := _flat(attacker.approach_velocity)
	if absf(attacker.get_forward().dot(heading)) < attacker.tuning.tip_hit_alignment:
		return false
	return (contact - attacker.global_position).dot(heading) >= attacker.def.length * 0.5 * attacker.tuning.tip_zone


static func _report(kind: StringName, contact: Vector3, normal: Vector3, travel: Vector3, speed: float, attacker: PenBody, victim: PenBody, spear_hit: bool) -> void:
	var info := ImpactInfo.new()
	info.kind = kind
	info.position = contact
	info.normal = normal
	info.direction = travel
	info.strength = clampf(speed / attacker.tuning.impact_speed_for_max, 0.0, 1.0)
	info.is_tip_hit = spear_hit
	info.attacker_index = attacker.player_index
	info.victim_index = victim.player_index if victim else -1
	Events.impact.emit(info)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()
