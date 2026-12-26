@tool
class_name CosmeticDef
extends Resource
## One sellable style item that changes how a pen moves or hits, never how strong it is.
## Designers: duplicate a file in res://data/cosmetics/, change the values, done.
## The inspector only shows the settings of the chosen slot. See docs/kb/cosmetics.md.

## Which part of the show this item changes. A pen wears one item per slot.
enum Slot { TRAIL, HIT_EFFECT, IDLE_ANIMATION, RING_OUT_EFFECT, VICTORY_POSE }
enum ColorSource {
	## The colour of the player using it (raspberry or aqua).
	PLAYER,
	## The accent colour of the skin the pen wears.
	SKIN_ACCENT,
	## The palette colour named in color_token.
	STYLE_TOKEN,
}
enum TrailStyle { RIBBON, DASHES, STARS, INK_DRIP }
## CLASSIC is the standard mix of stars, bolts and splats.
enum HitShape { CLASSIC, STARS, BOLTS, SPLATS, HEARTS, SKULLS }
enum IdleStyle { NONE, BOB, WOBBLE, SPIN_SHIMMER, BREATHE }
enum RingOutStyle { POOF, CONFETTI, INK_BOMB }
enum VictoryStyle { NONE, HOP, SPIN, WIGGLE }

## Names used for slots in saves, on the network and by the backend. Never rename or reorder.
const SLOT_KEYS: Array[String] = ["trail", "hit_effect", "idle_animation", "ring_out_effect", "victory_pose"]
## Settings starting with one of these belong to the slot with the same position.
const SLOT_PREFIXES: Array[String] = ["trail_", "hit_", "idle_", "ring_out_", "victory_"]

## Unique id, lowercase, no spaces. Must not match any pen, skin or arena id either.
## Never change it after release: saves and purchases refer to it.
@export var id: StringName = &""
@export var display_name: String = "Cosmetic"
@export var slot: Slot = Slot.TRAIL:
	set(value):
		slot = value
		notify_property_list_changed()

@export_group("Colour")
## Where the item's main colour comes from. Idle animations and victory poses have no colour.
@export var color_source: ColorSource = ColorSource.PLAYER
## Palette colour for STYLE_TOKEN. The two player colours are left out on purpose, so an
## item can never make a pen look like the opponent's.
@export_enum("INK", "PAPER", "YELLOW", "PURPLE", "PURPLE_DEEP", "ORANGE", "RED", "GREEN") var color_token: String = "YELLOW"

@export_group("Trail")
## RIBBON = solid streaks, DASHES = broken streaks, STARS / INK_DRIP = shapes left behind.
@export var trail_style: TrailStyle = TrailStyle.RIBBON
## Thickness compared with the standard trail (1 = the trail_width in the feel config).
@export_range(0.25, 3.0, 0.05) var trail_width: float = 1.0
## How long the trail stays compared with the standard one (1 = trail_duration in the feel config).
@export_range(0.25, 3.0, 0.05) var trail_length: float = 1.0
## Distance between two dashes, stars or drips in world units. RIBBON ignores it.
@export_range(0.15, 2.0, 0.05) var trail_spacing: float = 0.5

@export_group("Hit effect")
## What flies out of a hit.
@export var hit_shape: HitShape = HitShape.CLASSIC
## Comic words shown on hits instead of the standard ones. Empty = standard words.
@export var hit_words: PackedStringArray = []
## How many shapes fly compared with the standard hit.
@export_range(0.25, 2.0, 0.05) var hit_count: float = 1.0

@export_group("Idle animation")
## BOB = hovers up and down, WOBBLE = rocks from side to side, SPIN_SHIMMER = rolls around
## itself now and then, BREATHE = grows and shrinks. The pen's aim line never moves.
@export var idle_style: IdleStyle = IdleStyle.NONE
## Repeats per second.
@export_range(0.1, 4.0, 0.05) var idle_speed: float = 1.0
## How strong the movement is: 0 = invisible, 1 = as wild as the style allows.
@export_range(0.0, 1.0, 0.05) var idle_amount: float = 0.5

@export_group("Ring-out effect")
## Shown when the pen wearing it goes over the edge. POOF = the standard dust puff.
@export var ring_out_style: RingOutStyle = RingOutStyle.POOF
## Size of the effect compared with the standard one.
@export_range(0.5, 2.0, 0.05) var ring_out_size: float = 1.0

@export_group("Victory pose")
## What the pen does when it wins the match.
@export var victory_style: VictoryStyle = VictoryStyle.NONE
## Moves per second.
@export_range(0.25, 6.0, 0.25) var victory_speed: float = 2.0
## How long the pen celebrates (seconds).
@export_range(0.5, 5.0, 0.1) var victory_duration: float = 2.0

@export_group("Store")
@export var unlocked_by_default: bool = true
@export var price_coins: int = 0
@export var price_gems: int = 0
@export_enum("Common", "Rare", "Epic", "Legendary") var rarity: int = 0


## The item's main colour for this player and skin (skin may be null).
func resolve_color(player_index: int, skin: SkinDef) -> Color:
	match color_source:
		ColorSource.SKIN_ACCENT when skin != null:
			return skin.accent
		ColorSource.STYLE_TOKEN:
			return PaletteMaterial.color_of(color_token)
	return Style.player_color(player_index)


## Shows only the settings of the chosen slot in the inspector.
func _validate_property(property: Dictionary) -> void:
	var property_name: String = property["name"]
	for index in SLOT_PREFIXES.size():
		if index != slot and property_name.begins_with(SLOT_PREFIXES[index]):
			property["usage"] &= ~PROPERTY_USAGE_EDITOR
