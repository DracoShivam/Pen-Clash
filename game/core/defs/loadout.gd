class_name Loadout
extends RefCounted
## What one pen wears in one match: a skin plus at most one cosmetic per slot.
## Small and id-based when saved or sent, so it can travel over the network.

## null = the pen's default skin.
var skin: SkinDef

## CosmeticDef.Slot -> CosmeticDef. Slots without an entry use the standard look.
var _cosmetics: Dictionary[int, CosmeticDef] = {}


## A loadout wearing this skin and everything the skin comes with.
static func from_skin(p_skin: SkinDef) -> Loadout:
	var loadout := Loadout.new()
	loadout.skin = p_skin
	if p_skin != null:
		for cosmetic in p_skin.bundled_cosmetics:
			loadout.wear(cosmetic)
	return loadout


## The item in this slot, or null for the standard look.
func get_cosmetic(slot: CosmeticDef.Slot) -> CosmeticDef:
	return _cosmetics.get(slot)


## Puts an item into its slot, replacing what was there. null is ignored.
func wear(cosmetic: CosmeticDef) -> void:
	if cosmetic != null:
		_cosmetics[cosmetic.slot] = cosmetic


## JSON-friendly ids: { "skin": id, "cosmetics": { slot name: id } }.
func to_dict() -> Dictionary:
	var ids := {}
	for slot in _cosmetics:
		ids[CosmeticDef.SLOT_KEYS[slot]] = String(_cosmetics[slot].id)
	return {"skin": String(skin.id) if skin != null else "", "cosmetics": ids}


## Rebuilds a loadout from to_dict(). Unknown ids, wrong slots and malformed data (it may
## come from another device or a newer version) are skipped.
static func from_dict(data: Dictionary) -> Loadout:
	var loadout := Loadout.new()
	loadout.skin = Catalog.get_skin(StringName(str(data.get("skin", ""))))
	var ids: Variant = data.get("cosmetics", {})
	if ids is Dictionary:
		for slot in CosmeticDef.SLOT_KEYS.size():
			var cosmetic: CosmeticDef = Catalog.get_cosmetic(StringName(str((ids as Dictionary).get(CosmeticDef.SLOT_KEYS[slot], ""))))
			if cosmetic != null and cosmetic.slot == slot:
				loadout.wear(cosmetic)
	return loadout
