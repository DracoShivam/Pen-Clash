extends UiScreen
## Shop with four tabs: pens, skins, coin packs and extras (cosmetics). Everything goes through Store.

const TABS: Array[String] = ["PENS", "SKINS", "COINS", "EXTRAS"]
const COINS_TAB := 2

var _tab: int = 0
var _tab_row: HBoxContainer
var _column: VBoxContainer
var _test_note: Sticker


func _build() -> void:
	set_title("SHOP")
	_tab_row = HBoxContainer.new()
	body.add_child(_tab_row)
	_test_note = Sticker.create("TEST SHOP - NO REAL MONEY IS CHARGED", Style.PAPER, -1.0, 26)
	_test_note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(_test_note)
	_column = add_scroll_column()
	Store.product_finished.connect(_on_product_finished)
	Store.restore_finished.connect(_on_restore_finished)
	_open_tab(clampi(int(Config.get_arg("tab", "0")), 0, TABS.size() - 1))


func _open_tab(tab: int) -> void:
	_tab = tab if tab != COINS_TAB or Store.can_sell_products() else 0
	UiKit.clear(_tab_row)
	for i in TABS.size():
		if i == COINS_TAB and not Store.can_sell_products():
			continue
		var button := PunkButton.create(TABS[i], &"EnergyButton" if i == _tab else &"GhostButton", _open_tab.bind(i), 42)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pop_delay = -1.0
		_tab_row.add_child(button)
	_refresh()


func _refresh() -> void:
	_test_note.visible = _tab == COINS_TAB and Store.is_test_store()
	UiKit.clear(_column)
	match _tab:
		0:
			_list_pens()
		1:
			_list_skins()
		COINS_TAB:
			_list_products()
		3:
			_list_cosmetics()


func _list_pens() -> void:
	for pen: PenDef in Catalog.pens:
		var glyph := PenGlyph.new()
		glyph.setup(pen, SaveGame.get_skin_for(pen))
		var item := ShopItem.create(glyph, pen.display_name, pen.description, pen.archetype, Style.PAPER)
		_column.add_child(item)
		_set_price(item, pen.id, pen.price_coins, pen.price_gems, func() -> bool: return Store.try_buy_pen(pen))


func _list_skins() -> void:
	for pen: PenDef in Catalog.pens:
		for skin in pen.skins:
			if skin == null or skin.unlocked_by_default:
				continue
			var glyph := PenGlyph.new()
			glyph.setup(pen, skin)
			var item := ShopItem.create(glyph, skin.display_name, "", "FOR " + pen.display_name, Style.PAPER)
			_column.add_child(item)
			_set_price(item, skin.id, skin.price_coins, skin.price_gems, func() -> bool: return Store.try_buy_skin(skin))


func _list_cosmetics() -> void:
	for cosmetic: CosmeticDef in Catalog.cosmetics:
		if cosmetic.unlocked_by_default:
			continue
		var item := ShopItem.create(CosmeticIcon.create(cosmetic), cosmetic.display_name, "", CosmeticDef.SLOT_KEYS[cosmetic.slot].replace("_", " ").to_upper(), Style.PAPER)
		_column.add_child(item)
		_set_price(item, cosmetic.id, cosmetic.price_coins, cosmetic.price_gems, func() -> bool: return Store.try_buy_cosmetic(cosmetic))


func _list_products() -> void:
	for product: ProductDef in Store.products:
		var item := ShopItem.create(ProductIcon.create(product), product.title, product.description, product.badge, Style.PAPER)
		_column.add_child(item)
		if product.is_one_time() and product.grants_item_ids.all(func(id: StringName) -> bool: return SaveGame.owns(id)):
			item.set_owned()
		else:
			item.set_buy_button(PunkButton.create(Store.price_of(product), &"BuyButton", Store.buy_product.bind(product), 40))
	_column.add_child(PunkButton.create("RESTORE PURCHASES", &"GhostButton", Store.restore_purchases, 32))


func _set_price(item: ShopItem, id: StringName, coins: int, gems: int, buy: Callable) -> void:
	if SaveGame.owns(id):
		item.set_owned()
		return
	var button := PriceButton.create_price(coins, gems, func() -> void:
		if buy.call():
			Events.ui_sound.emit(&"confirm")
			App.toast("IT'S YOURS!")
			item.set_owned()
		else:
			UiKit.shake(item)
			App.toast(UiKit.cannot_afford_text(gems)))
	item.set_buy_button(button)


func _on_restore_finished(count: int) -> void:
	App.toast("PURCHASES RESTORED!" if count > 0 else "NOTHING TO RESTORE")
	_refresh()


func _on_product_finished(product: ProductDef, success: bool, message: String) -> void:
	App.toast("GOT %s!" % product.title if success else message.to_upper())
	if success:
		Events.ui_sound.emit(&"confirm")
	_refresh()
