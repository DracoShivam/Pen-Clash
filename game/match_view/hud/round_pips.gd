class_name RoundPips
extends Control
## Row of diamonds showing rounds won.

@export_range(6.0, 40.0, 1.0) var pip_size: float = 13.0
@export_range(0.0, 40.0, 1.0) var pip_gap: float = 10.0

var _total: int = 2
var _won: int = 0


func set_score(won: int, total: int) -> void:
	_won = won
	_total = total
	custom_minimum_size = Vector2(_total * (pip_size * 2.0 + pip_gap), pip_size * 2.0 + Style.UI_OUTLINE)
	queue_redraw()


func _draw() -> void:
	var step := pip_size * 2.0 + pip_gap
	var x := size.x * 0.5 - step * (_total - 1) * 0.5
	for i in _total:
		var c := Vector2(x + step * i, size.y * 0.5)
		_diamond(c, pip_size + Style.UI_OUTLINE * 0.5, Style.INK)
		_diamond(c, pip_size - Style.UI_OUTLINE * 0.5, Style.YELLOW if i < _won else Style.PURPLE_DEEP)


func _diamond(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), color)
