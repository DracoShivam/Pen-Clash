class_name MatchHud
extends CanvasLayer
## Everything 2D during a match. Listens to Events for what happened and to the match
## controller for numbers; sends the player's button presses out as signals.

signal move_pressed
signal confirm_pressed
signal cancel_pressed
signal resume_pressed
signal pause_pressed
signal quit_pressed
signal rematch_pressed
signal phone_passed

@export_group("Banner hold times (seconds)")
@export_range(0.1, 4.0, 0.05) var turn_banner_time: float = 0.65
@export_range(0.1, 4.0, 0.05) var round_banner_time: float = 0.75
@export_range(0.1, 4.0, 0.05) var result_banner_time: float = 1.3
@export_group("Layout")
## Gap to the screen edges (on top of the phone's safe area).
@export_range(0.0, 80.0, 1.0) var edge_margin: float = 22.0
@export_range(200.0, 600.0, 1.0) var pull_area_height: float = 290.0
## Height of the calm plate behind the controls.
@export_range(100.0, 600.0, 1.0) var deck_height: float = 422.0
## Height of the banner band's centre, 0 = top, 1 = bottom.
@export_range(0.0, 1.0, 0.01) var banner_height01: float = 0.225
@export var pen_strip_size: Vector2 = Vector2(620, 88)
@export_group("Flick names")
## Squareness of flick to pen (0..1) below which the flick is a SPEAR.
@export_range(0.0, 1.0, 0.01) var spear_below: float = 0.35
## Twist (0..1) from which a SWEEP becomes a SWIRL, then a HELICOPTER.
@export_range(0.0, 1.0, 0.01) var swirl_from: float = 0.2
@export_range(0.0, 1.0, 0.01) var helicopter_from: float = 0.6
@export_group("Danger")
@export_range(0.0, 20.0, 0.5) var rage_wobble_speed: float = 9.0

const CARD_SIZE := Vector2(236, 118)
## Smallest comfortable touch target for a thumb.
const PAUSE_BUTTON_SIZE := Vector2(92, 88)
const STRIP_GAP := 6.0
const FLICK_SWEEP := "SWEEP"
const FLICK_SWIRL := "SWIRL"
const FLICK_SPEAR := "SPEAR"
const FLICK_HELICOPTER := "HELICOPTER"

var _match: MatchController
var _hotseat: bool = false
## Local seat in bot / online play, -1 when nobody local plays.
var _local_seat: int = -1
var _human_turn: bool = false
var _pause_open: bool = false
var _time: float = 0.0

var _safe := Control.new()
var _cards: Array[PlayerCard] = [PlayerCard.new(), PlayerCard.new()]
var _badge := TurnBadge.new()
var _rage := HudKit.label("", 30, Style.YELLOW)
var _rage_box := PanelContainer.new()
var _banner := MatchBanner.new()
var _deck := ControlDeck.new()
var _pull := PullHandle.new()
var _strip := PenStrip.new()
var _flick_box := PanelContainer.new()
var _flick_word := HudKit.label("", 34, Style.INK, false)
var _move_button: Button
var _pause_button: Button
var _move_bar := HBoxContainer.new()
var _confirm_button: Button
var _hint := HudKit.label("DRAG YOUR PEN", 40, Style.PAPER)
var _overlay := OverlayPanel.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Events.round_started.connect(_on_round_started)
	Events.turn_started.connect(_on_turn_started)
	Events.round_ended.connect(_on_round_ended)
	Events.score_changed.connect(func(_scores: PackedInt32Array) -> void: _show_scores())
	Events.sudden_death_started.connect(_on_sudden_death)
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()


## local_seat: which seat this device plays, or -1. hotseat: both seats share this phone.
func setup(match_controller: MatchController, local_seat: int, hotseat: bool) -> void:
	_match = match_controller
	_local_seat = local_seat
	_hotseat = hotseat
	for i in _cards.size():
		var pen := _match.get_pen(i)
		var pen_name := pen.def.display_name if pen and pen.def else ""
		_cards[i].setup(_player_name(i), pen_name, Style.player_color(i))
	_show_scores()


