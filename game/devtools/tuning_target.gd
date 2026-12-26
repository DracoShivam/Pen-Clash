class_name TuningTarget
extends RefCounted
## One tab of the tuning panel: a live resource plus the file it came from.

## Where edits go in exported builds, which cannot write res:// files.
const OVERRIDES_PATH := "user://tuning_overrides.json"
const PENS_SECTION := "pens"

## Text on the tab.
var title: String
## The resource the running game is using right now.
var live: Resource
## The .tres file it was loaded from ("" when it only exists in memory).
var path: String
## Key in the overrides dictionary: "physics", "rules", "feel" or "pens".
var section: String


func _init(p_title: String, p_live: Resource, p_path: String, p_section: String) -> void:
	title = p_title
	live = p_live
	path = p_path
	section = p_section


## Every resource a designer can tune: the three configs, all catalogue pens and any
## extra pens in the running match (may be null).
static func collect(running_match: MatchController) -> Array[TuningTarget]:
	var out: Array[TuningTarget] = [
		TuningTarget.new("Physics", Config.physics, Config.PHYSICS_PATH, "physics"),
		TuningTarget.new("Rules", Config.rules, Config.RULES_PATH, "rules"),
		TuningTarget.new("Feel", Config.feel, Config.FEEL_PATH, "feel"),
	]
	var pens: Array[PenDef] = Catalog.pens.duplicate()
	if is_instance_valid(running_match):
		for body in running_match.pens:
			if is_instance_valid(body) and body.def and not pens.has(body.def):
				pens.append(body.def)
	for pen in pens:
		out.append(TuningTarget.new(pen.display_name, pen, pen.resource_path, PENS_SECTION))
	return out


## A fresh copy of what is on disk (script defaults when there is no file).
func load_saved() -> Resource:
	if path != "" and ResourceLoader.exists(path):
		var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if saved:
			return saved
	return (live.get_script() as GDScript).new()


## Puts every value back to what is on disk.
func reset() -> void:
	TuningSpec.copy_values(load_saved(), live)


## Keeps the live values. Returns a sentence describing what happened.
func save() -> String:
	if OS.has_feature("editor") and path != "":
		var error := ResourceSaver.save(live, path)
		if error != OK:
			return "SAVE FAILED: %s" % error_string(error)
		return "Saved to %s" % path.trim_prefix("res://")
	return _save_override()


## This tab as a Config.apply_overrides dictionary. Pens are keyed by id.
func to_overrides(only: Array[StringName] = []) -> Dictionary:
	var values := TuningSpec.to_overrides(live, only)
	if section == PENS_SECTION:
		return {section: {String(live.get("id")): values}}
	return {section: values}


## Re-applies overrides saved earlier on this device.
static func apply_saved_overrides() -> void:
	var all := _read_overrides()
	for target in collect(null):
		var values: Dictionary = all.get(target.section, {})
		if target.section == PENS_SECTION:
			values = values.get(String(target.live.get("id")), {})
		TuningSpec.apply_overrides(target.live, values)


func _save_override() -> String:
	var changed := TuningSpec.changed_fields(live, load_saved())
	var all := _read_overrides()
	var mine := to_overrides(changed) if not changed.is_empty() else {section: {}}
	if section == PENS_SECTION:
		var pens: Dictionary = all.get(section, {})
		pens.erase(String(live.get("id")))
		pens.merge(mine[section], true)
		all[section] = pens
	else:
		all[section] = mine[section]
	var file := FileAccess.open(OVERRIDES_PATH, FileAccess.WRITE)
	if file == null:
		return "SAVE FAILED: %s" % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(all, "\t"))
	return "Saved on this device only (%s). Use COPY JSON to send it to the team." % OVERRIDES_PATH


static func _read_overrides() -> Dictionary:
	if not FileAccess.file_exists(OVERRIDES_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OVERRIDES_PATH))
	return parsed if parsed is Dictionary else {}
