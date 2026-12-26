class_name Toast
extends CanvasLayer
## A short sticker message that pops up near the bottom and leaves by itself.

const SHOW_TIME := 1.3
const LAYER := 90
const HEIGHT_FRACTION := 0.72

static var _current: Toast


## Shows a message, replacing any toast that is still up.
static func popup(parent: Node, message: String) -> void:
	if is_instance_valid(_current):
		_current.queue_free()
	_current = Toast.new()
	_current._message = message
	parent.add_child(_current)


var _message: String = ""


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sticker := Sticker.create(_message, Style.YELLOW)
	sticker.theme = UiKit.theme()
	sticker.font_size = 46
	add_child(sticker)
	var screen := get_viewport().get_visible_rect().size
	var wanted := sticker.get_combined_minimum_size()
	sticker.size = wanted
	sticker.position = Vector2((screen.x - wanted.x) * 0.5, screen.y * HEIGHT_FRACTION)
	sticker.pivot_offset = wanted * 0.5
	Style.pop_in(sticker)
	await get_tree().create_timer(SHOW_TIME, true, false, true).timeout
	var tween := create_tween()
	tween.tween_property(sticker, "scale", Vector2.ZERO, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await tween.finished
	queue_free()
