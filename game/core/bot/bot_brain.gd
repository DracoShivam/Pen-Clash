class_name BotBrain
extends RefCounted
## Decides one bot turn. No state: give it the match, a profile and a random source and
## it returns a TurnCommand. It tries many flicks, guesses what each would do using the
## same numbers the physics uses, and keeps the best one. If none is good it may move.
##
## A pen keeps its facing when flicked, so what matters is the lane it sweeps: side-on
## that lane is as wide as the pen is long, end-first it is a narrow spear. Flicked near an
## end while side-on, it whirls: a wide sweep with a fast far end, at the cost of distance.

## Scoring weights. A clean, certain ring-out is worth about 1.
const WEIGHT_RING_OUT := 0.75
const WEIGHT_CENTRED_HIT := 0.25
const WEIGHT_SELF_RISK := 2.0
## Score bonus for whirling shots when the bot is in the mood (BotProfile.end_flick_taste).
const END_FLICK_BONUS := 0.3
const MISS_SCORE := -0.1
## Hitting a prop first is worse than a plain miss: the pen bounces who knows where.
const BLOCKED_SCORE := -0.5
## How much of a planned square, braking hit to count on (0 = assume every hit is glancing).
const SQUARE_HIT_TRUST := 0.7
## Aim to push this many times further than needed, because the estimate is only rough.
const PUSH_SAFETY := 1.4
## A hit at the very end of the opponent still pushes it this fraction as far.
const OFF_CENTRE_PUSH := 0.6
## While nobody can be knocked out: a push over this fraction of the way to the edge is
## wasted, and a good push is worth this share of a ring-out.
const PROTECTED_PUSH_LIMIT := 0.9
const PROTECTED_PUSH_VALUE := 0.5
## The flick must be at least this off-centre (0..1) for the pen to count as whirling.
const WHIRL_LEVER := 0.5
## Share of a spinning pen's end speed that adds to the hit on average.
const SPIN_HIT_SHARE := 0.5
## Directions tried: this far (radians) either side of straight at the opponent.
const AIM_FAN := 0.8
## Extra room (units) the bot wants between its stopping point and the edge.
const EDGE_COMFORT := 0.6
## Even a perfect aim gets this much sideways doubt (units), so wide lanes are preferred.
const BASE_DOUBT := 0.1
const PROP_LAYER_MASK := 1 << 2

## Reposition search: directions around the opponent, and gaps (units) left between pens.
const REPOSITION_DIRECTIONS := 16
const REPOSITION_GAPS: Array[float] = [1.0, 1.8, 2.6]
## This much table behind a pen counts as completely safe.
const SAFE_ROOM := 4.0
## How much better a new spot must be to be worth giving up an attack.
const REPOSITION_MIN_GAIN := 0.25


## The best turn this bot can think of.
static func decide(match_controller: MatchController, player: int, profile: BotProfile, rng: RandomNumberGenerator) -> TurnCommand:
	var best := _best_shot(match_controller, player, profile, rng)
	if best.score < profile.good_shot_score and match_controller.can_reposition(player) \
			and rng.randf() < profile.reposition_willingness:
		var spot := _best_reposition(match_controller, player)
		if spot.is_finite():
			return TurnCommand.reposition(player, spot)
	return _with_error(player, best, profile, rng)


## Same as decide() but never repositions.
static func decide_attack(match_controller: MatchController, player: int, profile: BotProfile, rng: RandomNumberGenerator) -> TurnCommand:
	return _with_error(player, _best_shot(match_controller, player, profile, rng), profile, rng)


static func _with_error(player: int, shot: Shot, profile: BotProfile, rng: RandomNumberGenerator) -> TurnCommand:
	var error := deg_to_rad(profile.aim_error_deg)
	var yaw := shot.yaw + clampf(rng.randfn(0.0, error * 0.5), -error, error)
	var power := shot.power * (1.0 + rng.randf_range(-profile.power_error, profile.power_error))
	return TurnCommand.attack(player, yaw, power, shot.spin)


# --- Attacking --------------------------------------------------------------------------

static func _best_shot(match_controller: MatchController, player: int, profile: BotProfile, rng: RandomNumberGenerator) -> Shot:
	var me := match_controller.get_pen(player)
	var foe := match_controller.get_pen(match_controller.get_opponent_index(player))
	var straight_yaw := match_controller.get_yaw_to_opponent(player)
	var whirl_bonus := END_FLICK_BONUS if rng.randf() < profile.end_flick_taste else 0.0
	var best := Shot.new()
	for flick_point in _flick_points(profile.spin_samples, rng):
		for i in profile.yaw_samples:
			var yaw := straight_yaw + lerpf(-AIM_FAN, AIM_FAN, float(i) / float(profile.yaw_samples - 1))
			var line := _read_line(match_controller, me, foe, yaw, flick_point, profile.aim_error_deg)
			var bonus := whirl_bonus * line.hit_chance if line.lever >= WHIRL_LEVER else 0.0
			for p in profile.power_samples:
				var power := float(p) / float(profile.power_samples - 1)
				var score := _score_shot(match_controller, me, foe, line, power, profile.caution) + bonus
				if score > best.score:
					best.score = score
					best.yaw = yaw
					best.power = power
					best.spin = flick_point
	return best


