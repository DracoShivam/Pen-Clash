extends UiScreen
## LAN BATTLE: host a game or join one on the same Wi-Fi, pick pens, press READY.
## Two faces: "connect" (no session yet) and "versus" (inside a lobby).

const LAST_ADDRESS_KEY := "last_lan_address"
const LOCALHOST := "127.0.0.1"
const FIELD_HEIGHT := 88.0

var _status: Sticker
var _connect_view: VBoxContainer
var _versus_view: VBoxContainer
var _address: LineEdit
var _games: VBoxContainer
var _cards: Array[LobbySeatCard] = []
var _address_label: Label
var _address_box: Control
var _pen_label: Label
var _arena_label: Label
var _arena_buttons: Array[PunkButton] = []
var _ready_button: PunkButton
var _pens: Array[PenDef] = []
var _pen_index: int = 0
var _discovery: LanDiscovery


func _init() -> void:
	title = "LAN BATTLE"
	show_wallet = false


func _build() -> void:
	_status = Sticker.create("SAME WI-FI, TWO PHONES, ONE TABLE", Style.PAPER, -1.0, 30)
	body.add_child(_status)
	_build_connect_view()
	_build_versus_view()
	_discovery = LanDiscovery.new()
	add_child(_discovery)
	_discovery.games_changed.connect(_refresh_games)
	Net.lobby_changed.connect(_refresh)
	Net.connected.connect(_on_connected)
	Net.connection_failed.connect(_on_session_ended)
	Net.disconnected.connect(_on_session_ended)
	_load_pens()
	_send_loadout()
	_refresh()


func on_back() -> void:
	if Net.is_active():
		Net.leave()
	else:
		App.goto_menu()


# --- Building --------------------------------------------------------------------------

func _build_connect_view() -> void:
	_connect_view = _make_view()
	var host_card := UiKit.card(Style.PURPLE_DEEP, 26)
	var host_column := VBoxContainer.new()
	host_column.add_theme_constant_override(&"separation", 14)
	host_card.add_child(host_column)
	host_column.add_child(UiKit.label("START A TABLE", &"HeaderLabel", 44))
	host_column.add_child(UiKit.paragraph("Your phone runs the match. A friend on the same Wi-Fi joins you.", 26))
	host_column.add_child(_wide_button("HOST GAME", &"EnergyButton", _on_host_pressed, 66))
	_connect_view.add_child(host_card)

	var join_card := UiKit.card(Style.PURPLE_DEEP, 26)
	join_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var join_column := VBoxContainer.new()
	join_column.add_theme_constant_override(&"separation", 14)
	join_card.add_child(join_column)
	join_column.add_child(UiKit.label("CRASH A TABLE", &"HeaderLabel", 44))
	_games = VBoxContainer.new()
	_games.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games.add_theme_constant_override(&"separation", 12)
	join_column.add_child(_games)
	join_column.add_child(UiKit.paragraph("Or type the address shown on your friend's phone:", 26))
	_address = LineEdit.new()
	_address.text = str(SaveGame.get_setting(LAST_ADDRESS_KEY, ""))
	_address.placeholder_text = "192.168.1.20"
	_address.max_length = 64
	_address.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	_address.custom_minimum_size.y = FIELD_HEIGHT
	_address.text_submitted.connect(func(_text: String) -> void: _on_join_pressed())
	join_column.add_child(_address)
	join_column.add_child(_wide_button("JOIN", &"", _on_join_pressed, 60))
	_connect_view.add_child(join_card)


func _build_versus_view() -> void:
	_versus_view = _make_view()
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 26)
	for i in LobbyState.SEAT_COUNT:
		var card := LobbySeatCard.new(i)
		_cards.append(card)
		row.add_child(card)
	# A MarginContainer stacks its children, so the VS sticker sits on top of both cards.
	var stack := MarginContainer.new()
	stack.add_child(row)
	var versus := Sticker.create("VS", Style.YELLOW, -8.0, 72)
	versus.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	versus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stack.add_child(versus)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_versus_view.add_child(stack)

	_address_box = UiKit.card(Style.PAPER, 16)
	_address_label = UiKit.label("", &"HeaderLabel", 54)
	_address_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_address_box.add_child(_address_label)
	_versus_view.add_child(_address_box)

	_pen_label = UiKit.label("", &"HeaderLabel", 44)
	_versus_view.add_child(_make_picker(_pen_label, _step_pen, [] as Array[PunkButton]))
	_arena_label = UiKit.label("", &"HeaderLabel", 38)
	_versus_view.add_child(_make_picker(_arena_label, _step_arena, _arena_buttons))
	_ready_button = _wide_button("READY!", &"EnergyButton", _on_ready_pressed, 78)
	_ready_button.sound = &"confirm"
	_ready_button.custom_minimum_size.y = 132
	_versus_view.add_child(_ready_button)


func _make_view() -> VBoxContainer:
	var view := VBoxContainer.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_theme_constant_override(&"separation", 22)
	body.add_child(view)
	return view


func _wide_button(caption: String, variation: StringName, action: Callable, font_size: int) -> PunkButton:
	var button := PunkButton.create(caption, variation, action, font_size)
	button.custom_minimum_size.y = 104
	button.pop_delay = -1.0
	return button


## [<]  LABEL  [>]
func _make_picker(label: Label, step: Callable, store_buttons: Array[PunkButton]) -> Control:
	var card := UiKit.card(Style.PURPLE_DEEP, 14)
	var row := HBoxContainer.new()
	card.add_child(row)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for direction: int in [-1, 1]:
		var button := PunkButton.create_icon(&"left" if direction < 0 else &"right", &"Button", step.bind(direction))
		button.pop_delay = -1.0
		store_buttons.append(button)
		row.add_child(button)
	row.add_child(label)
	row.move_child(label, 1)
	return card


