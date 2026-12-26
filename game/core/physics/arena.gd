class_name Arena
extends Node3D
## CONTRACT STUB - the physics owner replaces the bodies, the signatures stay.
## Runtime battlefield built from an ArenaDef: table, props, backdrop.
## Table top is at y = 0, centred on this node's origin.

var def: ArenaDef


## Factory: builds the whole arena node tree from data.
static func build(_def: ArenaDef) -> Arena:
	var a := Arena.new()
	a.def = _def
	return a


## Is this world position above the table top? margin > 0 shrinks the table.
func is_over_table(_world_pos: Vector3, _margin: float = 0.0) -> bool:
	return true


## Nearest point over the table (y kept).
func clamp_to_table(world_pos: Vector3, _margin: float = 0.0) -> Vector3:
	return world_pos


## Distance from a point to the table edge along a flat direction (INF if already off).
func distance_to_edge(_from: Vector3, _dir: Vector3) -> float:
	return 0.0


func get_spawn_position(_player_index: int) -> Vector3:
	return Vector3.ZERO


## Spawn facing in radians.
func get_spawn_yaw(_player_index: int) -> float:
	return 0.0


## Can this pen be dropped here (not inside a prop or another pen)? Used by reposition.
func is_spot_free(_world_pos: Vector3, _yaw: float, _pen: PenBody, _min_pen_gap: float = 0.0) -> bool:
	return true


## Puts pushable props back where the ArenaDef says (new round).
func reset_props() -> void:
	pass
