class_name CameraRig
extends Node3D
## The match camera. Decides where to stand for each moment (aiming, watching, moving a
## pen, a ring-out) and glides there. Runs on real time, so it stays alive during
## hit-stop and slow motion. Every number below is a designer knob.

enum Shot { TABLE, AIM, ACTION, RING_OUT }

@export_group("Aim (over the shoulder)")
## Distance behind the pen.
@export_range(1.0, 10.0, 0.1) var aim_distance: float = 5.0
## Camera height at the lowest and highest vertical drag.
@export_range(0.5, 6.0, 0.1) var aim_height_min: float = 2.0
@export_range(1.0, 12.0, 0.1) var aim_height_max: float = 6.5
## Starting vertical position between the two (0..1).
@export_range(0.0, 1.0, 0.05) var aim_height_default: float = 0.2
## How far ahead of the pen the camera looks.
@export_range(0.0, 8.0, 0.1) var aim_look_ahead: float = 0.5
@export_range(20.0, 100.0, 1.0) var aim_fov: float = 62.0
## Extra distance at full pull.
@export_range(0.0, 4.0, 0.05) var charge_pull_back: float = 0.7
## Degrees of zoom-in at full pull (tension).
@export_range(0.0, 30.0, 0.5) var charge_fov_tighten: float = 9.0
## Pull amount above which the camera trembles, and by how much.
@export_range(0.0, 1.0, 0.01) var tremble_threshold: float = 0.85
@export_range(0.0, 0.2, 0.005) var tremble_amount: float = 0.02

@export_group("Action (both pens)")
@export_range(2.0, 20.0, 0.1) var action_distance_min: float = 5.5
@export_range(2.0, 30.0, 0.1) var action_distance_max: float = 14.0
## Camera height as a fraction of its distance.
@export_range(0.1, 2.0, 0.05) var action_height_ratio: float = 0.62
## Empty space kept around the pens (units).
@export_range(0.0, 4.0, 0.1) var action_margin: float = 1.3
@export_range(20.0, 100.0, 1.0) var action_fov: float = 60.0

@export_group("Whole table (intro, reposition)")
## Angle above the horizon, degrees. 90 = straight down.
@export_range(20.0, 89.0, 1.0) var table_pitch_deg: float = 60.0
## 1 = table just fits the screen, above 1 leaves more air.
@export_range(0.8, 2.0, 0.05) var table_fit: float = 1.45
## Looks towards the viewer by this share of the table depth, which lifts the table
## above the thumb controls.
@export_range(-0.5, 0.5, 0.01) var table_shift: float = 0.13
@export_range(20.0, 100.0, 1.0) var table_fov: float = 55.0

@export_group("Ring-out")
## Real seconds spent staring at the falling pen.
@export_range(0.0, 4.0, 0.1) var ring_out_time: float = 1.3
@export_range(0.5, 8.0, 0.1) var ring_out_back: float = 2.6
@export_range(0.5, 8.0, 0.1) var ring_out_height: float = 2.8
@export_range(20.0, 100.0, 1.0) var ring_out_fov: float = 52.0

@export_group("Smoothing (higher = snappier)")
@export_range(1.0, 40.0, 0.5) var aim_snap: float = 13.0
@export_range(1.0, 40.0, 0.5) var action_snap: float = 7.0
@export_range(1.0, 40.0, 0.5) var table_snap: float = 7.0
@export_range(1.0, 40.0, 0.5) var ring_out_snap: float = 9.0
@export_range(1.0, 40.0, 0.5) var fov_snap: float = 10.0

const MAX_FRAME_TIME := 0.05

## 0 = lowest, 1 = highest aim camera. Driven by vertical drag.
var aim_height01: float = 0.2

var _match: MatchController
var _shot: Shot = Shot.TABLE
## Seat whose side of the table the camera stays on.
var _viewer: int = 0
var _aim_yaw: float = 0.0
var _power: float = 0.0
var _action_dir: Vector3 = Vector3.FORWARD
var _falling_pen: PenBody
var _ring_out_from: Vector3
var _ring_out_dir: Vector3 = Vector3.FORWARD
var _ring_out_left: float = 0.0
var _eye: Vector3
var _look: Vector3
var _fov: float = 60.0
var _want_eye: Vector3
var _want_look: Vector3
var _want_fov: float = 60.0

@onready var camera: Camera3D = $Camera3D


func setup(match_controller: MatchController, viewer_index: int) -> void:
	_match = match_controller
	_viewer = viewer_index
	aim_height01 = aim_height_default
	_solve_table()
	_glide(1.0, 1.0)


## Stand behind a player's pen, looking along the flick direction. Call every frame while aiming.
func show_aim(player_index: int, yaw: float, power01: float) -> void:
	_viewer = player_index
	_aim_yaw = yaw
	_power = power01
	_shot = Shot.AIM


## Frame both pens from the viewer's side of the table.
func show_action(viewer_index: int) -> void:
	_viewer = viewer_index
	var me := _match.get_pen(viewer_index)
	var other := _match.get_pen(_match.get_opponent_index(viewer_index))
	if me and other:
		var line := other.global_position - me.global_position
		line.y = 0.0
		if line.length() > 0.1:
			_action_dir = line.normalized()
	_shot = Shot.ACTION


## Rise up and show the whole table.
func show_table(viewer_index: int) -> void:
	_viewer = viewer_index
	_shot = Shot.TABLE


