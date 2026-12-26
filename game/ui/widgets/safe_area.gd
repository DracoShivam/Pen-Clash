class_name SafeArea
extends MarginContainer
## Keeps its content clear of notches and rounded corners, and in a phone-width column on wide windows.

@export var margin: int = 24
## Content never gets wider than this.
@export var max_width: float = 720.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_apply)
	_apply()


func _apply() -> void:
	var screen := get_viewport_rect().size
	var side := maxf(margin, (screen.x - max_width) * 0.5 + margin)
	var inset := _notch_insets(screen)
	add_theme_constant_override(&"margin_left", int(side + inset.position.x))
	add_theme_constant_override(&"margin_top", int(margin + inset.position.y))
	add_theme_constant_override(&"margin_right", int(side + inset.size.x))
	add_theme_constant_override(&"margin_bottom", int(margin + inset.size.y))


## Unsafe borders in UI units: position = left/top, size = right/bottom.
func _notch_insets(screen: Vector2) -> Rect2:
	if not OS.has_feature("mobile"):
		return Rect2()
	var window := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if window.x <= 0.0 or safe.size.x <= 0.0:
		return Rect2()
	var to_ui := screen / window
	var top_left := (safe.position * to_ui).max(Vector2.ZERO)
	var bottom_right := ((window - safe.end) * to_ui).max(Vector2.ZERO)
	return Rect2(top_left, bottom_right)
