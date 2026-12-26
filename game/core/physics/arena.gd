class_name Arena
extends Node3D
## Runtime battlefield built from an ArenaDef: table, props, floor, backdrop.
## Table top is at y = 0, centred on this node's origin.

const TABLE_MATERIAL_PATH := "res://assets/materials/table_toon.tres"
## The floor sits this far below the height at which a pen counts as fallen.
const FLOOR_BELOW_FALL := 3.5
const FLOOR_SIZE := Vector3(200.0, 1.0, 200.0)
## Stand-in for a prop whose scene is missing.
const FALLBACK_PROP_SIZE := Vector3(0.8, 0.5, 1.2)
const ROUND_TABLE_SEGMENTS := 64
## Keeps the "is this spot free" probe from touching the table top itself.
const PROBE_LIFT := 0.02
## Rounding slack: a spot clamped to the edge (a dragged pen) must still count as on the table.
const EDGE_TOLERANCE := 0.0001

var def: ArenaDef

var _props: Array[RigidBody3D] = []
var _prop_starts: Array[Transform3D] = []


## Factory: builds the whole arena node tree from data.
static func build(arena_def: ArenaDef) -> Arena:
	var arena := Arena.new()
	arena.def = arena_def
	arena.name = "Arena"
	arena._build_table()
	arena._build_floor()
	for placement in arena_def.obstacles:
		if placement:
			arena._build_prop(placement)
	if not Config.is_headless():
		arena._build_backdrop()
	return arena


## Is this world position above the table top? margin > 0 shrinks the table.
func is_over_table(world_pos: Vector3, margin: float = 0.0) -> bool:
	var p := _to_table(world_pos)
	if _is_round():
		return p.length() <= maxf(_table_radius() - margin, 0.0) + EDGE_TOLERANCE
	var half := _half_size(margin) + Vector2.ONE * EDGE_TOLERANCE
	return absf(p.x) <= half.x and absf(p.y) <= half.y


## Nearest point over the table (y kept).
func clamp_to_table(world_pos: Vector3, margin: float = 0.0) -> Vector3:
	var p := _to_table(world_pos)
	if _is_round():
		p = p.limit_length(maxf(_table_radius() - margin, 0.0))
	else:
		var half := _half_size(margin)
		p = p.clamp(-half, half)
	var origin := _origin()
	return Vector3(origin.x + p.x, world_pos.y, origin.z + p.y)


## Distance from a point to the table edge along a flat direction (INF if already off).
func distance_to_edge(from: Vector3, dir: Vector3) -> float:
	var flat_dir := Vector2(dir.x, dir.z).normalized()
	if flat_dir == Vector2.ZERO or not is_over_table(from):
		return INF
	var p := _to_table(from)
	if _is_round():
		var along := p.dot(flat_dir)
		return -along + sqrt(maxf(along * along + _table_radius() * _table_radius() - p.length_squared(), 0.0))
	var half := _half_size(0.0)
	var distance := INF
	for axis in 2:
		if not is_zero_approx(flat_dir[axis]):
			distance = minf(distance, (half[axis] * signf(flat_dir[axis]) - p[axis]) / flat_dir[axis])
	return maxf(distance, 0.0)


## Start position of a player's pen, on the table top.
func get_spawn_position(player_index: int) -> Vector3:
	if player_index < 0 or player_index >= def.spawn_positions.size():
		return _origin()
	var spawn := def.spawn_positions[player_index]
	return _origin() + Vector3(spawn.x, 0.0, spawn.y)


## Spawn facing in radians.
func get_spawn_yaw(player_index: int) -> float:
	if player_index < 0 or player_index >= def.spawn_yaws_deg.size():
		return 0.0
	return deg_to_rad(def.spawn_yaws_deg[player_index])


## Can this pen be dropped here (not inside a prop or another pen)? Used by reposition.
func is_spot_free(world_pos: Vector3, yaw: float, pen: PenBody, min_pen_gap: float = 0.0) -> bool:
	return not _probe_hits(world_pos, yaw, pen, 0.0, PenBody.LAYER_PROPS) \
		and not _probe_hits(world_pos, yaw, pen, min_pen_gap, PenBody.LAYER_PENS)


## Puts pushable props back where the ArenaDef says (new round).
func reset_props() -> void:
	for i in _props.size():
		_props[i].linear_velocity = Vector3.ZERO
		_props[i].angular_velocity = Vector3.ZERO
		_props[i].transform = _prop_starts[i]
		_props[i].force_update_transform()


