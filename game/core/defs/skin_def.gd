class_name SkinDef
extends Resource
## A recolour for a pen. Pen models are painted with three masks (primary, secondary,
## accent); a skin just says which colour each mask gets. Cheap to make, easy to sell.

@export var id: StringName = &""
@export var display_name: String = "Skin"
@export var primary: Color = Style.PINK
@export var secondary: Color = Style.PAPER
@export var accent: Color = Style.YELLOW
## Optional pattern laid over the primary colour (stripes, dots, graffiti...).
@export var pattern: Texture2D
## Extras included with this skin (a trail, a hit effect...), at most one per slot. The pen
## uses them while it wears the skin, unless the player equips something else in that slot.
@export var bundled_cosmetics: Array[CosmeticDef] = []

@export_group("Store")
@export var unlocked_by_default: bool = true
@export var price_coins: int = 0
@export var price_gems: int = 0
@export_enum("Common", "Rare", "Epic", "Legendary") var rarity: int = 0
