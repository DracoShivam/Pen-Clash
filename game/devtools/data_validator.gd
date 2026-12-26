class_name DataValidator
extends RefCounted
## Checks the designer data in res://data/ and explains problems in plain language.
## ERROR = will misbehave in game, must be fixed. WARNING = works, but look at it.
## Uses no autoloads, so it also runs from the command line (tools/validate.sh).

enum Severity { ERROR, WARNING }

const FOLDERS: Dictionary = {
	"pens": "res://data/pens",
	"arenas": "res://data/arenas",
	"skins": "res://data/skins",
	"cosmetics": "res://data/cosmetics",
	"bots": "res://data/bots",
	"modes": "res://data/modes",
	"rules": "res://data/rules",
	"physics": "res://data/physics",
	"feel": "res://data/feel",
}
## Sections whose files need a unique id.
const ID_SECTIONS: Array[String] = ["pens", "arenas", "skins", "cosmetics", "bots", "modes"]
## Everything a player can own is saved by id alone, so ids must differ between these too.
const OWNABLE_SECTIONS: Array[String] = ["pens", "arenas", "skins", "cosmetics"]
const GAME_MODE_BASE := "res://game/core/match/modes/game_mode.gd"
const PLAYER_COUNT := 2
## A full-power launch longer than this many table depths is almost certainly suicide.
const MAX_TRAVEL_TABLE_DEPTHS := 1.6
## Half-size assumed for a prop whose model cannot be measured.
const FALLBACK_PROP_HALF_SIZE := Vector2(0.5, 0.5)
## Room a pen needs around its centre line at the start of a round.
const SPAWN_CLEARANCE := 0.1


## One finding.
class Issue extends RefCounted:
	var severity: Severity
	var path: String
	var message: String

	func _init(p_severity: Severity, p_path: String, p_message: String) -> void:
		severity = p_severity
		path = p_path
		message = p_message

	func _to_string() -> String:
		var tag := "ERROR  " if severity == Severity.ERROR else "WARNING"
		return "%s  %s: %s" % [tag, path.trim_prefix("res://"), message]


var issues: Array[Issue] = []


## Validates everything on disk.
static func validate_project() -> DataValidator:
	var validator := DataValidator.new()
	var data := {}
	for section: String in FOLDERS:
		data[section] = validator._load_folder(FOLDERS[section])
	validator.validate(data)
	return validator


## data: section name -> { file path -> Resource }. Sections may be missing.
func validate(data: Dictionary) -> void:
	for section: String in data:
		var files: Dictionary = data[section]
		if ID_SECTIONS.has(section):
			_check_ids(files)
		for path: String in files:
			_check_ranges(path, files[path])
			_check_prices(path, files[path])
	_check_ownable_ids(data)
	for path: String in data.get("skins", {}):
		_check_skin(path, data["skins"][path])
	for path: String in data.get("modes", {}):
		_check_mode(path, data["modes"][path])
	var arenas: Dictionary = data.get("arenas", {})
	var pens: Dictionary = data.get("pens", {})
	for path: String in arenas:
		_check_arena(path, arenas[path], pens.values())
	var tunings: Array = data.get("physics", {}).values()
	var tuning: PhysicsTuning = tunings[0] if not tunings.is_empty() else PhysicsTuning.new()
	for path: String in pens:
		_check_pen(path, pens[path], arenas.values(), tuning)
	for section: String in ["pens", "arenas"]:
		if data.has(section):
			_check_free_item(section, data[section])


func count(severity: Severity) -> int:
	return issues.filter(func(i: Issue) -> bool: return i.severity == severity).size()


func has_errors() -> bool:
	return count(Severity.ERROR) > 0


## Multi-line, human-readable result.
func report() -> String:
	var lines: PackedStringArray = []
	for severity: Severity in [Severity.ERROR, Severity.WARNING]:
		for issue in issues:
			if issue.severity == severity:
				lines.append(str(issue))
	lines.append("%d errors, %d warnings" % [count(Severity.ERROR), count(Severity.WARNING)])
	return "\n".join(lines)


func _error(path: String, message: String) -> void:
	issues.append(Issue.new(Severity.ERROR, path, message))


func _warn(path: String, message: String) -> void:
	issues.append(Issue.new(Severity.WARNING, path, message))


func _load_folder(folder: String) -> Dictionary:
	var out := {}
	for file_name in DirAccess.get_files_at(folder):
		if not file_name.ends_with(".tres"):
			continue
		var path := folder.path_join(file_name)
		var res := ResourceLoader.load(path)
		if res:
			out[path] = res
			for field_name in unknown_fields(FileAccess.get_file_as_string(path), res):
				_warn(path, "%s is not a known field and is ignored (typo, or removed from the game)" % field_name)
		else:
			_error(path, "cannot be opened (broken file or missing script)")
	return out


