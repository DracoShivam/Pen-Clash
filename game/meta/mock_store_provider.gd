class_name MockStoreProvider
extends StoreProvider
## Stand-in store for development: every purchase succeeds at once and nothing is charged.


func purchase(product_id: StringName) -> void:
	purchase_finished.emit(product_id, true, "")


func is_available() -> bool:
	return true


func is_test() -> bool:
	return true
