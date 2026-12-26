class_name RepositionGhost
extends Node3D
## The floating stand-in shown while a player drags their pen to a new spot.
## GREEN = you may drop it here, RED = you may not.

## Height the ghost floats above the table.
@export_range(0.0, 2.0, 0.05) var hover_height: float = 0.45
@export_range(0.0, 0.5, 0.01) var bob_amount: float = 0.07
@export_range(0.0, 20.0, 0.5) var bob_speed: float = 7.0
## Ring drawn on the table under the ghost.
@export_range(0.02, 0.5, 0.01) var ring_width: float = 0.12
@export_range(3, 24, 1) var ring_dashes: int = 10
@export_range(0.0, 5.0, 0.1) var ring_spin_speed: float = 0.8
@export_range(0.0, 0.2, 0.005) var ink_width: float = 0.05

const RING_LIFT := 0.02
const DASH_SEGMENTS := 4

## Spot on the table under the ghost (y = the pen's resting height).
var spot: Vector3 = Vector3.ZERO
var is_valid: bool = true

var _model: Node3D
var _ring := FlatShapeMesh.new()
var _pen: PenBody
var _time: float = 0.0


func _ready() -> void:
	add_child(_ring)
	_ring.top_level = true
	visible = false


## Starts at the pen's own spot, keeping its facing.
func open(pen: PenBody) -> void:
	_pen = pen
	_show_real_pen(false)
	spot = pen.global_position
	rotation = Vector3(0.0, pen.get_yaw(), 0.0)
	_build_model(pen.def)
	visible = true
	set_valid(true, true)


func close() -> void:
	visible = false
	_show_real_pen(true)
	_pen = null
	if _model:
		_model.queue_free()
		_model = null


## Recolours the ghost. `force` repaints even if nothing changed.
func set_valid(valid: bool, force: bool = false) -> void:
	if valid == is_valid and not force:
		return
	is_valid = valid
	var color := Style.GREEN if valid else Style.RED
	if _model and _model.has_method(&"apply_skin"):
		var skin := SkinDef.new()
		skin.primary = color
		skin.secondary = Style.shade(color)
		skin.accent = Style.PAPER
		_model.call(&"apply_skin", skin)
	elif _model is MeshInstance3D:
		((_model as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = color


func _process(delta: float) -> void:
	if not visible or _pen == null:
		return
	_time += delta
	global_position = Vector3(spot.x, hover_height + sin(_time * bob_speed) * bob_amount, spot.z)
	var center := Vector3(spot.x, RING_LIFT, spot.z)
	var inner := _pen.def.length * 0.5
	_ring.begin()
	var color := Style.GREEN if is_valid else Style.RED
	var step := TAU / ring_dashes
	for i in ring_dashes:
		var from := _time * ring_spin_speed + step * i
		var to := from + step * 0.6
		var pad := ink_width / inner
		_ring.arc(center, inner - ink_width, inner + ring_width + ink_width, from - pad, to + pad, DASH_SEGMENTS, Style.INK)
		_ring.arc(center + Vector3.UP * RING_LIFT, inner, inner + ring_width, from, to, DASH_SEGMENTS, color)
	_ring.finish()


## The real pen is "in your hand" while the ghost is out.
func _show_real_pen(shown: bool) -> void:
	if is_instance_valid(_pen) and _pen.visual:
		_pen.visual.visible = shown


func _build_model(def: PenDef) -> void:
	if _model:
		_model.queue_free()
	if def.model_scene_path != "" and ResourceLoader.exists(def.model_scene_path):
		_model = (load(def.model_scene_path) as PackedScene).instantiate() as Node3D
	if _model == null:
		var capsule := CapsuleMesh.new()
		capsule.radius = def.radius
		capsule.height = def.length
		var body := MeshInstance3D.new()
		body.mesh = capsule
		body.rotation.x = PI * 0.5
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		body.material_override = mat
		_model = body
	add_child(_model)
