class_name HowToPicture
extends Control
## Small animated diagram for one How To Play step.

const PEN_LENGTH := 86.0
const CYCLE_SPEED := 1.6

## Which diagram: &"aim", &"power", &"spin", &"move" or &"win".
@export var step: StringName = &"aim"

var _time: float = 0.0


static func create(step_id: StringName) -> HowToPicture:
	var picture := HowToPicture.new()
	picture.step = step_id
	return picture


func _init() -> void:
	custom_minimum_size = Vector2(170, 140)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var wave := sin(_time * CYCLE_SPEED)
	var pull := absf(wave)
	match step:
		&"aim":
			_pen(center, 0.35, Style.PINK)
			var direction := Vector2.from_angle(_time * CYCLE_SPEED)
			_arrow(center + direction * 52.0, direction)
		&"power":
			_pen(center - Vector2(0, 28), 0.0, Style.PINK)
			_arrow(center + Vector2(0, 8 + pull * 34.0), Vector2.DOWN)
		&"spin":
			_pen(center - Vector2(0, 18), _time * 5.0, Style.PINK)
			_arrow(center + Vector2(wave * 44.0, 50), Vector2(signf(cos(_time * CYCLE_SPEED)), 0))
		&"move":
			draw_circle(center + Vector2(wave * 38.0, 40), 20.0, Style.INK)
			_pen(center + Vector2(wave * 38.0, -pull * 14.0), 0.5, Style.PINK)
		&"win":
			var edge := size.x * 0.66
			UiKit.draw_inked_polygon(self, PackedVector2Array([Vector2(6, center.y + 8), Vector2(edge, center.y + 8), Vector2(edge - 8, center.y + 36), Vector2(6, center.y + 36)]), Style.ORANGE)
			_pen(Vector2(size.x * 0.3, center.y - 8), 0.0, Style.PINK)
			var fall := fposmod(_time * 0.7, 1.0)
			_pen(Vector2(edge + 22.0 * fall, center.y - 26 + 80.0 * fall * fall), fall * 5.0, Style.CYAN)


func _pen(at: Vector2, angle: float, color: Color) -> void:
	var half := PEN_LENGTH * 0.5
	var body := PackedVector2Array([Vector2(-half, -10), Vector2(half - 20, -10), Vector2(half, 0), Vector2(half - 20, 10), Vector2(-half, 10)])
	for i in body.size():
		body[i] = at + body[i].rotated(angle)
	UiKit.draw_inked_polygon(self, body, color)


func _arrow(at: Vector2, direction: Vector2) -> void:
	var shape := PackedVector2Array([Vector2(24, 0), Vector2(0, -20), Vector2(0, -8), Vector2(-20, -8), Vector2(-20, 8), Vector2(0, 8), Vector2(0, 20)])
	for i in shape.size():
		shape[i] = at + shape[i].rotated(direction.angle())
	UiKit.draw_inked_polygon(self, shape, Style.YELLOW)
