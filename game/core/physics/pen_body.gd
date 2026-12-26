class_name PenBody
extends RigidBody3D
## A pen on the table. Lies along its local Z axis, tip pointing to -Z (forward).
## A flick sends it in any direction without turning it: sideways sweep, end-first
## spear or a spinning helicopter. Glides with simple arcade damping; hits are resolved by ImpactSolver.
## Numbers come from PenDef (this pen) and PhysicsTuning (every pen).

## Centre crossed the table edge: the pen is doomed (emitted once).
signal ring_out(pen: PenBody)
## Dropped below the arena's fall height (emitted once).
signal fell(pen: PenBody)

const LAYER_TABLE := 1
const LAYER_PENS := 2
const LAYER_PROPS := 4
const LAYER_FLOOR := 8
const MAX_CONTACTS := 8
## Damping once a pen is over the edge: almost none, so it drops fast and tumbles.
const FALL_DAMP := 0.2
## A contact whose normal points up at least this much means the pen lies on top of something.
const ON_TOP_NORMAL := 0.7

var def: PenDef
var skin: SkinDef
var player_index: int = -1
## true once the pen has rung out or fallen this round.
var is_out: bool = false
var tuning: PhysicsTuning
## The rules of the match this pen plays in (settle speeds).
var rules: MatchRules
var arena: Arena
## The model node (may be null when headless).
var visual: Node3D
## Velocity just before the latest physics step, i.e. before the engine resolved any hit.
var approach_velocity: Vector3 = Vector3.ZERO
## Yaw spin (radians/s) just before the latest physics step.
var approach_spin: float = 0.0
## Sudden-death multiplier for the current shot; back to 1 once the pen stops.
var rage: float = 1.0

var _shape: CollisionShape3D
var _over_edge: bool = false
var _over_edge_time: float = 0.0
var _has_fallen: bool = false
var _has_landed: bool = false
var _is_puppet: bool = false
var _net_state: Array = []
## Game time (seconds) this pen has lived. Slows down with hit-stop, unlike the tick counter.
var _clock: float = 0.0
## Other object's instance id -> _clock time at which it may trigger an impact again.
var _hit_ready_time: Dictionary[int, float] = {}


## Builds collision + visuals from the def. Call once, before adding to the tree or right after.
func setup(p_def: PenDef, p_player_index: int, p_skin: SkinDef = null, p_tuning: PhysicsTuning = null, p_arena: Arena = null, p_rules: MatchRules = null) -> void:
	def = p_def
	player_index = p_player_index
	skin = p_skin if p_skin else p_def.default_skin
	tuning = p_tuning if p_tuning else Config.physics
	rules = p_rules if p_rules else Config.rules
	arena = p_arena
	name = "Pen%d" % player_index
	collision_layer = LAYER_PENS
	collision_mask = LAYER_TABLE | LAYER_PENS | LAYER_PROPS | LAYER_FLOOR
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = MAX_CONTACTS
	can_sleep = false
	# Only puppets are ever frozen; static keeps them exactly where the host says after a teleport.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.0
	_shape = CollisionShape3D.new()
	_shape.shape = CapsuleShape3D.new()
	_shape.rotation.x = PI * 0.5
	add_child(_shape)
	refresh_from_def()
	_set_flat_lock(true)
	position.y = def.radius
	if not Config.is_headless():
		_build_visual()
	if not Events.tuning_changed.is_connected(refresh_from_def):
		Events.tuning_changed.connect(refresh_from_def)


## Re-reads size, mass, bounce and glide from the PenDef (used by live tuning).
func refresh_from_def() -> void:
	var capsule := _shape.shape as CapsuleShape3D
	capsule.radius = def.radius
	capsule.height = maxf(def.length, def.radius * 2.0)
	mass = def.mass
	physics_material_override.bounce = def.bounce
	gravity_scale = tuning.gravity / float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_apply_damping()


## Flick the pen in the world direction `yaw` at pull amount 0..1. The pen keeps its facing.
## spin = where along the pen the finger hits: -1 tail end, 0 middle, +1 tip end.
## Square to the pen an end flick whirls it; along the pen it is a straight spear.
## rage_mult scales the knockback it deals.
func launch(yaw: float, power01: float, rage_mult: float = 1.0, spin: float = 0.0) -> void:
	var lever := flick_lever(yaw, spin)
	rage = rage_mult
	linear_velocity = Vector3.FORWARD.rotated(Vector3.UP, yaw) * def.launch_speed(power01, absf(lever))
	angular_velocity = Vector3.UP * def.launch_spin(power01, lever)
	approach_velocity = linear_velocity
	approach_spin = angular_velocity.y
	_hit_ready_time.clear()


