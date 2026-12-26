class_name StoreProvider
extends RefCounted
## Talks to a real-money store. Subclass once per platform (Play Billing, StoreKit...)
## and hand it to Store.set_provider(). See game/meta/README.md.

## Emitted once for every purchase() call. message is player-readable when it failed.
signal purchase_finished(product_id: StringName, success: bool, message: String)
## Emitted once after restore() with everything the account already owns.
signal restore_finished(product_ids: Array[StringName])


## Starts a purchase. The answer arrives through purchase_finished.
func purchase(product_id: StringName) -> void:
	purchase_finished.emit(product_id, false, "Store is not available")


## Asks the platform which one-time products this account owns.
func restore() -> void:
	restore_finished.emit([] as Array[StringName])


## Localised price from the platform, or "" to use ProductDef.price_label.
func get_price(_product_id: StringName) -> String:
	return ""


## True when this provider can really take orders. The base class cannot.
func is_available() -> bool:
	return false


## True when no real money is charged; the shop then labels everything as a test.
func is_test() -> bool:
	return false
