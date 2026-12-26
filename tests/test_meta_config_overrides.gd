extends TestCase
## Config.apply_overrides: remote tuning is untrusted input.

var _config: Node


func _ready() -> void:
	_config = load("res://game/core/services/config.gd").new()
	_config.feel = FeelConfig.new()
	_config.rules = MatchRules.new()
	_config.physics = PhysicsTuning.new()


func _exit_tree() -> void:
	_config.free()


func test_good_values_apply() -> void:
	_config.apply_overrides({"rules": {"turn_time": 15, "rounds_to_win": 3.0}, "feel": {"shake_enabled": false, "ring_out_text": "BYE!"}})
	check_near(_config.rules.turn_time, 15.0, 0.001, "float from int")
	check_eq(_config.rules.rounds_to_win, 3, "int from JSON number")
	check_eq(_config.feel.shake_enabled, false, "bool")
	check_eq(_config.feel.ring_out_text, "BYE!", "text")


func test_numbers_are_clamped() -> void:
	_config.apply_overrides({"physics": {"gravity": 1e9}, "rules": {"rounds_to_win": -4}})
	check_near(_config.physics.gravity, 80.0, 0.001, "top of the range")
	check_eq(_config.rules.rounds_to_win, 1, "bottom of the range")


func test_bad_input_is_ignored() -> void:
	var gravity: float = _config.physics.gravity
	var script: Script = _config.physics.get_script()
	_config.apply_overrides({
		"physics": {"gravity": "lots", "script": null, "resource_path": "res://x", "gravty": 5, "knockback_bonus": null},
		"nonsense": {"a": 1},
		"rules": 7,
	})
	check_eq(_config.physics.gravity, gravity, "wrong type refused")
	check_eq(_config.physics.get_script(), script, "script untouched")
	check_eq(_config.physics.resource_path, "", "built-ins untouched")


func test_every_exported_default_survives_a_round_trip() -> void:
	for section: String in ["feel", "rules", "physics"]:
		var target: Resource = _config.get(section)
		for info: Dictionary in target.get_property_list():
			if info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and info["usage"] & PROPERTY_USAGE_EDITOR and info["type"] != TYPE_OBJECT:
				var before: Variant = target.get(info["name"])
				check(_config._clean_override(info, before) != null, "%s.%s can be overridden" % [section, info["name"]])
