extends TestCase
## Every art path promised in docs/DESIGN.md exists, loads and has the right shape and size.

const PROP_IDS: Array[String] = ["book", "eraser", "mug", "sharpener", "ruler", "sticky_notes", "tape_roll", "pencil_cup"]
const LENGTH_TOLERANCE := 0.02
## Caps and clips may poke out of the barrel by this much.
const MAX_BULGE := 0.1


func test_pens_match_their_defs() -> void:
	for path: String in ResourceLoader.list_directory("res://data/pens"):
		var def := load("res://data/pens/" + path) as PenDef
		if def == null:
			continue
		var scene_path := "res://assets/pens/%s.tscn" % def.id
		if not ResourceLoader.exists(scene_path):
			check(false, "missing " + scene_path)
			continue
		var visual := (load(scene_path) as PackedScene).instantiate() as PenVisual
		check(visual != null, "%s root is not a PenVisual" % scene_path)
		# Both orders must work: skin before and after entering the tree.
		visual.apply_skin(def.default_skin)
		add_child(visual)
		visual.apply_skin(null)
		visual.set_owner_color(Style.CYAN)
		visual.set_highlight(true)
		var bounds := _bounds(visual)
		check_near(bounds.size.z, def.length, LENGTH_TOLERANCE, "%s length" % def.id)
		check_near(bounds.get_center().z, 0.0, LENGTH_TOLERANCE, "%s centring" % def.id)
		check(bounds.size.x * 0.5 >= def.radius * 0.95 and bounds.size.x * 0.5 <= def.radius + MAX_BULGE, "%s width %f" % [def.id, bounds.size.x])
		visual.queue_free()


func test_props_are_layered_bodies_on_the_table() -> void:
	for id: String in PROP_IDS:
		var body := (load("res://assets/props/%s.tscn" % id) as PackedScene).instantiate() as RigidBody3D
		check(body != null, "%s root is not a RigidBody3D" % id)
		body.freeze = true
		add_child(body)
		check_eq(body.collision_layer, 4, id + " layer")
		check_eq(body.collision_mask, 15, id + " mask")
		check(not body.find_children("*", "CollisionShape3D").is_empty(), id + " has no shape")
		check_near(_bounds(body).position.y, 0.0, LENGTH_TOLERANCE, id + " base height")
		body.queue_free()


func test_environment_and_materials_load() -> void:
	var backdrop := (load("res://assets/environment/backdrop_default.tscn") as PackedScene).instantiate() as Node3D
	add_child(backdrop)
	check(backdrop.find_children("*", "Camera3D").is_empty(), "backdrop must not own a camera")
	check_eq(backdrop.find_children("*", "DirectionalLight3D").size(), 1, "suns")
	check_eq(backdrop.find_children("*", "WorldEnvironment").size(), 1, "environments")
	backdrop.queue_free()
	var table := load("res://assets/materials/table_toon.tres") as ShaderMaterial
	check(table != null and table.shader != null, "table material")
	check(load("res://assets/shaders/toon.gdshader") is Shader, "toon shader")


func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box := mesh.global_transform * mesh.get_aabb()
		out = box if out.size == Vector3.ZERO else out.merge(box)
	return out
