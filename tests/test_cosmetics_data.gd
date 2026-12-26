extends TestCase
## Cosmetic items: shipped data, loadouts, ownership and buying.

const PRICE := 120

var _save_file: String = ""


func _ready() -> void:
	SaveGame.reset()


func _exit_tree() -> void:
	SaveGame.path_override = ""
	if _save_file != "" and FileAccess.file_exists(_save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_file))
	SaveGame.reset()


func _locked_item(price: int) -> CosmeticDef:
	var cosmetic := CosmeticDef.new()
	cosmetic.id = &"test_only_cosmetic"
	cosmetic.unlocked_by_default = false
	cosmetic.price_coins = price
	return cosmetic


func _item(slot: CosmeticDef.Slot, free: bool) -> CosmeticDef:
	for cosmetic: CosmeticDef in Catalog.cosmetics_in_slot(slot):
		if cosmetic.unlocked_by_default == free:
			return cosmetic
	return null


func test_every_file_is_valid() -> void:
	var files := DirAccess.get_files_at(Catalog.COSMETICS_DIR)
	check_eq(Catalog.cosmetics.size(), files.size(), "every file loads")
	var ids := {}
	for list: Array in [Catalog.pens, Catalog.arenas, Catalog.skins]:
		for sold: Resource in list:
			ids[sold.get("id")] = true
	for cosmetic: CosmeticDef in Catalog.cosmetics:
		check(cosmetic.id != &"" and not ids.has(cosmetic.id), "unique id '%s'" % cosmetic.id)
		ids[cosmetic.id] = true
		check(CosmeticDef.Slot.values().has(cosmetic.slot), "%s has a valid slot" % cosmetic.id)
		check(cosmetic.unlocked_by_default or cosmetic.price_coins + cosmetic.price_gems > 0, "%s has a price" % cosmetic.id)


func test_every_slot_has_content_and_one_free_item() -> void:
	check_eq(CosmeticDef.SLOT_KEYS.size(), CosmeticDef.Slot.size(), "a key per slot")
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		var items: Array[CosmeticDef] = Catalog.cosmetics_in_slot(slot)
		var free := items.filter(func(c: CosmeticDef) -> bool: return c.unlocked_by_default)
		check(items.size() >= 3, "%s has 3 items" % CosmeticDef.SLOT_KEYS[slot])
		check_eq(free.size(), 1, "%s free items" % CosmeticDef.SLOT_KEYS[slot])


func test_loadout_round_trip_through_json() -> void:
	var loadout := Loadout.from_skin(Catalog.skins[0])
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		loadout.wear(_item(slot, false))
	var copy := Loadout.from_dict(JSON.parse_string(JSON.stringify(loadout.to_dict())) as Dictionary)
	check_eq(copy.skin, loadout.skin, "skin")
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		check_eq(copy.get_cosmetic(slot), loadout.get_cosmetic(slot), CosmeticDef.SLOT_KEYS[slot])


func test_loadout_ignores_bad_data() -> void:
	var trail := _item(CosmeticDef.Slot.TRAIL, false)
	var loadout := Loadout.from_dict({"skin": 5, "cosmetics": {"hit_effect": String(trail.id), "trail": "nope", "idle_animation": []}})
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		check_eq(loadout.get_cosmetic(slot), null, CosmeticDef.SLOT_KEYS[slot])
	check_eq(Loadout.from_dict({"cosmetics": 3}).get_cosmetic(CosmeticDef.Slot.TRAIL), null, "cosmetics not a dictionary")


func test_skin_bundle_is_worn_until_overridden() -> void:
	var bundled := _item(CosmeticDef.Slot.TRAIL, false)
	var skin := SkinDef.new()
	skin.bundled_cosmetics = [bundled]
	var config := MatchConfig.new()
	config.skins = [skin]
	check_eq(config.get_loadout(0).get_cosmetic(CosmeticDef.Slot.TRAIL), bundled, "bundle worn without a loadout")
	check_eq(config.get_loadout(1).get_cosmetic(CosmeticDef.Slot.TRAIL), null, "other seat is standard")
	var chosen := _item(CosmeticDef.Slot.TRAIL, true)
	var loadout := Loadout.from_skin(skin)
	loadout.wear(chosen)
	check_eq(loadout.get_cosmetic(CosmeticDef.Slot.TRAIL), chosen, "player's choice wins")


func test_equip_and_own_survive_a_restart() -> void:
	var pen: PenDef = Catalog.default_pen()
	var slot := CosmeticDef.Slot.TRAIL
	var item := _item(slot, false)
	_save_file = "user://test_cosmetics_save.json"
	SaveGame.path_override = _save_file
	check(SaveGame.owns(_item(slot, true).id), "free item is owned")
	check(not SaveGame.owns(item.id), "locked at first")
	SaveGame.set_equipped_cosmetic(pen.id, slot, item)
	check_eq(SaveGame.get_equipped_cosmetic(pen.id, slot), null, "a locked item cannot be worn")
	SaveGame.unlock(item.id)
	SaveGame.save()
	SaveGame.load_from_disk()
	check(SaveGame.owns(item.id), "still owned")
	check_eq(SaveGame.get_equipped_cosmetic(pen.id, slot), item, "still equipped")
	check_eq(App.make_config(&"bot", pen, pen, Catalog.default_arena()).get_loadout(0).get_cosmetic(slot), item, "travels into the match")
	SaveGame.set_equipped_cosmetic(pen.id, slot, null)
	check_eq(SaveGame.get_equipped_cosmetic(pen.id, slot), null, "cleared")


func test_buy_success_and_insufficient_funds() -> void:
	var item := _locked_item(PRICE)
	var before: int = SaveGame.get_coins()
	check(Store.try_buy_cosmetic(item), "purchase succeeds")
	check(SaveGame.owns(item.id), "owned")
	check_eq(SaveGame.get_coins(), before - PRICE, "charged once")
	check(not Store.try_buy_cosmetic(item), "cannot buy twice")
	var pricey := _locked_item(before * 10)
	pricey.id = &"test_only_pricey"
	check(not Store.try_buy_cosmetic(pricey), "refused")
	check(not SaveGame.owns(pricey.id), "not owned")
	check_eq(SaveGame.get_coins(), before - PRICE, "coins untouched")
