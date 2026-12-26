extends Node3D
## Art check scene: every pen and prop on a table with the default backdrop.
## Open and press F6, or from a terminal (note the bare `--`):
##   tools/gd.sh res://assets/gallery.tscn -- --shot=/abs/out.png [--focus=<pen or prop id>] [--view=player|top|side|back] [--round] [--highlight]
## --focus shows one model close up. --view=player is a gameplay-like camera.

const PEN_IDS: Array[String] = ["classic", "tank", "needle", "lancer", "bouncer", "spinner"]
const PROP_IDS: Array[String] = ["book", "eraser", "mug", "sharpener", "ruler", "sticky_notes", "tape_roll", "pencil_cup"]
const TABLE_MATERIAL: ShaderMaterial = preload("res://assets/materials/table_toon.tres")

## Roughly how high a resting barrel sits.
const PEN_HEIGHT := 0.17

## Frames to wait before saving, so shaders and shadows are ready.
@export var shot_delay_frames: int = 30
@export var table_size: Vector2 = Vector2(7.0, 10.0)
@export var table_thickness: float = 0.4

@onready var _camera: Camera3D = $Camera
@onready var _table: MeshInstance3D = $Table


func _ready() -> void:
	var args := _parse_args()
	_build_table(args.has("round"))
	var focus: String = args.get("focus", "")
	if focus.is_empty():
		_line_up_everything()
	else:
		_show_one(focus)
	_place_camera(args.get("view", "focus" if not focus.is_empty() else "all"))
	if args.has("shot"):
		_save_shot(args["shot"])


func _parse_args() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		out[parts[0]] = parts[1] if parts.size() > 1 else ""
	return out


func _build_table(is_round: bool) -> void:
	if is_round:
		var disc := CylinderMesh.new()
		disc.top_radius = table_size.x * 0.5
		disc.bottom_radius = disc.top_radius
		disc.height = table_thickness
		_table.mesh = disc
	else:
		var slab := BoxMesh.new()
		slab.size = Vector3(table_size.x, table_thickness, table_size.y)
		_table.mesh = slab
	_table.position.y = -table_thickness * 0.5
	var material := TABLE_MATERIAL.duplicate() as ShaderMaterial
	material.set_shader_parameter(&"table_size", table_size)
	material.set_shader_parameter(&"round", is_round)
	_table.material_override = material


func _line_up_everything() -> void:
	for i: int in PEN_IDS.size():
		var pen := _spawn("res://assets/pens/%s.tscn" % PEN_IDS[i], Vector3(-2.4 + i * 0.96, PEN_HEIGHT, 3.0))
		if pen is PenVisual:
			(pen as PenVisual).set_highlight(i == 0)
			(pen as PenVisual).set_owner_color(Style.player_color(i % Style.PLAYER_COLORS.size()) if i >= 4 else Color.TRANSPARENT)
	var spots: Array[Vector2] = [Vector2(-1.7, -2.4), Vector2(0.4, 0.9), Vector2(0.5, -3.0), Vector2(1.6, 0.9),
			Vector2(2.4, -1.6), Vector2(-0.9, 1.0), Vector2(0.6, -1.0), Vector2(-2.2, 0.6)]
	for i: int in PROP_IDS.size():
		_spawn("res://assets/props/%s.tscn" % PROP_IDS[i], Vector3(spots[i].x, 0.0, spots[i].y))


func _show_one(id: String) -> void:
	if id in PEN_IDS:
		var active := _spawn("res://assets/pens/%s.tscn" % id, Vector3(0.0, PEN_HEIGHT, 2.6))
		(active as PenVisual).set_highlight(_parse_args().has("highlight"))
		_spawn("res://assets/pens/%s.tscn" % PEN_IDS[(PEN_IDS.find(id) + 1) % PEN_IDS.size()], Vector3(0.0, PEN_HEIGHT, -3.0)).rotation.y = PI
	else:
		_spawn("res://assets/props/%s.tscn" % id, Vector3(0.0, 0.0, 2.6))


func _spawn(path: String, at: Vector3) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	if node is RigidBody3D:
		(node as RigidBody3D).freeze = true
	add_child(node)
	node.position = at
	return node


func _place_camera(view: String) -> void:
	match view:
		"player":
			_look(Vector3(0.0, 2.4, 6.4), Vector3(0.0, 0.1, 0.2))
		"focus":
			_look(Vector3(0.75, 1.15, 4.1), Vector3(0.0, 0.2, 2.5))
		"top":
			_look(Vector3(0.0, 13.0, 0.5), Vector3.ZERO)
		"side":
			_look(Vector3(-7.5, 3.0, 1.0), Vector3(0.0, 0.0, 0.0))
		"back":
			_look(Vector3(0.0, 2.4, -6.4), Vector3(0.0, 0.1, -0.2))
		_:
			_look(Vector3(0.0, 7.0, 8.6), Vector3(0.0, 0.0, 0.3))


func _look(from: Vector3, to: Vector3) -> void:
	_camera.look_at_from_position(from, to)


func _save_shot(path: String) -> void:
	for i: int in shot_delay_frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	print("Gallery shot %s: %s" % [path, error_string(error)])
	get_tree().quit()
