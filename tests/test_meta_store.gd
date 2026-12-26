extends TestCase
## Store purchases and App.make_config.

var _events: Array[StringName] = []


func _ready() -> void:
	SaveGame.reset()
	Events.analytics_event.connect(_on_analytics)


func _exit_tree() -> void:
	SaveGame.reset()


func _on_analytics(event_name: StringName, _props: Dictionary) -> void:
	_events.append(event_name)


func _pen(price: int) -> PenDef:
	var pen := PenDef.new()
	pen.id = &"test_only_pen"
	pen.unlocked_by_default = false
	pen.price_coins = price
	return pen


func test_buy_pen_success() -> void:
	var pen := _pen(120)
	check(Store.try_buy_pen(pen), "purchase succeeds")
	check(SaveGame.owns(pen.id), "pen owned")
	check_eq(SaveGame.get_coins(), 180, "coins spent")
	check_eq(_events, [&"purchase_attempt", &"purchase_result"] as Array[StringName], "analytics")
	check(not Store.try_buy_pen(pen), "cannot buy twice")
	check_eq(SaveGame.get_coins(), 180, "not charged twice")


func test_buy_pen_insufficient_funds() -> void:
	var pen := _pen(5000)
	check(not Store.try_buy_pen(pen), "purchase refused")
	check(not SaveGame.owns(pen.id), "pen not owned")
	check_eq(SaveGame.get_coins(), 300, "coins untouched")


func test_gem_price_takes_nothing_when_short() -> void:
	var pen := _pen(100)
	pen.price_gems = 5
	check(not Store.try_buy_pen(pen), "refused without gems")
	check_eq(SaveGame.get_coins(), 300, "coins untouched")


func test_product_grants() -> void:
	var product: ProductDef = Store.get_product(&"starter_bundle")
	check(product != null, "starter bundle exists")
	if product == null:
		return
	Store.buy_product(product)
	check_eq(SaveGame.get_coins(), 300 + product.grants_coins, "coins granted")
	check_eq(SaveGame.get_gems(), product.grants_gems, "gems granted")
	for id in product.grants_item_ids:
		check(SaveGame.owns(id), "%s granted" % id)


func test_make_config_modes() -> void:
	var p1: PenDef = Catalog.default_pen()
	var p2: PenDef = Catalog.pens[-1] if not Catalog.pens.is_empty() else PenDef.new()
	var arena: ArenaDef = Catalog.default_arena()
	var human := MatchConfig.CONTROLLER_HUMAN
	var expected := {&"bot": MatchConfig.CONTROLLER_BOT, &"hotseat": human, &"sandbox": human}
	for mode: StringName in expected:
		var config: MatchConfig = App.make_config(mode, p1, p2, arena)
		check_eq(config.mode, mode, "mode")
		check_eq(config.controllers.size(), 2, "controllers")
		check_eq(config.controllers[0], human, "%s seat 1" % mode)
		check_eq(config.controllers[1], expected[mode], "%s seat 2" % mode)
		check_eq(config.pens.size(), 2, "pens")
		check_eq(config.skins.size(), 2, "skins")
		check_eq(config.arena, arena, "arena")
		check(config.bot_profile != null, "bot profile")


func test_mirror_match_gets_different_skins() -> void:
	var pen: PenDef = Catalog.default_pen()
	if pen.skins.size() < 2:
		return
	var config: MatchConfig = App.make_config(&"bot", pen, pen, Catalog.default_arena())
	check(config.skins[0] != config.skins[1], "mirror match skins differ")
