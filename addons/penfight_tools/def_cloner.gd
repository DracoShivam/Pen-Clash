@tool
extends RefCounted
## Makes a new pen or arena by copying an existing data file under a new id.
## Works on the text of the .tres, so it runs in the editor and from the shell
## (tools/new_pen.sh, tools/new_arena.sh) with the same result.

const FOLDERS: Dictionary = {"pen": "res://data/pens", "arena": "res://data/arenas"}
const ID_PATTERN := "^[a-z][a-z0-9_]*$"


## kind: "pen" or "arena". template_id "" = first file. Leave new_name empty to derive it
## from the id. Returns {"path": new file} or {"error": reason}.
static func clone(kind: String, new_id: String, template_id: String = "", new_name: String = "") -> Dictionary:
	if not FOLDERS.has(kind):
		return {"error": "Unknown kind \"%s\" (use pen or arena)." % kind}
	if RegEx.create_from_string(ID_PATTERN).search(new_id) == null:
		return {"error": "Id \"%s\" must be lowercase letters, digits and _ only." % new_id}
	var ids := list_ids(kind)
	if ids.is_empty():
		return {"error": "No %s files to copy in %s." % [kind, FOLDERS[kind]]}
	if ids.has(new_id):
		return {"error": "Id \"%s\" already exists (%s)." % [new_id, ids[new_id]]}
	var template: String = template_id if template_id != "" else String(ids.keys()[0])
	if not ids.has(template):
		return {"error": "No %s called \"%s\". Choose from: %s" % [kind, template, ", ".join(ids.keys())]}
	var text := FileAccess.get_file_as_string(ids[template])
	var path := "%s/%02d_%s.tres" % [FOLDERS[kind], _next_number(ids.values()), new_id]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"error": "Cannot write %s." % path}
	file.store_string(rewrite(text, new_id, new_name if new_name != "" else new_id.capitalize()))
	file.close()
	return {"path": path}


## The template text with a new id and name. Only the main [resource] block changes,
## and the file uid is dropped so Godot gives the copy its own.
static func rewrite(text: String, new_id: String, new_name: String) -> String:
	var split_at := text.rfind("\n[resource]\n")
	var head := RegEx.create_from_string("(?m)^(\\[gd_resource[^\\]]*?) uid=\"[^\"]*\"").sub(text.left(split_at), "$1")
	var body := text.substr(split_at)
	body = _set_line(body, "id", "&\"%s\"" % new_id)
	body = _set_line(body, "display_name", "\"%s\"" % new_name.c_escape())
	return head + body


## id -> file path for every file of a kind, in file order.
static func list_ids(kind: String) -> Dictionary:
	var out := {}
	var id_line := RegEx.create_from_string("(?m)^id = &?\"([^\"]*)\"")
	for file_name in DirAccess.get_files_at(FOLDERS[kind]):
		if not file_name.ends_with(".tres"):
			continue
		var path: String = String(FOLDERS[kind]).path_join(file_name)
		var text := FileAccess.get_file_as_string(path)
		var found := id_line.search(text, maxi(text.rfind("\n[resource]\n"), 0))
		if found:
			out[found.get_string(1)] = path
	return out


static func _set_line(body: String, key: String, value: String) -> String:
	var line := RegEx.create_from_string("(?m)^%s = .*$" % key)
	var found := line.search(body)
	if found:
		return body.left(found.get_start()) + "%s = %s" % [key, value] + body.substr(found.get_end())
	# Godot omits values equal to the default: add the line under the script line.
	var script_line := RegEx.create_from_string("(?m)^script = .*$").search(body)
	var at := script_line.get_end() if script_line else body.length()
	return body.left(at) + "\n%s = %s" % [key, value] + body.substr(at)


static func _next_number(paths: Array) -> int:
	var highest := 0
	for path: String in paths:
		highest = maxi(highest, path.get_file().get_slice("_", 0).to_int())
	return highest + 1