## Is this screen point on the pull handle?
func is_on_pull_handle(point: Vector2) -> bool:
	return _pull.is_grabbed_at(point)


## Shows the controls for the current input mode.
func show_mode(mode: TurnInput.Mode) -> void:
	_human_turn = mode != TurnInput.Mode.OFF
	_deck.visible = _human_turn
	_pull.visible = mode == TurnInput.Mode.AIM
	_strip.visible = mode == TurnInput.Mode.AIM
	_flick_box.visible = mode == TurnInput.Mode.AIM
	_move_button.visible = mode == TurnInput.Mode.AIM
	_move_bar.visible = mode == TurnInput.Mode.REPOSITION
	_hint.visible = mode == TurnInput.Mode.REPOSITION
	if mode == TurnInput.Mode.AIM:
		var allowed := _match.can_reposition(_match.current_player)
		_move_button.disabled = not allowed
		_move_button.text = "MOVE" if allowed else "ATTACK\nFIRST"
		_move_button.add_theme_font_size_override(&"font_size", 38 if allowed else 26)
	elif mode == TurnInput.Mode.REPOSITION:
		_pop(_confirm_button)


func show_pull(power01: float, held: bool) -> void:
	_pull.power01 = power01
	_pull.held = held


## Is this screen point on the pen strip?
func is_on_pen_strip(point: Vector2) -> bool:
	return _strip.is_touched_at(point)


## Flick point for a screen position on the pen strip.
func strip_point_at(point: Vector2) -> float:
	return _strip.point_at(point)


## Updates the pen strip and the one-word name of this flick.
## tip_side: how far the pen's tip points to the right on screen, -1..1.
func show_flick_point(flick_point: float, tip_side: float, held: bool, player_index: int) -> void:
	_strip.show_point(flick_point, tip_side, held, Style.player_color(player_index))
	var twist := absf(flick_point * tip_side)
	var word := FLICK_SWEEP
	if absf(tip_side) < spear_below:
		word = FLICK_SPEAR
	elif twist >= helicopter_from:
		word = FLICK_HELICOPTER
	elif twist >= swirl_from:
		word = FLICK_SWIRL
	if _flick_word.text != word:
		_flick_word.text = word
		Style.pop_in(_flick_box)


## Paints the DROP button by whether the ghost may land here.
func show_drop_allowed(allowed: bool) -> void:
	if _confirm_button.disabled == allowed:
		_confirm_button.disabled = not allowed


func show_pause() -> void:
	_pause_open = true
	_overlay.open()
	_overlay.add_title("PAUSED", Style.PURPLE, 84)
	_overlay.add_button("RESUME", Style.YELLOW, close_pause)
	_overlay.add_button("QUIT", Style.PAPER, quit_pressed.emit)


## Closes the pause menu and lets the match continue.
func close_pause() -> void:
	_pause_open = false
	_overlay.close()
	resume_pressed.emit()


func is_pause_open() -> bool:
	return _pause_open


## Is any full-screen panel (pause, pass the phone, result) up?
func is_overlay_open() -> bool:
	return _overlay.visible


## Hotseat cover so the next player can take the phone without the clock running.
func show_pass_phone(player_index: int) -> void:
	_overlay.open()
	_overlay.add_line("PASS THE PHONE TO", Style.PAPER, 44)
	_overlay.add_title(_player_name(player_index).to_upper(), Style.player_color(player_index), 84)
	_overlay.add_button("TAP TO GO", Style.YELLOW, func() -> void:
		_overlay.close()
		phone_passed.emit())


## Final screen. coins < 0 hides the coin line.
func show_match_result(winner_index: int, scores: PackedInt32Array, coins: int) -> void:
	_pause_open = false
	_overlay.open_burst(Style.player_color(winner_index) if winner_index >= 0 else Style.PURPLE)
	_overlay.add_hero(_match_title(winner_index), Style.PAPER)
	if coins >= 0:
		_overlay.add_corner_sticker("+%d COINS" % coins, Style.YELLOW, 40)
	_add_winner_pen(winner_index)
	_overlay.add_line("%d - %d" % [scores[0], scores[1]], Style.PAPER, 96)
	_overlay.add_button("REMATCH", Style.YELLOW, rematch_pressed.emit)
	_overlay.add_button("MENU", Style.PURPLE_DEEP, quit_pressed.emit)