## Evenly spread flick points (-1 tail .. 1 tip), the middle first so ties stay simple.
## Which end is tried first is random, so the bot does not always whirl the same way.
static func _flick_points(count: int, rng: RandomNumberGenerator) -> PackedFloat64Array:
	var points := PackedFloat64Array([0.0])
	var per_side := floori(count / 2.0)
	var first_end := 1.0 if rng.randf() < 0.5 else -1.0
	for i in range(1, per_side + 1):
		var amount := first_end * float(i) / float(per_side)
		points.append(amount)
		points.append(-amount)
	return points


## Everything about a direction that does not depend on power.
static func _read_line(match_controller: MatchController, me: PenBody, foe: PenBody, yaw: float, flick_point: float, aim_error_deg: float) -> ShotLine:
	var line := ShotLine.new()
	var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var to_foe := foe.global_position - me.global_position
	to_foe.y = 0.0
	var along := to_foe.dot(dir)
	var off_line := absf(to_foe.cross(dir).y)
	# Same geometry as the physics: an end flick only whirls when square to the pen.
	line.lever = absf(flick_point) * absf(me.get_forward().cross(dir).y)
	# A spinning pen turns as it slides, so its lane grows towards its full length.
	var my_half_width := lerpf(_half_width(me, dir), me.def.length * 0.5, line.lever)
	var reach := my_half_width + _half_width(foe, dir)
	var doubt := BASE_DOUBT + absf(along) * tan(deg_to_rad(aim_error_deg))
	line.is_spear = absf(me.get_forward().dot(dir)) >= match_controller.physics.tip_hit_alignment
	line.centring = clampf(1.0 - off_line / reach, 0.0, 1.0)
	line.contact_distance = maxf(along - _half_depth(me, dir) - _half_depth(foe, dir), 0.0)
	line.my_edge = match_controller.arena.distance_to_edge(me.global_position, dir)
	line.foe_edge = match_controller.arena.distance_to_edge(foe.global_position, dir)
	line.is_blocked = _is_blocked(match_controller, me, yaw, my_half_width, line.contact_distance)
	if along > 0.0 and off_line < reach and not line.is_blocked:
		line.hit_chance = clampf((reach - off_line) / doubt, 0.0, 1.0)
	return line


static func _score_shot(match_controller: MatchController, me: PenBody, foe: PenBody, line: ShotLine, power: float, caution: float) -> float:
	var launch_speed := me.def.launch_speed(power, line.lever)
	var travel := me.slide_distance(launch_speed)
	var safe_edge := line.my_edge - EDGE_COMFORT
	var miss_risk := _overshoot(travel, safe_edge)
	if line.hit_chance <= 0.0 or travel <= line.contact_distance:
		return (BLOCKED_SCORE if line.is_blocked else MISS_SCORE) - WEIGHT_SELF_RISK * caution * miss_risk
	# With linear damping, speed drops in proportion to the distance already covered.
	var end_speed := absf(me.def.launch_spin(power, line.lever)) * me.def.length * 0.5
	var closing := (launch_speed + end_speed * SPIN_HIT_SHARE) * (1.0 - line.contact_distance / travel)
	var push := _estimated_push(match_controller, me, foe, closing, line.is_spear)
	var pushed := push * lerpf(OFF_CENTRE_PUSH, 1.0, line.centring) / maxf(line.foe_edge, 0.1)
	var ring_out := clampf(pushed / PUSH_SAFETY, 0.0, 1.0)
	if match_controller.is_knockout_protected:
		ring_out = pushed * PROTECTED_PUSH_VALUE if pushed <= PROTECTED_PUSH_LIMIT else 0.0
	# Square hits stop the attacker; glancing ones barely slow it down.
	var speed_kept := lerpf(1.0, me.def.recoil_keep, line.centring * SQUARE_HIT_TRUST)
	var after_hit := line.contact_distance + (travel - line.contact_distance) * speed_kept
	var risk := lerpf(miss_risk, _overshoot(after_hit, safe_edge), line.hit_chance)
	var gain := WEIGHT_RING_OUT * ring_out + WEIGHT_CENTRED_HIT * line.centring
	return gain * line.hit_chance - WEIGHT_SELF_RISK * caution * risk


