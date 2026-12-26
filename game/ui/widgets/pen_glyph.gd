class_name PenGlyph
extends Control
## Flat 2D drawing of a pen in a skin's colours. Cheap stand-in for the 3D model in lists.

@export var tilt_deg: float = -28.0

var _pen: PenDef
var _skin: SkinDef
var _locked: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(130, 100)


## Chooses what to draw. A locked pen gets a padlock on top.
func setup(pen: PenDef, skin: SkinDef, locked: bool = false) -> void:
	_pen = pen
	_skin = skin
	_locked = locked
	queue_redraw()


func _draw() -> void:
	if _pen == null:
		return
	var primary := _skin.primary if _skin else Style.PINK
	var secondary := _skin.secondary if _skin else Style.PURPLE_DEEP
	var accent := _skin.accent if _skin else Style.YELLOW
	var length := minf(size.x * 0.52, 90.0) * _pen.length
	var half := clampf(_pen.radius * 100.0, 9.0, 20.0)
	draw_set_transform(size * 0.5, deg_to_rad(tilt_deg))
	var left := -length * 0.5
	var right := length * 0.5
	var barrel := PackedVector2Array([Vector2(left, -half), Vector2(right - half * 1.8, -half), Vector2(right - half * 1.8, half), Vector2(left, half)])
	var tip := PackedVector2Array([Vector2(right - half * 1.8, -half), Vector2(right, -2), Vector2(right, 2), Vector2(right - half * 1.8, half)])
	var cap := PackedVector2Array([Vector2(left, -half * 1.15), Vector2(left + length * 0.3, -half * 1.15), Vector2(left + length * 0.3, half * 1.15), Vector2(left, half * 1.15)])
	var clip := PackedVector2Array([Vector2(left + 4, -half * 1.6), Vector2(left + length * 0.42, -half * 1.6), Vector2(left + length * 0.42, -half * 0.9), Vector2(left + 4, -half * 0.9)])
	for shape: PackedVector2Array in [barrel, tip, cap]:
		var shadow := shape.duplicate()
		for i in shadow.size():
			shadow[i] += Vector2(5, 7)
		draw_colored_polygon(shadow, Style.INK)
	UiKit.draw_inked_polygon(self, barrel, primary, 5.0)
	UiKit.draw_inked_polygon(self, tip, accent, 5.0)
	UiKit.draw_inked_polygon(self, cap, secondary, 5.0)
	UiKit.draw_inked_polygon(self, clip, accent, 4.0)
	draw_rect(Rect2(left + length * 0.36, -half * 0.6, length * 0.22, half * 0.35), Style.PAPER)
	draw_set_transform(Vector2.ZERO)
	if _locked:
		UiKit.draw_lock(self, size * Vector2(0.78, 0.72), 20.0)
