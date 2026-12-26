extends UiScreen
## Choose the battlefield, the game mode (and the bot difficulty in VS BOT), then fight.

const PEN_SELECT := "res://game/ui/screens/pen_select.tscn"

var _index: int = 0
var _bot: BotProfile
var _mode: GameModeDef
var _mode_row: HBoxContainer
var _card: PanelContainer
var _name: Label
var _description: Label
var _map: MiniMap
var _dots: Label
var _bot_row: HBoxContainer
var _action_row: HBoxContainer


func _build() -> void:
	set_title("PICK A TABLE")
	_bot = Catalog.default_bot()
	body.add_child(_make_card())
	_dots = UiKit.label("", &"HeaderLabel", 34)
	_dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_dots)
	_mode = Catalog.default_mode()
	_mode_row = HBoxContainer.new()
	if Catalog.modes.size() > 1:
		body.add_child(_mode_row)
		_refresh_modes()
	_bot_row = HBoxContainer.new()
	if App.draft_mode == App.MODE_BOT:
		var heading := Sticker.create("BOT LEVEL", Style.PAPER, -2.0, 30)
		heading.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		body.add_child(heading)
		body.add_child(_bot_row)
		_refresh_bots()
	_action_row = HBoxContainer.new()
	_action_row.custom_minimum_size.y = 124
	body.add_child(_action_row)
	_show()


func on_back() -> void:
	App.goto(PEN_SELECT)


func _make_card() -> Control:
	_card = UiKit.card(Style.PURPLE_DEEP)
	_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	_card.add_child(column)
	_name = UiKit.label("", &"TitleLabel", 64, Style.PAPER)
	column.add_child(_name)
	_map = MiniMap.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_map)
	_description = UiKit.paragraph("", 26)
	_description.custom_minimum_size.y = 80
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_description)
	return _card


func _arena() -> ArenaDef:
	return Catalog.arenas[_index] if not Catalog.arenas.is_empty() else Catalog.default_arena()


func _step(direction: int) -> void:
	Events.ui_sound.emit(&"tick")
	_index = posmod(_index + direction, maxi(Catalog.arenas.size(), 1))
	_show()
	UiKit.pop(_map)


func _show() -> void:
	var arena := _arena()
	_name.text = arena.display_name.to_upper()
	_description.text = arena.description
	_map.show_arena(arena)
	_dots.text = "%d / %d" % [_index + 1, maxi(Catalog.arenas.size(), 1)]
	UiKit.clear(_action_row)
	_action_row.add_child(_arrow(&"left", -1))
	_action_row.add_child(_make_main_button(arena))
	_action_row.add_child(_arrow(&"right", 1))


func _arrow(glyph: StringName, direction: int) -> PunkButton:
	var button := PunkButton.create_icon(glyph, &"", _step.bind(direction))
	button.custom_minimum_size.x = 112
	button.pop_delay = -1.0
	return button


func _make_main_button(arena: ArenaDef) -> PunkButton:
	var button: PunkButton
	# Unsaved test arenas may have no id yet; those are always playable.
	if arena.id == &"" or SaveGame.owns(arena.id):
		button = PunkButton.create("FIGHT!", &"EnergyButton", _fight, 78)
		button.sound = &"confirm"
	else:
		button = PriceButton.create_price(arena.price_coins, 0, _buy, 58)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pop_delay = -1.0
	return button


func _refresh_bots() -> void:
	UiKit.clear(_bot_row)
	var easiest_first := Catalog.bots.duplicate()
	easiest_first.sort_custom(func(a: BotProfile, b: BotProfile) -> bool: return a.aim_error_deg > b.aim_error_deg)
	for bot: BotProfile in easiest_first:
		var button := PunkButton.create(bot.display_name.to_upper(), &"EnergyButton" if bot == _bot else &"GhostButton", _pick_bot.bind(bot), 36)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pop_delay = -1.0
		_bot_row.add_child(button)


func _pick_bot(bot: BotProfile) -> void:
	_bot = bot
	_refresh_bots()


func _refresh_modes() -> void:
	UiKit.clear(_mode_row)
	for mode in Catalog.modes:
		var button := PunkButton.create(mode.display_name.to_upper(), &"EnergyButton" if mode == _mode else &"GhostButton", _pick_mode.bind(mode), 36)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pop_delay = -1.0
		_mode_row.add_child(button)


func _pick_mode(mode: GameModeDef) -> void:
	_mode = mode
	_refresh_modes()


func _buy() -> void:
	if Store.try_buy_arena(_arena()):
		Events.ui_sound.emit(&"confirm")
		_show()
	else:
		UiKit.shake(_action_row)
		App.toast("NOT ENOUGH COINS!")


func _fight() -> void:
	var p1: PenDef = App.draft_pens[0] if not App.draft_pens.is_empty() else SaveGame.get_selected_pen()
	var p2: PenDef = App.draft_pens[1] if App.draft_pens.size() > 1 else _bot_pen(p1)
	App.start_match(App.make_config(App.draft_mode, p1, p2, _arena(), _bot, _mode))


## Bots bring a random pen, different from the player's when possible.
func _bot_pen(player_pen: PenDef) -> PenDef:
	var options: Array[PenDef] = Catalog.pens.filter(func(pen: PenDef) -> bool: return pen != player_pen)
	return options.pick_random() if not options.is_empty() else player_pen
