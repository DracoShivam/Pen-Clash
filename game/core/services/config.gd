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
func apply_overrides(overrides: Dictionary) -> void:
	var targets := {"feel": feel, "rules": rules, "physics": physics}
	for section: String in overrides:
		var target: Resource = targets.get(section)
		if target == null or not overrides[section] is Dictionary:
			continue
		var values: Dictionary = overrides[section]
		for prop: String in values:
			if prop in target:
				target.set(prop, values[prop])
	Events.tuning_changed.emit()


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
