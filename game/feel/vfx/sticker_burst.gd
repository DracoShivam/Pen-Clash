class_name StickerBurst
extends Node3D
## One-shot explosion of inked stickers. Reused from a pool; call fire() to play.

const LIFETIME := 0.55
## Particles start slightly spread so they are visible during the hit-stop freeze.
const HEAD_START := 0.05
## The one hero sticker is this much bigger than the biggest of the rest.
const HERO_SCALE := 1.6

var _emitters: Array[CPUParticles3D] = []
## A single big sticker (first mesh) that leads the burst.
var _hero: CPUParticles3D


## Builds one emitter per mesh, plus the hero.
func setup(meshes: Array[ArrayMesh]) -> void:
	for mesh in meshes:
		_emitters.append(_new_emitter(mesh))
	_hero = _new_emitter(meshes[0])
	_hero.lifetime_randomness = 0.0


func _new_emitter(mesh: ArrayMesh) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.mesh = mesh
	emitter.emitting = false
	emitter.one_shot = true
	emitter.explosiveness = 1.0
	emitter.lifetime = LIFETIME
	emitter.preprocess = HEAD_START
	emitter.lifetime_randomness = 0.4
	emitter.local_coords = false
	emitter.gravity = Vector3(0.0, -14.0, 0.0)
	emitter.damping_min = 4.0
	emitter.damping_max = 9.0
	emitter.angle_min = -180.0
	emitter.angle_max = 180.0
	emitter.angular_velocity_min = -360.0
	emitter.angular_velocity_max = 360.0
	emitter.scale_amount_curve = _shrink_curve()
	add_child(emitter)
	return emitter


## count = total stickers, size = biggest radius x2 in world units, speed in units/second,
## direction = main travel direction, spread in degrees around it.
func fire(at: Vector3, direction: Vector3, spread: float, count: int, size: float, speed: float, colors: Array[Color]) -> void:
	global_position = at
	var share := ceili(float(count) / _emitters.size())
	for emitter in _all_emitters():
		var is_hero := emitter == _hero
		emitter.amount = 1 if is_hero else maxi(1, share)
		emitter.direction = direction
		emitter.spread = spread
		emitter.initial_velocity_min = speed * 0.35
		emitter.initial_velocity_max = speed
		emitter.scale_amount_min = size * (0.5 * HERO_SCALE if is_hero else 0.12)
		emitter.scale_amount_max = size * (0.5 * HERO_SCALE if is_hero else 0.5)
		emitter.color_initial_ramp = _hard_ramp(colors)
		emitter.restart()
		emitter.emitting = true


func stop() -> void:
	for emitter in _all_emitters():
		emitter.emitting = false
		emitter.visible = false
		emitter.restart()
		emitter.emitting = false
		emitter.visible = true


func _all_emitters() -> Array[CPUParticles3D]:
	var all := _emitters.duplicate()
	all.append(_hero)
	return all


## Full size, then a quick shrink to nothing (never an alpha fade).
static func _shrink_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.55, 0.9))
	curve.add_point(Vector2(1.0, 0.0))
	return curve


## Each particle picks one flat palette colour, never a blend.
static func _hard_ramp(colors: Array[Color]) -> Gradient:
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / colors.size())
	ramp.offsets = offsets
	ramp.colors = PackedColorArray(colors)
	return ramp
