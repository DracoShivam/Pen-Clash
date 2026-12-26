class_name ScreenFlash
extends ColorRect
## Full-screen drawn effects: the two-tone impact frame and the launch speed lines.
## One instance per shader. Snaps on, redraws its lines like animation frames, snaps off.

## How often the lines are redrawn with new positions (seconds).
const REDRAW_EVERY := 0.04

var _material := ShaderMaterial.new()
var _left: float = 0.0
var _duration: float = 1.0
var _until_redraw: float = 0.0
## The first frame never counts down, so a slow frame cannot swallow the whole flash.
var _is_fresh: bool = false
## Called with progress 0..1 each frame while showing.
var _on_progress: Callable


func _init(shader: Shader) -> void:
	_material.shader = shader
	material = _material
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## params are shader uniforms; focus is a screen position in pixels.
func flash(focus: Vector2, duration: float, params: Dictionary[StringName, Variant], on_progress: Callable = Callable()) -> void:
	var screen := get_viewport_rect().size
	_material.set_shader_parameter(&"focus", focus / screen)
	_material.set_shader_parameter(&"aspect", screen.y / screen.x)
	for key in params:
		_material.set_shader_parameter(key, params[key])
	_on_progress = on_progress
	_duration = maxf(duration, 0.001)
	_left = _duration
	_until_redraw = 0.0
	visible = true
	_is_fresh = true
	_refresh()


## Advance by real seconds (keeps running during hit-stop).
func tick(real_delta: float) -> void:
	if not visible:
		return
	if _is_fresh:
		_is_fresh = false
		return
	_left -= real_delta
	_until_redraw -= real_delta
	if _left <= 0.0:
		visible = false
	else:
		_refresh()


func set_param(key: StringName, value: Variant) -> void:
	_material.set_shader_parameter(key, value)


func _refresh() -> void:
	if _until_redraw <= 0.0:
		_until_redraw = REDRAW_EVERY
		_material.set_shader_parameter(&"seed", randf() * 50.0)
	if _on_progress.is_valid():
		_on_progress.call(1.0 - _left / _duration)
