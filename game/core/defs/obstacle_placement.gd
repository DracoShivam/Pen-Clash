class_name ObstaclePlacement
extends Resource
## One prop on an arena table (a book, an eraser, a mug...).

## Prop scene from res://assets/props/. Root must be a RigidBody3D.
@export_file("*.tscn") var scene_path: String = ""
## Table-space position (x, z). The prop sits on the table top.
@export var position: Vector2 = Vector2.ZERO
@export_range(-180.0, 180.0, 1.0) var yaw_deg: float = 0.0
@export_range(0.25, 4.0, 0.05) var scale: float = 1.0
## false = bolted down (a wall). true = can be knocked around and off the table.
@export var pushable: bool = false
## Mass when pushable.
@export_range(0.2, 20.0, 0.1) var mass: float = 3.0
