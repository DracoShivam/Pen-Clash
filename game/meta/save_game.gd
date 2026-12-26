extends Node
## Autoload "SaveGame": the player's profile (wallet, owned items, loadout, settings, stats).
## Stored as JSON in user://save.json. Changes are written shortly after they happen and
## always when the app is paused or closed.

## Premium currency total changed.
signal gems_changed(total: int)

const SAVE_VERSION := 1
const SAVE_PATH := "user://save.json"
const STARTING_COINS := 300
## Changes inside this window (seconds) share one disk write, e.g. while dragging a slider.
const WRITE_DELAY := 0.4
## Settings a fresh profile starts with.
const DEFAULT_SETTINGS := {
	"sfx_volume": 0.9,
	"music_volume": 0.7,
	"shake": 1.0,
	"haptics": true,
	"player_name": "PLAYER 1",
}

## The pen the player last equipped.
var selected_pen_id: StringName:
	get:
		return StringName(str(_data["selected_pen"]))
	set(value):
		_data["selected_pen"] = String(value)
		_mark_dirty()

## Tests set this to write to a temp file. Empty = SAVE_PATH, and no writing when headless.
var path_override: String = ""

var _data: Dictionary = _fresh_data()
var _dirty: bool = false
var _write_timer: Timer


func _ready() -> void:
	_write_timer = Timer.new()
	_write_timer.one_shot = true
	_write_timer.ignore_time_scale = true
	_write_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_write_timer.timeout.connect(save)
	add_child(_write_timer)
	load_from_disk()


func _notification(what: int) -> void:
	var leaving := what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_EXIT_TREE
	if leaving and _dirty:
		save()


# --- Wallet -----------------------------------------------------------------------

## Soft currency the player has.
func get_coins() -> int:
	return int(_data["coins"])


## Gives coins (match rewards, packs). Negative amounts are ignored; use spend_coins().
func add_coins(n: int) -> void:
	if n <= 0:
		return
	_data["coins"] = get_coins() + n
	_mark_dirty()
	Events.coins_changed.emit(get_coins())


## Takes coins if the player can afford it. Returns false and changes nothing otherwise.
func spend_coins(n: int) -> bool:
	if n < 0 or get_coins() < n:
		return false
	_data["coins"] = get_coins() - n
	_mark_dirty()
	Events.coins_changed.emit(get_coins())
	return true


## Premium currency the player has.
func get_gems() -> int:
	return int(_data["gems"])


## Gives premium currency.
func add_gems(n: int) -> void:
	if n <= 0:
		return
	_data["gems"] = get_gems() + n
	_mark_dirty()
	gems_changed.emit(get_gems())


## Takes gems if the player can afford it. Returns false and changes nothing otherwise.
func spend_gems(n: int) -> bool:
	if n < 0 or get_gems() < n:
		return false
	_data["gems"] = get_gems() - n
	_mark_dirty()
	gems_changed.emit(get_gems())
	return true


# --- Ownership --------------------------------------------------------------------

## True if the player has this pen, skin, arena or product. Free items are always owned.
func owns(item_id: StringName) -> bool:
	if (_data["owned"] as Array).has(String(item_id)):
		return true
	return _is_free(item_id)


## Gives an item permanently.
func unlock(item_id: StringName) -> void:
	if item_id == &"" or owns(item_id):
		return
	(_data["owned"] as Array).append(String(item_id))
	_mark_dirty()
	Events.item_unlocked.emit(item_id)


# --- Loadout ----------------------------------------------------------------------

## The equipped pen, or the first pen in the catalog if the saved one is gone or locked.
func get_selected_pen() -> PenDef:
	var pen: PenDef = Catalog.get_pen(selected_pen_id)
	return pen if pen and owns(pen.id) else Catalog.default_pen()


## The skin equipped on a pen (its default skin if none was chosen).
func get_skin_for(pen: PenDef) -> SkinDef:
	var chosen := StringName(str((_data["skins"] as Dictionary).get(String(pen.id), "")))
	for skin in pen.skins:
		if skin and skin.id == chosen and owns(skin.id):
			return skin
	return pen.default_skin