## Look over the edge at a pen that is falling, then go back to the previous shot.
func show_ring_out(pen: PenBody) -> void:
	_falling_pen = pen
	_ring_out_from = pen.global_position
	_ring_out_dir = Vector3(_ring_out_from.x, 0.0, _ring_out_from.z).normalized()
	_ring_out_left = ring_out_time


## Stops staring at a fallen pen right away (a new round begins).
func end_ring_out() -> void:
	_ring_out_left = 0.0


## Where a screen point hits the table plane. Falls back to the origin when it misses.
func screen_to_table(screen_pos: Vector2) -> Vector3:
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(
		camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	return hit if hit is Vector3 else Vector3.ZERO


func _process(delta: float) -> void:
	# Undo slow motion: the camera lives in real time.
	var dt := minf(delta / maxf(Engine.time_scale, 0.001), MAX_FRAME_TIME)
	if _match == null or _match.arena == null:
		return
	var snap := _solve(dt)
	_glide(1.0 - exp(-snap * dt), 1.0 - exp(-fov_snap * dt))


func _solve(dt: float) -> float:
	if _ring_out_left > 0.0 and is_instance_valid(_falling_pen):
		_ring_out_left -= dt
		_want_eye = _ring_out_from - _ring_out_dir * ring_out_back + Vector3.UP * ring_out_height
		_want_look = _falling_pen.global_position
		_want_look.y = maxf(_want_look.y, _match.arena.def.fall_y)
		_want_fov = ring_out_fov
		return ring_out_snap
	match _shot:
		Shot.AIM:
			_solve_aim()
			return aim_snap
		Shot.ACTION:
			_solve_action()
			return action_snap
		_:
			_solve_table()
			return table_snap


func _solve_aim() -> void:
	var pen := _match.get_pen(_viewer)
	if pen == null:
		return
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _aim_yaw)
	var origin := pen.global_position
	var height := lerpf(aim_height_min, aim_height_max, aim_height01)
	_want_eye = origin - forward * (aim_distance + charge_pull_back * _power) + Vector3.UP * height
	_want_look = origin + forward * aim_look_ahead
	_want_fov = aim_fov - charge_fov_tighten * _power


func _solve_action() -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	for pen in _match.pens:
		var p := pen.global_position
		if p.y < _match.arena.def.fall_y * 0.5:
			continue
		p.y = 0.0
		low = low.min(p)
		high = high.max(p)
	if low == Vector3.INF:
		return
	var middle := (low + high) * 0.5
	var right := _action_dir.cross(Vector3.UP)
	var half_width := tan(_half_width_angle(action_fov))
	var distance := action_distance_min
	for pen in _match.pens:
		var rel := pen.global_position - middle
		var needed := (absf(rel.dot(right)) + action_margin) / half_width - rel.dot(_action_dir)
		distance = maxf(distance, needed)
	distance = minf(distance, action_distance_max)
	_want_eye = middle - _action_dir * distance + Vector3.UP * distance * action_height_ratio
	_want_look = middle
	_want_fov = action_fov


func _solve_table() -> void:
	var def := _match.arena.def if _match.arena else null
	if def == null:
		return
	var size := def.table_size
	if def.table_shape == ArenaDef.TableShape.ROUND:
		size.y = size.x
	var pitch := deg_to_rad(table_pitch_deg)
	var by_width := size.x * 0.5 / tan(_half_width_angle(table_fov))
	var by_depth := size.y * 0.5 * sin(pitch) / tan(deg_to_rad(table_fov) * 0.5)
	var distance := maxf(by_width, by_depth) * table_fit
	# Stand square to the table on the viewer's side, whichever way their pen faces.
	var forward := Vector3.FORWARD if _match.arena.get_spawn_position(_viewer).z >= 0.0 else Vector3.BACK
	var center := -forward * table_shift * size.y
	_want_eye = center - forward * cos(pitch) * distance + Vector3.UP * sin(pitch) * distance
	_want_look = center
	_want_fov = table_fov


func _glide(weight: float, fov_weight: float) -> void:
	_eye = _eye.lerp(_want_eye, weight)
	_look = _look.lerp(_want_look, weight)
	_fov = lerpf(_fov, _want_fov, fov_weight)
	if _eye.distance_squared_to(_look) < 0.01:
		return
	look_at_from_position(_eye, _look, Vector3.UP)
	_apply_feel()


## Shake, roll and zoom punch come from the feel layer; the rig only adds them on top.
func _apply_feel() -> void:
	var offset := Vector3.ZERO
	if _shot == Shot.AIM and _power >= tremble_threshold:
		offset = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * tremble_amount
	if Feel.has_method(&"get_shake_offset"):
		offset += Feel.call(&"get_shake_offset") as Vector3
	camera.position = offset
	camera.rotation.z = float(Feel.call(&"get_shake_roll")) if Feel.has_method(&"get_shake_roll") else 0.0
	var kick := float(Feel.call(&"get_fov_kick")) if Feel.has_method(&"get_fov_kick") else 0.0
	camera.fov = clampf(_fov + kick, 10.0, 120.0)


## Half of the horizontal view angle for a vertical FOV on the current screen shape.
func _half_width_angle(fov_deg: float) -> float:
	var screen := get_viewport().get_visible_rect().size
	return atan(tan(deg_to_rad(fov_deg) * 0.5) * screen.x / maxf(screen.y, 1.0))
