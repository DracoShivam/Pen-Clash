class_name PenTrail
extends MeshInstance3D
## Three flat tapered ribbons streaming from a launched pen: one from each end and one from
## the middle. A sliding pen leaves parallel streaks, a spinning pen draws a spiral.

## Where each ribbon starts along the pen: 0 = middle, 1 = tip, -1 = back end.
const ANCHORS: Array[float] = [-0.9, 0.0, 0.9]
const MIDDLE_LANE := 1
## The trail ends once no part of the pen is faster than this (units/second).
const MIN_SPEED := 1.5
## Grace period before MIN_SPEED counts, as the launch may land a frame later (seconds).
const START_GRACE := 0.1
## Evens out frames that fall between two physics ticks (1 = no smoothing).
const SPEED_SMOOTHING := 0.3
const MIN_STEP := 0.02
const INK_BORDER := 0.045
const RIBBON_HEIGHT := 0.03
## Height gap between ribbons, so crossing ones never flicker.
const LANE_LIFT := 0.006
const INK_DROP := 0.018
## Share of the spacing a dash fills.
const DASH_FILL := 0.55
## Radius of a left-behind shape compared with half the trail width.
const STAMP_SCALE := 2.0
## Drips differ in size by up to this share.
const DRIP_VARIETY := 0.5
const SHADER := preload("res://game/feel/vfx/trail.gdshader")

var _pen: PenBody
## Per moment: one position per anchor.
var _points: Array[PackedVector3Array] = []
var _ages: PackedFloat32Array = []
## Per moment: path length of every lane, so dashes and stars stay put while the tail disappears.
var _travelled: Array[PackedFloat32Array] = []
## The equipped trail item, null for the standard ribbon.
var _cosmetic: CosmeticDef
var _running_for: float = 0.0
var _recording: bool = false
var _speed: float = 0.0
var _last_anchors: PackedVector3Array = []
var _immediate := ImmediateMesh.new()
var _fill := _flat_material(Style.PINK)
var _middle_fill := _flat_material(Style.PAPER)
var _ink := _flat_material(Style.INK)


func _init() -> void:
	mesh = _immediate
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_process(false)


## color = the outer streaks. cosmetic = null for the standard ribbon. The middle streak shows
## the owner when the outer ones do not, so it is always clear whose pen is flying.
func follow(pen: PenBody, color: Color, cosmetic: CosmeticDef = null, owner_color: Color = color) -> void:
	stop()
	_pen = pen
	_cosmetic = cosmetic
	_middle_fill.set_shader_parameter(&"fill_color", Style.PAPER if color == owner_color else owner_color)
	_fill.set_shader_parameter(&"fill_color", color)
	_running_for = 0.0
	_speed = 0.0
	_last_anchors = _read_anchors()
	_recording = true
	set_process(true)


func stop() -> void:
	_recording = false
	_points.clear()
	_ages.clear()
	_travelled.clear()
	_immediate.clear_surfaces()
	set_process(false)


func _process(delta: float) -> void:
	_running_for += delta
	_forget_old_points(delta)
	if _recording:
		_record(delta)
	if _points.is_empty() and not _recording:
		stop()
		return
	_rebuild()


func _forget_old_points(delta: float) -> void:
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] > _lifetime():
		_ages.remove_at(0)
		_points.remove_at(0)
		_travelled.remove_at(0)


## Speed is measured from movement, because network puppets have no velocity.
func _record(delta: float) -> void:
	if not is_instance_valid(_pen) or _pen.is_out:
		_recording = false
		return
	var anchors := _read_anchors()
	_speed = lerpf(_speed, _largest_step(_last_anchors, anchors) / maxf(delta, 0.0001), SPEED_SMOOTHING)
	_last_anchors = anchors
	if _running_for > START_GRACE and _speed < MIN_SPEED:
		_recording = false
		return
	if _points.is_empty() or _largest_step(_points[-1], anchors) > MIN_STEP:
		_travelled.append(_measure_path(anchors))
		_points.append(anchors)
		_ages.append(0.0)


func _read_anchors() -> PackedVector3Array:
	var half_length := _pen.def.length * 0.5 if _pen.def != null else 0.0
	var along := -_pen.global_basis.z * half_length
	var out := PackedVector3Array()
	for lane in ANCHORS.size():
		var at := _pen.global_position + along * ANCHORS[lane]
		at.y = maxf(at.y * 0.5, RIBBON_HEIGHT) + lane * LANE_LIFT
		out.append(at)
	return out


static func _largest_step(from: PackedVector3Array, to: PackedVector3Array) -> float:
	var largest := 0.0
	for lane in to.size():
		largest = maxf(largest, from[lane].distance_to(to[lane]))
	return largest


