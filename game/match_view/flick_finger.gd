class_name FlickFinger
extends Node3D
## Chunky cartoon finger that shows where the pen gets flicked. It sits on the
## chosen flick point, draws back with power and wears the player's colour. Built from simple
## shapes so it needs no model file.

## Gap between the fingertip and the pen before pulling.
@export_range(0.0, 1.0, 0.01) var rest_gap: float = 0.12
## Extra distance the finger draws back at full pull.
@export_range(0.0, 3.0, 0.05) var draw_back: float = 0.4
@export_range(0.05, 0.5, 0.01) var finger_radius: float = 0.12
@export_range(0.2, 2.0, 0.05) var finger_length: float = 0.7
## Height of the finger above the table.
@export_range(0.0, 1.0, 0.01) var height: float = 0.16
## Little idle poke, to say "I am about to flick".
@export_range(0.0, 0.3, 0.01) var poke_amount: float = 0.05
@export_range(0.0, 20.0, 0.5) var poke_speed: float = 6.0

var _cuff_material: StandardMaterial3D
var _nail_material: StandardMaterial3D
var _time: float = 0.0


func _ready() -> void:
	visible = false
	if Config.is_headless():
		return
	var skin := _flat_material(Style.PAPER)
	_cuff_material = _flat_material(Style.PINK)
	_nail_material = _flat_material(Style.PINK)
	var finger := CapsuleMesh.new()
	finger.radius = finger_radius
	finger.height = finger_length
	_add_part(finger, skin, Vector3(0.0, 0.0, finger_length * 0.5), Vector3(PI * 0.5, 0.0, 0.0))
	var cuff := CylinderMesh.new()
	cuff.top_radius = finger_radius * 1.4
	cuff.bottom_radius = finger_radius * 1.2
	cuff.height = finger_length * 0.35
	cuff.radial_segments = 12
	_add_part(cuff, _cuff_material, Vector3(0.0, 0.0, finger_length * 0.95), Vector3(PI * 0.5, 0.0, 0.0))
	var nail := SphereMesh.new()
	nail.radius = finger_radius * 0.62
	nail.height = finger_radius * 0.7
	_add_part(nail, _nail_material, Vector3(0.0, finger_radius * 0.75, finger_radius * 1.1), Vector3.ZERO)


## Puts the finger on the chosen part of `pen`, on the side opposite the flick direction.
func show_flick(pen: PenBody, player_index: int, flick_yaw: float, power01: float, flick_point: float) -> void:
	if Config.is_headless():
		return
	visible = true
	_time += get_process_delta_time()
	_cuff_material.albedo_color = Style.player_color(player_index)
	_nail_material.albedo_color = Style.player_color(player_index)
	var forward := FlickMath.direction(flick_yaw)
	var along := FlickMath.direction(pen.get_yaw()) * pen.def.length * 0.5
	var contact := along * flick_point
	# Side-on the finger follows the barrel; end-on it can only push the back end.
	var squareness := absf(sin(flick_yaw - pen.get_yaw()))
	var behind_end := -absf(along.dot(forward)) - contact.dot(forward)
	var slip := lerpf(behind_end, 0.0, smoothstep(0.2, 0.6, squareness))
	var gap := pen.def.radius + rest_gap + draw_back * power01 + sin(_time * poke_speed) * poke_amount * (1.0 - power01)
	var spot := pen.global_position + contact + forward * (slip - gap)
	spot.y = height
	global_transform = Transform3D(Basis(Vector3.UP, flick_yaw), spot)


## Middle of the finger, for picking it up on screen.
func get_grab_position() -> Vector3:
	return global_transform * Vector3(0.0, 0.0, finger_length * 0.5)


func hide_flick() -> void:
	visible = false


func _add_part(mesh: PrimitiveMesh, material: StandardMaterial3D, at: Vector3, turn: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation = turn
	add_child(part)


func _flat_material(color: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Style.INK
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = Style.WORLD_OUTLINE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.next_pass = ink
	return mat
