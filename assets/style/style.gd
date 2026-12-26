class_name Style
extends RefCounted
## The one place the game's look is defined: "INK PUNK" (see docs/STYLE.md).
## UI, VFX, models and shaders all pull colours and proportions from here so the
## whole game reads as one design. Change a value here and everything follows.

# --- Palette ---------------------------------------------------------------------
## Outlines, shadows, text. Never use pure black or grey.
const INK := Color("14121f")
## Light surfaces and text on dark.
const PAPER := Color("fff7e6")
## Player 1, primary brand colour.
const PINK := Color("ff3b6b")
## Player 2.
const CYAN := Color("2ec4b6")
## Energy, power, the active thing, highlights.
const YELLOW := Color("ffe14d")
## Backgrounds and depth.
const PURPLE := Color("7b2ff7")
const PURPLE_DEEP := Color("2a1a5e")
## Warnings, coins, danger ramps towards RED.
const ORANGE := Color("ff9f1c")
const RED := Color("ff2e2e")
const GREEN := Color("7ae582")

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

# --- Motion ----------------------------------------------------------------------
const POP_TIME := 0.22
const POP_OVERSHOOT := 1.15
const PRESS_SQUASH := 0.92


static func player_color(player_index: int) -> Color:
	return PLAYER_COLORS[clampi(player_index, 0, PLAYER_COLORS.size() - 1)]


## Shadow tone of a colour: darker and pushed towards purple, never grey.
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
static func pop_in(node: CanvasItem, delay: float = 0.0) -> Tween:
	node.scale = Vector2.ZERO
	var t := node.create_tween()
	t.tween_interval(delay)
	t.tween_property(node, "scale", Vector2.ONE * POP_OVERSHOOT, POP_TIME * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "scale", Vector2.ONE, POP_TIME * 0.4).set_trans(Tween.TRANS_SINE)
	return t


## Squash-and-return used on every button press.
static func press(node: CanvasItem) -> Tween:
	var t := node.create_tween()
	t.tween_property(node, "scale", Vector2.ONE * PRESS_SQUASH, 0.05)
	t.tween_property(node, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return t
