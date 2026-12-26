@tool
class_name PaletteMaterial
extends ShaderMaterial
## A shader material whose colours are Style palette names instead of colour values,
## so retuning Style recolours the whole world. Pick a shader, then map its colour
## uniforms to names, e.g. {"base_color": "PURPLE", "ink": "INK"}.

const STYLE_SCRIPT: GDScript = preload("res://assets/style/style.gd")
const UNIFORM_PREFIX := "shader_parameter/"

## Shader colour uniform -> palette name (INK, PAPER, PINK, CYAN, YELLOW, PURPLE, PURPLE_DEEP, ORANGE, RED, GREEN).
@export var palette: Dictionary[StringName, String] = {}:
	set(value):
		palette = value
		apply_palette()


## Looks up a Style colour by name. Unknown names warn and return PINK so they are easy to spot.
static func color_of(color_name: String) -> Color:
	var constants := STYLE_SCRIPT.get_script_constant_map()
	if constants.get(color_name) is Color:
		return constants[color_name]
	push_warning("Unknown palette colour '%s'" % color_name)
	return Style.PINK


## Pushes every mapped colour into the shader.
func apply_palette() -> void:
	for uniform_name: StringName in palette:
		set_shader_parameter(uniform_name, color_of(palette[uniform_name]))


# Mapped colours are never saved as values, so they cannot go stale.
func _validate_property(property: Dictionary) -> void:
	var property_name: String = property.name
	if property_name.begins_with(UNIFORM_PREFIX) and palette.has(StringName(property_name.trim_prefix(UNIFORM_PREFIX))):
		property.usage &= ~PROPERTY_USAGE_STORAGE
