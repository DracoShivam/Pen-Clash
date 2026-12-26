class_name TuningField
extends RefCounted
## Description of one editable value on a Resource (see TuningSpec.fields_of).

enum Kind { BOOL, INT, FLOAT, ENUM, COLOR, TEXT, WORDS, VECTOR2 }

## Property name on the resource, e.g. &"max_launch_speed".
var name: StringName
## Human label, e.g. "Max Launch Speed".
var label: String
## The @export_group this value sits in ("General" when it has none).
var group: String
var kind: Kind
## Only meaningful when has_range is true.
var min_value: float = 0.0
var max_value: float = 0.0
var step: float = 0.01
var has_range: bool = false
## ENUM: option label -> int value.
var options: Dictionary = {}
## The `##` comment written above the field in its script.
var help: String = ""
