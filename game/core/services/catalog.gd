extends Node
## Autoload "Catalog": every pen, arena, skin, cosmetic, bot and game mode found in res://data/.
## Drop a new .tres into the right folder and it appears here - no code changes.

const PENS_DIR := "res://data/pens"
const ARENAS_DIR := "res://data/arenas"
const SKINS_DIR := "res://data/skins"
const BOTS_DIR := "res://data/bots"
const MODES_DIR := "res://data/modes"
const COSMETICS_DIR := "res://data/cosmetics"

var pens: Array[PenDef] = []
var arenas: Array[ArenaDef] = []
var skins: Array[SkinDef] = []
var bots: Array[BotProfile] = []
var modes: Array[GameModeDef] = []
var cosmetics: Array[CosmeticDef] = []


func _ready() -> void:
	reload()


func reload() -> void:
	pens.assign(_load_dir(PENS_DIR))
	arenas.assign(_load_dir(ARENAS_DIR))
	skins.assign(_load_dir(SKINS_DIR))
	bots.assign(_load_dir(BOTS_DIR))
	modes.assign(_load_dir(MODES_DIR))
	cosmetics.assign(_load_dir(COSMETICS_DIR))


func get_pen(id: StringName) -> PenDef:
	return _find(pens, id) as PenDef


func get_arena(id: StringName) -> ArenaDef:
	return _find(arenas, id) as ArenaDef


func get_skin(id: StringName) -> SkinDef:
	return _find(skins, id) as SkinDef


func get_bot(id: StringName) -> BotProfile:
	return _find(bots, id) as BotProfile


func get_cosmetic(id: StringName) -> CosmeticDef:
	return _find(cosmetics, id) as CosmeticDef


## Every cosmetic for one slot, in file-name order.
func cosmetics_in_slot(slot: CosmeticDef.Slot) -> Array[CosmeticDef]:
	return cosmetics.filter(func(cosmetic: CosmeticDef) -> bool: return cosmetic.slot == slot)


## A game mode by id, or null. A MatchConfig without a mode plays the duel.
func get_mode(id: StringName) -> GameModeDef:
	return _find(modes, id) as GameModeDef


## First pen/arena/bot/mode, for defaults and fallbacks.
func default_pen() -> PenDef:
	return pens[0] if not pens.is_empty() else PenDef.new()


func default_arena() -> ArenaDef:
	return arenas[0] if not arenas.is_empty() else ArenaDef.new()


func default_bot() -> BotProfile:
	var normal := get_bot(&"normal")
	if normal:
		return normal
	return bots[0] if not bots.is_empty() else BotProfile.new()


## The first file in data/modes. Without any files: a plain duel.
func default_mode() -> GameModeDef:
	return modes[0] if not modes.is_empty() else GameModeDef.new()


static func _find(list: Array, id: StringName) -> Resource:
	for item: Resource in list:
		if item.get("id") == id:
			return item
	return null


## Loads every resource in a folder, sorted by file name (prefix files 01_, 02_ to order them).
static func _load_dir(dir_path: String) -> Array[Resource]:
	var out: Array[Resource] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	var names: Array[String] = []
	for file_name in dir.get_files():
		# Exported builds list "x.tres.remap"; the loader wants the original name.
		var clean := file_name.trim_suffix(".remap")
		if (clean.ends_with(".tres") or clean.ends_with(".res")) and not names.has(clean):
			names.append(clean)
	names.sort()
	for n in names:
		var res := ResourceLoader.load(dir_path.path_join(n))
		if res:
			out.append(res)
	return out
