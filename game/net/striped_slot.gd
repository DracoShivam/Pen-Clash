class_name StripedSlot
extends Control
## An empty place with diagonal stripes and a wobbling sticker: "nobody here yet".

const STRIPE_STEP := 44.0
const STRIPE_WIDTH := 16.0
## How far stripe colour moves from PURPLE towards the dark ground.
const STRIPE_SHADE := 0.55
const DASH := 22.0
const WOBBLE_DEG := 3.0
const WOBBLE_SPEED := 4.0

@export var text: String = ""
## Inked dashes around the slot (off when the parent card already has an outline).
@export var show_border: bool = true

var _sticker: Sticker
var _time: float = 0.0


static func create(sticker_text: String, with_border: bool) -> StripedSlot:
	var slot := StripedSlot.new()
	slot.text = sticker_text
	slot.show_border = with_border
	return slot


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sticker = Sticker.create(text, Style.PAPER, 0.0, 36)
	center.add_child(_sticker)


func _process(delta: float) -> void:
	_time += delta
	_sticker.tilt_deg = sin(_time * WOBBLE_SPEED) * WOBBLE_DEG


func _draw() -> void:
	var frame := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)])
	var slant := size.y / tan(deg_to_rad(Style.STRIPE_ANGLE_DEG))
	var x := -slant
	while x < size.x:
		var stripe := PackedVector2Array([
			Vector2(x, size.y), Vector2(x + STRIPE_WIDTH, size.y),
			Vector2(x + STRIPE_WIDTH + slant, 0.0), Vector2(x + slant, 0.0),
		])
		for piece in Geometry2D.intersect_polygons(stripe, frame):
			draw_colored_polygon(piece, Style.shade(Style.PURPLE, STRIPE_SHADE))
		x += STRIPE_STEP
	if show_border:
		for i in frame.size():
			draw_dashed_line(frame[i], frame[(i + 1) % frame.size()], Style.INK, Style.UI_OUTLINE, DASH)
