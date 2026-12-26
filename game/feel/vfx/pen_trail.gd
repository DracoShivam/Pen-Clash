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
const SHADER := preload("res://game/feel/vfx/trail.gdshader")

var _pen: PenBody
## Per moment: one position per anchor.
var _points: Array[PackedVector3Array] = []
var _ages: PackedFloat32Array = []
var _running_for: float = 0.0
var _recording: bool = false
var _speed: float = 0.0
var _last_anchors: PackedVector3Array = []
var _immediate := ImmediateMesh.new()
var _fill := _flat_material(Style.PINK)
var _middle_fill := _flat_material(Style.YELLOW)
var _ink := _flat_material(Style.INK)


func _init() -> void:
	mesh = _immediate
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_process(false)


func follow(pen: PenBody, color: Color) -> void:
	stop()
	_pen = pen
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
	while not _ages.is_empty() and _ages[0] > Config.feel.trail_duration:
		_ages.remove_at(0)
		_points.remove_at(0)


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
	var half_width := Config.feel.trail_width * 0.5
	for lane in ANCHORS.size():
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


static func _flat_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"fill_color", color)
	return material
