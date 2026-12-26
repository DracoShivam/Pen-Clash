class_name MatchView
extends Node3D
## The playable match scene. Builds a MatchController from App.pending_config (or a
## default bot match when run on its own with F6) and connects it to the camera, touch
## input and HUD. Contains no rules: those live in MatchController.
##
## Command line, after "--":  --view-shot=/abs/path.png  save a screenshot and quit
##   (--shot works too, but DevTools also listens to it and may quit first)
##   --shot-frames=N  wait N physics ticks (120/s)    --autoplay  a bot plays the human seats
##   --shot-power=0..1 --shot-point=-1..1 --shot-turn=degrees  hold this flick
##   --shot-mode=reposition|pass|pause|result
##   --tutorial[=aim|point|pull|move]  force the first-match tutorial (see tutorial/coach_marks.gd)
##   --mode=hotseat   both seats on this device (standalone default match only)

## Hotseat: cover the screen between turns so the phone can be handed over.
@export var hotseat_cover_enabled: bool = true
## Seconds between the last ring-out and the result screen.
@export_range(0.0, 5.0, 0.1) var result_delay: float = 1.4
## Pixels around the flick finger that still pick it up.
@export_range(20.0, 200.0, 1.0) var finger_grab_radius: float = 64.0
## Pause offline matches when the app goes to the background or loses focus. Designers
## can switch it off to tweak values in the editor while the match keeps running.
@export var pause_on_focus_loss: bool = true
@export_range(1, 2000, 1) var default_shot_frames: int = 360

const MATCH_SCENE_PATH := "res://game/match_view/match.tscn"
const BOT_CONTROLLER_PATH := "res://game/core/bot/bot_controller.gd"
const ONLINE_MODES: Array[StringName] = [&"lan_host", &"lan_client", &"server"]
const SHOT_SETTLE_FRAMES := 60
const NOBODY := -1

var match_controller: MatchController
var config: MatchConfig

## The person currently in control, null during anyone else's turn.
var _active_human: HumanController
## Seat whose side of the table the camera takes.
var _viewer: int = 0
var _local_seat: int = -1
var _hotseat: bool = false
var _last_phone_holder: int = -1
var _match_over: bool = false

@onready var _camera_rig: CameraRig = $CameraRig
@onready var _hud: MatchHud = $MatchHud
@onready var _input: TurnInput = $TurnInput
@onready var _aim_preview: AimPreview = $AimPreview
@onready var _ghost: RepositionGhost = $RepositionGhost
@onready var _finger: FlickFinger = $FlickFinger
@onready var _rings: OwnerRings = $OwnerRings
@onready var _poser: PenPoser = $PenPoser


func _ready() -> void:
	add_to_group(HumanController.VIEW_GROUP)
	config = App.get(&"pending_config") as MatchConfig
	if config == null:
		config = _default_config()
	if Config.has_arg("autoplay"):
		_hand_seats_to_bots()
	var coach := CoachMarks.prepare(config)
	match_controller = MatchController.new()
	match_controller.name = "MatchController"
	add_child(match_controller)
	match_controller.setup(config)
	_apply_loadouts()
	_find_local_seats()
	_connect_everything()
	_camera_rig.setup(match_controller, _viewer)
	_input.setup(match_controller, _ghost)
	_rings.setup(match_controller)
	_hud.setup(match_controller, _local_seat, _hotseat)
	if coach:
		add_child(coach)
		coach.begin(match_controller, _hud, _local_seat)
	match_controller.start()
	var shot_path := Config.get_arg("view-shot", Config.get_arg("shot"))
	if shot_path != "":
		_take_screenshot(shot_path)


## Android back / Esc (called by App): steps back out of whatever is open, or pauses.
func on_back() -> void:
	if _match_over:
		_on_quit_pressed()
	elif _hud.is_pause_open():
		_hud.close_pause()
	elif _input.mode == TurnInput.Mode.REPOSITION:
		_input.cancel_reposition()
	elif not _hud.is_overlay_open():
		_on_pause_pressed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_on_focus_lost()


## The app went to the background or a system panel covers it.
func _on_focus_lost() -> void:
	if not is_node_ready():
		return
	_input.cancel_touches()
	var is_capturing := Config.has_arg("shot") or Config.has_arg("view-shot")
	var is_offline := not ONLINE_MODES.has(config.mode)
	if pause_on_focus_loss and is_offline and _local_seat != NOBODY and not is_capturing and not _hud.is_overlay_open():
		_on_pause_pressed()


## Called by a HumanController when its turn begins.
func begin_human_turn(human: HumanController) -> void:
	_active_human = human
	_viewer = human.player_index
	_input.begin(human.player_index)
	if _hotseat and hotseat_cover_enabled and _last_phone_holder != human.player_index and not Config.is_headless():
		if _last_phone_holder != -1:
			_hud.show_pass_phone(human.player_index)
			get_tree().paused = true
		_last_phone_holder = human.player_index


## Called by a HumanController when its turn is over.
func end_human_turn(human: HumanController) -> void:
	if human == _active_human:
		_release_control()


