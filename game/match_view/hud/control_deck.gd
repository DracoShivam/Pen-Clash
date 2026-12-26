class_name ControlDeck
extends Control
## Calm slanted plate behind the thumb controls, so they never fight with the table edge.

## How much higher the right end sits than the left (pixels).
@export_range(-120.0, 120.0, 1.0) var slant: float = 34.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_colored_polygon(_plate(0.0), Style.INK)
	draw_colored_polygon(_plate(Style.UI_OUTLINE * 2.0), Style.PURPLE_DEEP)


func _plate(inset: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0.0, slant + inset), Vector2(size.x, inset), Vector2(size.x, size.y), Vector2(0.0, size.y)])
