class_name TurnInput
extends Node
## Turns touches (and desktop keys) into aiming, pulling and repositioning for the
## player whose turn it is. Knows nothing about cameras or HUD drawing: it keeps the
## current aim in plain variables and announces decisions through signals.
##
## Touch: drag anywhere = orbit around the pen (camera direction = flick direction),
##        drag the finger (in the world or on the pen strip) = which part of the pen to
##        flick, drag the pull handle down = power, let go = flick.
## Keys:  A/D or left/right orbit, W/S or up/down tilt camera, Q/E move the
##        flick point, hold Space to charge, R reposition, Enter confirm, Backspace cancel.

enum Mode { OFF, AIM, REPOSITION }

## The player let go of the bow with enough power.
signal fire_requested(yaw: float, power01: float, flick_point: float)
signal reposition_requested(position: Vector3)
signal mode_changed(mode: Mode)
## Vertical drag, as a change of camera height in 0..1 units.
signal camera_height_dragged(delta01: float)

@export_group("Aim")
## Degrees of orbit per pixel dragged sideways (720 px wide screen).
@export_range(0.02, 1.0, 0.01) var yaw_degrees_per_pixel: float = 0.28
## Camera height change per pixel dragged up or down.
@export_range(0.0, 0.02, 0.0005) var height_per_pixel: float = 0.0022

@export_group("Pull (bow)")
## Pixels of downward drag for full power.
@export_range(60.0, 600.0, 5.0) var pull_distance: float = 210.0
## Shape of the pull. 1 = even, above 1 = fine control at low power, below 1 = quick to charge.
@export_range(0.3, 3.0, 0.05) var pull_curve: float = 1.2
## Letting go below this pull cancels the shot.
@export_range(0.0, 0.5, 0.01) var min_fire_power: float = 0.08
## Seconds for the bow to snap back after a cancel.
@export_range(0.0, 0.5, 0.01) var cancel_snap_time: float = 0.1

@export_group("Flick point")
## Where on the pen each player starts the match: -1 = tail, 0 = middle, 1 = tip.
## Slightly off-centre, so new players discover spin right away.
@export_range(-1.0, 1.0, 0.05) var default_flick_point: float = 0.35

@export_group("Reposition")
## Touching the table further than this from the ghost makes it jump under the finger.
@export_range(0.0, 5.0, 0.1) var grab_radius: float = 1.6

@export_group("Keyboard (desktop testing)")
@export_range(10.0, 360.0, 5.0) var key_yaw_degrees_per_second: float = 100.0
@export_range(0.1, 3.0, 0.05) var key_height_per_second: float = 0.9
## Flick point change per second while holding Q (towards the tail) or E (towards the tip).
@export_range(0.1, 5.0, 0.05) var key_point_per_second: float = 1.6
## Seconds of holding Space for full power.
@export_range(0.1, 5.0, 0.05) var key_charge_time: float = 1.1

const NO_FINGER := -1

var mode: Mode = Mode.OFF
var player_index: int = 0
## Flick direction as a world yaw in radians. The pen itself does not turn.
var aim_yaw: float = 0.0
## Which part of the pen gets flicked: -1 = tail end, 0 = middle, 1 = tip end.
var flick_point: float = 0.0
## Shaped pull amount 0..1.
var power01: float = 0.0
## Set by the match view: is this screen point on the pull handle?
var is_on_pull_handle: Callable
## Set by the match view: asks whether a touch grabs the flick finger. Returns a Callable
## (screen point -> flick point) to follow while dragging, or an empty one.
var grab_flick_point: Callable
## Set by the match view: screen point -> table point.
var screen_to_table: Callable

var _match: MatchController
var _ghost: RepositionGhost
var _aim_finger: int = NO_FINGER
var _pull_finger: int = NO_FINGER
var _pull_start_y: float = 0.0
var _point_finger: int = NO_FINGER
var _point_from_screen: Callable
## player index -> flick point they used last in this match
var _remembered_points: Dictionary[int, float] = {}
var _key_charging: bool = false
var _grab_offset: Vector3 = Vector3.ZERO
var _snap_tween: Tween


