class_name BotBrain
extends RefCounted
## Decides one bot turn. No state: give it the match, a profile and a random source and
## it returns a TurnCommand. It tries many shots, guesses what each would do using the
## same numbers the physics uses, and keeps the best one. If none is good it may move.

## Scoring weights. A clean ring-out is worth about 1.
const WEIGHT_RING_OUT := 0.75
const WEIGHT_CENTRED_HIT := 0.25
const WEIGHT_SELF_RISK := 1.5
## Aim to push this many times further than needed, because the estimate is only rough.
const PUSH_SAFETY := 1.5
## A shot that misses is only worth how well it turns the pen towards the opponent.
const MISS_SCORE := -0.1
const WEIGHT_FACING := 0.3
## Extra room (units) the bot wants between its stopping point and the edge.
const EDGE_COMFORT := 0.6
const WEAKEST_POWER := 0.0
const PROP_LAYER_MASK := 1 << 2
## Reposition search: distances (units, tip to opponent) and how much of the arc to use.
const REPOSITION_GAPS: Array[float] = [1.0, 1.6, 2.4]
const REPOSITION_ANGLES := 9
const REPOSITION_ARC_USE := 0.8


## The best turn this bot can think of.
static func decide(match_controller: MatchController, player: int, profile: BotProfile, rng: RandomNumberGenerator) -> TurnCommand:
	var best := _best_shot(match_controller, player, profile)
	if best.score < profile.good_shot_score and match_controller.can_reposition(player) \
			and rng.randf() < profile.reposition_willingness:
		var spot := _best_reposition(match_controller, player)
		if spot.is_finite():
			return TurnCommand.reposition(player, spot)
	return _with_error(player, best, profile, rng)


## Same as decide() but never repositions.
static func decide_attack(match_controller: MatchController, player: int, profile: BotProfile, rng: RandomNumberGenerator) -> TurnCommand:
	return _with_error(player, _best_shot(match_controller, player, profile), profile, rng)


static func _with_error(player: int, shot: Shot, profile: BotProfile, rng: RandomNumberGenerator) -> TurnCommand:
	var error := deg_to_rad(profile.aim_error_deg)
	var yaw := shot.yaw + clampf(rng.randfn(0.0, error * 0.5), -error, error)
	var power := shot.power * (1.0 + rng.randf_range(-profile.power_error, profile.power_error))
	return TurnCommand.attack(player, yaw, power)


static func _best_shot(match_controller: MatchController, player: int, profile: BotProfile) -> Shot:
	var me := match_controller.get_pen(player)
	var foe := match_controller.get_pen(match_controller.get_opponent_index(player))
	var base_yaw := match_controller.get_turn_base_yaw(player)
	var arc := deg_to_rad(me.def.turn_arc_deg)
	var yaws: Array[float] = [match_controller.clamp_aim_yaw(player, _yaw_towards(me.global_position, foe.global_position))]
	for i in profile.yaw_samples:
		yaws.append(base_yaw + lerpf(-arc, arc, float(i) / float(profile.yaw_samples - 1)))
	var best := Shot.new()
	for yaw in yaws:
		var line := _read_line(match_controller, me, foe, yaw)
		for p in profile.power_samples:
			var power := lerpf(WEAKEST_POWER, 1.0, float(p) / float(profile.power_samples - 1))
			var score := _score_shot(match_controller, me, foe, line, power, profile.caution)
			if score > best.score:
				best.score = score
				best.yaw = yaw
				best.power = power
	return best


## Everything about a direction that does not depend on power.
static func _read_line(match_controller: MatchController, me: PenBody, foe: PenBody, yaw: float) -> ShotLine:
	var line := ShotLine.new()
	var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var to_foe := foe.global_position - me.global_position
	to_foe.y = 0.0
	var along := to_foe.dot(dir)
	var foe_side_on := absf(foe.get_forward().cross(dir).y)
	var reach := me.def.radius + foe.def.radius + foe.def.length * 0.5 * foe_side_on
	line.centring = clampf(1.0 - absf(to_foe.cross(dir).y) / reach, 0.0, 1.0)
	line.contact_distance = maxf(along - me.def.length * 0.5 - foe.def.radius, 0.0)
	line.my_edge = match_controller.arena.distance_to_edge(me.global_position, dir)
	line.foe_edge = match_controller.arena.distance_to_edge(foe.global_position, dir)
	line.facing_error = absf(angle_difference(yaw, _yaw_towards(me.global_position, foe.global_position))) / PI
	line.is_hit = along > 0.0 and line.centring > 0.0 \
			and not _is_blocked(match_controller, me, dir, line.contact_distance + me.def.length * 0.5)
	return line


