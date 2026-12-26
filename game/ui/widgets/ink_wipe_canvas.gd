class_name InkWipeCanvas
extends Control
## Draws the ragged ink slabs for InkWipe.

const TOOTH_HEIGHT := 90.0
const TOOTH_DEPTH := 70.0
## Slabs drawn back to front: each trails the previous one by LAG of the sweep.
const COLORS: Array[Color] = [Style.YELLOW, Style.PAPER, Style.INK]
const LAG := 0.14

## 0 = clear, 1 = fully covered, 2 = clear again.
var progress: float = 0.0:
	set(value):
		progress = value
		queue_redraw()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if progress <= 0.0 or progress >= 2.0:
		return
	var covering := progress <= 1.0
	var stretch := 1.0 + LAG * (COLORS.size() - 1)
	for i in COLORS.size():
		# Ink leads on the way out and trails on the way in, so colour always rims the edge.
		var lag := LAG * (i if covering else COLORS.size() - 1 - i)
		var local := clampf(fposmod(progress, 1.0) * stretch - lag, 0.0, 1.0)
		if progress == 1.0:
			local = 1.0
		var margin := TOOTH_DEPTH * 2.0 + size.y * Style.UI_SKEW
		var edge := lerpf(-margin, size.x + margin, local)
		_draw_slab(COLORS[i], edge, covering or progress == 1.0)


func _draw_slab(color: Color, edge: float, ink_on_left: bool) -> void:
	var far := -TOOTH_DEPTH * 4.0 - size.y if ink_on_left else size.x + TOOTH_DEPTH * 4.0 + size.y
	var points := PackedVector2Array([Vector2(far, -TOOTH_HEIGHT)])
	var y := -TOOTH_HEIGHT
	var tooth := 0
	while y <= size.y + TOOTH_HEIGHT:
		var slant := (size.y - y) * Style.UI_SKEW
		points.append(Vector2(edge + slant - size.y * Style.UI_SKEW * 0.5 + (TOOTH_DEPTH if tooth % 2 == 0 else 0.0), y))
		y += TOOTH_HEIGHT * (0.5 if tooth % 3 == 0 else 1.0)
		tooth += 1
	points.append(Vector2(far, y))
	draw_colored_polygon(points, color)
