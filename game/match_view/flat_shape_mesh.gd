class_name FlatShapeMesh
extends MeshInstance3D
## Draws bold flat shapes lying on the table (strips, arcs, stars) in plain palette
## colours. Call begin(), add shapes, then finish(). Used by all in-world aim helpers.

var _mesh := ImmediateMesh.new()
var _vertex_count := 0


func _init() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	material_override = mat


func begin() -> void:
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_vertex_count = 0


func finish() -> void:
	if _vertex_count == 0:
		# An empty surface is an error in Godot, so add one invisible triangle.
		triangle(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Color.TRANSPARENT)
	_mesh.surface_end()


func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for p: Vector3 in [a, b, c]:
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(p)
	_vertex_count += 3


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)


## A straight bar between two points.
func strip(from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var side := (to - from).normalized().cross(Vector3.UP) * width * 0.5
	quad(from - side, to - side, to + side, from + side, color)


## Part of a ring around `center`, between two world yaws (radians).
func arc(center: Vector3, inner: float, outer: float, yaw_from: float, yaw_to: float, segments: int, color: Color) -> void:
	for i in segments:
		var a := Vector3.FORWARD.rotated(Vector3.UP, lerpf(yaw_from, yaw_to, float(i) / segments))
		var b := Vector3.FORWARD.rotated(Vector3.UP, lerpf(yaw_from, yaw_to, float(i + 1) / segments))
		quad(center + a * inner, center + a * outer, center + b * outer, center + b * inner, color)


## Ring segment whose thickness grows from width_from to width_to (a comet tail).
func tapered_arc(center: Vector3, radius: float, width_from: float, width_to: float, yaw_from: float, yaw_to: float, segments: int, color: Color) -> void:
	for i in segments:
		var t0 := float(i) / segments
		var t1 := float(i + 1) / segments
		var a := Vector3.FORWARD.rotated(Vector3.UP, lerpf(yaw_from, yaw_to, t0))
		var b := Vector3.FORWARD.rotated(Vector3.UP, lerpf(yaw_from, yaw_to, t1))
		var half_a := lerpf(width_from, width_to, t0) * 0.5
		var half_b := lerpf(width_from, width_to, t1) * 0.5
		quad(center + a * (radius - half_a), center + a * (radius + half_a), center + b * (radius + half_b), center + b * (radius - half_b), color)


## A comic burst star.
func star(center: Vector3, inner: float, outer: float, points: int, spin: float, color: Color) -> void:
	var steps := points * 2
	for i in steps:
		var a := Vector3.FORWARD.rotated(Vector3.UP, spin + TAU * i / steps)
		var b := Vector3.FORWARD.rotated(Vector3.UP, spin + TAU * (i + 1) / steps)
		var ra := outer if i % 2 == 0 else inner
		var rb := inner if i % 2 == 0 else outer
		triangle(center, center + a * ra, center + b * rb, color)


## An arrowhead whose flat back sits at `base`.
func arrow_head(base: Vector3, direction: Vector3, length: float, width: float, color: Color) -> void:
	var side := direction.cross(Vector3.UP) * width * 0.5
	triangle(base - side, base + direction * length, base + side, color)


## A V-shaped bracket pointing along `direction`. `at` = middle of its back edge line,
## `nose` = how far the point sticks out ahead of the arms.
func chevron(at: Vector3, direction: Vector3, width: float, nose: float, thickness: float, color: Color) -> void:
	var side := direction.cross(Vector3.UP) * width * 0.5
	var forward := direction * thickness
	var point := at + direction * nose
	quad(at - side, at - side + forward, point + forward, point, color)
	quad(point, point + forward, at + side + forward, at + side, color)