## Values written in a .tres that its resource type does not have. Godot drops them silently.
static func unknown_fields(tres_text: String, res: Resource) -> PackedStringArray:
	var out: PackedStringArray = []
	var body := tres_text.substr(maxi(tres_text.rfind("\n[resource]"), 0))
	for found in RegEx.create_from_string("(?m)^(\\w+) = ").search_all(body):
		var field_name := found.get_string(1)
		if not field_name in res:
			out.append(field_name)
	return out


func _check_ids(files: Dictionary) -> void:
	var seen := {}
	for path: String in files:
		var id := String(files[path].get("id"))
		if id.is_empty():
			_error(path, "id is empty")
		elif seen.has(id):
			_error(path, "id \"%s\" is already used by %s" % [id, String(seen[id]).get_file()])
		else:
			seen[id] = path
			if id != id.to_lower() or id.contains(" "):
				_error(path, "id \"%s\" must be lowercase with no spaces" % id)


func _check_ownable_ids(data: Dictionary) -> void:
	var owners := {}
	for section in OWNABLE_SECTIONS:
		var files: Dictionary = data.get(section, {})
		for path: String in files:
			var id := String(files[path].get("id"))
			if id != "" and owners.has(id) and owners[id][0] != section:
				_error(path, "id \"%s\" is already used by %s in data/%s" % [id, String(owners[id][1]).get_file(), owners[id][0]])
			else:
				owners[id] = [section, path]


func _check_skin(path: String, skin: SkinDef) -> void:
	var slots := {}
	for cosmetic in skin.bundled_cosmetics:
		if cosmetic == null:
			_error(path, "bundled_cosmetics has an empty slot")
		elif slots.has(cosmetic.slot):
			_error(path, "bundles two items for the %s slot (%s and %s)" % [CosmeticDef.SLOT_KEYS[cosmetic.slot], slots[cosmetic.slot], cosmetic.id])
		else:
			slots[cosmetic.slot] = cosmetic.id


func _check_mode(path: String, mode: GameModeDef) -> void:
	if not ResourceLoader.exists(mode.script_path):
		_error(path, "script_path points to a missing file (%s)" % mode.script_path)
	elif not _is_game_mode(load(mode.script_path) as GDScript):
		_error(path, "script_path must be a script that extends GameMode (%s)" % mode.script_path)
	if mode.rules_override:
		_check_ranges(path + " rules_override", mode.rules_override)


static func _is_game_mode(script: GDScript) -> bool:
	if script == null or not script.can_instantiate():
		return false
	var base := script.get_base_script()
	while base:
		if base.resource_path == GAME_MODE_BASE:
			return true
		base = base.get_base_script()
	return false


func _check_ranges(path: String, res: Resource) -> void:
	for field in TuningSpec.fields_of(res):
		if not field.has_range:
			continue
		var value := float(res.get(field.name))
		var tolerance := field.step * 0.01
		if value > field.max_value + tolerance:
			_error(path, "%s %s is above the allowed %s" % [field.name, _num(value), _num(field.max_value)])
		elif value < field.min_value - tolerance:
			_error(path, "%s %s is below the allowed %s" % [field.name, _num(value), _num(field.min_value)])


func _check_prices(path: String, res: Resource) -> void:
	for price_field: String in ["price_coins", "price_gems"]:
		if price_field in res and int(res.get(price_field)) < 0:
			_error(path, "%s is negative" % price_field)
	if not "unlocked_by_default" in res or res.get("unlocked_by_default"):
		return
	var gems := int(res.get("price_gems")) if "price_gems" in res else 0
	if int(res.get("price_coins")) <= 0 and gems <= 0:
		_warn(path, "is locked but has no price, so nobody can get it")


func _check_free_item(section: String, files: Dictionary) -> void:
	for res: Resource in files.values():
		if res.get("unlocked_by_default"):
			return
	_error(FOLDERS[section], "at least one of the %s must be unlocked_by_default" % section)


func _check_file(path: String, field_name: String, target: String) -> void:
	if target.is_empty():
		_warn(path, "%s is empty, a plain fallback is used" % field_name)
	elif not ResourceLoader.exists(target):
		_warn(path, "%s points to a missing file (%s), a plain fallback is used" % [field_name, target])


func _check_pen(path: String, pen: PenDef, arenas: Array, tuning: PhysicsTuning) -> void:
	_check_file(path, "model_scene_path", pen.model_scene_path)
	if pen.default_skin == null:
		_error(path, "default_skin is not set")
	if pen.skins.has(null):
		_error(path, "the skins list has an empty slot")
	if pen.min_launch_speed >= pen.max_launch_speed:
		_error(path, "min_launch_speed %s must be lower than max_launch_speed %s" % [_num(pen.min_launch_speed), _num(pen.max_launch_speed)])
	for arena: ArenaDef in arenas:
		var travel := _slide_distance(pen, arena, tuning)
		var depth := _table_extent(arena).y
		if travel > depth * MAX_TRAVEL_TABLE_DEPTHS:
			_warn(path, "a full-power shot slides %s units on \"%s\", over %sx its table depth (%s)" % [_num(travel), arena.display_name, _num(MAX_TRAVEL_TABLE_DEPTHS), _num(depth)])


