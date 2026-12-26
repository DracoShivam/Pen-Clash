class_name UiKit
extends RefCounted
## Shortcuts for building INK PUNK screens in code: labels, boxes, pop-ins, icons.

const THEME_PATH := "res://assets/ui/theme.tres"
const DISPLAY_FONT_PATH := "res://assets/fonts/display.ttf"
## Slant for tall panels, where the full UI_SKEW would lean too far.
const TALL_SKEW := 0.025
## Smallest height (and icon-button width) of anything a thumb must hit, at 720 wide.
const MIN_TOUCH := 88.0


## The shared theme, or null before theme_builder.gd has run.
static func theme() -> Theme:
	return load(THEME_PATH) as Theme if ResourceLoader.exists(THEME_PATH) else null


## The chunky title font.
static func display_font() -> Font:
	return load(DISPLAY_FONT_PATH) as Font if ResourceLoader.exists(DISPLAY_FONT_PATH) else ThemeDB.fallback_font


## A label using one of the theme variations (HeaderLabel, TitleLabel, StickerLabel) or "" for body text.
static func label(text: String, variation: StringName = &"", size: int = 0, color: Color = Color.TRANSPARENT) -> Label:
	var out := Label.new()
	out.text = text
	out.theme_type_variation = variation
	if size > 0:
		if variation == &"HeaderLabel" or variation == &"TitleLabel":
			# Keep the outline and shadow in proportion to the text.
			Style.shout(out, size, Style.YELLOW if variation == &"TitleLabel" else Style.PAPER)
		else:
			out.add_theme_font_size_override(&"font_size", size)
	if color.a > 0.0:
		out.add_theme_color_override(&"font_color", color)
	return out


## Body text that wraps to the width it is given.
static func paragraph(text: String, size: int = 24, color: Color = Style.PAPER) -> Label:
	var out := label(text, &"", size, color)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return out


## A big card with the given fill.
static func card(fill: Color, margin: int = 22) -> PanelContainer:
	var out := PanelContainer.new()
	var box := Style.box(fill, TALL_SKEW)
	box.set_content_margin_all(margin)
	out.add_theme_stylebox_override(&"panel", box)
	return out


## Pop-in that also works inside containers, which reset scale while laying out.
static func pop(node: Control, delay: float = 0.0) -> void:
	node.modulate.a = 0.0
	var tween := node.create_tween().set_ignore_time_scale(true)
	tween.tween_interval(delay + 0.03)
	tween.tween_callback(func() -> void:
		node.modulate.a = 1.0
		Style.pop_in(node))


## Quick "no!" wiggle, used when something cannot be bought.
static func shake(node: Control) -> void:
	Events.ui_sound.emit(&"error")
	Style.center_pivot(node)
	var tween := node.create_tween().set_ignore_time_scale(true)
	for angle: float in [4.0, -4.0, 3.0, -2.0, 0.0]:
		tween.tween_property(node, "rotation_degrees", angle, 0.05)


## What to tell a player whose purchase was refused. gems = the item's gem price.
static func cannot_afford_text(gems: int) -> String:
	return "NOT ENOUGH %s!" % ("GEMS" if gems > 0 and SaveGame.get_gems() < gems else "COINS")


## Removes and frees every child.
static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


# --- Drawn icons (call from _draw) -------------------------------------------------

## A fat inked coin.
static func draw_coin(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_circle(center + Vector2(3, 3), radius + 4.0, Style.INK)
	canvas.draw_circle(center, radius + 4.0, Style.INK)
	canvas.draw_circle(center, radius, Style.ORANGE)
	canvas.draw_circle(center, radius * 0.68, Style.YELLOW)
	canvas.draw_rect(Rect2(center - Vector2(radius * 0.14, radius * 0.42), Vector2(radius * 0.28, radius * 0.84)), Style.INK)


## A cut gem.
static func draw_gem(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var shape := PackedVector2Array([Vector2(-0.6, -0.8), Vector2(0.6, -0.8), Vector2(1.0, -0.2), Vector2(0.0, 1.0), Vector2(-1.0, -0.2)])
	draw_inked_polygon(canvas, scaled(shape, center, radius), Style.CYAN)
	canvas.draw_colored_polygon(scaled(PackedVector2Array([Vector2(-0.45, -0.6), Vector2(0.1, -0.6), Vector2(-0.3, -0.2), Vector2(-0.7, -0.2)]), center, radius), Style.PAPER)


## A padlock.
static func draw_lock(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_arc(center - Vector2(0, radius * 0.25), radius * 0.55, PI, TAU, 16, Style.INK, radius * 0.42)
	var body := PackedVector2Array([Vector2(-0.8, -0.25), Vector2(0.9, -0.25), Vector2(0.8, 0.9), Vector2(-0.9, 0.9)])
	draw_inked_polygon(canvas, scaled(body, center, radius), Style.YELLOW)
	canvas.draw_circle(center + Vector2(0, radius * 0.3), radius * 0.2, Style.INK)


## A chunky chevron arrow. direction: -1 left, 1 right.
static func draw_arrow(canvas: CanvasItem, center: Vector2, radius: float, direction: float, color: Color) -> void:
	var shape := PackedVector2Array([Vector2(1.0, 0.0), Vector2(-0.1, -1.0), Vector2(-0.1, -0.4), Vector2(-1.0, -0.4), Vector2(-1.0, 0.4), Vector2(-0.1, 0.4), Vector2(-0.1, 1.0)])
	for i in shape.size():
		shape[i].x *= direction
	draw_inked_polygon(canvas, scaled(shape, center, radius), color)


## Fills a polygon and traces it in ink.
static func draw_inked_polygon(canvas: CanvasItem, points: PackedVector2Array, fill: Color, outline: float = Style.UI_OUTLINE) -> void:
	canvas.draw_colored_polygon(points, fill)
	var closed := points.duplicate()
	closed.append(points[0])
	closed.append(points[1])
	canvas.draw_polyline(closed, Style.INK, outline, true)


## Moves a unit-sized shape to a centre and scales it.
static func scaled(points: PackedVector2Array, center: Vector2, radius: float) -> PackedVector2Array:
	var out := points.duplicate()
	for i in out.size():
		out[i] = center + out[i] * radius
	return out


## A comic burst: alternating long and short spikes around a centre.
static func burst(center: Vector2, inner: Vector2, outer: Vector2, spikes: int, spin: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in spikes * 2:
		var angle := spin + PI * i / spikes
		# Uneven spikes look hand drawn; the pattern is fixed so it does not flicker.
		var wobble := 1.0 + 0.1 * sin(i * 2.7)
		out.append(center + Vector2.from_angle(angle) * (outer * wobble if i % 2 == 0 else inner))
	return out
