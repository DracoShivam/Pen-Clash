class_name DevtoolsTheme
extends RefCounted
## Compact INK PUNK theme shared by the tuning panel and the sandbox.
## Smaller outlines than the game UI, same palette, skew and hard shadows.

const DISPLAY_FONT := "res://assets/fonts/display.ttf"
const BODY_FONT := "res://assets/fonts/body.ttf"
const FONT_SIZE := 22
const OUTLINE := 3
const SHADOW := Vector2(3, 3)
const SKEW := 0.12
## Smallest height that is comfortable to hit with a thumb.
const TOUCH_HEIGHT := 64.0
const GRABBER_SIZE := Vector2i(26, 42)
## Button text colours while idle / while pressed or disabled.
const TEXT_STATES: Array[String] = ["font_color", "font_hover_color", "font_focus_color"]
const PRESSED_TEXT_STATES: Array[String] = ["font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]
const TRACK_HEIGHT := 8.0

static var _cached: Theme


## The shared theme (built once).
static func get_theme() -> Theme:
	if _cached == null:
		_cached = _build()
	return _cached


## Recolours one button, e.g. pink for P1. Text switches to stay readable.
static func tint(button: Button, fill: Color) -> void:
	button.add_theme_stylebox_override("normal", _button_box(fill))
	button.add_theme_stylebox_override("hover", _button_box(fill))
	for state: String in TEXT_STATES:
		button.add_theme_color_override(state, Style.text_on(fill))


## The display font at any size, or null before the font exists.
static func display_font() -> Font:
	return _font(DISPLAY_FONT)


static func _font(path: String) -> Font:
	return load(path) as Font if ResourceLoader.exists(path) else null


static func _button_box(fill: Color) -> StyleBoxFlat:
	var box := Style.box(fill, SKEW, OUTLINE, SHADOW)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box


static func _flat_box(fill: Color, margin: float) -> StyleBoxFlat:
	var box := Style.box(fill, 0.0, OUTLINE, Vector2.ZERO)
	box.set_content_margin_all(margin)
	return box


static func _build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	theme.default_font = _font(BODY_FONT)
	var display := display_font()
	for type: String in ["Button", "OptionButton", "ColorPickerButton"]:
		theme.set_stylebox("normal", type, _button_box(Style.PAPER))
		theme.set_stylebox("hover", type, _button_box(Style.PAPER))
		theme.set_stylebox("pressed", type, _button_box(Style.YELLOW))
		theme.set_stylebox("hover_pressed", type, _button_box(Style.YELLOW))
		theme.set_stylebox("disabled", type, _button_box(Style.shade(Style.PAPER)))
		theme.set_stylebox("focus", type, StyleBoxEmpty.new())
		for state: String in TEXT_STATES + PRESSED_TEXT_STATES:
			theme.set_color(state, type, Style.INK)
		if display:
			theme.set_font("font", type, display)
	var arrow := _arrow_icon()
	theme.set_icon("arrow", "OptionButton", arrow)
	theme.set_stylebox("panel", "PanelContainer", _flat_box(Style.PURPLE_DEEP, 12))
	theme.set_stylebox("panel", "PopupMenu", _flat_box(Style.PAPER, 10))
	theme.set_stylebox("hover", "PopupMenu", _flat_box(Style.YELLOW, 4))
	theme.set_color("font_color", "PopupMenu", Style.INK)
	theme.set_color("font_hover_color", "PopupMenu", Style.INK)
	theme.set_constant("v_separation", "PopupMenu", 14)
	theme.set_stylebox("normal", "LineEdit", _flat_box(Style.PAPER, 6))
	theme.set_stylebox("focus", "LineEdit", _flat_box(Style.YELLOW, 6))
	theme.set_color("font_color", "LineEdit", Style.INK)
	if display:
		theme.set_font("font", "LineEdit", display)
	theme.set_color("caret_color", "LineEdit", Style.INK)
	theme.set_color("font_color", "Label", Style.PAPER)
	theme.set_stylebox("panel", "TooltipPanel", _flat_box(Style.PAPER, 8))
	theme.set_color("font_color", "TooltipLabel", Style.INK)
	_style_slider(theme)
	_style_scrollbars(theme)
	return theme


static func _style_slider(theme: Theme) -> void:
	var track := _flat_box(Style.PAPER, TRACK_HEIGHT)
	var filled := _flat_box(Style.PURPLE, TRACK_HEIGHT)
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var grabber := _grabber_icon()
	for icon: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		theme.set_icon(icon, "HSlider", grabber)


static func _style_scrollbars(theme: Theme) -> void:
	for type: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type, _flat_box(Style.INK, 5))
		for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			theme.set_stylebox(state, type, _flat_box(Style.YELLOW, 5))


## Yellow block with an ink border, drawn in code so there is no asset to manage.
static func _grabber_icon() -> ImageTexture:
	var image := Image.create_empty(GRABBER_SIZE.x, GRABBER_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Style.INK)
	image.fill_rect(Rect2i(Vector2i.ONE * OUTLINE, GRABBER_SIZE - Vector2i.ONE * OUTLINE * 2), Style.YELLOW)
	return ImageTexture.create_from_image(image)


static func _arrow_icon() -> ImageTexture:
	const HALF := 8
	var image := Image.create_empty(HALF * 2, HALF, false, Image.FORMAT_RGBA8)
	for y in HALF:
		image.fill_rect(Rect2i(y, y, (HALF - y) * 2, 1), Style.INK)
	return ImageTexture.create_from_image(image)
