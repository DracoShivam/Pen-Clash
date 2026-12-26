class_name Logo
extends Control
## The hand-drawn "PEN FIGHT" sticker logo: crooked letters with an ink-paper-ink
## outline on a comic burst. Drawn in code so it stays sharp at any size.

const BASE_SIZE := Vector2(640.0, 380.0)
## Per-letter layout: letter, centre, tilt in degrees, font size.
const TOP_WORD: Array = [["P", Vector2(168, 118), -10.0, 210], ["E", Vector2(283, 104), -3.0, 196], ["N", Vector2(408, 98), 5.0, 214]]
const BOTTOM_WORD: Array = [["F", Vector2(122, 278), -8.0, 226], ["I", Vector2(214, 270), -2.0, 210], ["G", Vector2(312, 268), 3.0, 222], ["H", Vector2(430, 262), -4.0, 216], ["T", Vector2(542, 258), 7.0, 232]]
const OUTER_INK := 54
const PAPER_RING := 34
const INNER_INK := 18
const SHADOW := Vector2(12, 14)

## How much the letters bob (pixels at base size).
@export_range(0.0, 20.0, 0.5) var bob: float = 4.0
@export_range(0.0, 10.0, 0.1) var bob_speed: float = 3.0

var _time: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(0, 350)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var fit := minf(size.x / BASE_SIZE.x, size.y / BASE_SIZE.y)
	var origin := (size - BASE_SIZE * fit) * 0.5
	draw_set_transform(origin, 0.0, Vector2.ONE * fit)
	var center := Vector2(322, 192)
	var spin := sin(_time * 0.8) * 0.03
	var spikes := UiKit.burst(center, Vector2(262, 138), Vector2(335, 200), 15, spin)
	var shadow := spikes.duplicate()
	for i in shadow.size():
		shadow[i] += SHADOW
	draw_colored_polygon(shadow, Style.INK)
	UiKit.draw_inked_polygon(self, spikes, Style.CYAN, 9.0)
	_draw_bolt(origin, fit)
	var font := UiKit.display_font()
	# All letters share each outline pass, so they merge into a single die-cut sticker.
	for step in 5:
		_draw_word(font, TOP_WORD, Style.PINK, step, origin, fit, 0.0)
		_draw_word(font, BOTTOM_WORD, Style.YELLOW, step, origin, fit, 1.4)


func _draw_word(font: Font, word: Array, fill: Color, step: int, origin: Vector2, fit: float, phase: float) -> void:
	for i in word.size():
		var letter: String = word[i][0]
		var at: Vector2 = word[i][1]
		var font_size: int = word[i][3]
		at.y += sin(_time * bob_speed + i * 0.9 + phase) * bob
		var shift := SHADOW if step == 0 else Vector2.ZERO
		draw_set_transform(origin + (at + shift) * fit, deg_to_rad(word[i][2]), Vector2.ONE * fit)
		var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := Vector2(-width * 0.5, font_size * 0.36)
		match step:
			0, 1:
				draw_string_outline(font, pos, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, OUTER_INK, Style.INK)
			2:
				draw_string_outline(font, pos, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAPER_RING, Style.PAPER)
			3:
				draw_string_outline(font, pos + Vector2(3, 4), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INNER_INK, Style.INK)
			4:
				draw_string(font, pos, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, fill)
	draw_set_transform(Vector2.ZERO)


## Lightning bolt slashing behind the letters.
func _draw_bolt(origin: Vector2, fit: float) -> void:
	draw_set_transform(origin + Vector2(560, 92) * fit, 0.25 + sin(_time * 2.0) * 0.05, Vector2.ONE * fit)
	var bolt := PackedVector2Array([Vector2(10, -88), Vector2(-46, 12), Vector2(-8, 8), Vector2(-26, 84), Vector2(44, -22), Vector2(6, -16), Vector2(48, -80)])
	UiKit.draw_inked_polygon(self, bolt, Style.ORANGE, 9.0)
	draw_set_transform(Vector2.ZERO)
