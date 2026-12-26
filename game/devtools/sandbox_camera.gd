class_name SandboxCamera
extends Camera3D
## Simple orbit camera for the test bench. Adds the real shake and FOV punch from Feel.

@export_range(10.0, 89.0, 1.0) var pitch_deg: float = 48.0
@export_range(-180.0, 180.0, 1.0) var yaw_deg: float = 24.0
@export_range(3.0, 40.0, 0.5) var distance: float = 15.0
@export_range(20.0, 100.0, 1.0) var base_fov: float = 60.0
## Degrees turned per dragged pixel.
@export_range(0.05, 1.0, 0.05) var orbit_speed: float = 0.3
## Distance change per wheel notch.
@export_range(1.01, 1.5, 0.01) var zoom_step: float = 1.1

## While the tuning drawer is open: step back this much and slide the table up into the free
## area, so a tweak can be felt without closing the drawer.
@export_range(1.0, 3.0, 0.05) var drawer_distance_mult: float = 1.6
@export_range(0.0, 0.6, 0.01) var drawer_shift: float = 0.2

const PITCH_LIMITS := Vector2(12.0, 88.0)
const DISTANCE_LIMITS := Vector2(4.0, 40.0)


## Set by the sandbox every frame.
var drawer_open: bool = false


## Turns the view by a finger or mouse drag.
func orbit(drag_pixels: Vector2) -> void:
	yaw_deg -= drag_pixels.x * orbit_speed
	pitch_deg = clampf(pitch_deg + drag_pixels.y * orbit_speed, PITCH_LIMITS.x, PITCH_LIMITS.y)


## notches > 0 zooms in.
func zoom(notches: float) -> void:
	distance = clampf(distance * pow(zoom_step, -notches), DISTANCE_LIMITS.x, DISTANCE_LIMITS.y)


## Where a screen point touches the table plane (y = 0).
func screen_to_table(screen_pos: Vector2) -> Vector3:
	var origin := project_ray_origin(screen_pos)
	var direction := project_ray_normal(screen_pos)
	var hit: Variant = Plane.PLANE_XZ.intersects_ray(origin, direction)
	return hit if hit is Vector3 else Vector3.ZERO


func _process(_delta: float) -> void:
	basis = Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0))
	var view_distance := distance * (drawer_distance_mult if drawer_open else 1.0)
	position = basis.z * view_distance
	if drawer_open:
		position -= basis.y * view_distance * drawer_shift
	fov = base_fov
	if Feel.has_method("get_shake_offset"):
		position += basis * (Feel.call("get_shake_offset") as Vector3)
		rotate_object_local(Vector3.BACK, Feel.call("get_shake_roll"))
		fov += Feel.call("get_fov_kick")
