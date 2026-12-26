extends TestCase
## Release builds must not hand out paid products, whatever provider is plugged in.


## Stands in for Play Billing / StoreKit.
class RealProvider extends StoreProvider:
	func purchase(product_id: StringName) -> void:
		purchase_finished.emit(product_id, true, "")

	func is_available() -> bool:
		return true


var _store: Node
var _results: Array[bool] = []


func _ready() -> void:
	SaveGame.reset()
	_store = load("res://game/meta/store.gd").new()
	_store._allow_test_purchases = false
	add_child(_store)
	_store.product_finished.connect(func(_product: ProductDef, success: bool, _message: String) -> void: _results.append(success))


func _exit_tree() -> void:
	SaveGame.reset()


func _buy_starter_bundle() -> void:
	_store.buy_product(_store.get_product(&"starter_bundle"))


func test_release_build_refuses_products() -> void:
	check(not _store.can_sell_products(), "nothing for sale")
	_buy_starter_bundle()
	check_eq(_results, [false] as Array[bool], "refused")
	check_eq(SaveGame.get_coins(), 300, "no coins granted")
	check_eq(SaveGame.get_gems(), 0, "no gems granted")


func test_release_build_refuses_the_mock_provider() -> void:
	_store.set_provider(MockStoreProvider.new())
	check(not _store.can_sell_products(), "mock does not count")
	_buy_starter_bundle()
	check_eq(_results, [false] as Array[bool], "refused")
	check_eq(SaveGame.get_gems(), 0, "no gems granted")


func test_real_provider_sells_in_release() -> void:
	_store.set_provider(RealProvider.new())
	check(_store.can_sell_products(), "for sale")
	_buy_starter_bundle()
	check_eq(_results, [true] as Array[bool], "bought")
	check(SaveGame.get_gems() > 0, "gems granted")


func test_soft_currency_still_works_in_release() -> void:
	var pen := PenDef.new()
	pen.id = &"test_only_pen"
	pen.unlocked_by_default = false
	pen.price_coins = 100
	check(_store.try_buy_pen(pen), "coins still buy pens")


func test_restore_reports_back() -> void:
	var counts: Array[int] = []
	_store.restore_finished.connect(func(count: int) -> void: counts.append(count))
	_store.restore_purchases()
	check_eq(counts, [0] as Array[int], "restore answers")