func setup(match_controller: MatchController, ghost: RepositionGhost) -> void:
	_match = match_controller
	_ghost = ghost


## Gives control to a player at the start of their turn.
func begin(p_player_index: int) -> void:
	player_index = p_player_index
	flick_point = _remembered_points.get(player_index, default_flick_point)
	_reset_aim()
	_set_mode(Mode.AIM)


## Takes control away (turn over, round over).
func end() -> void:
	_release_fingers()
	_ghost.close()
	_set_mode(Mode.OFF)


func is_pulling() -> bool:
	return _pull_finger != NO_FINGER or _key_charging


func is_choosing_point() -> bool:
	return _point_finger != NO_FINGER


## Enters reposition mode if the rules allow it. Returns whether it did.
func start_reposition() -> bool:
	if mode != Mode.AIM or not _match.can_reposition(player_index):
		return false
	_release_fingers()
	_ghost.open(_match.get_pen(player_index), _match.get_pen(_match.get_opponent_index(player_index)))
	_set_mode(Mode.REPOSITION)
	_validate_ghost()
	if Audio.has_method(&"play_sfx"):
		Audio.call(&"play_sfx", &"reposition_pick")
	return true


func confirm_reposition() -> void:
	if mode != Mode.REPOSITION:
		return
	if _validate_ghost():
		reposition_requested.emit(_ghost.spot)
	else:
		Events.ui_sound.emit(&"error")


func cancel_reposition() -> void:
	if mode != Mode.REPOSITION:
		return
	_ghost.close()
	_release_fingers()
	_set_mode(Mode.AIM)


## Lets go of everything without firing. Call it whenever finger releases may get lost:
## pause, an overlay opening, the app losing focus.
func cancel_touches() -> void:
	if mode == Mode.OFF:
		return
	_release_fingers()
	_announce_aim()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		cancel_touches()