# --- Actions -----------------------------------------------------------------------------

func _on_host_pressed() -> void:
	if Net.host() != OK:
		_say(Net.last_error, Style.RED)


func _on_join_pressed() -> void:
	_join(_address.text, Net.DEFAULT_PORT)


func _join(address: String, port: int) -> void:
	if address.strip_edges() == "":
		UiKit.shake(_address)
		_say("TYPE AN ADDRESS FIRST", Style.ORANGE)
		return
	SaveGame.set_setting(LAST_ADDRESS_KEY, address.strip_edges())
	if Net.join(address, port) == OK:
		_say("KNOCKING ON %s..." % address, Style.PAPER)
	else:
		_say(Net.last_error, Style.RED)
	_refresh()


func _on_ready_pressed() -> void:
	Net.set_choice({"ready": not Net.lobby.seats[Net.local_seat].is_ready})


func _step_pen(direction: int) -> void:
	_pen_index = posmod(_pen_index + direction, _pens.size())
	SaveGame.selected_pen_id = _pens[_pen_index].id
	_send_loadout()
	_refresh()


func _step_arena(direction: int) -> void:
	if Catalog.arenas.is_empty():
		return
	var current := Catalog.arenas.find(Catalog.get_arena(StringName(Net.lobby.arena_id)))
	var next: ArenaDef = Catalog.arenas[posmod(current + direction, Catalog.arenas.size())]
	Net.set_choice({"arena": String(next.id)})


func _load_pens() -> void:
	_pens = Catalog.pens.filter(func(pen: PenDef) -> bool: return SaveGame.owns(pen.id))
	if _pens.is_empty():
		_pens = [Catalog.default_pen()]
	_pen_index = maxi(_pens.find(SaveGame.get_selected_pen()), 0)


func _send_loadout() -> void:
	var pen := _pens[_pen_index]
	var skin: SkinDef = SaveGame.get_skin_for(pen)
	Net.set_choice({
		"name": str(SaveGame.get_setting("player_name", "")), "pen": String(pen.id),
		"skin": String(skin.id) if skin else "", "loadout": SaveGame.get_loadout(pen).to_dict(),
	})


# --- Showing -------------------------------------------------------------------------------

func _refresh() -> void:
	var in_lobby: bool = Net.stage == Net.Stage.LOBBY and Net.local_seat >= 0
	_connect_view.visible = not in_lobby
	_versus_view.visible = in_lobby
	if not in_lobby:
		if not Net.is_active():
			_discovery.listen()
			_refresh_games()
		return
	var lobby: LobbyState = Net.lobby
	for i in LobbyState.SEAT_COUNT:
		_cards[i].show_seat(lobby.seats[i], i == Net.local_seat)
	var opponent := lobby.seats[1 - Net.local_seat]
	var is_hosting: bool = Net.is_host()
	_address_box.visible = is_hosting and not opponent.is_taken
	_address_label.text = "\n".join(lan_addresses())
	if is_hosting and not opponent.is_taken:
		_discovery.announce(lobby.seats[0].player_name, Net.port)
	else:
		_discovery.stop()
	var pen: PenDef = Catalog.get_pen(StringName(lobby.seats[Net.local_seat].pen_id))
	_pen_label.text = (pen if pen else _pens[_pen_index]).display_name.to_upper()
	var arena: ArenaDef = Catalog.get_arena(StringName(lobby.arena_id))
	_arena_label.text = (arena if arena else Catalog.default_arena()).display_name.to_upper()
	for button in _arena_buttons:
		button.visible = Net.local_seat == 0
	var am_ready := lobby.seats[Net.local_seat].is_ready
	_ready_button.text = "HOLD ON!" if am_ready else "READY!"
	_ready_button.disabled = not opponent.is_taken
	if not opponent.is_taken:
		_say("TELL A FRIEND TO JOIN THIS ADDRESS", Style.PAPER)
	elif am_ready:
		_say("WAITING FOR %s..." % opponent.player_name, Style.PAPER)
	elif opponent.is_ready:
		_say("%s IS READY. ARE YOU?" % opponent.player_name, Style.ORANGE)
	else:
		_say("PICK YOUR PEN AND HIT READY", Style.PAPER)


func _refresh_games() -> void:
	UiKit.clear(_games)
	if _discovery.games.is_empty():
		var slot := StripedSlot.create("NO TABLES YET", true)
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_games.add_child(slot)
	for address: String in _discovery.games:
		var game: Dictionary = _discovery.games[address]
		var button := _wide_button("%s'S TABLE" % game["name"], &"", _join.bind(address, game["port"]), 40)
		button.custom_minimum_size.y = 84
		_games.add_child(button)


func _on_connected() -> void:
	Events.ui_sound.emit(&"confirm")


func _on_session_ended() -> void:
	_refresh()
	if Net.last_error != "":
		Events.ui_sound.emit(&"error")
		_say(Net.last_error, Style.RED)
	else:
		_say("SAME WI-FI, TWO PHONES, ONE TABLE", Style.PAPER)


func _say(message: String, fill: Color) -> void:
	_status.text = message
	_status.fill = fill


## This device's addresses on local networks, best guess first.
static func lan_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for address in IP.get_local_addresses():
		var is_private := address.begins_with("192.168.") or address.begins_with("10.") \
				or (address.begins_with("172.") and address.get_slice(".", 1).to_int() in range(16, 32))
		if is_private and out.size() < 2:
			out.append(address)
	return out if not out.is_empty() else PackedStringArray([LOCALHOST])
