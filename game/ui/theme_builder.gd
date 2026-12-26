extends SceneTree
## Rebuilds res://assets/ui/theme.tres from `Style` and the fonts in res://assets/fonts/.
## Change sizes or colours here (or in style.gd), then run:
##   tools/gd.sh --headless --script res://game/ui/theme_builder.gd

const OUT_PATH := "res://assets/ui/theme.tres"
const DISPLAY_FONT := "res://assets/fonts/display.ttf"
const BODY_FONT := "res://assets/fonts/body.ttf"

const SIZE_BODY := 24
const SIZE_BUTTON := 44
const SIZE_HEADER := 58
const SIZE_TITLE := 96
const SIZE_STICKER := 30
## Slant of tall panels; short ones use Style.UI_SKEW.
const TALL_SKEW := 0.025
const SLIDER_HEIGHT := 14
const KNOB := 56

var _theme := Theme.new()
var _display: Font
var _body: Font


func _initialize() -> void:
	_display = _font(DISPLAY_FONT)
	_body = _font(BODY_FONT)
	_theme.default_font = _body
	_theme.default_font_size = SIZE_BODY
	_build_labels()
	_build_buttons()
	_build_panels()
	_build_controls()
	_build_dev_controls()
	var error := ResourceSaver.save(_theme, OUT_PATH)
	print("theme: %s -> %s" % [OUT_PATH, error_string(error)])
	quit(0 if error == OK else 1)


func _font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	push_warning("theme_builder: %s missing, using a system font" % path)
	return SystemFont.new()


func _build_labels() -> void:
	_theme.set_color("font_color", "Label", Style.PAPER)
	# The body font has tall built-in leading; pull wrapped lines together.
	_theme.set_constant("line_spacing", "Label", -8)
	_label("HeaderLabel", SIZE_HEADER, Style.PAPER)
	_label("TitleLabel", SIZE_TITLE, Style.YELLOW)
	_label("StickerLabel", SIZE_STICKER, Style.INK)
	for constant: String in ["outline_size", "shadow_outline_size", "shadow_offset_x", "shadow_offset_y"]:
		_theme.set_constant(constant, "StickerLabel", 0)
	_theme.set_color("font_shadow_color", "StickerLabel", Color.TRANSPARENT)
	_theme.set_stylebox("normal", "StickerLabel", _padded(Style.box(Style.YELLOW, Style.UI_SKEW, 4, Vector2(5, 5)), 16, 4))


func _label(variation: String, size: int, color: Color) -> void:
	_theme.set_type_variation(variation, "Label")
	_theme.set_font("font", variation, _display)
	_theme.set_font_size("font_size", variation, size)
	_theme.set_color("font_color", variation, color)
	_theme.set_color("font_outline_color", variation, Style.INK)
	_theme.set_constant("outline_size", variation, Style.text_outline(size))
	_theme.set_color("font_shadow_color", variation, Style.INK)
	_theme.set_constant("shadow_offset_x", variation, roundi(size * 0.07))
	_theme.set_constant("shadow_offset_y", variation, roundi(size * 0.09))
	_theme.set_constant("shadow_outline_size", variation, Style.text_outline(size))


func _build_buttons() -> void:
	_button("Button", Style.PURPLE, Style.PAPER)
	_button("AccentButton", Style.PINK, Style.PAPER)
	_button("DangerButton", Style.RED, Style.PAPER)
	_button("GhostButton", Style.PURPLE_DEEP, Style.PAPER)
	_button("EnergyButton", Style.YELLOW, Style.INK)
	_button("BuyButton", Style.ORANGE, Style.INK)
	_button("PaperButton", Style.PAPER, Style.INK)


func _button(type: String, fill: Color, text: Color) -> void:
	if type != "Button":
		_theme.set_type_variation(type, "Button")
	_theme.set_font("font", type, _display)
	_theme.set_font_size("font_size", type, SIZE_BUTTON)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_theme.set_color(state, type, text)
	_theme.set_color("font_disabled_color", type, Style.shade(Style.PAPER))
	_theme.set_color("font_outline_color", type, Style.INK)
	# Ink text on a light fill must not get an ink outline, it would just turn into a blob.
	_theme.set_constant("outline_size", type, 0 if text == Style.INK else Style.text_outline(SIZE_BUTTON))
	_theme.set_stylebox("normal", type, _padded(Style.box(fill), 26, 10))
	_theme.set_stylebox("hover", type, _padded(Style.box(fill), 26, 10))
	var pushed := _pushed(_padded(Style.box(Style.shade(fill, 0.15), Style.UI_SKEW, Style.UI_OUTLINE, Vector2.ZERO), 26, 10))
	_theme.set_stylebox("pressed", type, pushed)
	_theme.set_stylebox("hover_pressed", type, pushed)
	_theme.set_stylebox("disabled", type, _padded(Style.box(Style.shade(fill, 0.6)), 26, 10))
	_theme.set_stylebox("focus", type, StyleBoxEmpty.new())