func _process(_delta: float) -> void:
	if _active_human == null:
		return
	match _input.mode:
		TurnInput.Mode.AIM:
			_show_aiming()
		TurnInput.Mode.REPOSITION:
			_hud.show_drop_allowed(_ghost.is_valid)


func _show_aiming() -> void:
	var seat := _active_human.player_index
	_camera_rig.show_aim(seat, _input.aim_yaw, _input.power01)
	var pen := match_controller.get_pen(seat)
	_aim_preview.show_flick(match_controller, seat, _input.aim_yaw, _input.power01, _input.flick_point)
	_finger.show_flick(pen, seat, _input.aim_yaw, _input.power01, _input.flick_point)
	_poser.pose(pen, _input.aim_yaw, _input.power01)
	_hud.show_pull(_input.power01, _input.is_pulling())
	# Sine of the angle between pen and flick: 1 = tip points right on screen, 0 = end-on.
	var tip_side := sin(_input.aim_yaw - pen.get_yaw())
	_hud.show_flick_point(_input.flick_point, tip_side, _input.is_choosing_point(), seat)


## Did a touch land on the pen strip or on the finger in the world? Returns how to turn
## further screen positions into a flick point, or an empty Callable for "no".
func _grab_flick_point(screen_point: Vector2) -> Callable:
	if _hud.is_on_pen_strip(screen_point):
		return _hud.strip_point_at
	var finger_on_screen := _camera_rig.camera.unproject_position(_finger.get_grab_position())
	if not _finger.visible or screen_point.distance_to(finger_on_screen) > finger_grab_radius:
		return Callable()
	var pen := match_controller.get_pen(_active_human.player_index)
	var start_point := _input.flick_point
	var start_hit := _camera_rig.screen_to_table(screen_point)
	var along := pen.get_forward() / (pen.def.length * 0.5)
	return func(point: Vector2) -> float:
		return start_point + (_camera_rig.screen_to_table(point) - start_hit).dot(along)


func _connect_everything() -> void:
	_input.is_on_pull_handle = _hud.is_on_pull_handle
	_input.grab_flick_point = _grab_flick_point
	_input.screen_to_table = _camera_rig.screen_to_table
	_input.fire_requested.connect(_on_fire_requested)
	_input.reposition_requested.connect(_on_reposition_requested)
	_input.mode_changed.connect(_on_input_mode_changed)
	_input.camera_height_dragged.connect(func(delta01: float) -> void:
		_camera_rig.aim_height01 = clampf(_camera_rig.aim_height01 + delta01, 0.0, 1.0))
	_hud.move_pressed.connect(_input.start_reposition)
	_hud.confirm_pressed.connect(_input.confirm_reposition)
	_hud.cancel_pressed.connect(_input.cancel_reposition)
	_hud.pause_pressed.connect(_on_pause_pressed)
	_hud.resume_pressed.connect(func() -> void: get_tree().paused = false)
	_hud.phone_passed.connect(func() -> void: get_tree().paused = false)
	_hud.quit_pressed.connect(_on_quit_pressed)
	_hud.rematch_pressed.connect(_on_rematch_pressed)
	Events.round_started.connect(_on_round_started)
	Events.turn_started.connect(_on_turn_started)
	Events.pen_launched.connect(_on_pen_launched)
	Events.pen_ring_out.connect(_on_pen_ring_out)
	Events.match_ended.connect(_on_match_ended)


func _release_control() -> void:
	_active_human = null
	_input.end()
	_hide_flick_helpers()
	_hud.show_pull(0.0, false)


func _hide_flick_helpers() -> void:
	_aim_preview.hide_flick()
	_finger.hide_flick()
	_poser.clear()


func _on_fire_requested(yaw: float, power01: float, flick_point: float) -> void:
	_submit(func(human: HumanController) -> bool: return human.submit_attack(yaw, power01, flick_point))


func _on_reposition_requested(world_position: Vector3) -> void:
	_submit(func(human: HumanController) -> bool: return human.submit_reposition(world_position))


## Hands a command to the match. Control is given up first, because the match may start
## the next turn (even this player's own) before submit returns.
func _submit(send: Callable) -> void:
	var human := _active_human
	if human == null:
		return
	_release_control()
	if send.call(human):
		return
	Events.ui_sound.emit(&"error")
	if match_controller.phase == MatchController.Phase.AIMING:
		_active_human = human
		_input.begin(human.player_index)


func _on_input_mode_changed(mode: TurnInput.Mode) -> void:
	_hud.show_mode(mode)
	if mode == TurnInput.Mode.REPOSITION:
		_hide_flick_helpers()
		_camera_rig.show_table(_viewer)


func _on_round_started(_round_index: int) -> void:
	_highlight_pen(NOBODY)
	_camera_rig.end_ring_out()
	_camera_rig.show_table(_viewer)


func _on_turn_started(player_index: int, _turn_number: int) -> void:
	_highlight_pen(player_index)
	if _active_human == null or _active_human.player_index != player_index:
		_camera_rig.show_action(_viewer)


func _on_pen_launched(_player_index: int, _power01: float) -> void:
	_highlight_pen(NOBODY)
	_camera_rig.show_action(_viewer)


