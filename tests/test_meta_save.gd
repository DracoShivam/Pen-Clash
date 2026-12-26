extends TestCase
## SaveGame: wallet, ownership and the JSON round trip.

const TEMP_PATH := "user://test_save_game.json"

var _save: Node


func _ready() -> void:
	_save = load("res://game/meta/save_game.gd").new()
	_save.path_override = TEMP_PATH
	_delete_file()
	add_child(_save)


func _exit_tree() -> void:
	_save._dirty = false
	_delete_file()


func _delete_file() -> void:
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))


func test_fresh_profile_has_starting_coins() -> void:
	check_eq(_save.get_coins(), 300, "starting coins")
	check_eq(_save.get_gems(), 0, "starting gems")


func test_spending() -> void:
	check(_save.spend_coins(100), "can afford 100")
	check_eq(_save.get_coins(), 200, "after spending")
	check(not _save.spend_coins(201), "cannot overspend")
	check(not _save.spend_coins(-5), "negative spend refused")
	check_eq(_save.get_coins(), 200, "unchanged after refusals")


func test_unlock_and_free_items() -> void:
	check(not _save.owns(&"made_up_item"), "unknown item not owned")
	_save.unlock(&"made_up_item")
	check(_save.owns(&"made_up_item"), "owned after unlock")
	for pen: PenDef in Catalog.pens:
		check_eq(_save.owns(pen.id), pen.unlocked_by_default, "default ownership of %s" % pen.id)


func test_round_trip_through_file() -> void:
	_save.add_coins(45)
	_save.add_gems(3)
	_save.unlock(&"made_up_item")
	_save.selected_pen_id = &"tank"
	_save.set_setting("shake", 0.25)
	_save.set_setting("player_name", "INKY")
	_save.record_match(true)
	_save.save()
	_save.load_from_disk()
	check_eq(_save.get_coins(), 345, "coins")
	check_eq(_save.get_gems(), 3, "gems")
	check(_save.owns(&"made_up_item"), "ownership")
	check_eq(_save.selected_pen_id, &"tank", "selected pen")
	check_near(float(_save.get_setting("shake", 1.0)), 0.25, 0.001, "shake")
	check_eq(_save.get_setting("player_name", ""), "INKY", "name")
	check_eq(_save.get_setting("haptics", false), true, "untouched default kept")
	check_eq(_save.get_stat(&"wins"), 1, "wins")


func test_damaged_file_starts_fresh() -> void:
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	file.store_string("[1, 2]")
	file.close()
	_save.load_from_disk()
	check_eq(_save.get_coins(), 300, "fresh profile after damage")


func test_reset() -> void:
	_save.add_coins(999)
	_save.unlock(&"made_up_item")
	_save.reset()
	check_eq(_save.get_coins(), 300, "coins after reset")
	check(not _save.owns(&"made_up_item"), "ownership after reset")