## Moves a box by the shadow offset, so a pressed button looks pushed into the page.
func _pushed(box: StyleBoxFlat) -> StyleBoxFlat:
	var offset := Style.UI_SHADOW
	box.expand_margin_left = -offset.x
	box.expand_margin_top = -offset.y
	box.expand_margin_right = offset.x
	box.expand_margin_bottom = offset.y
	box.content_margin_left += offset.x
	box.content_margin_right -= offset.x
	box.content_margin_top += offset.y
	box.content_margin_bottom -= offset.y
	return box


func _build_panels() -> void:
	_theme.set_stylebox("panel", "Panel", Style.box(Style.PURPLE_DEEP, TALL_SKEW))
	_theme.set_stylebox("panel", "PanelContainer", Style.box(Style.PURPLE_DEEP, TALL_SKEW))
	_panel("SkewPanel", Style.box(Style.PURPLE_DEEP))
	_panel("PaperPanel", Style.box(Style.PAPER, TALL_SKEW))


func _panel(variation: String, box: StyleBox) -> void:
	_theme.set_type_variation(variation, "PanelContainer")
	_theme.set_stylebox("panel", variation, box)


func _build_controls() -> void:
	_theme.set_stylebox("background", "ProgressBar", Style.box(Style.INK))
	_theme.set_stylebox("fill", "ProgressBar", Style.box(Style.YELLOW, Style.UI_SKEW, Style.UI_OUTLINE, Vector2.ZERO))
	_theme.set_font("font", "ProgressBar", _display)

	var knob := _icon("<rect x='10' y='6' width='36' height='44' rx='4' fill='%s' stroke='%s' stroke-width='7' transform='skewX(-8) translate(4 0)'/>" % [_hex(Style.PAPER), _hex(Style.INK)], KNOB, KNOB)
	for slider: String in ["HSlider", "VSlider"]:
		_theme.set_stylebox("slider", slider, _padded(Style.box(Style.PURPLE, 0.0, 5, Vector2(4, 4)), SLIDER_HEIGHT, SLIDER_HEIGHT))
		_theme.set_stylebox("grabber_area", slider, _padded(Style.box(Style.YELLOW, 0.0, 5, Vector2.ZERO), SLIDER_HEIGHT, SLIDER_HEIGHT))
		_theme.set_stylebox("grabber_area_highlight", slider, _padded(Style.box(Style.YELLOW, 0.0, 5, Vector2.ZERO), SLIDER_HEIGHT, SLIDER_HEIGHT))
		for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
			_theme.set_icon(state, slider, knob)

	_theme.set_stylebox("normal", "LineEdit", _padded(Style.box(Style.PAPER, 0.08), 22, 8))
	_theme.set_stylebox("focus", "LineEdit", _padded(Style.box(Style.YELLOW, 0.08), 22, 8))
	_theme.set_font("font", "LineEdit", _display)
	_theme.set_font_size("font_size", "LineEdit", 38)
	for key: String in ["font_color", "caret_color", "font_selected_color"]:
		_theme.set_color(key, "LineEdit", Style.INK)
	_theme.set_color("selection_color", "LineEdit", Style.CYAN)
	_theme.set_color("font_placeholder_color", "LineEdit", Style.shade(Style.PAPER, 0.5))

	_theme.set_font("font", "CheckButton", _display)
	_theme.set_font_size("font_size", "CheckButton", SIZE_BUTTON)
	_theme.set_icon("checked", "CheckButton", _switch(Style.GREEN, 62))
	_theme.set_icon("unchecked", "CheckButton", _switch(Style.shade(Style.PURPLE), 14))
	for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		_theme.set_stylebox(state, "CheckButton", StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_theme.set_color(state, "CheckButton", Style.PAPER)

	_theme.set_constant("separation", "HBoxContainer", 18)
	_theme.set_constant("separation", "VBoxContainer", 18)


## Controls mostly used by the lobby and the designer tools.
func _build_dev_controls() -> void:
	for type: String in ["OptionButton", "MenuButton"]:
		_theme.set_font("font", type, _display)
		_theme.set_font_size("font_size", type, 32)
		for state: String in ["normal", "hover", "disabled"]:
			_theme.set_stylebox(state, type, _padded(Style.box(Style.PURPLE), 20, 8))
		_theme.set_stylebox("pressed", type, _pushed(_padded(Style.box(Style.PURPLE, Style.UI_SKEW, Style.UI_OUTLINE, Vector2.ZERO), 20, 8)))
		_theme.set_stylebox("focus", type, StyleBoxEmpty.new())
	_theme.set_icon("arrow", "OptionButton", _icon("<path d='M4 8 L28 8 L16 26 Z' fill='%s' stroke='%s' stroke-width='4'/>" % [_hex(Style.YELLOW), _hex(Style.INK)], 32, 32))

	_theme.set_stylebox("panel", "PopupMenu", Style.box(Style.PURPLE_DEEP, 0.0))
	_theme.set_stylebox("panel", "PopupPanel", Style.box(Style.PURPLE_DEEP, 0.0))
	_theme.set_stylebox("panel", "TooltipPanel", Style.box(Style.PAPER, 0.0, 4, Vector2(4, 4)))
	_theme.set_color("font_color", "TooltipLabel", Style.INK)
	_theme.set_stylebox("hover", "PopupMenu", Style.box(Style.PURPLE, 0.0, 4, Vector2.ZERO))
	_theme.set_font("font", "PopupMenu", _display)
	_theme.set_font_size("font_size", "PopupMenu", 32)
	_theme.set_color("font_color", "PopupMenu", Style.PAPER)
	_theme.set_color("font_hover_color", "PopupMenu", Style.PAPER)

	_theme.set_font("font", "CheckBox", _display)
	_theme.set_icon("checked", "CheckBox", _check_box(true))
	_theme.set_icon("unchecked", "CheckBox", _check_box(false))
	for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		_theme.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())

	for type: String in ["TabBar", "TabContainer"]:
		_theme.set_font("font", type, _display)
		_theme.set_font_size("font_size", type, 32)
		_theme.set_stylebox("tab_selected", type, _padded(Style.box(Style.YELLOW, Style.UI_SKEW, Style.UI_OUTLINE, Vector2.ZERO), 20, 8))
		for state: String in ["tab_unselected", "tab_hovered", "tab_disabled"]:
			_theme.set_stylebox(state, type, _padded(Style.box(Style.PURPLE_DEEP, Style.UI_SKEW, Style.UI_OUTLINE, Vector2.ZERO), 20, 8))
		_theme.set_stylebox("tab_focus", type, StyleBoxEmpty.new())
		_theme.set_color("font_selected_color", type, Style.INK)
		_theme.set_color("font_unselected_color", type, Style.shade(Style.PAPER))
	_theme.set_stylebox("panel", "TabContainer", Style.box(Style.PURPLE_DEEP, 0.0))

	for bar: String in ["VScrollBar", "HScrollBar"]:
		_theme.set_stylebox("scroll", bar, _padded(Style.box(Style.INK, 0.0, 0, Vector2.ZERO), 7, 7))
		_theme.set_stylebox("scroll_focus", bar, StyleBoxEmpty.new())
		for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			_theme.set_stylebox(state, bar, Style.box(Style.YELLOW, 0.0, 3, Vector2.ZERO))


