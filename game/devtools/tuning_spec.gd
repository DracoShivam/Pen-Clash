class_name TuningSpec
extends RefCounted
## Turns any Resource into a list of editable fields by reading its exported
## properties, so a new @export shows up in every designer tool with no extra code.
## Pure functions only: no UI, no autoloads.

const DEFAULT_GROUP := "General"
const DEFAULT_FLOAT_STEP := 0.01
## Changing an id while the game runs would break saves and lookups.
const READ_ONLY: Array[StringName] = [&"id"]


## Every editable exported value of a resource, in the order it is declared.
static func fields_of(res: Resource) -> Array[TuningField]:
	var out: Array[TuningField] = []
	var help := help_of(res)
	var group := DEFAULT_GROUP
	for prop: Dictionary in res.get_property_list():
		var usage: int = prop["usage"]
		if usage & PROPERTY_USAGE_CATEGORY:
			group = DEFAULT_GROUP
		elif usage & PROPERTY_USAGE_GROUP:
			group = String(prop["name"]) if prop["name"] != "" else DEFAULT_GROUP
		elif usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_EDITOR:
			var field := _field_from(prop, group)
			if field and not READ_ONLY.has(field.name):
				field.help = help.get(String(field.name), "")
				out.append(field)
	return out


## Property name -> the `##` comment above it. Empty in builds that ship without source.
static func help_of(res: Resource) -> Dictionary:
	var out := {}
	var script := res.get_script() as GDScript
	if script == null:
		return out
	var pending: PackedStringArray = []
	for line in script.source_code.split("\n"):
		if line.begins_with("##"):
			pending.append(line.trim_prefix("##").strip_edges())
			continue
		var at := line.find("var ")
		if line.begins_with("@export") and at >= 0 and not pending.is_empty():
			out[line.substr(at + 4).get_slice(":", 0).strip_edges()] = " ".join(pending)
		pending.clear()
	return out


## Names of the fields whose values differ between two resources of the same type.
static func changed_fields(live: Resource, saved: Resource) -> Array[StringName]:
	var out: Array[StringName] = []
	for field in fields_of(live):
		if not same_value(live.get(field.name), saved.get(field.name)):
			out.append(field.name)
	return out


static func same_value(a: Variant, b: Variant) -> bool:
	if a is float and b is float:
		return is_equal_approx(a, b)
	return a == b


## One "Label: old -> new" line per changed field.
static func diff_lines(live: Resource, saved: Resource) -> PackedStringArray:
	var out: PackedStringArray = []
	for field_name in changed_fields(live, saved):
		out.append("%s: %s -> %s" % [String(field_name).capitalize(), show_value(saved.get(field_name)), show_value(live.get(field_name))])
	return out


static func show_value(value: Variant) -> String:
	if value is float:
		return str(snappedf(value, 0.001))
	if value is Color:
		return "#" + (value as Color).to_html(false)
	return str(value)


## Field values as JSON-safe data: the inner dictionary of Config.apply_overrides.
## Pass `only` to export just some fields.
static func to_overrides(res: Resource, only: Array[StringName] = []) -> Dictionary:
	var out := {}
	for field in fields_of(res):
		if only.is_empty() or only.has(field.name):
			out[String(field.name)] = _to_json(res.get(field.name))
	return out


## Writes values made by to_overrides() back onto a resource. Unknown names are ignored.
static func apply_overrides(res: Resource, values: Dictionary) -> void:
	for field in fields_of(res):
		if values.has(String(field.name)):
			res.set(field.name, _from_json(values[String(field.name)], field.kind))


## Copies every editable value from one resource to another.
static func copy_values(from: Resource, to: Resource) -> void:
	for field in fields_of(to):
		to.set(field.name, from.get(field.name))


static func _to_json(value: Variant) -> Variant:
	if value is Color:
		return (value as Color).to_html()
	if value is Vector2:
		return [value.x, value.y]
	if value is PackedStringArray:
		return Array(value)
	if value is float:
		return snappedf(value, 0.0001)
	if value is StringName:
		return String(value)
	return value


static func _from_json(value: Variant, kind: TuningField.Kind) -> Variant:
	match kind:
		TuningField.Kind.COLOR:
			return Color.from_string(str(value), Color.MAGENTA)
		TuningField.Kind.VECTOR2:
			return Vector2(value[0], value[1])
		TuningField.Kind.INT, TuningField.Kind.ENUM:
			return int(value)
		TuningField.Kind.WORDS:
			return PackedStringArray(value)
	return value


static func _field_from(prop: Dictionary, group: String) -> TuningField:
	var field := TuningField.new()
	field.name = StringName(prop["name"])
	field.label = String(prop["name"]).capitalize()
	field.group = group
	var hint: int = prop["hint"]
	var hint_string: String = prop["hint_string"]
	match prop["type"]:
		TYPE_BOOL:
			field.kind = TuningField.Kind.BOOL
		TYPE_INT:
			field.kind = TuningField.Kind.INT
			field.step = 1.0
			if hint == PROPERTY_HINT_ENUM:
				field.kind = TuningField.Kind.ENUM
				field.options = _parse_enum(hint_string)
		TYPE_FLOAT:
			field.kind = TuningField.Kind.FLOAT
			field.step = DEFAULT_FLOAT_STEP
		TYPE_COLOR:
			field.kind = TuningField.Kind.COLOR
		TYPE_VECTOR2:
			field.kind = TuningField.Kind.VECTOR2
		TYPE_STRING, TYPE_STRING_NAME:
			if hint == PROPERTY_HINT_FILE or hint == PROPERTY_HINT_FILE_PATH:
				return null
			field.kind = TuningField.Kind.TEXT
		TYPE_PACKED_STRING_ARRAY:
			field.kind = TuningField.Kind.WORDS
		_:
			return null
	if hint == PROPERTY_HINT_RANGE:
		_parse_range(field, hint_string)
	return field


static func _parse_range(field: TuningField, hint_string: String) -> void:
	var parts := hint_string.split(",")
	if parts.size() < 2:
		return
	field.has_range = true
	field.min_value = parts[0].to_float()
	field.max_value = parts[1].to_float()
	if parts.size() > 2 and parts[2].strip_edges().is_valid_float():
		field.step = parts[2].to_float()


static func _parse_enum(hint_string: String) -> Dictionary:
	var out := {}
	var next := 0
	for part in hint_string.split(","):
		var pieces := part.split(":")
		if pieces.size() > 1:
			next = pieces[1].to_int()
		out[pieces[0].strip_edges()] = next
		next += 1
	return out