## Gives one pen the "it is your turn" outline and takes it from the other.
func _highlight_pen(player_index: int) -> void:
	for pen in match_controller.pens:
		pen.set_highlight(pen.player_index == player_index)


func _on_pen_ring_out(player_index: int, _position: Vector3) -> void:
	var pen := match_controller.get_pen(player_index)
	if pen:
		_camera_rig.show_ring_out(pen)


func _on_match_ended(winner_index: int, scores: PackedInt32Array) -> void:
	_match_over = true
	var coins := _pay_coins(winner_index, scores)
	# Bound to this scene, so quitting during the delay simply drops it.
	var delay := create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	delay.tween_interval(result_delay)
	delay.tween_callback(_hud.show_match_result.bind(winner_index, scores, coins))


## Pays the local player and returns the amount, or -1 when nobody here earns coins.
## Pass & play always pays the loser's amount, so it cannot be farmed.
func _pay_coins(winner_index: int, scores: PackedInt32Array) -> int:
	if _local_seat < 0 or not SaveGame.has_method(&"add_coins"):
		return -1
	# A match arranged by the backend is paid by the backend.
	if ONLINE_MODES.has(config.mode) and not Net.join_auth.is_empty():
		return -1
	var rules := match_controller.rules
	var coins := rules.coins_loss
	if not _hotseat:
		coins = rules.coins_win if winner_index == _local_seat else rules.coins_loss
		coins += rules.coins_per_ring_out * scores[_local_seat]
	SaveGame.call(&"add_coins", coins)
	return coins


func _on_pause_pressed() -> void:
	if _match_over:
		return
	_input.cancel_touches()
	# An online match keeps running for the other player, so only the menu opens.
	get_tree().paused = not ONLINE_MODES.has(config.mode)
	_hud.show_pause()


func _on_quit_pressed() -> void:
	get_tree().paused = false
	if App.has_method(&"goto_menu"):
		App.call(&"goto_menu")
	else:
		get_tree().reload_current_scene()


func _on_rematch_pressed() -> void:
	get_tree().paused = false
	if App.has_method(&"start_match"):
		App.call(&"start_match", config)
	else:
		get_tree().change_scene_to_file(MATCH_SCENE_PATH)


func _exit_tree() -> void:
	get_tree().paused = false


func _find_local_seats() -> void:
	var seats: Array[int] = []
	for controller in match_controller.controllers:
		if controller.is_local_human():
			seats.append(controller.player_index)
	_hotseat = seats.size() > 1
	_local_seat = seats[0] if not seats.is_empty() else -1
	_viewer = maxi(_local_seat, 0)


## Dresses every pen in its cosmetics. Looks only; the physics bodies are not touched.
func _apply_loadouts() -> void:
	for pen in match_controller.pens:
		if pen.visual != null and pen.visual.has_method(&"apply_loadout"):
			pen.visual.call(&"apply_loadout", config.get_loadout(pen.player_index))


func _default_config() -> MatchConfig:
	var c := MatchConfig.new()
	c.arena = Catalog.get_arena(StringName(Config.get_arg("arena")))
	if c.arena == null:
		c.arena = Catalog.default_arena()
	for key: String in ["p1", "p2"]:
		var pen: PenDef = Catalog.get_pen(StringName(Config.get_arg(key)))
		if pen == null:
			pen = Catalog.default_pen()
		c.pens.append(pen)
		c.skins.append(pen.default_skin)
	c.bot_profile = Catalog.default_bot()
	if Config.get_arg("mode") == "hotseat":
		c.mode = &"hotseat"
		c.controllers = [MatchConfig.CONTROLLER_HUMAN, MatchConfig.CONTROLLER_HUMAN]
	return c


func _hand_seats_to_bots() -> void:
	if not ResourceLoader.exists(BOT_CONTROLLER_PATH):
		return
	for i in config.controllers.size():
		if config.controllers[i] == MatchConfig.CONTROLLER_HUMAN:
			config.controllers[i] = MatchConfig.CONTROLLER_BOT


# --- Screenshot hook (automated visual checks) -----------------------------------

func _take_screenshot(path: String) -> void:
	await _wait_ticks(int(Config.get_arg("shot-frames", str(default_shot_frames))))
	match Config.get_arg("shot-mode"):
		"reposition":
			_input.start_reposition()
		"pass":
			_hud.show_pass_phone(1)
		"pause":
			_hud.show_pause()
		"result":
			_hud.show_match_result(0, PackedInt32Array([2, 1]), match_controller.rules.coins_win)
	if Config.has_arg("shot-power"):
		_input.power01 = float(Config.get_arg("shot-power"))
		_input.flick_point = float(Config.get_arg("shot-point", str(_input.flick_point)))
		_input.aim_yaw += deg_to_rad(float(Config.get_arg("shot-turn", "0")))
	if Config.has_arg("shot-mode") or Config.has_arg("shot-power"):
		await _wait_ticks(SHOT_SETTLE_FRAMES)
	# Drawn on demand: a covered window is never redrawn, so waiting for a frame can hang.
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


func _wait_ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