func _check_box(on: bool) -> Texture2D:
	var body := "<rect x='4' y='4' width='34' height='34' rx='4' fill='%s' stroke='%s' stroke-width='6'/>" % [_hex(Style.PAPER), _hex(Style.INK)]
	if on:
		body += "<path d='M10 20 L19 30 L36 6' fill='none' stroke='%s' stroke-width='8'/>" % _hex(Style.INK)
	return _icon(body, 44, 44)


func _switch(fill: Color, knob_x: int) -> Texture2D:
	var ink := _hex(Style.INK)
	var body := "<g transform='skewX(-10) translate(10 0)'><rect x='4' y='6' width='104' height='48' rx='5' fill='%s' stroke='%s' stroke-width='6'/>" % [_hex(fill), ink]
	body += "<rect x='%d' y='6' width='42' height='48' rx='4' fill='%s' stroke='%s' stroke-width='6'/></g>" % [knob_x, _hex(Style.PAPER), ink]
	return _icon(body, 124, 60)


func _icon(svg_body: String, width: int, height: int) -> Texture2D:
	var image := Image.new()
	image.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>%s</svg>" % [width, height, svg_body])
	return ImageTexture.create_from_image(image)


func _hex(color: Color) -> String:
	return "#" + color.to_html(false)


func _padded(box: StyleBoxFlat, horizontal: float, vertical: float) -> StyleBoxFlat:
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	return box
