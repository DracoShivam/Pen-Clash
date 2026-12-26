class_name PenBody
extends RigidBody3D
## CONTRACT STUB - the physics owner replaces the bodies, the signatures stay.
## A pen on the table. Lies along its local Z axis, tip pointing to -Z (forward).

## Centre crossed the table edge: the pen is doomed (emitted once).
signal ring_out(pen: PenBody)
## Dropped below the arena's fall height (emitted once).
signal fell(pen: PenBody)

var def: PenDef
var skin: SkinDef
var player_index: int = -1
## true once the pen has rung out or fallen this round.
var is_out: bool = false


## Builds collision + visuals from the def. Call once, before adding to the tree or right after.
func setup(_def: PenDef, _player_index: int, _skin: SkinDef = null, _tuning: PhysicsTuning = null, _arena: Arena = null) -> void:
	pass


## Fire the pen tip-first along world yaw at pull amount 0..1. rage_mult scales the knockback it deals.
func launch(_yaw: float, _power01: float, _rage_mult: float = 1.0) -> void:
	pass


## Teleport (reposition / round reset). Zeroes all motion and clears is_out.
func place(_pos: Vector3, _yaw: float) -> void:
	pass


func get_yaw() -> float:
	return rotation.y


## Flat, normalised direction the tip points at.
func get_forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, get_yaw())


## true when the pen is (nearly) motionless, per MatchRules settle speeds.
func is_settled() -> bool:
	return true


## Rough slide distance for a launch at power01 with nothing in the way (aim preview, bot).
func predicted_travel_distance(_power01: float) -> float:
	return 0.0


## Network puppet mode: physics frozen, transform driven by apply_net_state().
func set_puppet(_enabled: bool) -> void:
	pass


## [position: Vector3, rotation: Quaternion, linear_velocity: Vector3, angular_velocity: Vector3, is_out: bool]
func get_net_state() -> Array:
	return [global_position, global_basis.get_rotation_quaternion(), linear_velocity, angular_velocity, is_out]


func apply_net_state(_state: Array) -> void:
	pass
