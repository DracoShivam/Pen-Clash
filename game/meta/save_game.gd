extends Node
## Autoload "SaveGame": the player's profile (wallet, owned items, loadout, settings, stats).
## Stored as JSON in user://save.json. Changes are written shortly after they happen and
## always when the app is paused or closed.

## Premium currency total changed.
signal gems_changed(total: int)
## The profile could not be written (for example: phone storage is full). It is retried
## automatically; this fires once per run of failures so the player can be told.
signal save_failed()

const SAVE_VERSION := 1
const SAVE_PATH := "user://save.json"
## The previous good save. Used when the main file is missing or damaged.
const BACKUP_SUFFIX := ".bak"
## A save that could not be read is kept under this name before a new one is written.
const DAMAGED_SUFFIX := ".damaged"
const STARTING_COINS := 300
## Changes inside this window (seconds) share one disk write, e.g. while dragging a slider.
const WRITE_DELAY := 0.4
## Seconds before trying again after a failed write.
const RETRY_DELAY := 5.0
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
var _failing: bool = false
var _notice: String = ""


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


## Online play: replaces wallet and owned items with what the backend says (it is always
## right). Use the "coins"/"gems" of get_wallet() and the "item_ids" of get_inventory().
func apply_server_state(coins: int, gems: int, item_ids: Array) -> void:
	_data["coins"] = maxi(coins, 0)
	_data["gems"] = maxi(gems, 0)
	_data["owned"] = item_ids.map(func(id: Variant) -> String: return str(id))
	_mark_dirty()
	Events.coins_changed.emit(get_coins())
	gems_changed.emit(get_gems())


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


## The cosmetic the player chose for a pen's slot, or null if none was chosen (or it is
## no longer owned). See get_loadout() for what the pen really wears.
func get_equipped_cosmetic(pen_id: StringName, slot: CosmeticDef.Slot) -> CosmeticDef:
	var worn: Variant = (_data["cosmetics"] as Dictionary).get(String(pen_id))
	if not worn is Dictionary:
		return null
	var cosmetic: CosmeticDef = Catalog.get_cosmetic(StringName(str((worn as Dictionary).get(CosmeticDef.SLOT_KEYS[slot], ""))))
	return cosmetic if cosmetic != null and cosmetic.slot == slot and owns(cosmetic.id) else null


## Equips a cosmetic on a pen. null clears the slot, so the skin's own extras show again.
func set_equipped_cosmetic(pen_id: StringName, slot: CosmeticDef.Slot, cosmetic: CosmeticDef) -> void:
	var all_pens: Dictionary = _data["cosmetics"]
	if not all_pens.get(String(pen_id)) is Dictionary:
		all_pens[String(pen_id)] = {}
	var worn: Dictionary = all_pens[String(pen_id)]
	if cosmetic == null:
		worn.erase(CosmeticDef.SLOT_KEYS[slot])
	elif cosmetic.slot == slot:
		worn[CosmeticDef.SLOT_KEYS[slot]] = String(cosmetic.id)
	_mark_dirty()


## Everything a pen wears: its skin, the skin's extras, and on top what the player chose.
func get_loadout(pen: PenDef) -> Loadout:
	var loadout := Loadout.from_skin(get_skin_for(pen))
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		loadout.wear(get_equipped_cosmetic(pen.id, slot))
	return loadout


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

## Writes the profile now. Returns false if it could not be stored; the old file is then
## untouched and the write is retried. Does nothing in headless runs (server, simulator,
## tests) unless path_override is set.
func save() -> bool:
	if not _can_write():
		_dirty = false
		return true
	if _write_profile(JSON.stringify(_data, "\t")):
		_dirty = false
		_failing = false
		return true
	_dirty = true
	push_warning("SaveGame: could not write %s, keeping the previous save" % _path())
	if _write_timer and _write_timer.is_inside_tree():
		_write_timer.start(RETRY_DELAY)
		if not _failing:
			_failing = true
			save_failed.emit()
	return false


## Reads the profile again, replacing what is in memory. A missing or damaged file is
## replaced by the backup if there is one; a damaged file is kept aside, never overwritten.
func load_from_disk() -> void:
	_data = _fresh_data()
	if not _can_write():
		return
	var path := _path()
	var had_file := FileAccess.file_exists(path)
	var loaded := _read_profile(path)
	if loaded.is_empty():
		if had_file:
			push_warning("SaveGame: %s is damaged, trying the backup" % path)
			_set_aside(path)
		loaded = _read_profile(path + BACKUP_SUFFIX)
		if not loaded.is_empty():
			_notice = "SAVE REPAIRED FROM BACKUP"
			_mark_dirty()
		elif had_file:
			_notice = "SAVE WAS DAMAGED - STARTED FRESH"
	if not loaded.is_empty():
		_merge(_data, _migrate(loaded))


## Player-readable message about the last load ("" if all was well). Reading it clears it.
func take_notice() -> String:
	var message := _notice
	_notice = ""
	return message


## Swaps in the new text without ever leaving the player without a good file:
## write a side file, read it back, turn the old save into the backup, then rename.
func _write_profile(text: String) -> bool:
	var path := _path()
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var stored := _store_text(file, text)
	file.close()
	if not stored or FileAccess.get_file_as_string(temp) != text:
		_remove(temp)
		return false
	if FileAccess.file_exists(path):
		if _read_profile(path).is_empty():
			# Unreadable: it must not replace a good backup, nor be thrown away.
			if not _set_aside(path):
				return false
		elif not _rename(path, path + BACKUP_SUFFIX):
			return false
	return _rename(temp, path)


## Writes the text and reports whether the system accepted it. Tests override this to
## act like a full disk.
func _store_text(file: FileAccess, text: String) -> bool:
	var accepted := file.store_string(text)
	file.flush()
	return accepted and file.get_error() == OK


## A stored profile, or an empty dictionary if the file is missing or damaged.
static func _read_profile(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	return json.data


## Moves a file we could not read out of the way, without replacing an earlier one.
static func _set_aside(path: String) -> bool:
	var target := path + DAMAGED_SUFFIX
	var number := 1
	while FileAccess.file_exists(target):
		number += 1
		target = "%s%s%d" % [path, DAMAGED_SUFFIX, number]
	return _rename(path, target)


static func _rename(from: String, to: String) -> bool:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to)) == OK


static func _remove(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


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
		"cosmetics": {},
		"settings": DEFAULT_SETTINGS.duplicate(),
		"stats": {"matches": 0, "wins": 0},
	}


## Copies loaded values over the defaults, keeping defaults for missing or wrong-typed keys.
static func _merge(base: Dictionary, loaded: Dictionary) -> void:
	for key: String in loaded:
		var value: Variant = loaded[key]
		if base.get(key) is Dictionary and value is Dictionary:
			_merge(base[key], value)
		elif not base.has(key) or _is_same_kind(base[key], value):
			base[key] = value


## Same type, where JSON's single number type counts as both int and float.
static func _is_same_kind(a: Variant, b: Variant) -> bool:
	var numbers: Array[int] = [TYPE_INT, TYPE_FLOAT]
	return typeof(a) == typeof(b) or (typeof(a) in numbers and typeof(b) in numbers)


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
	var cosmetic: CosmeticDef = Catalog.get_cosmetic(item_id)
	if cosmetic:
		return cosmetic.unlocked_by_default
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
