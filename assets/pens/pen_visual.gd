@tool
class_name PenVisual
extends ToonModel
## The look of one pen. Colours come from a SkinDef; without one the palette names
## set on this node are used. Each instance owns its materials, so two players can
## use the same pen with different skins.

const PEN_OUTLINE_SHADER: Shader = preload("res://assets/shaders/pen_outline.gdshader")
const HALO_SHADER: Shader = preload("res://assets/shaders/pen_halo.gdshader")
## Draws the halo after both pens have marked their stencil.
const HALO_PRIORITY := 1
## The idle animation steps aside while the pen travels faster than this (units/second)...
const CALM_SPEED := 0.4
## ...and takes this long to fade in or out (seconds).
const CALM_FADE := 0.25
## Time a victory pose takes to rise from and settle back to rest (seconds).
const VICTORY_BLEND := 0.15

## Halo width around the ink outline, as a multiple of the ink's own width.
@export_range(1.0, 5.0, 0.1) var halo_scale: float = 2.2

var _skin: SkinDef
var _highlighted: bool = false
var _owner_color: Color = Color.TRANSPARENT
var _halo: ShaderMaterial
## The mesh child the animations move. This node itself belongs to PenBody and PenPoser.
var _model: Node3D
var _model_rest: Transform3D
var _idle: CosmeticDef
var _idle_phase: float = 0.0
## 0 = travelling (no idle animation), 1 = lying still.
var _calm: float = 0.0
var _last_position: Vector3
var _victory: CosmeticDef
var _victory_time: float = 0.0


func _ready() -> void:
	super()
	_find_model()
	_update_animating()


func _process(delta: float) -> void:
	if _model == null or delta <= 0.0:
		return
	var pose := _next_idle_pose(delta) if _idle != null else Transform3D.IDENTITY
	if _victory != null:
		pose = _next_victory_pose(delta, pose)
	_model.transform = pose * _model_rest
	if _victory == null and _idle == null:
		_update_animating()


## Dresses the pen in a skin plus its animations. null = the standard look.
func apply_loadout(loadout: Loadout) -> void:
	if loadout != null and loadout.skin != null:
		apply_skin(loadout.skin)
	_idle = loadout.get_cosmetic(CosmeticDef.Slot.IDLE_ANIMATION) if loadout != null else null
	if _idle != null and _idle.idle_style == CosmeticDef.IdleStyle.NONE:
		_idle = null
	_idle_phase = 0.0
	_calm = 0.0
	_update_animating()


## Celebrates with this victory pose, then returns to rest.
func play_victory(cosmetic: CosmeticDef) -> void:
	_victory = cosmetic if cosmetic.victory_style != CosmeticDef.VictoryStyle.NONE else null
	_victory_time = 0.0
	_update_animating()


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
	_outline.shader = PEN_OUTLINE_SHADER
	if _skin != null:
		_set_masks(_skin.primary, _skin.secondary, _skin.accent, _skin.pattern)
	_update_halo(Style.YELLOW if _highlighted else _owner_color)


func _find_model() -> void:
	for child in get_children():
		if child is Node3D:
			_model = child as Node3D
			_model_rest = _model.transform
			return


## Costs nothing while there is nothing to animate.
func _update_animating() -> void:
	var animating := (_idle != null or _victory != null) and not Engine.is_editor_hint()
	set_process(animating)
	if not animating and _model != null:
		_model.transform = _model_rest


func _next_idle_pose(delta: float) -> Transform3D:
	var travelled := global_position.distance_to(_last_position)
	_last_position = global_position
	var target := 1.0 if travelled / delta < CALM_SPEED else 0.0
	_calm = move_toward(_calm, target, delta / CALM_FADE)
	# Starts from rest every time the pen has stopped, so nothing ever jumps.
	_idle_phase = _idle_phase + delta * _idle.idle_speed if _calm > 0.0 else 0.0
	return Transform3D.IDENTITY.interpolate_with(PenAnimator.idle_pose(_idle, _idle_phase), _calm)


func _next_victory_pose(delta: float, rest: Transform3D) -> Transform3D:
	_victory_time += delta
	var time_left := _victory.victory_duration - _victory_time
	var weight := clampf(minf(_victory_time, time_left) / VICTORY_BLEND, 0.0, 1.0)
	var pose := PenAnimator.victory_pose(_victory, _victory_time * _victory.victory_speed)
	if time_left <= 0.0:
		_victory = null
	return rest.interpolate_with(pose, weight)


func _update_halo(color: Color) -> void:
	if is_zero_approx(color.a):
		_outline.next_pass = null
		return
	if _halo == null:
		_halo = ShaderMaterial.new()
		_halo.shader = HALO_SHADER
		_halo.render_priority = HALO_PRIORITY
	_halo.set_shader_parameter(&"outline_color", color)
	_halo.set_shader_parameter(&"outline_width", Style.WORLD_OUTLINE * outline_scale * halo_scale)
	_outline.next_pass = _halo
