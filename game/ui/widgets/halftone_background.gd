class_name HalftoneBackground
extends ColorRect
## Full-screen animated halftone + stripe backdrop used behind every menu.

const SHADER := preload("res://game/ui/widgets/halftone_background.gdshader")

## Main colour of the screen. Dots and stripes are derived from it.
@export var tint: Color = Style.PURPLE:
	set(value):
		tint = value
		_apply()
## How close the pattern stays to the background (0 = same colour, 1 = full PURPLE_DEEP).
@export_range(0.0, 1.0, 0.05) var pattern_strength: float = 0.55


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	material = shader_material
	resized.connect(_apply)
	_apply()


func _apply() -> void:
	var shader_material := material as ShaderMaterial
	if shader_material == null:
		return
	shader_material.set_shader_parameter(&"base_color", tint)
	shader_material.set_shader_parameter(&"stripe_color", Style.shade(tint, pattern_strength * 0.3))
	shader_material.set_shader_parameter(&"dot_color", Style.shade(tint, pattern_strength))
	shader_material.set_shader_parameter(&"rect_size", size)
	shader_material.set_shader_parameter(&"dot_spacing", Style.HALFTONE_COARSE)
	shader_material.set_shader_parameter(&"dot_angle", deg_to_rad(Style.HALFTONE_ANGLE_DEG))
	shader_material.set_shader_parameter(&"stripe_angle", deg_to_rad(Style.STRIPE_ANGLE_DEG))
