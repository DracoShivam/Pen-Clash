extends Node
## Autoload "Store": the only place that sells things.
## In-game items cost coins/gems through SaveGame; real-money products go through a
## swappable StoreProvider: a mock in debug builds, none in release builds until a real one is set.

const PRODUCTS_DIR := "res://data/store"

## A real-money purchase ended. message is empty on success.
signal product_finished(product: ProductDef, success: bool, message: String)
## A restore ended; count = how many products the account owns.
signal restore_finished(count: int)

## Every ProductDef in res://data/store/, in shop order.
var products: Array[ProductDef] = []

var _provider: StoreProvider
## Fake purchases hand out paid items for free, so release builds must never accept them.
var _allow_test_purchases: bool = OS.is_debug_build()


func _ready() -> void:
	_load_products()
	set_provider(MockStoreProvider.new() if _allow_test_purchases else StoreProvider.new())


## Swaps the real-money backend.
func set_provider(p: StoreProvider) -> void:
	if _provider:
		_provider.purchase_finished.disconnect(_on_purchase_finished)
		_provider.restore_finished.disconnect(_on_restore_finished)
	_provider = p
	_provider.purchase_finished.connect(_on_purchase_finished)
	_provider.restore_finished.connect(_on_restore_finished)


## True when real-money products can be bought: a real provider is set, or this is a
## debug build with the mock. The shop hides its COINS tab otherwise.
func can_sell_products() -> bool:
	return _provider.is_available() and (_allow_test_purchases or not _provider.is_test())


## True while purchases are fake.
func is_test_store() -> bool:
	return _provider.is_test()


# --- Soft currency ----------------------------------------------------------------

## Buys a pen with coins/gems. False if already owned or too expensive.
func try_buy_pen(def: PenDef) -> bool:
	return _try_buy(&"pen", def.id, def.price_coins, def.price_gems)


## Buys a skin with coins/gems. False if already owned or too expensive.
func try_buy_skin(def: SkinDef) -> bool:
	return _try_buy(&"skin", def.id, def.price_coins, def.price_gems)


## Buys a cosmetic with coins/gems. False if already owned or too expensive.
func try_buy_cosmetic(def: CosmeticDef) -> bool:
	return _try_buy(&"cosmetic", def.id, def.price_coins, def.price_gems)


## Buys an arena with coins. False if already owned or too expensive.
func try_buy_arena(def: ArenaDef) -> bool:
	return _try_buy(&"arena", def.id, def.price_coins, 0)


# --- Real money -------------------------------------------------------------------

## The product with this id, or null.
func get_product(id: StringName) -> ProductDef:
	for product in products:
		if product.id == id:
			return product
	return null


## Starts a real-money purchase. Listen to product_finished for the result.
func buy_product(product: ProductDef) -> void:
	_report(&"iap_attempt", &"product", product.id, {"test": is_test_store()})
	if not can_sell_products():
		_on_purchase_finished(product.id, false, "Store is not available")
		return
	_provider.purchase(product.id)


## Restores one-time products (required by the App Store).
func restore_purchases() -> void:
	_provider.restore()


## Price text to show for a product.
func price_of(product: ProductDef) -> String:
	var live := _provider.get_price(product.id)
	return live if live != "" else product.price_label


func _try_buy(kind: StringName, id: StringName, coins: int, gems: int) -> bool:
	var props := {"coins": coins, "gems": gems}
	_report(&"purchase_attempt", kind, id, props)
	var reason := ""
	if SaveGame.owns(id):
		reason = "already_owned"
	elif SaveGame.get_coins() < coins or SaveGame.get_gems() < gems:
		reason = "insufficient_funds"
	if reason != "":
		_report(&"purchase_result", kind, id, props.merged({"success": false, "reason": reason}))
		return false
	SaveGame.spend_coins(coins)
	SaveGame.spend_gems(gems)
	SaveGame.unlock(id)
	_report(&"purchase_result", kind, id, props.merged({"success": true}))
	return true


func _on_purchase_finished(product_id: StringName, success: bool, message: String) -> void:
	var product := get_product(product_id)
	_report(&"iap_result", &"product", product_id, {"success": success, "message": message, "test": is_test_store()})
	if product == null:
		push_warning("Store: unknown product '%s'" % product_id)
		return
	if success:
		SaveGame.add_coins(product.grants_coins)
		SaveGame.add_gems(product.grants_gems)
		_grant_items(product)
		SaveGame.save()
	product_finished.emit(product, success, message)


## Restores only permanent items: coins and gems were already spent once.
func _on_restore_finished(product_ids: Array[StringName]) -> void:
	for id in product_ids:
		var product := get_product(id)
		if product:
			_grant_items(product)
	SaveGame.save()
	_report(&"iap_restore", &"product", &"", {"count": product_ids.size()})
	restore_finished.emit(product_ids.size())


func _grant_items(product: ProductDef) -> void:
	for item_id in product.grants_item_ids:
		SaveGame.unlock(item_id)


func _report(event_name: StringName, kind: StringName, id: StringName, props: Dictionary) -> void:
	Events.analytics_event.emit(event_name, {"kind": String(kind), "id": String(id)}.merged(props))


func _load_products() -> void:
	for file_name in DirAccess.get_files_at(PRODUCTS_DIR):
		var clean := file_name.trim_suffix(".remap")
		if clean.ends_with(".tres"):
			var product := load(PRODUCTS_DIR.path_join(clean)) as ProductDef
			if product:
				products.append(product)
	products.sort_custom(func(a: ProductDef, b: ProductDef) -> bool: return a.sort_order < b.sort_order)
