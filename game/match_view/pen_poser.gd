class_name PenPoser
extends Node
## Moves only the LOOK of a pen while its owner aims: swings it to the aimed direction,
## slides it back as the bow is pulled and trembles near full power. The physics body
## never moves, so nobody can shove the opponent just by aiming.

## How far the pen slides back at full pull (units).
@export_range(0.0, 1.5, 0.05) var pull_back_distance: float = 0.55
## Pull amount above which the pen starts to tremble.
@export_range(0.0, 1.0, 0.01) var tremble_threshold: float = 0.85
## Tremble size at full pull (units).
@export_range(0.0, 0.2, 0.005) var tremble_amount: float = 0.03

var _pen: PenBody
var _visual: Node3D
var _rest_transform: Transform3D


## Shows `pen` aimed along a world yaw (radians) with the bow pulled by power01.
func pose(pen: PenBody, yaw: float, power01: float) -> void:
	if pen != _pen:
		clear()
		_pen = pen
		_visual = pen.visual
		if _visual:
			_rest_transform = _visual.transform
	if _visual == null:
		return
	var swing := Basis(Vector3.UP, wrapf(yaw - pen.get_yaw(), -PI, PI))
	var offset := swing * Vector3.BACK * pull_back_distance * power01
	if power01 >= tremble_threshold:
		offset += swing * Vector3.RIGHT * randf_range(-tremble_amount, tremble_amount)
	_visual.transform = Transform3D(swing, offset) * _rest_transform


## Puts the pen's look back exactly on its physics body.
func clear() -> void:
	if is_instance_valid(_visual):
		_visual.transform = _rest_transform
	_pen = null
	_visual = null
