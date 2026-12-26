class_name SlamBanner
extends Node2D
## Full-width tilted strip whose letters slam in one after another ("RING OUT!").

const TILT_DEG := -5.0
const STRIP_HEIGHT := 190.0
const STRIP_OVERHANG := 80.0
const INK_PIXELS := 12.0
const FONT_SIZE := 150
## Share of the screen width the word may fill.
const MAX_WIDTH_SHARE := 0.88
## Where the strip sits, as a share of screen height (keeps the falling pen visible).
const HEIGHT_SHARE := 0.27
const LETTER_GAP := 0.035
const LETTER_TIME := 0.1
const LETTER_START_SCALE := 2.6
const EXIT_TIME := 0.12

var _strip_color: Color = Style.PINK
var _width: float = 0.0
var _letters := Node2D.new()
var _tween: Tween


func _init() -> void:
	visible = false
	add_child(_letters)


func slam(text: String, strip_color: Color, duration: float, screen: Vector2, font: Font) -> void:
	stop()
	_strip_color = strip_color
	_width = screen.x + STRIP_OVERHANG * 2.0
	position = Vector2(screen.x * 0.5, screen.y * HEIGHT_SHARE)
	rotation_degrees = TILT_DEG
	scale = Vector2(1.0, 0.0)
	visible = true
	queue_redraw()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "scale", Vector2.ONE, LETTER_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_letters(text, screen.x * MAX_WIDTH_SHARE, font)
	_tween.chain().tween_interval(duration)
	_tween.tween_property(self, "scale", Vector2(1.0, 0.0), EXIT_TIME)
	_tween.tween_callback(stop)


func stop() -> void:
	if _tween != null:
		_tween.kill()
	visible = false
	for letter in _letters.get_children():
		letter.free()


func _spawn_letters(text: String, max_width: float, font: Font) -> void:
	var total := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	_letters.scale = Vector2.ONE * minf(1.0, max_width / total)
	var pen_x := -total * 0.5
	for i in text.length():
		var advance := font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		if text[i] != " ":
			_spawn_letter(text[i], pen_x, advance, i, font)
		pen_x += advance


func _spawn_letter(character: String, x: float, advance: float, index: int, font: Font) -> void:
	var letter := Label.new()
	Style.shout(letter, FONT_SIZE, Style.YELLOW if index % 2 == 0 else Style.PAPER, font)
	letter.text = character
	_letters.add_child(letter)
	letter.reset_size()
	letter.position = Vector2(x + (advance - letter.size.x) * 0.5, -letter.size.y * 0.5)
	Style.center_pivot(letter)
	letter.rotation_degrees = Style.random_tilt(Style.TILT_DEG * 2.0)
	letter.scale = Vector2.ONE * LETTER_START_SCALE
	letter.visible = false
	var tween := letter.create_tween().set_ignore_time_scale(true)
	tween.tween_interval(LETTER_TIME * 0.5 + index * LETTER_GAP)
	tween.tween_callback(letter.show)
	tween.tween_property(letter, "scale", Vector2.ONE, LETTER_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _draw() -> void:
	var half := Vector2(_width, STRIP_HEIGHT) * 0.5
	draw_rect(Rect2(-half - Vector2(0, INK_PIXELS), Vector2(_width, STRIP_HEIGHT + INK_PIXELS * 2.5)), Style.INK)
	draw_rect(Rect2(-half, half * 2.0), _strip_color)
	# Slanted darker stripes keep the strip lively without a second hue.
	var stripe := Style.shade(_strip_color)
	var step := 64.0
	var x := -half.x
	while x < half.x:
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, half.y), Vector2(x + step * 0.4, half.y),
			Vector2(x + step * 1.1, -half.y), Vector2(x + step * 0.7, -half.y)]), stripe)
		x += step