## Rough slide distance of the opponent after being hit at `closing` speed.
static func _estimated_push(match_controller: MatchController, me: PenBody, foe: PenBody, closing: float, is_spear: bool) -> float:
	var tuning := match_controller.physics
	var rage := match_controller.rage_multiplier()
	var matchup := me.def.power / foe.def.resistance * sqrt(me.def.mass / foe.def.mass)
	if is_spear:
		matchup *= me.def.tip_bonus
	var speed := closing * tuning.knockback_bonus * matchup * rage
	# Same levelling-off as ImpactSolver.
	var cap := tuning.knockback_soft_cap * sqrt(matchup) * rage
	if cap > 0.0:
		speed = cap * tanh(speed / cap)
	return foe.slide_distance(minf(speed, tuning.max_pen_speed))


## 0 = stops safely before `limit`, 1 = ends well past it.
static func _overshoot(distance: float, limit: float) -> float:
	return clampf((distance - limit) / EDGE_COMFORT, 0.0, 1.0)


## Is any prop standing in the lane between this pen and the point of contact?
static func _is_blocked(match_controller: MatchController, me: PenBody, yaw: float, half_width: float, distance: float) -> bool:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var lane := BoxShape3D.new()
	lane.size = Vector3(half_width * 2.0, me.def.radius, distance + _half_depth(me, dir))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = lane
	query.transform = Transform3D(Basis(Vector3.UP, yaw), me.global_position + dir * lane.size.z * 0.5)
	query.collision_mask = PROP_LAYER_MASK
	return not match_controller.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Half the width of the lane a pen sweeps when moving along dir (big when side-on).
static func _half_width(pen: PenBody, dir: Vector3) -> float:
	return pen.def.radius + pen.def.length * 0.5 * absf(pen.get_forward().cross(dir).y)


## How far a pen sticks out ahead of its centre along dir (big when end-first).
static func _half_depth(pen: PenBody, dir: Vector3) -> float:
	return pen.def.radius + pen.def.length * 0.5 * absf(pen.get_forward().dot(dir))


# --- Repositioning ------------------------------------------------------------------------

## The best legal spot, or Vector3.INF if staying put is about as good.
static func _best_reposition(match_controller: MatchController, player: int) -> Vector3:
	var me := match_controller.get_pen(player)
	var foe := match_controller.get_pen(match_controller.get_opponent_index(player))
	var best := Vector3.INF
	var best_value := _spot_value(match_controller, me, foe, me.global_position) + REPOSITION_MIN_GAIN
	for i in REPOSITION_DIRECTIONS:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / float(REPOSITION_DIRECTIONS))
		for gap in REPOSITION_GAPS:
			var spot := foe.global_position - dir * (gap + _half_depth(me, dir) + _half_depth(foe, dir))
			spot.y = me.global_position.y
			if not match_controller.arena.is_over_table(spot):
				continue
			var value := _spot_value(match_controller, me, foe, spot)
			if value > best_value and match_controller.validate_command(TurnCommand.reposition(player, spot)) == "":
				best_value = value
				best = spot
	return best


## How good it is to stand at `spot` with the current facing. High when the opponent is
## between us and a close edge and we are side-on to them; low when an edge is close
## behind us, because they shoot next.
static func _spot_value(match_controller: MatchController, me: PenBody, foe: PenBody, spot: Vector3) -> float:
	var dir := foe.global_position - spot
	dir.y = 0.0
	dir = dir.normalized()
	var arena := match_controller.arena
	var threat := 1.0 - clampf(arena.distance_to_edge(foe.global_position, dir) / SAFE_ROOM, 0.0, 1.0)
	var exposure := 1.0 - clampf(arena.distance_to_edge(spot, -dir) / SAFE_ROOM, 0.0, 1.0)
	var side_on := absf(me.get_forward().cross(dir).y)
	return threat * (0.5 + 0.5 * side_on) - exposure


## A candidate attack.
class Shot:
	var yaw: float = 0.0
	var power: float = 0.0
	## Flick point along the pen, -1 tail .. 1 tip (TurnCommand.spin).
	var spin: float = 0.0
	var score: float = -INF


## What lies along one flick direction.
class ShotLine:
	## 0 = slides straight, 1 = whirls as fast as this pen can.
	var lever: float = 0.0
	## A prop is in the way.
	var is_blocked: bool = false
	## 0..1 chance to touch the opponent, given lane width and aim error.
	var hit_chance: float = 0.0
	## 1 = through the opponent's middle, 0 = only just touching.
	var centring: float = 0.0
	## End-first, so PenDef.tip_bonus applies.
	var is_spear: bool = false
	var contact_distance: float = 0.0
	var my_edge: float = 0.0
	var foe_edge: float = 0.0
