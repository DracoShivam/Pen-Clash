class_name Style
extends RefCounted
## The one place the game's look is defined: "INK PUNK" (see docs/STYLE.md).
## UI, VFX, models and shaders all pull colours and proportions from here so the
## whole game reads as one design. Change a value here and everything follows.

# --- Palette: "pencil case" -------------------------------------------------------
# Named after the things in a school pencil case, tuned as an ink-on-paper print: warm
# paper, warm ink, blue ballpoint ground, pencil yellow as the brand colour.
# Token names are historic (PURPLE is ballpoint blue); the values are what counts.
# Lightness (0 = black, 100 = white) is noted because the look must also read in greyscale.

## Outlines, shadows, text. Warm aubergine black. Never pure black or grey. L 11.
const INK := Color("211a26")
## Light surfaces and text on dark: exercise-book paper. L 94.
const PAPER := Color("f7ecd4")
## Player 1: correction-pen raspberry. Always the DARKER of the two player colours. L 51.
const PINK := Color("dd3765")
## Player 2: eraser aqua. Always the LIGHTER of the two (colour-blind safe). L 77.
const CYAN := Color("62cfc0")
## Brand colour and energy: pencil yellow. L 82.
const YELLOW := Color("f8c630")
## Calm ground: ballpoint blue. L 37.
const PURPLE := Color("474fa8")
## Depth and shadows: ink-pad navy. L 19.
const PURPLE_DEEP := Color("272b57")
## Hazard stripes, coins, danger ramp towards RED. L 65.
const ORANGE := Color("ee7f2d")
## Only for "you are about to lose something". L 48.
const RED := Color("d9301a")
## Only for yes / legal / owned. L 72.
const GREEN := Color("93bf4b")

const PLAYER_COLORS: Array[Color] = [PINK, CYAN]
const RARITY_COLORS: Array[Color] = [PAPER, CYAN, PURPLE, YELLOW]

# --- Proportions (UI numbers are pixels at the 720x1280 base) --------------------
const UI_OUTLINE := 6
const UI_SHADOW := Vector2(8, 8)
## StyleBoxFlat skew for parallelogram panels and buttons.
const UI_SKEW := 0.2
const UI_CORNER := 6
## Max random tilt in degrees for stickers, popups and banners.
const TILT_DEG := 3.0
## World-space ink outline width for models (outline shader `outline_width`).
const WORLD_OUTLINE := 0.035

# --- Hierarchy: outline weight (pixels at 720 wide) --------------------------------
## The one hero of a screen: logo, turn banner, comic popup, main button.
const OUTLINE_HERO := 10
## Everything normal. Same value as UI_OUTLINE.
const OUTLINE_NORMAL := UI_OUTLINE
## Small parts inside a panel: stat chips, swatches, icons.
const OUTLINE_SMALL := 4

# --- Print texture (one halftone screen and one stripe angle for the whole game) ---
## Distance between halftone dots in pixels at 720 wide: shading on models.
const HALFTONE_FINE := 8.0
## Distance between halftone dots in pixels at 720 wide: backgrounds and panels.
const HALFTONE_COARSE := 24.0
## Every halftone grid is rotated by this much, like a print screen.
const HALFTONE_ANGLE_DEG := 45.0
## Every decorative stripe leans the way UI_SKEW does: "/" at this angle from vertical.
const STRIPE_ANGLE_DEG := 30.0

# --- Motion ----------------------------------------------------------------------
const POP_TIME := 0.22
const POP_OVERSHOOT := 1.15
const PRESS_SQUASH := 0.92


static func player_color(player_index: int) -> Color:
	return PLAYER_COLORS[clampi(player_index, 0, PLAYER_COLORS.size() - 1)]


## Shadow tone of a colour: darker and pushed towards navy ink, never grey.
static func shade(c: Color, amount: float = 0.35) -> Color:
	return c.lerp(PURPLE_DEEP, amount)


## The standard ink-outlined, hard-shadowed, skewed panel/button box.
static func box(fill: Color, skew: float = UI_SKEW, outline: int = UI_OUTLINE, shadow: Vector2 = UI_SHADOW) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = INK
	sb.set_border_width_all(outline)
	sb.set_corner_radius_all(UI_CORNER)
	sb.skew = Vector2(skew, 0.0)
	sb.shadow_color = INK
	sb.shadow_size = 0 if shadow == Vector2.ZERO else 1
	sb.shadow_offset = shadow
	sb.anti_aliasing = true
	sb.set_content_margin_all(18)
	return sb


## The standard "pop in with overshoot" used by everything that appears.
## Ignores Engine.time_scale so UI stays snappy during hit-stop and slow-mo.
static func pop_in(node: CanvasItem, delay: float = 0.0) -> Tween:
	center_pivot(node)
	node.scale = Vector2.ZERO
	var t := node.create_tween().set_ignore_time_scale(true)
	t.tween_interval(delay)
	t.tween_property(node, "scale", Vector2.ONE * POP_OVERSHOOT, POP_TIME * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "scale", Vector2.ONE, POP_TIME * 0.4).set_trans(Tween.TRANS_SINE)
	return t


## Squash-and-return used on every button press.
static func press(node: CanvasItem) -> Tween:
	center_pivot(node)
	var t := node.create_tween().set_ignore_time_scale(true)
	t.tween_property(node, "scale", Vector2.ONE * PRESS_SQUASH, 0.05)
	t.tween_property(node, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return t


## Makes a Control scale and rotate around its middle, so pops and tilts feel centred.
static func center_pivot(node: CanvasItem) -> void:
	var control := node as Control
	if control != null:
		control.pivot_offset = control.size * 0.5


## A slightly-crooked angle in degrees for stickers, banners and popups.
## Everything rises to the right, as if stuck on by the same hand.
static func random_tilt(max_degrees: float = TILT_DEG) -> float:
	return -randf_range(max_degrees * 0.35, max_degrees)


## A colour printed thin on paper: keeps the hue but calms it down.
## Use for big areas (table tops, large panels), so hot accents stay special.
static func wash(c: Color, amount: float = 0.45) -> Color:
	return c.lerp(PAPER, amount)


## Text colour that reads on top of a flat fill: INK on light fills, PAPER on dark ones.
static func text_on(fill: Color) -> Color:
	return INK if fill.get_luminance() > 0.45 else PAPER


## Ink outline thickness for display text of a given size (keeps small text legible).
static func text_outline(font_size: int) -> int:
	return clampi(roundi(font_size * 0.28), 6, 28)


## Turns a Label into shouty display text: coloured fill, ink outline, hard ink shadow.
## Pass the display font when the shared theme is not applied to the label.
static func shout(label: Label, font_size: int, fill: Color = PAPER, font: Font = null) -> void:
	var outline := text_outline(font_size)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", fill)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_color_override("font_shadow_color", INK)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_constant_override("shadow_outline_size", outline)
	label.add_theme_constant_override("shadow_offset_x", maxi(3, roundi(font_size * 0.07)))
	label.add_theme_constant_override("shadow_offset_y", maxi(3, roundi(font_size * 0.09)))
	if font != null:
		label.add_theme_font_override("font", font)
