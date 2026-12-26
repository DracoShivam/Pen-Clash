extends UiScreen
## Your collection: tap an owned pen or skin to equip it.

const SHOP := "res://game/ui/screens/shop.tscn"

var _pen: PenDef
var _card: PenCard
var _grid: GridContainer
var _cosmetics := CosmeticPicker.new()


func _build() -> void:
	set_title("LOCKER")
	_pen = SaveGame.get_selected_pen()
	_card = PenCard.new()
	_card.show_stats = false
	_card.skin_tapped.connect(_on_skin_tapped)
	body.add_child(_card)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override(&"h_separation", 8)
	_grid.add_theme_constant_override(&"v_separation", 18)
	body.add_child(_grid)
	body.add_child(_cosmetics)
	_cosmetics.loadout_changed.connect(_refresh)
	body.add_child(PunkButton.create("GET MORE IN THE SHOP", &"", App.goto.bind(SHOP), 42))
	_refresh()


func _refresh() -> void:
	_card.show_pen(_pen, SaveGame.get_skin_for(_pen))
	_cosmetics.show_pen(_pen)
	UiKit.clear(_grid)
	for pen: PenDef in Catalog.pens:
		var owned: bool = SaveGame.owns(pen.id)
		var look := &"EnergyButton" if pen == _pen else (&"" if owned else &"GhostButton")
		var tile := PunkButton.create("", look, _on_pen_tapped.bind(pen))
		tile.custom_minimum_size.y = 110
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pop_delay = -1.0
		var glyph := PenGlyph.new()
		glyph.custom_minimum_size = Vector2.ZERO  # always as big as its tile
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glyph.setup(pen, SaveGame.get_skin_for(pen), not owned)
		tile.add_child(glyph)
		_grid.add_child(tile)


func _on_pen_tapped(pen: PenDef) -> void:
	if not SaveGame.owns(pen.id):
		Events.ui_sound.emit(&"error")
		App.toast("LOCKED! BUY IT IN THE SHOP")
		return
	_pen = pen
	SaveGame.selected_pen_id = pen.id
	_refresh()
	_card.slide_in(1)


func _on_skin_tapped(skin: SkinDef) -> void:
	if not SaveGame.owns(skin.id):
		Events.ui_sound.emit(&"error")
		App.toast("LOCKED! BUY IT IN THE SHOP")
		return
	SaveGame.set_skin_for(_pen, skin)
	_refresh()