func _rebuild() -> void:
	_immediate.clear_surfaces()
	if _points.size() < 2:
		return
	var half_width := Config.feel.trail_width * 0.5 * (_cosmetic.trail_width if _cosmetic != null else 1.0)
	var style := _cosmetic.trail_style if _cosmetic != null else CosmeticDef.TrailStyle.RIBBON
	for lane in ANCHORS.size():
		if style != CosmeticDef.TrailStyle.RIBBON:
			_add_marks(lane, half_width + INK_BORDER, INK_DROP, _ink, style, INK_BORDER)
			_add_marks(lane, half_width, 0.0, _middle_fill if lane == MIDDLE_LANE else _fill, style, 0.0)
			continue
		_add_ribbon(lane, half_width + INK_BORDER, INK_DROP, _ink)
		_add_ribbon(lane, half_width, 0.0, _middle_fill if lane == MIDDLE_LANE else _fill)


func _add_ribbon(lane: int, half_width: float, drop: float, material: ShaderMaterial) -> void:
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	var last := _points.size() - 1
	for i in _points.size():
		var forward := _points[mini(i + 1, last)][lane] - _points[maxi(i - 1, 0)][lane]
		var side := Vector3(-forward.z, 0.0, forward.x).normalized() * half_width * (float(i) / last)
		var centre := _points[i][lane] - Vector3.UP * drop
		_immediate.surface_add_vertex(centre - side)
		_immediate.surface_add_vertex(centre + side)
	_immediate.surface_end()


## Path length of every lane once the pen has reached these anchors.
func _measure_path(anchors: PackedVector3Array) -> PackedFloat32Array:
	var lengths := PackedFloat32Array()
	for lane in anchors.size():
		lengths.append(0.0 if _points.is_empty() else _travelled[-1][lane] + _points[-1][lane].distance_to(anchors[lane]))
	return lengths


func _lifetime() -> float:
	return Config.feel.trail_duration * (_cosmetic.trail_length if _cosmetic != null else 1.0)


## Draws one lane as separate shapes at a fixed spacing. grow widens every shape evenly (ink).
func _add_marks(lane: int, half_width: float, drop: float, material: ShaderMaterial, style: CosmeticDef.TrailStyle, grow: float) -> void:
	var triangles := PackedVector3Array()
	var spacing := _cosmetic.trail_spacing
	for mark in range(ceili(_travelled[0][lane] / spacing), floori(_travelled[-1][lane] / spacing) + 1):
		var start := mark * spacing
		if style == CosmeticDef.TrailStyle.DASHES:
			var end := minf(start + spacing * DASH_FILL, _travelled[-1][lane])
			_append_dash(triangles, lane, start - grow, end + grow, half_width - grow, grow)
		else:
			_append_stamp(triangles, lane, start, half_width - grow, grow, style, mark)
	if triangles.is_empty():
		return
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for vertex in triangles:
		_immediate.surface_add_vertex(vertex - Vector3.UP * drop)
	_immediate.surface_end()


func _append_dash(triangles: PackedVector3Array, lane: int, from: float, to: float, half_width: float, grow: float) -> void:
	var a := _sample(lane, from)
	var b := _sample(lane, to)
	var forward := b.origin - a.origin
	var side := Vector3(-forward.z, 0.0, forward.x).normalized()
	var side_a := side * (half_width * a.basis.x.x + grow)
	var side_b := side * (half_width * b.basis.x.x + grow)
	triangles.append_array([a.origin - side_a, a.origin + side_a, b.origin + side_b,
		a.origin - side_a, b.origin + side_b, b.origin - side_b])


func _append_stamp(triangles: PackedVector3Array, lane: int, at: float, half_width: float, grow: float, style: CosmeticDef.TrailStyle, mark: int) -> void:
	var spot := _sample(lane, at)
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(mark, lane))
	var radius := half_width * STAMP_SCALE * spot.basis.x.x
	if style == CosmeticDef.TrailStyle.INK_DRIP:
		radius *= 1.0 - DRIP_VARIETY * random.randf()
	if radius <= 0.0:
		return
	var shape := VfxShapes.star(5, 0.45) if style == CosmeticDef.TrailStyle.STARS else VfxShapes.blob(6, 0.3, 0.3, mark % 4)
	shape = Transform2D(random.randf() * TAU, Vector2.ONE * radius, 0.0, Vector2.ZERO) * shape
	if grow > 0.0:
		shape = VfxShapes.grow(shape, grow)
	for index in Geometry2D.triangulate_polygon(shape):
		triangles.append(spot.origin + Vector3(shape[index].x, 0.0, shape[index].y))


## Position on a lane at a path length. The scale is the freshness: 1 = just drawn, 0 = gone.
func _sample(lane: int, distance: float) -> Transform3D:
	var next := 1
	while next < _travelled.size() - 1 and _travelled[next][lane] < distance:
		next += 1
	var step := maxf(_travelled[next][lane] - _travelled[next - 1][lane], 0.0001)
	var along := clampf((distance - _travelled[next - 1][lane]) / step, 0.0, 1.0)
	var age := lerpf(_ages[next - 1], _ages[next], along)
	var freshness := maxf(1.0 - age / maxf(_lifetime(), 0.001), 0.0)
	return Transform3D(Basis.from_scale(Vector3.ONE * freshness), _points[next - 1][lane].lerp(_points[next][lane], along))


static func _flat_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"fill_color", color)
	return material