## Teleport (reposition / round reset). Zeroes all motion and clears is_out.
## The height of pos is ignored: the pen always lies on the table top.
func place(pos: Vector3, yaw: float) -> void:
	is_out = false
	_over_edge = false
	_over_edge_time = 0.0
	_has_fallen = false
	_has_landed = false
	rage = 1.0
	_hit_ready_time.clear()
	collision_mask |= LAYER_TABLE | LAYER_PROPS
	_set_flat_lock(true)
	_apply_damping()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	approach_velocity = Vector3.ZERO
	approach_spin = 0.0
	var spot := Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, def.radius, pos.z))
	if is_inside_tree():
		global_transform = spot
		# Tell the physics engine now. Otherwise a move made by a button press is undone:
		# the engine reports the old spot back before it has heard about the new one.
		force_update_transform()
	else:
		transform = spot


## Heading in radians about +Y (0 looks towards -Z).
func get_yaw() -> float:
	return rotation.y


## Flat, normalised direction the tip points at.
func get_forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, get_yaw())


## The pen's core line [tip end, tail end], flat on the table. Add def.radius around it for the body.
func get_core_segment() -> PackedVector3Array:
	var reach := get_forward() * maxf(def.length * 0.5 - def.radius, 0.0)
	var centre := Vector3(global_position.x, 0.0, global_position.z)
	return PackedVector3Array([centre + reach, centre - reach])


## true when the pen is (nearly) motionless, per MatchRules settle speeds.
## A pen that went out counts as settled once it has fallen.
func is_settled() -> bool:
	if is_out:
		return _has_fallen
	var velocity := linear_velocity
	var spin := angular_velocity
	if _is_puppet and not _net_state.is_empty():
		velocity = _net_state[2]
		spin = _net_state[3]
	return velocity.length() < rules.settle_linear_speed and spin.length() < rules.settle_angular_speed


## Velocity (just before the latest step) of the spot on this pen at world_point.
## The far end of a spinning pen moves much faster than its middle.
func approach_velocity_at(world_point: Vector3) -> Vector3:
	return approach_velocity + (Vector3.UP * approach_spin).cross(world_point - global_position)


## Turning leverage (-1..1) of a flick at point `spin` along the pen (-1 tail, +1 tip) in direction `yaw`.
## Full at an end pushed square to the pen, zero when pushed along the pen. Positive = counter-clockwise from above.
func flick_lever(yaw: float, spin: float) -> float:
	var push := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	return clampf(spin, -1.0, 1.0) * get_forward().cross(push).y


## Rough slide distance for a flick with nothing in the way (aim preview, bot).
## lever = flick_lever(yaw, spin); passing the flick point itself assumes a square push.
func predicted_travel_distance(power01: float, lever: float = 0.0) -> float:
	return slide_distance(def.launch_speed(power01, absf(lever)))


## How far this pen slides on this table when it starts at the given speed.
func slide_distance(speed: float) -> float:
	var damp := maxf(def.linear_damp * _glide_mult(), 0.01)
	var brake := tuning.stop_brake * _glide_mult()
	if brake <= 0.0:
		return speed / damp
	return speed / damp - brake / (damp * damp) * log(1.0 + speed * damp / brake)


## Marks this pen as the active one (outline pop). Does nothing when there is no model.
func set_highlight(on: bool) -> void:
	if visual and visual.has_method(&"set_highlight"):
		visual.call(&"set_highlight", on)


## Has this object's hit cooldown run out? If so, starts it again for both sides of a pen pair.
func claim_hit(other: Node3D) -> bool:
	if _clock < float(_hit_ready_time.get(other.get_instance_id(), 0.0)):
		return false
	_hit_ready_time[other.get_instance_id()] = _clock + tuning.hit_cooldown
	if other is PenBody:
		var other_pen := other as PenBody
		other_pen._hit_ready_time[get_instance_id()] = other_pen._clock + tuning.hit_cooldown
	return true


## Network puppet mode: physics frozen, transform driven by apply_net_state().
func set_puppet(enabled: bool) -> void:
	_is_puppet = enabled
	_net_state = []
	freeze = enabled


## [position: Vector3, rotation: Quaternion, linear_velocity: Vector3, angular_velocity: Vector3, is_out: bool]
func get_net_state() -> Array:
	return [global_position, global_basis.get_rotation_quaternion(), linear_velocity, angular_velocity, is_out]


## Puppet only: the newest state from the host. The pen glides smoothly towards it.
func apply_net_state(state: Array) -> void:
	if not _is_puppet or state.size() < 5:
		return
	_net_state = state
	is_out = state[4]
	_has_fallen = is_out and arena != null and (state[0] as Vector3).y < arena.def.fall_y
	if global_position.distance_to(state[0]) > tuning.puppet_snap_distance:
		global_transform = Transform3D(Basis(state[1] as Quaternion), state[0])


func _process(delta: float) -> void:
	if not _is_puppet or _net_state.is_empty():
		return
	var weight := 1.0 - exp(-tuning.puppet_smoothing * delta)
	var turn := global_basis.get_rotation_quaternion().slerp(_net_state[1], weight)
	global_transform = Transform3D(Basis(turn), global_position.lerp(_net_state[0], weight))


