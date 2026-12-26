extends TestCase
## Property list -> editable field extraction used by the tuning panel and validator.


func _field(res: Resource, field_name: StringName) -> TuningField:
	for field in TuningSpec.fields_of(res):
		if field.name == field_name:
			return field
	return null


func test_pen_fields_have_groups_ranges_and_types() -> void:
	var mass := _field(PenDef.new(), &"mass")
	check(mass != null, "mass found")
	check_eq(mass.group, "Body", "group")
	check_eq(mass.kind, TuningField.Kind.FLOAT, "kind")
	check(mass.has_range, "has range")
	check_near(mass.min_value, 0.2)
	check_near(mass.max_value, 6.0)
	check_near(mass.step, 0.05)
	check(mass.help.contains("Heavier pens"), "help text comes from the doc comment")
	var rarity := _field(PenDef.new(), &"rarity")
	check_eq(rarity.kind, TuningField.Kind.ENUM, "rarity kind")
	check_eq(rarity.options.get("Epic"), 2, "enum value")


func test_ids_and_references_are_not_editable() -> void:
	for hidden: StringName in [&"id", &"model_scene_path", &"default_skin", &"skins", &"resource_path"]:
		check(_field(PenDef.new(), hidden) == null, "%s should be hidden" % hidden)


func test_feel_fields_cover_bool_color_words_and_int() -> void:
	var feel := FeelConfig.new()
	check_eq(_field(feel, &"hitstop_enabled").kind, TuningField.Kind.BOOL)
	check_eq(_field(feel, &"hitstop_enabled").group, "Hit Stop")
	check_eq(_field(feel, &"impact_frame_color_a").kind, TuningField.Kind.COLOR)
	check_eq(_field(feel, &"popup_words_weak").kind, TuningField.Kind.WORDS)
	check_eq(_field(feel, &"haptic_ms_at_max").kind, TuningField.Kind.INT)


func test_overrides_survive_a_json_round_trip() -> void:
	var source := FeelConfig.new()
	source.shake_intensity = 2.5
	source.impact_frame_color_a = Color.RED
	source.popup_words_weak = ["BOP!"]
	var copy := FeelConfig.new()
	check_eq(TuningSpec.changed_fields(source, copy).size(), 3, "three fields differ")
	TuningSpec.apply_overrides(copy, JSON.parse_string(JSON.stringify(TuningSpec.to_overrides(source))))
	check_eq(TuningSpec.changed_fields(source, copy).size(), 0, "nothing differs after applying")
