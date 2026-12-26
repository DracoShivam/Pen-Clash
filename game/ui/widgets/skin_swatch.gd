class_name SkinSwatch
extends Button
## Tappable skin sample showing its three colours. Locked skins carry a padlock.

var skin: SkinDef
## True while this skin is the equipped / previewed one.
var chosen: bool = false:
	set(value):
		chosen = value
		queue_redraw()


static func create(skin_def: SkinDef, is_chosen: bool, on_pressed: Callable) -> SkinSwatch:
	var swatch := SkinSwatch.new()
	swatch.skin = skin_def
	swatch.chosen = is_chosen
	swatch.pressed.connect(on_pressed)
	return swatch


func _init() -> void:
	custom_minimum_size = Vector2(100, UiKit.MIN_TOUCH)
	focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button_down.connect(func() -> void:
		pivot_offset = size * 0.5
		Style.press(self)
		Events.ui_sound.emit(&"tick"))


func _draw() -> void:
	if skin == null:
		return
	var area := Rect2(Vector2(10, 8), size - Vector2(24, 22))
	if chosen:
		draw_colored_polygon(_slanted(area.grow(9.0)), Style.YELLOW)
	var shadow := area
	shadow.position += Vector2(5, 6)
	draw_colored_polygon(_slanted(shadow), Style.INK)
	draw_colored_polygon(_slanted(area), skin.primary)
	var third := Vector2(area.size.x * 0.33, area.size.y)
	draw_colored_polygon(_slanted(Rect2(area.position + Vector2(third.x, 0), third)), skin.secondary)
	draw_colored_polygon(_slanted(Rect2(area.position + Vector2(third.x * 2.0, 0), Vector2(area.size.x - third.x * 2.0, third.y))), skin.accent)
	var frame := _slanted(area)
	frame.append(frame[0])
	frame.append(frame[1])
	draw_polyline(frame, Style.INK, Style.UI_OUTLINE, true)
	if not SaveGame.owns(skin.id):
		UiKit.draw_lock(self, area.end - Vector2(6, 8), 14.0)


func _slanted(rect: Rect2) -> PackedVector2Array:
	var lean := Vector2(rect.size.y * Style.UI_SKEW * 0.5, 0)
	return PackedVector2Array([rect.position + lean, Vector2(rect.end.x, rect.position.y) + lean, rect.end - lean, Vector2(rect.position.x, rect.end.y) - lean])
