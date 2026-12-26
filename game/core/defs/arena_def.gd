class_name ArenaDef
extends Resource
## One battlefield ("level"). The table and its props are built from this data at
## runtime, so a new arena is just a new .tres file in res://data/arenas/.
## Table top is at y = 0, centred on the origin. X = width, Z = depth.
## Player 1 starts at +Z looking towards -Z; player 2 is the mirror image.

enum TableShape { RECT, ROUND }

@export_group("Identity")
@export var id: StringName = &""
@export var display_name: String = "Arena"
@export_multiline var description: String = ""

@export_group("Table")
@export var table_shape: TableShape = TableShape.RECT
## RECT: x = width, y = depth. ROUND: x = diameter (y ignored).
@export var table_size: Vector2 = Vector2(7.0, 10.0)
@export_range(0.1, 2.0, 0.05) var table_thickness: float = 0.4
## Multiplies every pen's glide damping. Below 1 = slippery, above 1 = sticky.
@export_range(0.3, 3.0, 0.05) var glide_mult: float = 1.0
## A pen below this height has fallen off.
@export var fall_y: float = -2.5

@export_group("Spawns")
## Table-space (x, z) start position for each player.
@export var spawn_positions: Array[Vector2] = [Vector2(0.0, 3.2), Vector2(0.0, -3.2)]
## Facing in degrees for each player. 0 looks towards -Z, 180 towards +Z.
@export var spawn_yaws_deg: Array[float] = [0.0, 180.0]

@export_group("Props")
@export var obstacles: Array[ObstaclePlacement] = []

@export_group("Look")
@export var table_color: Color = Color("f4a259")
@export var accent_color: Color = Color("2ec4b6")
## Scene with lights, sky and scenery around the table.
@export_file("*.tscn") var backdrop_scene_path: String = "res://assets/environment/backdrop_default.tscn"
## Music track id (see Audio). Empty = default battle track.
@export var music_id: StringName = &""

@export_group("Store")
@export var unlocked_by_default: bool = true
@export var price_coins: int = 0
