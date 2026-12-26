extends UiScreen
## Choose a pen. VS BOT: one pick. PASS & PLAY: player 1 picks, then player 2.

const ARENA_SELECT := "res://game/ui/screens/arena_select.tscn"
const SWIPE_DISTANCE := 90.0

var _index: int = 0
var _player: int = 0
## Skin being looked at (may be one the player does not own yet).
var _skin: SkinDef
var _card: PenCard
var _turn_sticker: Sticker
var _action_row: HBoxContainer
var _dots: Label
var _swipe_start: Vector2 = Vector2.INF


func _build() -> void:
	set_title("PICK A PEN")
	App.draft_pens.clear()
	_turn_sticker = Sticker.create("", Style.PINK, -2.0, 34)
	_turn_sticker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_turn_sticker.visible = App.draft_mode == App.MODE_HOTSEAT
	body.add_child(_turn_sticker)
	_card = PenCard.new()
	_card.skin_tapped.connect(_on_skin_tapped)
	body.add_child(_card)
	_dots = UiKit.label("", &"HeaderLabel", 34)
	_dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_dots)
	_action_row = HBoxContainer.new()
	_action_row.custom_minimum_size.y = 112
	body.add_child(_action_row)
	if Catalog.pens.is_empty():
		App.toast("NO PENS IN DATA/PENS")
		return
	_index = maxi(Catalog.pens.find(SaveGame.get_selected_pen()), 0)
	_begin_player(0)


func on_back() -> void:
	if _player == 1:
		App.draft_pens.clear()
		_begin_player(0)
	else:
		App.goto_menu()


## Swiping the card moves the carousel.
func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or touch.index != 0:
		return
	if touch.pressed:
		_swipe_start = touch.position if _card.get_global_rect().has_point(touch.position) else Vector2.INF
	elif _swipe_start != Vector2.INF:
		var moved := touch.position.x - _swipe_start.x
		_swipe_start = Vector2.INF
		if absf(moved) > SWIPE_DISTANCE:
			_step(-1 if moved > 0.0 else 1)


func _begin_player(player: int) -> void:
	_player = player
	_turn_sticker.text = "PLAYER %d PICKS" % (player + 1)
	_turn_sticker.fill = Style.player_color(player)
	UiKit.pop(_turn_sticker)
	_show(0)


func _pen() -> PenDef:
	return Catalog.pens[_index]


func _step(direction: int) -> void:
	Events.ui_sound.emit(&"tick")
	_index = posmod(_index + direction, Catalog.pens.size())
	_show(direction)


func _show(direction: int) -> void:
	_skin = SaveGame.get_skin_for(_pen())
	_refresh()
	if direction != 0:
		_card.slide_in(direction)


func _refresh() -> void:
	_card.show_pen(_pen(), _skin)
	_dots.text = "%d / %d" % [_index + 1, Catalog.pens.size()]
	UiKit.clear(_action_row)
	_action_row.add_child(_arrow(&"left", -1))
	_action_row.add_child(_make_main_button())
	_action_row.add_child(_arrow(&"right", 1))


func _arrow(glyph: StringName, direction: int) -> PunkButton:
	var button := PunkButton.create_icon(glyph, &"", _step.bind(direction))
	button.custom_minimum_size.x = 112
	button.pop_delay = -1.0
	return button


func _make_main_button() -> PunkButton:
	var pen := _pen()
	var button: PunkButton
	if not SaveGame.owns(pen.id):
		button = PriceButton.create_price(pen.price_coins, pen.price_gems, _buy_pen, 58)
	elif _skin and not SaveGame.owns(_skin.id):
		button = PriceButton.create_price(_skin.price_coins, _skin.price_gems, _buy_skin, 58)
	else:
		button = PunkButton.create("PICK!", &"EnergyButton", _confirm, 66)
		button.sound = &"confirm"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pop_delay = -1.0
	return button


func _on_skin_tapped(skin: SkinDef) -> void:
	_skin = skin
	if SaveGame.owns(skin.id):
		SaveGame.set_skin_for(_pen(), skin)
	_refresh()


func _buy_pen() -> void:
	_after_purchase(Store.try_buy_pen(_pen()), _pen().price_gems)


func _buy_skin() -> void:
	var bought: bool = Store.try_buy_skin(_skin)
	if bought:
		SaveGame.set_skin_for(_pen(), _skin)
	_after_purchase(bought, _skin.price_gems)


func _after_purchase(bought: bool, gems: int) -> void:
	if bought:
		Events.ui_sound.emit(&"confirm")
		App.toast("IT'S YOURS!")
		_refresh()
	else:
		UiKit.shake(_action_row)
		App.toast(UiKit.cannot_afford_text(gems))


func _confirm() -> void:
	# Replace, not append: a double tap during the screen change must not add a second pen.
	App.draft_pens.resize(_player)
	App.draft_pens.append(_pen())
	if _player == 0:
		SaveGame.selected_pen_id = _pen().id
	if App.draft_mode == App.MODE_HOTSEAT and _player == 0:
		_begin_player(1)
		return
	App.goto(ARENA_SELECT)
