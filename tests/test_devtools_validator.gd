extends TestCase
## Data validator rules, on definitions built in memory.


func _pen(id: StringName) -> PenDef:
	var pen := PenDef.new()
	pen.id = id
	pen.default_skin = SkinDef.new()
	return pen


func _report(data: Dictionary) -> DataValidator:
	var validator := DataValidator.new()
	validator.validate(data)
	return validator


func test_valid_pen_has_no_errors() -> void:
	var validator := _report({"pens": {"a.tres": _pen(&"a")}})
	check(not validator.has_errors(), validator.report())


func test_duplicate_id_is_an_error() -> void:
	var validator := _report({"pens": {"a.tres": _pen(&"a"), "b.tres": _pen(&"a")}})
	check(validator.report().contains("b.tres: id \"a\" is already used by a.tres"), validator.report())
	check(validator.has_errors(), "is an error")


func test_out_of_range_value_is_an_error() -> void:
	var pen := _pen(&"a")
	pen.max_launch_speed = 55.0
	var validator := _report({"pens": {"a.tres": pen}})
	check(validator.report().contains("max_launch_speed 55.0 is above the allowed 40.0"), validator.report())


func test_spawn_problems_are_errors() -> void:
	var arena := ArenaDef.new()
	arena.id = &"x"
	arena.spawn_positions = [Vector2(0.0, 3.0), Vector2(9.0, 0.0)]
	var prop := ObstaclePlacement.new()
	prop.position = Vector2(0.0, 3.0)
	arena.obstacles = [prop]
	var text := _report({"arenas": {"x.tres": arena}}).report()
	check(text.contains("spawn 1 is inside a prop"), text)
	check(text.contains("spawn 2 is not over the table"), text)


func test_removed_or_misspelled_fields_are_found() -> void:
	var text := "[gd_resource]\n\n[resource]\nmass = 1.0\nturn_arc_deg = 60.0\n"
	check_eq(DataValidator.unknown_fields(text, PenDef.new()), PackedStringArray(["turn_arc_deg"]))


func test_modes_need_a_working_script() -> void:
	var good := GameModeDef.new()
	good.id = &"good"
	var missing := GameModeDef.new()
	missing.id = &"missing"
	missing.script_path = "res://nope.gd"
	var wrong := GameModeDef.new()
	wrong.id = &"wrong"
	wrong.script_path = "res://game/core/defs/pen_def.gd"
	var validator := _report({"modes": {"good.tres": good, "missing.tres": missing, "wrong.tres": wrong}})
	check(not validator.report().contains("good.tres"), validator.report())
	check_eq(validator.count(DataValidator.Severity.ERROR), 2, validator.report())


func test_cosmetic_may_not_reuse_a_pen_id() -> void:
	var cosmetic := CosmeticDef.new()
	cosmetic.id = &"a"
	var text := _report({"pens": {"a.tres": _pen(&"a")}, "cosmetics": {"c.tres": cosmetic}}).report()
	check(text.contains("c.tres: id \"a\" is already used by a.tres in data/pens"), text)


func test_everything_locked_is_an_error() -> void:
	var pen := _pen(&"a")
	pen.unlocked_by_default = false
	check(_report({"pens": {"a.tres": pen}}).has_errors(), "needs a free pen")
