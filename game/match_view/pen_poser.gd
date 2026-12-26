class_name PenPoser
extends Node
## Moves only the LOOK of a pen while its owner winds up a flick: it leans back with the
## pull and trembles near full power. The physics body never moves.

## How far the pen slides back, away from the flick direction, at full pull (units).
@export_range(0.0, 1.0, 0.01) var pull_back_distance: float = 0.16
## Pull amount above which the pen starts to tremble.
@export_range(0.0, 1.0, 0.01) var tremble_threshold: float = 0.85
## Tremble size at full pull (units).
@export_range(0.0, 0.2, 0.005) var tremble_amount: float = 0.03

var _visual: Node3D
var _rest_position: Vector3


## Shows `pen` wound up for a flick along a world yaw (radians) with the bow pulled by power01.
func pose(pen: PenBody, flick_yaw: float, power01: float) -> void:
	if pen.visual != _visual:
		clear()
		_visual = pen.visual
		if _visual:
			_rest_position = _visual.position
	if _visual == null:
		return
	var forward := FlickMath.direction(flick_yaw)
	var offset := -forward * pull_back_distance * power01
	if power01 >= tremble_threshold:
		offset += forward.cross(Vector3.UP) * randf_range(-tremble_amount, tremble_amount)
	_visual.position = _rest_position + pen.global_basis.inverse() * offset


## Puts the pen's look back exactly on its physics body.
func clear() -> void:
	if is_instance_valid(_visual):
		_visual.position = _rest_position
	_visual = null
