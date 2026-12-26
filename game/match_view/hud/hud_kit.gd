class_name HudKit
extends RefCounted
## Small factory for the match HUD so every label and button shares one look.
## Uses the shared theme and display font when they exist.

const THEME_PATH := "res://assets/ui/theme.tres"
const DISPLAY_FONT_PATH := "res://assets/fonts/display.ttf"


static func shared_theme() -> Theme:
	return load(THEME_PATH) as Theme if ResourceLoader.exists(THEME_PATH) else null


static func display_font() -> Font:
	return load(DISPLAY_FONT_PATH) as Font if ResourceLoader.exists(DISPLAY_FONT_PATH) else ThemeDB.fallback_font


## Shouty label: display font, ink outline, hard ink shadow. `outlined` off = plain text
## for small INK captions on light fills.
static func label(text: String, font_size: int, color: Color = Style.PAPER, outlined: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.shout(l, font_size, color, display_font())
	if not outlined:
		l.add_theme_constant_override(&"outline_size", 0)
		l.add_theme_constant_override(&"shadow_outline_size", 0)
		l.add_theme_color_override(&"font_shadow_color", Color.TRANSPARENT)
	return l


## Skewed ink-outlined button that squashes and clicks when pressed.
static func button(text: String, fill: Color, font_size: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override(&"font", display_font())
	b.add_theme_font_size_override(&"font_size", font_size)
	b.add_theme_color_override(&"font_disabled_color", Style.PAPER)
	b.add_theme_color_override(&"font_outline_color", Style.INK)
	paint_button(b, fill)
	b.pressed.connect(func() -> void:
		Style.press(b)
		Events.ui_sound.emit(&"click"))
	return b


## Recolours a button made with button().
static func paint_button(b: Button, fill: Color) -> void:
	var text_color := Style.text_on(fill)
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(state, text_color)
	# Ink text must not get an ink outline, it would turn into a blob.
	var outline := 0 if text_color == Style.INK else Style.text_outline(b.get_theme_font_size(&"font_size"))
	b.add_theme_constant_override(&"outline_size", outline)
	b.add_theme_stylebox_override(&"normal", Style.box(fill))
	b.add_theme_stylebox_override(&"hover", Style.box(fill))
	b.add_theme_stylebox_override(&"pressed", Style.box(Style.shade(fill, 0.25)))
	b.add_theme_stylebox_override(&"disabled", Style.box(Style.PURPLE_DEEP))