func _add_winner_pen(winner_index: int) -> void:
	if winner_index < 0 or _match == null or Config.is_headless():
		return
	var pen := _match.get_pen(winner_index)
	if pen == null or pen.def == null:
		return
	var skins := _match.config.skins if _match.config else []
	_overlay.add_pen(pen.def, skins[winner_index] if winner_index < skins.size() else null)


func _process(delta: float) -> void:
	_time += delta
	if _match == null or _match.rules == null:
		return
	var on_clock := _match.phase == MatchController.Phase.AIMING and _match.rules.turn_time > 0.0
	_badge.set_time(maxf(_match.turn_time_left, 0.0) if on_clock else -1.0)
	_badge.set_status(_match.game_mode.status_text())
	var rage := _match.rage_multiplier()
	_rage_box.visible = rage > 1.0
	if _rage_box.visible:
		_rage.text = "SUDDEN DEATH x%.1f" % rage
		_rage_box.pivot_offset = _rage_box.size * 0.5
		_rage_box.rotation = sin(_time * rage_wobble_speed) * deg_to_rad(Style.TILT_DEG)


func _build() -> void:
	var theme := HudKit.shared_theme()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.theme = theme
	_overlay.theme = theme
	_deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_deck)
	add_child(_safe)
	_build_top_bar()
	_build_bottom()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.anchor_bottom = banner_height01 * 2.0
	add_child(_banner)
	add_child(_overlay)
	show_controls_off()


func _build_top_bar() -> void:
	for i in _cards.size():
		var card := _cards[i]
		card.custom_minimum_size = CARD_SIZE
		card.set_anchors_preset(Control.PRESET_TOP_LEFT if i == 0 else Control.PRESET_TOP_RIGHT)
		card.offset_left = 0.0 if i == 0 else -CARD_SIZE.x
		card.offset_right = CARD_SIZE.x if i == 0 else 0.0
		_safe.add_child(card)
	_badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_safe.add_child(_badge)
	var box := Style.box(Style.RED)
	box.set_content_margin_all(12)
	_rage_box.add_theme_stylebox_override(&"panel", box)
	_rage_box.add_child(_rage)
	_rage_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rage_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_rage_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_rage_box.offset_top = CARD_SIZE.y + 34.0
	_rage_box.visible = false
	_safe.add_child(_rage_box)
	_pause_button = HudKit.button("II", Style.PAPER, 36, PAUSE_BUTTON_SIZE)
	_pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_pause_button.offset_left = -PAUSE_BUTTON_SIZE.x
	_pause_button.offset_top = CARD_SIZE.y + 26.0
	_pause_button.pressed.connect(pause_pressed.emit)
	_safe.add_child(_pause_button)


func _build_bottom() -> void:
	_pull.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_pull.offset_top = -pull_area_height
	_safe.add_child(_pull)
	_strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_strip.offset_left = -pen_strip_size.x * 0.5
	_strip.offset_right = pen_strip_size.x * 0.5
	_strip.offset_bottom = -pull_area_height - STRIP_GAP
	_strip.offset_top = _strip.offset_bottom - pen_strip_size.y
	_safe.add_child(_strip)
	var chip := Style.box(Style.PAPER)
	chip.set_content_margin_all(14)
	_flick_box.add_theme_stylebox_override(&"panel", chip)
	_flick_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flick_box.add_child(_flick_word)
	_flick_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_flick_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_flick_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_flick_box.offset_bottom = -34.0
	_safe.add_child(_flick_box)
	_move_button = HudKit.button("MOVE", Style.PAPER, 38, Vector2(168, 104))
	_move_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_move_button.offset_top = -124.0
	_move_button.offset_bottom = -20.0
	_move_button.pressed.connect(move_pressed.emit)
	_safe.add_child(_move_button)
	_move_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_move_bar.offset_top = -140.0
	_move_bar.offset_bottom = -24.0
	_move_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_move_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_move_bar.add_theme_constant_override(&"separation", 40)
	var cancel := HudKit.button("CANCEL", Style.RED, 40, Vector2(260, 116))
	cancel.pressed.connect(cancel_pressed.emit)
	_confirm_button = HudKit.button("DROP!", Style.GREEN, 48, Vector2(300, 116))
	_confirm_button.pressed.connect(confirm_pressed.emit)
	_move_bar.add_child(cancel)
	_move_bar.add_child(_confirm_button)
	_safe.add_child(_move_bar)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -230.0
	_hint.offset_bottom = -170.0
	_safe.add_child(_hint)


