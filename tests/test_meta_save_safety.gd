extends TestCase
## SaveGame must never lose a good profile: full disk, damaged files, crashes mid-save.

const TEMP_PATH := "user://test_save_safety.json"


## A SaveGame whose disk can be "full": only half of the text arrives.
class FullDiskSave extends "res://game/meta/save_game.gd":
	var disk_full: bool = false
	## true = the system reports the error, false = it lies and says all went well.
	var reports_error: bool = true

	func _store_text(file: FileAccess, text: String) -> bool:
		if not disk_full:
			return super(file, text)
		file.store_string(text.left(text.length() / 2))
		return not reports_error


var _save: FullDiskSave


func _ready() -> void:
	_clean_up()
	_save = FullDiskSave.new()
	_save.path_override = TEMP_PATH
	add_child(_save)


func _exit_tree() -> void:
	_save._dirty = false
	_clean_up()


func _clean_up() -> void:
	for file_name in DirAccess.get_files_at("user://"):
		if file_name.begins_with(TEMP_PATH.get_file()):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + file_name))


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Leaves a good main file (5300 coins) and a good backup (5000 coins).
func _store_two_generations() -> void:
	_save.add_coins(4700)
	check(_save.save(), "first save")
	_save.add_coins(300)
	check(_save.save(), "second save")


func test_full_disk_keeps_the_old_save() -> void:
	_store_two_generations()
	var failures: Array[int] = [0]
	_save.save_failed.connect(func() -> void: failures[0] += 1)
	_save.disk_full = true
	for reports_error: bool in [true, false]:
		_save.reports_error = reports_error
		_save.add_coins(1)
		check(not _save.save(), "a truncated write is a failure")
		check(_save._dirty, "still waiting to be saved")
	check_eq(failures[0], 1, "player told once")
	check(not FileAccess.file_exists(TEMP_PATH + ".tmp"), "half-written file removed")
	_save.load_from_disk()
	check_eq(_save.get_coins(), 5300, "old save intact")


func test_saving_works_again_after_space_returns() -> void:
	_save.disk_full = true
	_save.add_coins(50)
	check(not _save.save(), "disk full")
	_save.disk_full = false
	check(_save.save(), "retry works")
	_save.load_from_disk()
	check_eq(_save.get_coins(), 350, "nothing lost")


func test_unopenable_path_fails_cleanly() -> void:
	_save.path_override = "user://no_such_folder/save.json"
	check(not _save.save(), "reported as failed")
	_save.path_override = TEMP_PATH


func test_damaged_save_recovers_from_backup() -> void:
	_store_two_generations()
	_write(TEMP_PATH, "{\"coins\": 53")
	_save.load_from_disk()
	check_eq(_save.get_coins(), 5000, "backup used")
	check(_save.take_notice() != "", "player is told")
	check_eq(_save.take_notice(), "", "but only once")
	check_eq(FileAccess.get_file_as_string(TEMP_PATH + _save.DAMAGED_SUFFIX), "{\"coins\": 53", "damaged file kept")
	check(_save.save(), "repaired save written")
	_save.load_from_disk()
	check_eq(_save.get_coins(), 5000, "repair survives a restart")


func test_crash_between_the_two_renames() -> void:
	_store_two_generations()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))
	_save.load_from_disk()
	check_eq(_save.get_coins(), 5000, "backup used when the main file is missing")


func test_file_damaged_while_running_never_replaces_the_backup() -> void:
	_store_two_generations()
	_write(TEMP_PATH, "garbage")
	check(_save.save(), "save over a damaged file")
	check_eq(FileAccess.get_file_as_string(TEMP_PATH + _save.DAMAGED_SUFFIX), "garbage", "damaged file kept")
	_write(TEMP_PATH, "garbage again")
	_save.load_from_disk()
	check_eq(_save.get_coins(), 5000, "backup is still the good one")
	check(FileAccess.file_exists(TEMP_PATH + _save.DAMAGED_SUFFIX + "2"), "second damaged file kept too")


func test_damaged_without_backup_starts_fresh_with_a_message() -> void:
	_write(TEMP_PATH, "")
	_save.load_from_disk()
	check_eq(_save.get_coins(), _save.STARTING_COINS, "fresh profile")
	check(_save.take_notice() != "", "player is told")
	check(FileAccess.file_exists(TEMP_PATH + _save.DAMAGED_SUFFIX), "damaged file kept")


func test_first_launch_is_silent() -> void:
	_save.load_from_disk()
	check_eq(_save.take_notice(), "", "no message for a new player")