static func _score_shot(match_controller: MatchController, me: PenBody, foe: PenBody, line: ShotLine, power: float, caution: float) -> float:
	var travel := me.predicted_travel_distance(power)
	var safe_edge := line.my_edge - EDGE_COMFORT
	var miss_risk := _overshoot(travel, safe_edge)
	if not line.is_hit or travel <= line.contact_distance:
		return MISS_SCORE - WEIGHT_FACING * line.facing_error - WEIGHT_SELF_RISK * caution * miss_risk
	# With linear damping, speed drops in proportion to the distance already covered.
	var speed_left := 1.0 - line.contact_distance / travel
	var closing := me.def.launch_speed(power) * speed_left
	var push := _estimated_push(match_controller, me, foe, closing)
	var ring_out := clampf(push * (0.5 + 0.5 * line.centring) / maxf(line.foe_edge * PUSH_SAFETY, 0.1), 0.0, 1.0)
	var after_hit := line.contact_distance + (travel - line.contact_distance) * me.def.recoil_keep
	# An off-centre aim may miss, so trust the hit only as far as it is centred.
	var risk := lerpf(miss_risk, _overshoot(after_hit, safe_edge), line.centring)
	return WEIGHT_RING_OUT * ring_out + WEIGHT_CENTRED_HIT * line.centring - WEIGHT_SELF_RISK * caution * risk


## Rough slide distance of the opponent after being hit at `closing` speed.
static func _estimated_push(match_controller: MatchController, me: PenBody, foe: PenBody, closing: float) -> float:
	var tuning := match_controller.physics
	var strength := me.def.power * me.def.tip_bonus / foe.def.resistance * sqrt(me.def.mass / foe.def.mass)
	var speed := closing * tuning.knockback_bonus * strength * match_controller.rage_multiplier()
	return foe.slide_distance(minf(speed, tuning.max_pen_speed))


## 0 = stops safely before `limit`, 1 = ends well past it.
static func _overshoot(distance: float, limit: float) -> float:
	return clampf((distance - limit) / EDGE_COMFORT, 0.0, 1.0)


static func _is_blocked(match_controller: MatchController, me: PenBody, dir: Vector3, distance: float) -> bool:
	var from := me.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * distance, PROP_LAYER_MASK)
	return not match_controller.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## A legal spot from which the opponent sits between this pen and a nearby edge.
## Returns Vector3.INF when there is none.
static func _best_reposition(match_controller: MatchController, player: int) -> Vector3:
	var me := match_controller.get_pen(player)
	var foe := match_controller.get_pen(match_controller.get_opponent_index(player))
	var arc := deg_to_rad(me.def.turn_arc_deg) * REPOSITION_ARC_USE
	var best := Vector3.INF
	var best_score := -INF
	for i in REPOSITION_ANGLES:
		var yaw := me.get_yaw() + lerpf(-arc, arc, float(i) / float(REPOSITION_ANGLES - 1))
		var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
		var foe_edge := match_controller.arena.distance_to_edge(foe.global_position, dir)
		for gap in REPOSITION_GAPS:
			var spot := foe.global_position - dir * (gap + me.def.length)
			spot.y = me.global_position.y
			# Short push for them, plenty of table behind us in case they hit back.
			var room_behind := match_controller.arena.distance_to_edge(spot, -dir)
			var score := minf(room_behind, foe_edge) * 0.5 - foe_edge
			if score > best_score and match_controller.validate_command(TurnCommand.reposition(player, spot)) == "":
				best_score = score
				best = spot
	return best


static func _yaw_towards(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


## A candidate attack.
class Shot:
	var yaw: float = 0.0
	var power: float = 0.0
	var score: float = -INF


## What lies along one aim direction.
class ShotLine:
	var is_hit: bool = false
	## 1 = through the opponent's middle, 0 = only just touching.
	var centring: float = 0.0
	var contact_distance: float = 0.0
	var my_edge: float = 0.0
	var foe_edge: float = 0.0
	## 0 = pointing at the opponent, 1 = pointing away.
	var facing_error: float = 0.0
