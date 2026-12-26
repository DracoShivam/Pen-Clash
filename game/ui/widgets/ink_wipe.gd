class_name InkWipe
extends CanvasLayer
## Screen transition: ragged slabs of ink sweep across, then sweep away.

## Seconds for each half (cover, then reveal).
const HALF_TIME := 0.24
const LAYER := 100

var _canvas: InkWipeCanvas


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_canvas = InkWipeCanvas.new()
	add_child(_canvas)


## Fills the screen with ink. Await it, then change scene.
func cover() -> void:
	Events.ui_sound.emit(&"confirm")
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	await _sweep(0.0, 1.0)


## Sweeps the ink away again.
func reveal() -> void:
	await _sweep(1.0, 2.0)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sweep(from: float, to: float) -> void:
	_canvas.progress = from
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_canvas, "progress", to, HALF_TIME)
	await tween.finished