func _physics_process(delta: float) -> void:
	_clock += delta
	if _is_puppet or arena == null or _has_fallen:
		return
	if not _over_edge and not arena.is_over_table(global_position):
		_go_over_edge()
	if _over_edge:
		_over_edge_time += delta
		if is_out and _over_edge_time > tuning.ring_out_ghost_delay:
			collision_mask &= ~(LAYER_TABLE | LAYER_PROPS)
	if global_position.y < arena.def.fall_y:
		_has_fallen = true
		is_out = true
		fell.emit(self)
		Events.pen_fell.emit(player_index)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _is_puppet:
		return
	for i in state.get_contact_count():
		_handle_contact(state, i)
	if not _over_edge:
		_glide(state)
		_slide_off_top(state)
	state.angular_velocity = state.angular_velocity.limit_length(tuning.max_spin)
	state.linear_velocity = state.linear_velocity.limit_length(tuning.max_pen_speed)
	approach_velocity = state.linear_velocity
	approach_spin = state.angular_velocity.y


func _handle_contact(state: PhysicsDirectBodyState3D, contact: int) -> void:
	var other := state.get_contact_collider_object(contact) as CollisionObject3D
	if other == null:
		return
	if other is PenBody:
		var other_pen := other as PenBody
		if not is_out and not other_pen.is_out:
			ImpactSolver.resolve_pen_hit(self, other_pen)
	elif other.collision_layer & LAYER_PROPS:
		if not is_out:
			var normal := state.get_contact_local_normal(contact)
			ImpactSolver.resolve_prop_hit(self, other, state.get_contact_collider_position(contact), normal)
	elif other.collision_layer & LAYER_FLOOR and not _has_landed:
		_has_landed = true
		ImpactSolver.report_landing(self, state.get_contact_collider_position(contact))


## Constant drag that finishes off the slide, and no climbing on top of things.
func _glide(state: PhysicsDirectBodyState3D) -> void:
	var flat := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z)
	flat = flat.move_toward(Vector3.ZERO, tuning.stop_brake * _glide_mult() * state.step)
	state.linear_velocity = Vector3(flat.x, minf(state.linear_velocity.y, tuning.upward_pop), flat.z)
	state.angular_velocity = state.angular_velocity.move_toward(Vector3.ZERO, tuning.spin_brake * _glide_mult() * state.step)
	if flat.length() < rules.settle_linear_speed and state.angular_velocity.length() < rules.settle_angular_speed:
		rage = 1.0


## A pen that hopped onto a flat prop (or another pen) never rests there: it slides off,
## away from the middle of whatever carries it, or inward if that would lead off the table.
func _slide_off_top(state: PhysicsDirectBodyState3D) -> void:
	var speed := tuning.unstick_push_speed
	if arena == null or Vector2(state.linear_velocity.x, state.linear_velocity.z).length() >= speed:
		return
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as CollisionObject3D
		if other == null or not other.collision_layer & (LAYER_PENS | LAYER_PROPS) \
				or state.get_contact_local_normal(i).y < ON_TOP_NORMAL:
			continue
		var direction := _flat_direction(global_position - other.global_position)
		if arena.distance_to_edge(global_position, direction) < def.length:
			direction = _flat_direction(arena.global_position - global_position)
		state.linear_velocity = Vector3(direction.x * speed, state.linear_velocity.y, direction.z * speed)
		return


## Flat and normalised; the way the tip points when there is no direction to speak of.
func _flat_direction(v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	return get_forward() if flat.is_zero_approx() else flat.normalized()


func _go_over_edge() -> void:
	_over_edge = true
	_set_flat_lock(false)
	linear_damp = FALL_DAMP
	angular_damp = FALL_DAMP
	var outward := global_position - arena.clamp_to_table(global_position)
	outward.y = 0.0
	outward = outward.normalized()
	linear_velocity += outward * tuning.ring_out_push
	angular_velocity += Vector3.UP.cross(outward) * tuning.ring_out_tumble
	if tuning.ring_out_on_center_exit:
		is_out = true
		ring_out.emit(self)
		Events.pen_ring_out.emit(player_index, global_position)


func _set_flat_lock(locked: bool) -> void:
	axis_lock_angular_x = locked
	axis_lock_angular_z = locked


func _apply_damping() -> void:
	if _over_edge:
		return
	linear_damp = def.linear_damp * _glide_mult()
	angular_damp = def.angular_damp * _glide_mult()


func _glide_mult() -> float:
	return arena.def.glide_mult if arena else 1.0


func _build_visual() -> void:
	if def.model_scene_path != "" and ResourceLoader.exists(def.model_scene_path):
		var scene := load(def.model_scene_path) as PackedScene
		if scene:
			visual = scene.instantiate() as Node3D
	if visual == null:
		visual = FallbackVisuals.pen(def, Style.player_color(player_index))
	add_child(visual)
	if skin and visual.has_method(&"apply_skin"):
		visual.call(&"apply_skin", skin)
	if visual.has_method(&"set_owner_color"):
		visual.call(&"set_owner_color", Style.player_color(player_index))
