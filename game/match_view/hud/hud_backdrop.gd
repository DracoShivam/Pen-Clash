class_name HudBackdrop
extends Control
## Solid drawn background behind overlays: calm diagonal stripes, or a spinning
## starburst with halftone corners in the winner's colour.

@export_range(10.0, 300.0, 1.0) var stripe_width: float = 70.0
@export_range(6, 48, 1) var ray_count: int = 16
## Turns per second of the starburst.
@export_range(0.0, 1.0, 0.01) var spin_speed: float = 0.04
@export_range(10.0, 80.0, 1.0) var dot_spacing: float = 34.0
## Rows of halftone dots growing from the top and bottom edges.
@export_range(0, 20, 1) var dot_rows: int = 9

var _burst: bool = false
var _color: Color = Style.PURPLE
var _spin: float = 0.0


func show_stripes() -> void:
	_burst = false
	set_process(false)
	queue_redraw()


func show_burst(color: Color) -> void:
	_burst = true
	_color = color
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_spin += delta * spin_speed * TAU
	queue_redraw()


func _draw() -> void:
	if _burst:
		_draw_burst()
	else:
		_draw_stripes()


func _draw_stripes() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.PURPLE_DEEP)
	var x := -size.y
	while x < size.x:
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, size.y), Vector2(x + stripe_width, size.y),
			Vector2(x + stripe_width + size.y, 0.0), Vector2(x + size.y, 0.0)]), Style.shade(Style.PURPLE, 0.75))
		x += stripe_width * 2.0


func _draw_burst() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), _color)
	var center := size * 0.5
	var reach := size.length()
	var step := TAU / ray_count
	for i in ray_count:
		var angle := _spin + step * i
		draw_colored_polygon(PackedVector2Array([
			center, center + Vector2.from_angle(angle) * reach,
			center + Vector2.from_angle(angle + step * 0.5) * reach]), Style.shade(_color, 0.3))
	for row in dot_rows:
		var radius := dot_spacing * 0.55 * (1.0 - float(row) / dot_rows)
		var x := dot_spacing * 0.5 * (row % 2)
		while x < size.x + dot_spacing:
			var y := row * dot_spacing * 0.5
			draw_circle(Vector2(x, y), radius, Style.PURPLE_DEEP)
			draw_circle(Vector2(x, size.y - y), radius, Style.PURPLE_DEEP)
			x += dot_spacing