## Would a pen-shaped capsule, fattened by `gap`, touch anything on these layers?
func _probe_hits(world_pos: Vector3, yaw: float, pen: PenBody, gap: float, layers: int) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = pen.def.radius + gap
	capsule.height = maxf(pen.def.length, pen.def.radius * 2.0) + gap * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(
		Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5),
		Vector3(world_pos.x, _origin().y + pen.def.radius + PROBE_LIFT, world_pos.z))
	query.collision_mask = layers
	query.exclude = [pen.get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _build_table() -> void:
	var table := StaticBody3D.new()
	table.name = "Table"
	table.collision_layer = PenBody.LAYER_TABLE
	table.collision_mask = 0
	table.position.y = -def.table_thickness * 0.5
	# Absorbent: cancels the pens' own bounciness so they never bounce off the table top.
	table.physics_material_override = PhysicsMaterial.new()
	table.physics_material_override.absorbent = true
	table.physics_material_override.bounce = 1.0
	table.physics_material_override.friction = Config.physics.prop_friction
	var collision := CollisionShape3D.new()
	var mesh: PrimitiveMesh
	if _is_round():
		var cylinder := CylinderShape3D.new()
		cylinder.radius = _table_radius()
		cylinder.height = def.table_thickness
		collision.shape = cylinder
		var disc := CylinderMesh.new()
		disc.top_radius = _table_radius()
		disc.bottom_radius = _table_radius()
		disc.height = def.table_thickness
		disc.radial_segments = ROUND_TABLE_SEGMENTS
		mesh = disc
	else:
		var size := Vector3(def.table_size.x, def.table_thickness, def.table_size.y)
		var box := BoxShape3D.new()
		box.size = size
		collision.shape = box
		var slab := BoxMesh.new()
		slab.size = size
		mesh = slab
	# Sharp edges: rounded ones let a pen resting close to the edge slide off by itself.
	collision.shape.margin = 0.0
	table.add_child(collision)
	if not Config.is_headless():
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.material_override = _table_material()
		table.add_child(visual)
	add_child(table)


func _table_material() -> Material:
	var source: ShaderMaterial = null
	if ResourceLoader.exists(TABLE_MATERIAL_PATH):
		source = load(TABLE_MATERIAL_PATH) as ShaderMaterial
	if source == null:
		return FallbackVisuals.inked(def.table_color)
	var material := source.duplicate() as ShaderMaterial
	material.set_shader_parameter(&"base_color", def.table_color)
	material.set_shader_parameter(&"accent_color", def.accent_color)
	material.set_shader_parameter(&"table_size", def.table_size)
	material.set_shader_parameter(&"round", _is_round())
	if material.next_pass == null:
		material.next_pass = FallbackVisuals.outline()
	return material


func _build_floor() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Floor"
	ground.collision_layer = PenBody.LAYER_FLOOR
	ground.collision_mask = 0
	ground.position.y = def.fall_y - FLOOR_BELOW_FALL - FLOOR_SIZE.y * 0.5
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	collision.shape = box
	ground.add_child(collision)
	add_child(ground)


func _build_prop(placement: ObstaclePlacement) -> void:
	var prop: RigidBody3D = null
	if placement.scene_path != "" and ResourceLoader.exists(placement.scene_path):
		var scene := load(placement.scene_path) as PackedScene
		if scene:
			prop = scene.instantiate() as RigidBody3D
	if prop == null:
		prop = _fallback_prop()
	# Physics bodies must not be scaled themselves, so scale their contents instead.
	for child in prop.get_children():
		if child is Node3D:
			var part := child as Node3D
			part.transform = Transform3D(Basis.from_scale(Vector3.ONE * placement.scale), Vector3.ZERO) * part.transform
	prop.collision_layer = PenBody.LAYER_PROPS
	prop.collision_mask = PenBody.LAYER_TABLE | PenBody.LAYER_PENS | PenBody.LAYER_PROPS | PenBody.LAYER_FLOOR
	prop.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	prop.freeze = not placement.pushable
	prop.mass = placement.mass
	prop.linear_damp = Config.physics.prop_damp * def.glide_mult
	prop.angular_damp = Config.physics.prop_damp * def.glide_mult
	prop.transform = Transform3D(
		Basis(Vector3.UP, deg_to_rad(placement.yaw_deg)),
		Vector3(placement.position.x, 0.0, placement.position.y))
	add_child(prop)
	_props.append(prop)
	_prop_starts.append(prop.transform)


func _fallback_prop() -> RigidBody3D:
	var prop := RigidBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FALLBACK_PROP_SIZE
	collision.shape = box
	collision.position.y = FALLBACK_PROP_SIZE.y * 0.5
	prop.add_child(collision)
	if not Config.is_headless():
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = FALLBACK_PROP_SIZE
		visual.mesh = mesh
		visual.position.y = FALLBACK_PROP_SIZE.y * 0.5
		visual.material_override = FallbackVisuals.inked(def.accent_color)
		prop.add_child(visual)
	return prop


func _build_backdrop() -> void:
	var backdrop: Node3D = null
	if def.backdrop_scene_path != "" and ResourceLoader.exists(def.backdrop_scene_path):
		var scene := load(def.backdrop_scene_path) as PackedScene
		if scene:
			backdrop = scene.instantiate() as Node3D
	add_child(backdrop if backdrop else FallbackVisuals.backdrop())


func _is_round() -> bool:
	return def.table_shape == ArenaDef.TableShape.ROUND


func _table_radius() -> float:
	return def.table_size.x * 0.5


func _half_size(margin: float) -> Vector2:
	return (def.table_size * 0.5 - Vector2.ONE * margin).max(Vector2.ZERO)


func _origin() -> Vector3:
	return global_position if is_inside_tree() else position


## World position -> flat table coordinates (x, z).
func _to_table(world_pos: Vector3) -> Vector2:
	var local := world_pos - _origin()
	return Vector2(local.x, local.z)