func _check_arena(path: String, arena: ArenaDef, pens: Array) -> void:
	_check_file(path, "backdrop_scene_path", arena.backdrop_scene_path)
	var size := _table_extent(arena)
	if size.x <= 0.0 or size.y <= 0.0:
		_error(path, "table_size must be larger than zero")
	if arena.fall_y >= 0.0:
		_error(path, "fall_y %s must be below the table top (negative)" % _num(arena.fall_y))
	if arena.spawn_positions.size() < PLAYER_COUNT:
		_error(path, "needs %d spawn_positions" % PLAYER_COUNT)
	if arena.spawn_yaws_deg.size() < PLAYER_COUNT:
		_error(path, "needs %d spawn_yaws_deg" % PLAYER_COUNT)
	for i in arena.obstacles.size():
		var prop := arena.obstacles[i]
		var label := "prop #%d" % (i + 1)
		if prop == null:
			_error(path, "%s is an empty slot" % label)
			continue
		_check_file(path, label + " scene_path", prop.scene_path)
		_check_ranges(path + " " + label, prop)
		if not _over_table(arena, prop.position):
			_warn(path, "%s (%s) is not over the table" % [label, prop.scene_path.get_file().get_basename()])
	_check_spawns(path, arena, pens)


func _check_spawns(path: String, arena: ArenaDef, pens: Array) -> void:
	var half_length := 0.0
	var radius := 0.0
	for pen: PenDef in pens:
		half_length = maxf(half_length, pen.length * 0.5)
		radius = maxf(radius, pen.radius)
	for i in arena.spawn_positions.size():
		var spawn := arena.spawn_positions[i]
		if not _over_table(arena, spawn):
			_error(path, "spawn %d is not over the table" % (i + 1))
		var yaw := deg_to_rad(arena.spawn_yaws_deg[i]) if i < arena.spawn_yaws_deg.size() else 0.0
		var nose := Vector2(-sin(yaw), -cos(yaw)) * half_length
		for prop in arena.obstacles:
			if prop and _segment_hits_prop(spawn - nose, spawn + nose, radius + SPAWN_CLEARANCE, prop):
				_error(path, "spawn %d is inside a prop (%s)" % [i + 1, prop.scene_path.get_file().get_basename()])


## Full-power slide with nothing in the way. Same maths as PenBody.slide_distance.
static func _slide_distance(pen: PenDef, arena: ArenaDef, tuning: PhysicsTuning) -> float:
	var speed := pen.max_launch_speed
	var damp := maxf(pen.linear_damp * arena.glide_mult, 0.01)
	var brake := tuning.stop_brake * arena.glide_mult
	if brake <= 0.0:
		return speed / damp
	return speed / damp - brake / (damp * damp) * log(1.0 + speed * damp / brake)


static func _table_extent(arena: ArenaDef) -> Vector2:
	if arena.table_shape == ArenaDef.TableShape.ROUND:
		return Vector2(arena.table_size.x, arena.table_size.x)
	return arena.table_size


static func _over_table(arena: ArenaDef, point: Vector2) -> bool:
	if arena.table_shape == ArenaDef.TableShape.ROUND:
		return point.length() <= arena.table_size.x * 0.5
	return absf(point.x) <= arena.table_size.x * 0.5 and absf(point.y) <= arena.table_size.y * 0.5


## Does a pen lying from a to b (table space) overlap the prop's footprint?
static func _segment_hits_prop(a: Vector2, b: Vector2, clearance: float, prop: ObstaclePlacement) -> bool:
	const SAMPLES := 8
	var footprint := _prop_footprint(prop.scene_path)
	footprint = Rect2(footprint.position * prop.scale, footprint.size * prop.scale).grow(clearance)
	for i in SAMPLES + 1:
		var offset := a.lerp(b, float(i) / SAMPLES) - prop.position
		# Table space (x, z): a +Y yaw turns the prop by -yaw here, so undo it with +yaw.
		if footprint.has_point(offset.rotated(deg_to_rad(prop.yaw_deg))):
			return true
	return false


## Flat (x, z) bounds of a prop scene, measured from its collision shapes.
static func _prop_footprint(scene_path: String) -> Rect2:
	var fallback := Rect2(-FALLBACK_PROP_HALF_SIZE, FALLBACK_PROP_HALF_SIZE * 2.0)
	if not ResourceLoader.exists(scene_path):
		return fallback
	var scene := ResourceLoader.load(scene_path) as PackedScene
	if scene == null:
		return fallback
	var root := scene.instantiate()
	var bounds := AABB()
	var found := false
	for node in root.find_children("*", "CollisionShape3D", true, false):
		var shape_node := node as CollisionShape3D
		if shape_node.shape == null:
			continue
		var box := shape_node.transform * shape_node.shape.get_debug_mesh().get_aabb()
		bounds = bounds.merge(box) if found else box
		found = true
	root.free()
	if not found:
		return fallback
	return Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)


static func _num(value: float) -> String:
	return str(snappedf(value, 0.01))
