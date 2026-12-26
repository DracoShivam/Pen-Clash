@tool
class_name ToonModel
extends Node3D
## Paints a mask-coloured model (see tools/blender/README.md) in INK PUNK style:
## toon shading plus ink outline. Used by props, scenery and pens.
## Put the .glb under this node and pick palette names; there is nothing else to set up.

const TOON_SHADER: Shader = preload("res://assets/shaders/pen_toon.gdshader")
const OUTLINE_SHADER: Shader = preload("res://assets/shaders/outline.gdshader")
const STYLE_SCRIPT: GDScript = preload("res://assets/style/style.gd")

## Palette colour for the red-painted parts (the main body).
@export_enum("INK", "PAPER", "PINK", "CYAN", "YELLOW", "PURPLE", "PURPLE_DEEP", "ORANGE", "RED", "GREEN") var primary: String = "PINK":
	set(value):
		primary = value
		_refresh()
## Palette colour for the green-painted parts (grips, caps, bands).
@export_enum("INK", "PAPER", "PINK", "CYAN", "YELLOW", "PURPLE", "PURPLE_DEEP", "ORANGE", "RED", "GREEN") var secondary: String = "PURPLE":
	set(value):
		secondary = value
		_refresh()
## Palette colour for the blue-painted parts (small loud details).
@export_enum("INK", "PAPER", "PINK", "CYAN", "YELLOW", "PURPLE", "PURPLE_DEEP", "ORANGE", "RED", "GREEN") var accent: String = "YELLOW":
	set(value):
		accent = value
		_refresh()
## 0 = full palette colour. Higher sinks everything into background purple.
## Leave at 0 for anything on the table; use 0.4 and up for scenery.
@export_range(0.0, 1.0, 0.05) var background_fade: float = 0.0:
	set(value):
		background_fade = value
		_refresh()
## Multiplies the standard ink outline width.
@export_range(0.0, 4.0, 0.1) var outline_scale: float = 1.0:
	set(value):
		outline_scale = value
		_refresh()
## Scenery can skip shadows to save phone GPU time.
@export var casts_shadow: bool = true:
	set(value):
		casts_shadow = value
		_refresh()

var _toon: ShaderMaterial
var _outline: ShaderMaterial


func _ready() -> void:
	_refresh()


## Looks up a Style palette colour by name ("PINK", "INK"...).
static func palette_color(color_name: String) -> Color:
	return STYLE_SCRIPT.get_script_constant_map().get(color_name, Style.PINK)


## Creates this instance's own materials and applies them to every mesh below. Safe to call twice.
func _ensure_materials() -> void:
	if _toon != null:
		return
	_outline = ShaderMaterial.new()
	_outline.shader = OUTLINE_SHADER
	_toon = ShaderMaterial.new()
	_toon.shader = TOON_SHADER
	_toon.next_pass = _outline
	_toon.set_shader_parameter(&"shade_color", Style.PURPLE_DEEP)


func _refresh() -> void:
	if not is_node_ready():
		return
	_ensure_materials()
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_override = _toon
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_colors()


## Pushes the current colours into the materials. PenVisual overrides this to use a skin.
func _apply_colors() -> void:
	_set_masks(palette_color(primary), palette_color(secondary), palette_color(accent), null)
	_set_outline(Style.INK, outline_scale)


func _set_masks(first: Color, second: Color, third: Color, pattern: Texture2D) -> void:
	_toon.set_shader_parameter(&"primary", _faded(first))
	_toon.set_shader_parameter(&"secondary", _faded(second))
	_toon.set_shader_parameter(&"accent", _faded(third))
	_toon.set_shader_parameter(&"paper", _faded(Style.PAPER))
	_toon.set_shader_parameter(&"ink", Style.INK)
	_toon.set_shader_parameter(&"specular_color", _faded(Style.PAPER))
	_toon.set_shader_parameter(&"pattern", pattern)


func _set_outline(color: Color, width_scale: float) -> void:
	_outline.set_shader_parameter(&"outline_color", color)
	_outline.set_shader_parameter(&"outline_width", Style.WORLD_OUTLINE * width_scale)


func _faded(color: Color) -> Color:
	return Style.shade(color, background_fade)
