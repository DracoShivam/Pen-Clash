class_name CosmeticPicker
extends VBoxContainer
## Locker section: one tab per cosmetic slot, and under it every item for that slot.
## Tap an owned item to equip it on the current pen, a locked one to buy it.

## The pen's cosmetics changed. Call show_pen() again to refresh the tiles.
signal loadout_changed

## Short tab captions, in the order of CosmeticDef.Slot.
const SLOT_CAPTIONS: Array[String] = ["TRAIL", "HIT", "IDLE", "K.O.", "WIN"]
const TAB_HEIGHT := 60.0
const TAB_FONT_SIZE := 30
const TILE_SIZE := Vector2(156, 164)
const LEAN_INSET := 18
const NAME_FONT_SIZE := 20
const STATE_FONT_SIZE := 24
const PRICE_FONT_SIZE := 36

var _pen: PenDef
var _slot: CosmeticDef.Slot = CosmeticDef.Slot.TRAIL
var _tabs := HBoxContainer.new()
var _tiles := HBoxContainer.new()


func _init() -> void:
	add_theme_constant_override(&"separation", 10)
	add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size.y = TILE_SIZE.y + Style.UI_SHADOW.y
	add_child(scroll)
	_tiles.add_theme_constant_override(&"separation", 12)
	# The tiles lean out of their boxes; keep the scroll area from cutting the corners off.
	var inset := MarginContainer.new()
	inset.add_theme_constant_override(&"margin_left", LEAN_INSET)
	inset.add_theme_constant_override(&"margin_right", LEAN_INSET)
	scroll.add_child(inset)
	inset.add_child(_tiles)


## Shows what this pen wears.
func show_pen(pen: PenDef) -> void:
	_pen = pen
	_rebuild()


func _rebuild() -> void:
	UiKit.clear(_tabs)
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		var tab := PunkButton.create(SLOT_CAPTIONS[slot], &"EnergyButton" if slot == _slot else &"GhostButton", _open_slot.bind(slot), TAB_FONT_SIZE)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = TAB_HEIGHT
		tab.pop_delay = -1.0
		_tabs.add_child(tab)
	UiKit.clear(_tiles)
	var worn := _worn_cosmetic()
	for cosmetic: CosmeticDef in Catalog.cosmetics_in_slot(_slot):
		_tiles.add_child(_make_tile(cosmetic, cosmetic == worn))


## What shows in the open slot right now; the slot's free item stands for the standard look.
func _worn_cosmetic() -> CosmeticDef:
	var worn: CosmeticDef = SaveGame.get_loadout(_pen).get_cosmetic(_slot)
	if worn != null:
		return worn
	for cosmetic: CosmeticDef in Catalog.cosmetics_in_slot(_slot):
		if cosmetic.unlocked_by_default:
			return cosmetic
	return null


func _make_tile(cosmetic: CosmeticDef, is_worn: bool) -> PunkButton:
	var usable := is_worn or SaveGame.owns(cosmetic.id)
	var tile := PunkButton.create("", &"EnergyButton" if is_worn else (&"" if usable else &"GhostButton"))
	tile.pressed.connect(_on_tile_pressed.bind(cosmetic, tile))
	tile.custom_minimum_size = TILE_SIZE
	tile.pop_delay = -1.0
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, Style.UI_OUTLINE * 2)
	column.add_theme_constant_override(&"separation", 0)
	tile.add_child(column)
	var icon := CosmeticIcon.create(cosmetic, SaveGame.get_skin_for(_pen))
	icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(icon)
	var ink := Style.INK if is_worn else Style.PAPER
	var caption := UiKit.paragraph(cosmetic.display_name.to_upper(), NAME_FONT_SIZE, ink)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	if usable:
		var state := UiKit.label("EQUIPPED" if is_worn else "EQUIP", &"StickerLabel", STATE_FONT_SIZE, ink)
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(state)
	else:
		var price := PriceButton.create_price(cosmetic.price_coins, cosmetic.price_gems, Callable(), PRICE_FONT_SIZE)
		# The whole tile is the buy button; this only shows the price.
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price.pop_delay = -1.0
		column.add_child(price)
	return tile


func _open_slot(slot: CosmeticDef.Slot) -> void:
	_slot = slot
	_rebuild()


func _on_tile_pressed(cosmetic: CosmeticDef, tile: Control) -> void:
	if not SaveGame.owns(cosmetic.id) and cosmetic != _bundled_cosmetic():
		if not Store.try_buy_cosmetic(cosmetic):
			UiKit.shake(tile)
			App.toast(UiKit.cannot_afford_text(cosmetic.price_gems))
			return
		Events.ui_sound.emit(&"confirm")
		App.toast("IT'S YOURS!")
	# The skin's own extra needs no entry of its own: clearing the slot shows it again.
	SaveGame.set_equipped_cosmetic(_pen.id, _slot, null if cosmetic == _bundled_cosmetic() else cosmetic)
	loadout_changed.emit()


## The item the pen's skin brings along for the open slot, or null.
func _bundled_cosmetic() -> CosmeticDef:
	return Loadout.from_skin(SaveGame.get_skin_for(_pen)).get_cosmetic(_slot)
