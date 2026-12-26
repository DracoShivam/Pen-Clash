class_name ImpactSolver
extends RefCounted
## The arcade layer on top of the physics engine: decides who hit whom, how far the
## victim flies, how it spins, and tells the rest of the game through Events.impact.
## All strengths come from PhysicsTuning (shared) and PenDef (per pen).


## Resolves pen-vs-pen contact once per hit. Safe to call from both pens and every tick.
static func resolve_pen_hit(pen_a: PenBody, pen_b: PenBody) -> void:
	var tuning := pen_a.tuning
	var seg_a := pen_a.get_core_segment()
	var seg_b := pen_b.get_core_segment()
	var points := Geometry3D.get_closest_points_between_segments(seg_a[0], seg_a[1], seg_b[0], seg_b[1])
	var normal := direction_between(pen_a, pen_b, points)
	var speed_a := pen_a.approach_velocity.dot(normal)
	var speed_b := -pen_b.approach_velocity.dot(normal)
	var closing := speed_a + speed_b
	if closing <= 0.0 or not pen_a.claim_hit(pen_b):
		return
	var attacker := pen_a if speed_a >= speed_b else pen_b
	var victim := pen_b if attacker == pen_a else pen_a
	if attacker == pen_b:
		normal = -normal
	if closing >= tuning.min_impact_speed:
		var contact := (points[0] + points[1]) * 0.5
		contact.y = attacker.global_position.y
		_apply_knockback(attacker, victim, normal, closing, contact)
	_force_apart(attacker, victim, normal)


## Pen bumps an obstacle: reports the impact and gives loose props a little extra shove.
static func resolve_prop_hit(pen: PenBody, prop: CollisionObject3D, contact: Vector3, contact_normal: Vector3) -> void:
	var tuning := pen.tuning
	var normal := _flat(contact_normal)
	var closing := absf(pen.approach_velocity.dot(normal))
	if closing < tuning.min_impact_speed or not pen.claim_hit(prop):
		return
	var travel := _flat(pen.approach_velocity)
	var body := prop as RigidBody3D
	if body and not body.freeze:
		body.apply_central_impulse(travel * closing * pen.def.mass * tuning.prop_shove_bonus)
	_report(&"prop", contact, -travel, travel, closing, pen, null, false)


## A pen that went over the edge has hit the floor.
static func report_landing(pen: PenBody, contact: Vector3) -> void:
	var speed := pen.approach_velocity.length()
	_report(&"land", contact, Vector3.UP, _flat(pen.approach_velocity), speed, pen, null, false)


## Flat direction from pen_a to pen_b at their closest points (centre to centre when they overlap).
static func direction_between(pen_a: PenBody, pen_b: PenBody, closest: PackedVector3Array) -> Vector3:
	var dir := _flat(closest[1] - closest[0])
	if dir == Vector3.ZERO:
		dir = _flat(pen_b.global_position - pen_a.global_position)
	return dir if dir != Vector3.ZERO else pen_a.get_forward()


static func _apply_knockback(attacker: PenBody, victim: PenBody, normal: Vector3, closing: float, contact: Vector3) -> void:
	var tuning := attacker.tuning
	var strength := clampf(closing / tuning.impact_speed_for_max, 0.0, 1.0)
	var travel := _flat(attacker.approach_velocity)
	var tip_hit := _is_tip_hit(attacker, travel, contact)

	var push_dir := travel.lerp(normal, tuning.normal_vs_travel_blend).normalized()
	var matchup := attacker.def.power * sqrt(attacker.def.mass / victim.def.mass) / victim.def.resistance
	matchup *= attacker.def.tip_bonus if tip_hit else 1.0
	var push := push_dir * closing * tuning.knockback_bonus * matchup * attacker.rage
	# The engine's own bounce is already in linear_velocity; the soft cap covers both.
	var gained := victim.linear_velocity - victim.approach_velocity + push
	gained = _soften(gained, tuning.knockback_soft_cap * sqrt(matchup) * attacker.rage)
	var victim_velocity := victim.approach_velocity + gained
	victim_velocity.y = tuning.upward_pop * strength if strength > tuning.pop_threshold else 0.0
	victim.linear_velocity = victim_velocity.limit_length(tuning.max_pen_speed)

	# How far from the victim's middle the hit landed: 0 = dead centre, +/-1 = at an end.
	var lever := contact - victim.global_position
	var off_centre := clampf(lever.cross(push_dir).y / (victim.def.length * 0.5), -1.0, 1.0)
	var spin := off_centre * closing * tuning.spin_per_speed * attacker.def.spin_on_hit / victim.def.resistance
	victim.angular_velocity = Vector3(0.0, clampf(victim.angular_velocity.y + spin, -tuning.max_spin, tuning.max_spin), 0.0)

	# Head-on hits cost the attacker speed (recoil_keep); glancing hits barely slow it.
	var head_on := absf(travel.dot(normal))
	attacker.linear_velocity = attacker.approach_velocity * lerpf(1.0, attacker.def.recoil_keep, head_on)
	attacker.linear_velocity.y = 0.0

	_report(&"pen", contact, normal, travel, closing, attacker, victim, tip_hit)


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


static func _is_tip_hit(attacker: PenBody, travel: Vector3, contact: Vector3) -> bool:
	var forward := attacker.get_forward()
	if forward.dot(travel) < attacker.tuning.tip_hit_alignment:
		return false
	var along := (contact - attacker.global_position).dot(forward)
	return along >= attacker.def.length * 0.5 * attacker.tuning.tip_zone


static func _report(kind: StringName, contact: Vector3, normal: Vector3, travel: Vector3, speed: float, attacker: PenBody, victim: PenBody, tip_hit: bool) -> void:
	var info := ImpactInfo.new()
	info.kind = kind
	info.position = contact
	info.normal = normal
	info.direction = travel
	info.strength = clampf(speed / attacker.tuning.impact_speed_for_max, 0.0, 1.0)
	info.is_tip_hit = tip_hit
	info.attacker_index = attacker.player_index
	info.victim_index = victim.player_index if victim else -1
	Events.impact.emit(info)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()