## Hides every play control (opponent's turn, shot playing out).
func show_controls_off() -> void:
	show_mode(TurnInput.Mode.OFF)


func _apply_safe_area() -> void:
	var insets := Vector4.ONE * edge_margin
	if OS.has_feature("mobile"):
		var window := Vector2(DisplayServer.window_get_size())
		var area := Rect2(DisplayServer.get_display_safe_area())
		if not area.has_area():
			area = Rect2(Vector2.ZERO, window)
		var to_canvas := get_viewport().get_visible_rect().size / window.max(Vector2.ONE)
		insets += Vector4(maxf(area.position.x, 0.0) * to_canvas.x, maxf(area.position.y, 0.0) * to_canvas.y,
			maxf(window.x - area.end.x, 0.0) * to_canvas.x, maxf(window.y - area.end.y, 0.0) * to_canvas.y)
	_safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe.offset_left = insets.x
	_safe.offset_top = insets.y
	_safe.offset_right = -insets.z
	_safe.offset_bottom = -insets.w
	_deck.anchor_top = 1.0
	_deck.offset_top = -(insets.w + deck_height)


func _player_name(player_index: int) -> String:
	if _match and _match.config and player_index < _match.config.player_names.size():
		return _match.config.player_names[player_index]
	return "P%d" % (player_index + 1)


func _show_scores() -> void:
	for i in _cards.size():
		_cards[i].set_score(_match.scores[i], _match.game_mode.score_target(), _match.game_mode.score_label())


func _on_round_started(round_index: int) -> void:
	_show_scores()
	for card in _cards:
		card.set_active(false)
	_banner.shout(_match.game_mode.round_title(round_index), Style.PURPLE, round_banner_time, "FIGHT!")


func _on_turn_started(player_index: int, turn_number: int) -> void:
	_badge.set_turn(turn_number)
	for i in _cards.size():
		_cards[i].set_active(i == player_index)
	var text := "P%d'S TURN" % (player_index + 1)
	if _local_seat >= 0 and not _hotseat:
		text = "YOUR TURN" if player_index == _local_seat else "OPPONENT..."
	_banner.shout(text, Style.player_color(player_index), turn_banner_time)


## The feel layer already shouts "RING OUT!" at the edge, so this names the winner.
func _on_round_ended(winner_index: int, round_scores: PackedInt32Array) -> void:
	_show_scores()
	if winner_index < 0:
		_banner.shout("DOUBLE K.O.!", Style.PURPLE, result_banner_time, "RUN IT BACK")
	else:
		_banner.shout("P%d TAKES IT!" % (winner_index + 1), Style.player_color(winner_index),
			result_banner_time, "%d - %d" % [round_scores[0], round_scores[1]])


func _on_sudden_death() -> void:
	_banner.shout("SUDDEN DEATH", Style.RED, result_banner_time, "HITS GET HARDER EVERY TURN")


func _match_title(winner_index: int) -> String:
	if winner_index < 0:
		return "DRAW!"
	if _local_seat >= 0 and not _hotseat:
		return "YOU WIN!" if winner_index == _local_seat else "YOU LOSE!"
	return "%s\nWINS!" % _player_name(winner_index).to_upper()


func _pop(control: Control) -> void:
	Style.pop_in(control)