func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.OFF:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_finger_down(touch.index, touch.position)
		else:
			_finger_up(touch.index, touch.canceled)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_finger_moved(drag.index, drag.position, drag.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key_pressed((event as InputEventKey).physical_keycode)


func _process(delta: float) -> void:
	if mode == Mode.AIM:
		_poll_keys(delta)


func _finger_down(index: int, position: Vector2) -> void:
	if mode == Mode.REPOSITION:
		if _aim_finger == NO_FINGER:
			_aim_finger = index
			var hit: Vector3 = screen_to_table.call(position)
			_grab_offset = _ghost.spot - hit
			_grab_offset.y = 0.0
			if _grab_offset.length() > grab_radius:
				_grab_offset = Vector3.ZERO
			_move_ghost(hit)
	elif _pull_finger == NO_FINGER and is_on_pull_handle.call(position):
		_pull_finger = index
		_pull_start_y = position.y
		_stop_snap()
		Events.ui_sound.emit(&"tick")
	elif _point_finger == NO_FINGER and _try_grab_point(position):
		_point_finger = index
	elif _aim_finger == NO_FINGER:
		_aim_finger = index


func _try_grab_point(position: Vector2) -> bool:
	_point_from_screen = grab_flick_point.call(position)
	if not _point_from_screen.is_valid():
		return false
	Events.ui_sound.emit(&"tick")
	_set_flick_point(_point_from_screen.call(position))
	return true


func _finger_moved(index: int, position: Vector2, relative: Vector2) -> void:
	if mode == Mode.REPOSITION:
		if index == _aim_finger:
			_move_ghost(screen_to_table.call(position))
	elif index == _pull_finger:
		_set_pull((position.y - _pull_start_y) / pull_distance)
	elif index == _point_finger:
		_set_flick_point(_point_from_screen.call(position))
	elif index == _aim_finger:
		_swing(-relative.x * yaw_degrees_per_pixel)
		camera_height_dragged.emit(relative.y * height_per_pixel)


func _finger_up(index: int, canceled: bool) -> void:
	if index == _aim_finger:
		_aim_finger = NO_FINGER
	elif index == _point_finger:
		_point_finger = NO_FINGER
	elif index == _pull_finger:
		_pull_finger = NO_FINGER
		_release_bow(canceled)


func _key_pressed(key: Key) -> void:
	match key:
		KEY_R:
			if mode == Mode.AIM:
				start_reposition()
			else:
				cancel_reposition()
		KEY_BACKSPACE:
			cancel_reposition()
		KEY_ENTER, KEY_KP_ENTER:
			confirm_reposition()
		KEY_SPACE:
			if mode == Mode.AIM and not is_pulling():
				_stop_snap()
				_key_charging = true
				power01 = 0.0


func _poll_keys(delta: float) -> void:
	var turn := _key_axis(KEY_D, KEY_RIGHT, KEY_A, KEY_LEFT)
	if turn != 0.0:
		_swing(turn * key_yaw_degrees_per_second * delta)
	var lift := _key_axis(KEY_S, KEY_DOWN, KEY_W, KEY_UP)
	if lift != 0.0:
		camera_height_dragged.emit(lift * key_height_per_second * delta)
	var slide := _key_axis(KEY_Q, KEY_Q, KEY_E, KEY_E)
	if slide != 0.0:
		_set_flick_point(flick_point + slide * key_point_per_second * delta)
	if _key_charging:
		if Input.is_physical_key_pressed(KEY_SPACE):
			power01 = minf(power01 + delta / key_charge_time, 1.0)
			_announce_aim()
		else:
			_key_charging = false
			_release_bow(false)


static func _key_axis(minus_a: Key, minus_b: Key, plus_a: Key, plus_b: Key) -> float:
	var plus := Input.is_physical_key_pressed(plus_a) or Input.is_physical_key_pressed(plus_b)
	var minus := Input.is_physical_key_pressed(minus_a) or Input.is_physical_key_pressed(minus_b)
	return float(plus) - float(minus)


## Orbits the flick direction by degrees (positive = left). Any direction is allowed.
func _swing(degrees: float) -> void:
	aim_yaw = wrapf(aim_yaw + deg_to_rad(degrees), -PI, PI)
	_announce_aim()


## Chooses the part of the pen to flick and remembers it for this player's next turn.
func _set_flick_point(point: float) -> void:
	flick_point = clampf(point, -1.0, 1.0)
	_remembered_points[player_index] = flick_point
	_announce_aim()


func _set_pull(raw: float) -> void:
	power01 = pow(clampf(raw, 0.0, 1.0), pull_curve)
	_announce_aim()


func _release_bow(canceled: bool) -> void:
	if not canceled and power01 >= min_fire_power:
		fire_requested.emit(aim_yaw, power01, flick_point)
		return
	_stop_snap()
	_snap_tween = create_tween()
	_snap_tween.tween_method(func(p: float) -> void:
		power01 = p
		_announce_aim(), power01, 0.0, cancel_snap_time)


func _stop_snap() -> void:
	if _snap_tween:
		_snap_tween.kill()
		_snap_tween = null


func _announce_aim() -> void:
	Events.aim_changed.emit(player_index, aim_yaw, power01, flick_point)


## Every turn starts looking from the player's pen towards the opponent.
func _reset_aim() -> void:
	_release_fingers()
	var opponent := _match.get_pen(_match.get_opponent_index(player_index))
	aim_yaw = FlickMath.yaw_towards(_match.get_pen(player_index).global_position, opponent.global_position)
	_announce_aim()


func _release_fingers() -> void:
	_stop_snap()
	_aim_finger = NO_FINGER
	_pull_finger = NO_FINGER
	_point_finger = NO_FINGER
	_key_charging = false
	power01 = 0.0


func _set_mode(new_mode: Mode) -> void:
	mode = new_mode
	mode_changed.emit(mode)


func _move_ghost(table_point: Vector3) -> void:
	var margin := _match.rules.reposition_edge_margin if _match.rules else 0.0
	var spot := _match.arena.clamp_to_table(table_point + _grab_offset, margin)
	spot.y = _match.get_pen(player_index).global_position.y
	_ghost.spot = spot
	_validate_ghost()


func _validate_ghost() -> bool:
	var reason := _match.validate_command(TurnCommand.reposition(player_index, _ghost.spot))
	_ghost.set_valid(reason == "")
	return reason == ""
