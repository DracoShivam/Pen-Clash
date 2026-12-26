extends Node
## Autoload "Config": the active tuning resources plus command-line options.
## Designers edit the .tres files in res://data/; the in-game tuning panel edits the
## live copies held here and can save them back.

const FEEL_PATH := "res://data/feel/default_feel.tres"
const RULES_PATH := "res://data/rules/default_rules.tres"
const PHYSICS_PATH := "res://data/physics/default_physics.tres"
## Optional JSON overrides, e.g. pushed by a live-ops server later:
## {"rules": {"turn_time": 15}, "physics": {...}, "feel": {...}}
const REMOTE_OVERRIDES_PATH := "user://remote_config.json"

var feel: FeelConfig
var rules: MatchRules
var physics: PhysicsTuning
## key -> value from "--key=value" / "--flag" after the "--" separator on the command line.
var args: Dictionary = {}


func _ready() -> void:
	args = _parse_args(OS.get_cmdline_user_args())
	feel = _load_or_new(FEEL_PATH, FeelConfig) as FeelConfig
	rules = _load_or_new(RULES_PATH, MatchRules) as MatchRules
	physics = _load_or_new(PHYSICS_PATH, PhysicsTuning) as PhysicsTuning
	apply_overrides_file(REMOTE_OVERRIDES_PATH)


## true when there is no window (dedicated server, simulator, tests).
func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func has_arg(key: String) -> bool:
	return args.has(key)


func get_arg(key: String, default_value: String = "") -> String:
	return String(args.get(key, default_value))


## Applies {"rules": {...}, "physics": {...}, "feel": {...}} on top of the loaded resources.
## The data comes from outside the game, so only exported fields are accepted, values must
## have the right type, and numbers are clamped to the field's range. Anything refused is
## reported as a warning and skipped.
func apply_overrides(overrides: Dictionary) -> void:
	var targets := {"feel": feel, "rules": rules, "physics": physics}
	for section: Variant in overrides:
		if not targets.has(section) or not overrides[section] is Dictionary:
			push_warning("Config: ignored override section '%s'" % section)
			continue
		_apply_section(targets[section], str(section), overrides[section])
	Events.tuning_changed.emit()


static func _apply_section(target: Resource, section: String, values: Dictionary) -> void:
	var fields := {}
	for info: Dictionary in target.get_property_list():
		var is_exported: bool = info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and info["usage"] & PROPERTY_USAGE_EDITOR
		if is_exported:
			fields[info["name"]] = info
	for key: Variant in values:
		var value: Variant = _clean_override(fields[key], values[key]) if fields.has(key) else null
		if value == null:
			push_warning("Config: ignored override %s.%s = %s" % [section, key, values[key]])
		else:
			target.set(key, value)


## The value converted to the field's type and range, or null if it does not fit.
static func _clean_override(field: Dictionary, value: Variant) -> Variant:
	match field["type"]:
		TYPE_BOOL:
			return value if value is bool else null
		TYPE_INT, TYPE_FLOAT:
			if not (value is int or value is float) or not is_finite(value):
				return null
			var number := _clamp_to_range(field, float(value))
			return roundi(number) if field["type"] == TYPE_INT else number
		TYPE_STRING, TYPE_STRING_NAME:
			return value if value is String or value is StringName else null
		TYPE_COLOR:
			if value is String and Color.html_is_valid(value):
				return Color.html(value)
			return value if value is Color else null
		TYPE_PACKED_STRING_ARRAY:
			var is_list: bool = value is PackedStringArray or (value is Array and (value as Array).all(func(item: Variant) -> bool: return item is String))
			return PackedStringArray(value) if is_list else null
	return null


static func _clamp_to_range(field: Dictionary, number: float) -> float:
	if field["hint"] != PROPERTY_HINT_RANGE:
		return number
	var parts: PackedStringArray = str(field["hint_string"]).split(",")
	var low := number if parts.has("or_less") else maxf(number, float(parts[0]))
	return low if parts.has("or_greater") else minf(low, float(parts[1]))


func apply_overrides_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		apply_overrides(parsed)


func _load_or_new(path: String, type: Script) -> Resource:
	if ResourceLoader.exists(path):
		# Duplicate so live tuning never silently edits the cached file resource.
		return ResourceLoader.load(path).duplicate(true)
	return type.new()


static func _parse_args(raw: PackedStringArray) -> Dictionary:
	var out := {}
	for a in raw:
		var s := a.trim_prefix("--")
		var eq := s.find("=")
		if eq == -1:
			out[s] = "true"
		else:
			out[s.substr(0, eq)] = s.substr(eq + 1)
	return out
