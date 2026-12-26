class_name PunkButton
extends Button
## The game's button: skewed ink box, squashes when pressed, plays a UI sound.

## Sound kind sent to Events.ui_sound: &"click", &"confirm", &"back" or &"error".
@export var sound: StringName = &"click"
## Optional drawn icon instead of text: &"left", &"right", &"lock" or &"help".
@export var glyph: StringName = &""
## Seconds to wait before popping in. Negative = no pop-in.
@export var pop_delay: float = 0.0

## Crooked sticker tilt in degrees; survives container layout.
@export_range(-10.0, 10.0, 0.5) var tilt_deg: float = 0.0


## Makes a button in one line. variation: AccentButton, DangerButton, GhostButton, EnergyButton, BuyButton or "".
static func create(caption: String, variation: StringName = &"", on_pressed: Callable = Callable(), font_size: int = 0) -> PunkButton:
	var button := PunkButton.new()
	button.text = caption
	button.theme_type_variation = variation
	if font_size > 0:
		button.add_theme_font_size_override(&"font_size", font_size)
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	return button


## Makes a square icon button.
static func create_icon(icon_glyph: StringName, variation: StringName, on_pressed: Callable) -> PunkButton:
	var button := create("", variation, on_pressed)
	button.glyph = icon_glyph
	button.custom_minimum_size = Vector2.ONE * UiKit.MIN_TOUCH
	return button


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	# A button that ignores touches is only a price tag on a bigger button.
	if mouse_filter != Control.MOUSE_FILTER_IGNORE:
		custom_minimum_size.y = maxf(custom_minimum_size.y, UiKit.MIN_TOUCH)
	button_down.connect(_on_button_down)
	var container := get_parent() as Container
	if container:
		# Containers reset rotation every time they lay out their children.
		container.sort_children.connect(_apply_tilt)
	_apply_tilt()
	if pop_delay >= 0.0:
		UiKit.pop(self, pop_delay)


func _draw() -> void:
	var color := get_theme_color(&"font_color")
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.27
	match glyph:
		&"left":
			UiKit.draw_arrow(self, center, radius, -1.0, color)
		&"right":
			UiKit.draw_arrow(self, center, radius, 1.0, color)
		&"help":
			var font := UiKit.display_font()
			var font_size := roundi(size.y * 0.7)
			var width := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2(center.x - width * 0.5, center.y + font_size * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		&"lock":
			UiKit.draw_lock(self, center, radius)


func _apply_tilt() -> void:
	pivot_offset = size * 0.5
	rotation_degrees = tilt_deg


func _on_button_down() -> void:
	pivot_offset = size * 0.5
	Style.press(self)
	Events.ui_sound.emit(sound)
