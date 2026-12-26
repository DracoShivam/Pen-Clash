class_name ShockRing
extends MeshInstance3D
## Flat ring that snaps outward across the table and thins to nothing.

const START_THICKNESS := 0.5
## Thinnest the ring may get, as a share of its radius.
const MIN_THICKNESS := 0.07
const HEIGHT_ABOVE_TABLE := 0.04
const SHADER := preload("res://game/feel/vfx/shock_ring.gdshader")

var _material := ShaderMaterial.new()
var _tween: Tween


func _init() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	mesh = plane
	_material.shader = SHADER
	_material.set_shader_parameter(&"ink_color", Style.INK)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func fire(at: Vector3, radius: float, color: Color, duration: float) -> void:
	stop()
	global_position = Vector3(at.x, minf(at.y, 0.0) + HEIGHT_ABOVE_TABLE, at.z)
	_material.set_shader_parameter(&"band_color", color)
	visible = true
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(_show_progress.bind(radius), 0.0, 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(stop)


func stop() -> void:
	if _tween != null:
		_tween.kill()
	visible = false


func _show_progress(progress: float, radius: float) -> void:
	var thickness := START_THICKNESS * (1.0 - progress)
	# Snap off before it becomes a broken hairline.
	visible = thickness > MIN_THICKNESS
	scale = Vector3.ONE * maxf(0.05, radius * (0.25 + 0.75 * progress))
	_material.set_shader_parameter(&"thickness", thickness)
