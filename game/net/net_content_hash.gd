class_name NetContentHash
extends RefCounted
## A fingerprint of all gameplay data (pens, arenas, modes, rules, physics files). Two devices
## with different fingerprints would disagree about the match, so they refuse to play.
## Names, prices and colours do not count; live tuning does not either, because the
## host sends its live rules and physics with every match.

const LENGTH := 16
## Exported fields that cannot change who wins.
const COSMETIC_FIELDS: PackedStringArray = [
	"display_name", "description", "archetype", "model_scene_path", "backdrop_scene_path", "music_id",
	"unlocked_by_default", "price_coins", "price_gems", "rarity",
]


## Fingerprint of the data shipped in this build.
static func compute() -> String:
	var plain: Array = []
	for list: Array in [Catalog.pens, Catalog.arenas, Catalog.modes]:
		var entries: Array[String] = []
		for resource: Resource in list:
			entries.append(var_to_str(to_plain(resource)))
		entries.sort()
		plain.append_array(entries)
	for path: String in [Config.RULES_PATH, Config.PHYSICS_PATH]:
		if ResourceLoader.exists(path):
			plain.append(var_to_str(to_plain(ResourceLoader.load(path))))
	return "\n".join(PackedStringArray(plain)).sha256_text().left(LENGTH)


## Gameplay values of a resource as nested [name, value] pairs; skins and textures skipped.
static func to_plain(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).map(to_plain)
	if value is ObstaclePlacement or value is PenDef or value is ArenaDef or value is GameModeDef \
			or value is MatchRules or value is PhysicsTuning:
		var out: Array = []
		for property: Dictionary in (value as Resource).get_property_list():
			var usage: int = property["usage"]
			if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE and not COSMETIC_FIELDS.has(property["name"]):
				out.append([property["name"], to_plain((value as Resource).get(property["name"]))])
		return out
	return null if value is Object or value is Color else value
