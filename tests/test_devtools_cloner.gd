extends TestCase
## New Pen / New Arena copying (shell scripts and editor dock share this code).

const Cloner := preload("res://addons/penfight_tools/def_cloner.gd")
const TEMP_PATH := "user://test_cloned_pen.tres"


func test_rewritten_pen_loads_with_new_identity() -> void:
	var source := PenDef.new()
	source.id = &"old"
	source.display_name = "Old"
	source.mass = 2.5
	source.default_skin = SkinDef.new()
	source.default_skin.id = &"old_skin"
	ResourceSaver.save(source, TEMP_PATH)
	var text := Cloner.rewrite(FileAccess.get_file_as_string(TEMP_PATH), "fresh", "Fresh \"One\"")
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var pen := ResourceLoader.load(TEMP_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PenDef
	check(pen != null, "copy loads")
	if pen:
		check_eq(pen.id, &"fresh")
		check_eq(pen.display_name, "Fresh \"One\"")
		check_near(pen.mass, 2.5)
		check_eq(pen.default_skin.id, &"old_skin", "skins inside the file keep their id")
	DirAccess.remove_absolute(TEMP_PATH)


func test_missing_id_line_is_added() -> void:
	var text := Cloner.rewrite("[gd_resource type=\"Resource\" uid=\"uid://abc\" format=3]\n\n[resource]\nscript = ExtResource(\"1\")\n", "fresh", "Fresh")
	check(text.contains("id = &\"fresh\""), text)
	check(not text.contains("uid://abc"), "uid removed")


func test_bad_ids_are_refused() -> void:
	check(Cloner.clone("pen", "Bad Id").has("error"), "spaces and capitals refused")
