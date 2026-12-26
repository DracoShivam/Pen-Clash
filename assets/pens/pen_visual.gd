@tool
class_name PenVisual
extends ToonModel
## The look of one pen. Colours come from a SkinDef; without one the palette names
## set on this node are used. Each instance owns its materials, so two players can
## use the same pen with different skins.

## Halo width around the ink outline, as a multiple of the ink's own width.
@export_range(1.0, 5.0, 0.1) var halo_scale: float = 2.2
## How far the halo sits behind the pen, so it only shows around the silhouette.
@export_range(0.0, 0.2, 0.01) var halo_push_back: float = 0.05

var _skin: SkinDef
var _highlighted: bool = false
var _owner_color: Color = Color.TRANSPARENT
var _halo: ShaderMaterial


## Recolours the pen. Pass null to go back to the built-in colours. Works before
## or after the pen is added to the scene.
func apply_skin(skin: SkinDef) -> void:
	_skin = skin
	_refresh()


## Turns the "this pen is active" look on or off: a fat yellow halo around the ink.
func set_highlight(on: bool) -> void:
	_highlighted = on
	_refresh()


## Rings the pen in its owner's colour (Style.player_color) so identical pens can be
## told apart. The yellow highlight wins while it is on. Color.TRANSPARENT removes the ring.
func set_owner_color(color: Color) -> void:
	_owner_color = color
	_refresh()


func _apply_colors() -> void:
	super()
	if _skin != null:
		_set_masks(_skin.primary, _skin.secondary, _skin.accent, _skin.pattern)
	_update_halo(Style.YELLOW if _highlighted else _owner_color)


func _update_halo(color: Color) -> void:
	if is_zero_approx(color.a):
		_outline.next_pass = null
		return
	if _halo == null:
		_halo = ShaderMaterial.new()
		_halo.shader = OUTLINE_SHADER
	_halo.set_shader_parameter(&"outline_color", color)
	_halo.set_shader_parameter(&"outline_width", Style.WORLD_OUTLINE * outline_scale * halo_scale)
	_halo.set_shader_parameter(&"depth_pull", -halo_push_back)
	_outline.next_pass = _halo
