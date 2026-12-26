class_name VfxShapes
extends RefCounted
## The drawn shapes every effect is made of (star, bolt, splat, puff), as outlines and
## as inked sticker meshes. Shapes fit a circle of radius 1.

const INK_WIDTH := 0.2
const STICKER_SHADER := preload("res://game/feel/vfx/sticker.gdshader")


## Spiky burst. jitter 0..1 makes the spikes uneven; pass a seed to repeat a shape.
static func star(spikes: int, inner_radius: float, jitter: float = 0.0, shape_seed: int = 0) -> PackedVector2Array:
	var random := RandomNumberGenerator.new()
	random.seed = shape_seed
	var points := PackedVector2Array()
	for i in spikes * 2:
		var radius := inner_radius if i % 2 == 1 else 1.0 - jitter * random.randf()
		points.append(Vector2.from_angle(TAU * i / (spikes * 2) - PI / 2.0) * radius)
	return points


static func bolt() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0.25, 1.0), Vector2(-0.55, -0.1), Vector2(-0.05, -0.1),
		Vector2(-0.3, -1.0), Vector2(0.55, 0.25), Vector2(0.05, 0.25)])


## Round blob with a bumpy edge: few big bumps = puff, many uneven bumps = ink splat.
static func blob(bumps: int, depth: float, jitter: float, shape_seed: int) -> PackedVector2Array:
	const POINTS_PER_BUMP := 6
	var random := RandomNumberGenerator.new()
	random.seed = shape_seed
	var points := PackedVector2Array()
	for bump in bumps:
		var reach := 1.0 - jitter * random.randf()
		for i in POINTS_PER_BUMP:
			var along := float(i) / POINTS_PER_BUMP
			var radius := (1.0 - depth) + (reach - (1.0 - depth)) * sin(PI * along)
			points.append(Vector2.from_angle(TAU * (bump + along) / bumps) * radius)
	return points


## The same shape grown outward (used for ink borders).
static func grow(points: PackedVector2Array, amount: float) -> PackedVector2Array:
	var grown := Geometry2D.offset_polygon(points, amount, Geometry2D.JOIN_MITER)
	return grown[0] if not grown.is_empty() else points


## Flat mesh: ink border with the fill floating just in front. Tint it per particle.
static func sticker_mesh(points: PackedVector2Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_polygon(tool, grow(points, INK_WIDTH), 0.0, 0.0)
	_add_polygon(tool, points, 0.02, 1.0)
	var mesh := tool.commit()
	var material := ShaderMaterial.new()
	material.shader = STICKER_SHADER
	material.set_shader_parameter(&"ink_color", Style.INK)
	mesh.surface_set_material(0, material)
	return mesh


static func _add_polygon(tool: SurfaceTool, points: PackedVector2Array, z: float, fill: float) -> void:
	for index in Geometry2D.triangulate_polygon(points):
		tool.set_uv(Vector2(fill, 0.0))
		tool.add_vertex(Vector3(points[index].x, points[index].y, z))
