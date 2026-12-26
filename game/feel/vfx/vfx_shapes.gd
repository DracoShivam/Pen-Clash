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


static func heart() -> PackedVector2Array:
	const POINTS := 28
	var points := PackedVector2Array()
	for i in POINTS:
		var t := TAU * i / POINTS
		# The classic heart curve, squeezed into a circle of radius 1.
		points.append(Vector2(16.0 * pow(sin(t), 3.0),
			13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t) + 2.5) / 17.0)
	return points


## Chunky cartoon skull without its eyes (see skull_face).
static func skull() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-0.45, -0.95), Vector2(0.45, -0.95), Vector2(0.5, -0.45), Vector2(0.9, -0.2),
		Vector2(0.95, 0.35), Vector2(0.6, 0.85), Vector2(0.0, 1.0), Vector2(-0.6, 0.85),
		Vector2(-0.95, 0.35), Vector2(-0.9, -0.2), Vector2(-0.5, -0.45)])


## The holes of the skull, drawn in ink: two eyes, a nose and a tooth gap.
static func skull_face() -> Array[PackedVector2Array]:
	return [
		PackedVector2Array([Vector2(-0.7, 0.05), Vector2(-0.3, -0.1), Vector2(-0.12, 0.2), Vector2(-0.4, 0.45), Vector2(-0.7, 0.35)]),
		PackedVector2Array([Vector2(0.7, 0.05), Vector2(0.3, -0.1), Vector2(0.12, 0.2), Vector2(0.4, 0.45), Vector2(0.7, 0.35)]),
		PackedVector2Array([Vector2(-0.12, -0.35), Vector2(0.12, -0.35), Vector2(0.0, -0.1)]),
		PackedVector2Array([Vector2(-0.06, -0.95), Vector2(0.06, -0.95), Vector2(0.06, -0.6), Vector2(-0.06, -0.6)])]


## Slip of paper for confetti.
static func paper_slip() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-0.9, -0.45), Vector2(0.7, -0.45), Vector2(0.9, 0.45), Vector2(-0.7, 0.45)])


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
## ink_details are extra shapes drawn in ink on top (eyes of a skull).
static func sticker_mesh(points: PackedVector2Array, ink_details: Array[PackedVector2Array] = []) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_polygon(tool, grow(points, INK_WIDTH), 0.0, 0.0)
	_add_polygon(tool, points, 0.02, 1.0)
	for detail in ink_details:
		_add_polygon(tool, detail, 0.04, 0.0)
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