## Equips a skin on a pen.
func set_skin_for(pen: PenDef, skin: SkinDef) -> void:
	(_data["skins"] as Dictionary)[String(pen.id)] = String(skin.id)
	_mark_dirty()


# --- Settings and stats -----------------------------------------------------------

## Reads an option. Known keys are listed in DEFAULT_SETTINGS; any other key is allowed too.
func get_setting(key: String, default: Variant) -> Variant:
	return (_data["settings"] as Dictionary).get(key, default)


## Stores an option (must be JSON-friendly: bool, number, string).
func set_setting(key: String, value: Variant) -> void:
	(_data["settings"] as Dictionary)[key] = value
	_mark_dirty()


## Lifetime counters: &"matches" or &"wins".
func get_stat(stat: StringName) -> int:
	return int((_data["stats"] as Dictionary).get(String(stat), 0))


## Counts a finished match in the player's stats.
func record_match(won: bool) -> void:
	var stats: Dictionary = _data["stats"]
	stats["matches"] = get_stat(&"matches") + 1
	if won:
		stats["wins"] = get_stat(&"wins") + 1
	_mark_dirty()


# --- Disk -------------------------------------------------------------------------

## Writes the profile now. Does nothing in headless runs (server, simulator, tests)
## unless path_override is set.
func save() -> void:
	_dirty = false
	if not _can_write():
		return
	# Write to a side file first so a crash mid-write can never destroy the profile.
	var path := _path()
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("SaveGame: cannot write %s (%s)" % [temp, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(_data, "\t"))
	file.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path))


## Reads the profile again, replacing what is in memory.
func load_from_disk() -> void:
	_data = _fresh_data()
	if not _can_write() or not FileAccess.file_exists(_path()):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path()))
	if not parsed is Dictionary:
		push_warning("SaveGame: save file is damaged, starting fresh")
		return
	_merge(_data, _migrate(parsed as Dictionary))


## Wipes everything back to a new player.
func reset() -> void:
	_data = _fresh_data()
	save()
	Events.coins_changed.emit(get_coins())
	gems_changed.emit(get_gems())


## Upgrades old saves. When SAVE_VERSION goes up, add one `if version < N` step here.
func _migrate(data: Dictionary) -> Dictionary:
	data["version"] = SAVE_VERSION
	return data


static func _fresh_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": STARTING_COINS,
		"gems": 0,
		"owned": [],
		"selected_pen": "",
		"skins": {},
		"settings": DEFAULT_SETTINGS.duplicate(),
		"stats": {"matches": 0, "wins": 0},
	}


## Copies loaded values over the defaults, keeping defaults for missing or wrong-typed keys.
static func _merge(base: Dictionary, loaded: Dictionary) -> void:
	for key: String in loaded:
		var value: Variant = loaded[key]
		if base.get(key) is Dictionary:
			if value is Dictionary:
				(base[key] as Dictionary).merge(value as Dictionary, true)
		elif base.get(key) is Array:
			if value is Array:
				base[key] = value
		else:
			base[key] = value


func _is_free(item_id: StringName) -> bool:
	var pen: PenDef = Catalog.get_pen(item_id)
	if pen:
		return pen.unlocked_by_default
	var arena: ArenaDef = Catalog.get_arena(item_id)
	if arena:
		return arena.unlocked_by_default
	var skin: SkinDef = Catalog.get_skin(item_id)
	if skin:
		return skin.unlocked_by_default
	for owner_pen: PenDef in Catalog.pens:
		for pen_skin in owner_pen.skins:
			if pen_skin and pen_skin.id == item_id:
				return pen_skin.unlocked_by_default
	return false


func _mark_dirty() -> void:
	_dirty = true
	if _write_timer and _write_timer.is_inside_tree() and _write_timer.is_stopped():
		_write_timer.start(WRITE_DELAY)


func _can_write() -> bool:
	return path_override != "" or not Config.is_headless()


func _path() -> String:
	return path_override if path_override != "" else SAVE_PATH
