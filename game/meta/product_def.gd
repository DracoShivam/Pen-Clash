class_name ProductDef
extends Resource
## One real-money product. Add a .tres to res://data/store/ and it shows up in the shop.

## Must match the product id registered in Google Play Console / App Store Connect.
@export var id: StringName = &""
@export var title: String = "Product"
@export_multiline var description: String = ""
## Shown until the real store returns a localised price.
@export var price_label: String = "$0.99"
## Small sticker on the card, e.g. "BEST VALUE". Empty = none.
@export var badge: String = ""
## Shop order, low first.
@export var sort_order: int = 0

@export_group("Grants")
@export_range(0, 100000, 10) var grants_coins: int = 0
@export_range(0, 10000, 1) var grants_gems: int = 0
## Pen, skin or arena ids, or feature flags such as "remove_ads".
@export var grants_item_ids: Array[StringName] = []


## True when owning it once is enough (it grants items), so it should not be sold twice.
func is_one_time() -> bool:
	return not grants_item_ids.is_empty()
