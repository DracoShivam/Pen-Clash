class_name MatchNetHost
extends MatchNetSync
## Host / dedicated server half. The match running here is the truth: this relays its
## events and state, streams positions while anything moves, checks every remote command,
## and decides forfeits (left, did not come back in time, or away from keyboard).

## Never resets, so clients can always tell old position updates from new ones.
static var _sequence: int = 0

var _last_snapshot_ms: int = 0
var _last_sent_bodies: Array = []
var _last_aim_ms: int = 0
var _started_ms: int = 0
## Seat -> time (ms) its reconnect grace runs out.
var _grace_deadlines: Dictionary[int, int] = {}
var _held_turn_time: float = 0.0
var _timeouts_in_a_row: PackedInt32Array = [0, 0]
var _is_over: bool = false
var _is_forfeit: bool = false


func _ready() -> void:
	_started_ms = Time.get_ticks_msec()
	net.match_message.connect(_on_match_message)
	net.seat_dropped.connect(_on_seat_dropped)
	net.seat_returned.connect(_on_seat_returned)
	game.phase_changed.connect(func(_phase: MatchController.Phase) -> void: _send_state())
	game.turn_timed_out.connect(_on_turn_timed_out)
	Events.aim_changed.connect(_on_aim_changed)
	for event_name in RELAYED_EVENTS:
		Events.connect(event_name, _on_game_event.bind(event_name))


func _physics_process(_delta: float) -> void:
	if _is_over:
		return
	var now := Time.get_ticks_msec()
	if not _grace_deadlines.is_empty():
		if game.phase == MatchController.Phase.AIMING:
			game.turn_time_left = _held_turn_time
		for seat: int in _grace_deadlines.keys():
			if now > _grace_deadlines[seat]:
				forfeit(seat, "did_not_return")
				return
	if now - _last_snapshot_ms >= 1000.0 / _settings().snapshot_rate_hz:
		_send_snapshot(false, false)


## Ends the match now; the other seat wins.
func forfeit(loser_seat: int, reason: String) -> void:
	if _is_over:
		return
	NetLog.event("forfeit", {"seat": loser_seat, "reason": reason})
	_is_forfeit = true
	game.set_physics_process(false)
	game.controllers[game.current_player].end_turn()
	game.apply_sync_state({"phase": MatchController.Phase.MATCH_END})
	Events.match_ended.emit(game.get_opponent_index(loser_seat), game.scores)


# --- Outgoing ------------------------------------------------------------------------

func _on_game_event(...args: Array) -> void:
	if _is_over:
		return
	var event_name: StringName = args.pop_back()
	match event_name:
		&"round_started", &"pen_repositioned":
			_send_snapshot(true, true)
		&"pen_rescued":
			# Deferred: whoever emits this may still be about to move the pen.
			_send_snapshot.call_deferred(true, true)
		&"turn_started":
			_open_turn(args[0])
		&"resolve_finished":
			_send_snapshot(true, false)
		&"impact":
			args = [(args[0] as ImpactInfo).to_dict()]
	NetLog.event(event_name, {"args": args} if event_name != &"impact" else {"strength": args[0]["s"]})
	net.send_to_seats(NetProtocol.EVENT, {"t": Time.get_ticks_msec(), "e": event_name, "a": args})
	if event_name == &"match_ended":
		_finish(args[0])


func _finish(winner: int) -> void:
	_is_over = true
	net.finish_match.call_deferred({
		"winner_seat": winner, "scores": Array(game.scores), "rounds": game.round_index + 1,
		"duration_s": snappedf((Time.get_ticks_msec() - _started_ms) / 1000.0, 0.1), "forfeit": _is_forfeit,
	})


## Remote players silently get a little extra time to cover the trip over the network.
func _open_turn(seat: int) -> void:
	if _is_remote(seat) and game.rules.turn_time > 0.0:
		game.turn_time_left += _settings().latency_grace
	_held_turn_time = game.turn_time_left


func _send_state(seat: int = -1) -> void:
	if _is_over:
		return
	var state := game.get_sync_state()
	if _is_remote(game.current_player):
		state["time"] = minf(state["time"], game.rules.turn_time)
	net.send_to_seats(NetProtocol.STATE, {"t": Time.get_ticks_msec(), "s": state, "waiting": _grace_deadlines.keys()}, true, seat)


func _send_snapshot(reliable: bool, is_cut: bool, seat: int = -1) -> void:
	var snapshot := NetSnapshot.new()
	for pen in game.pens:
		snapshot.pens.append(pen.get_net_state())
	for prop in props:
		snapshot.props.append([prop.global_position, prop.global_basis.get_rotation_quaternion()])
	var bodies := [snapshot.pens, snapshot.props]
	if not reliable and bodies == _last_sent_bodies:
		return
	_last_sent_bodies = bodies
	_last_snapshot_ms = Time.get_ticks_msec()
	_sequence += 1
	snapshot.sequence = _sequence
	snapshot.tick = Engine.get_physics_frames()
	snapshot.time_ms = _last_snapshot_ms
	snapshot.is_cut = is_cut
	net.send_to_seats(NetProtocol.SNAPSHOT, snapshot.encode(), reliable, seat)


func _on_aim_changed(seat: int, yaw: float, power01: float, spin: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_aim_ms >= 1000.0 / _settings().aim_rate_hz:
		_last_aim_ms = now
		net.send_to_seats(NetProtocol.AIM, {"p": seat, "y": yaw, "w": power01, "s": spin}, false, -1, seat)


# --- Incoming (already size- and rate-checked by Net) ----------------------------------

func _on_match_message(seat: int, type: StringName, body: Variant, _received_ms: int) -> void:
	if seat < 0 or _is_over:
		return
	match type:
		NetProtocol.COMMAND:
			_on_command(seat, body)
		NetProtocol.AIM:
			_on_remote_aim(seat, body)
		NetProtocol.RESYNC:
			_send_state(seat)
			_send_snapshot(true, true, seat)


func _on_command(seat: int, body: Dictionary) -> void:
	var cmd := NetProtocol.parse_command(body, seat)
	if cmd == null:
		net.report_bad_command(seat)
		return
	var reason := NetProtocol.check_turn(seat, game.current_player, game.phase == MatchController.Phase.AIMING)
	if reason == "":
		reason = (game.controllers[seat] as RemoteController).submit_remote(cmd)
	if reason == "":
		_timeouts_in_a_row[seat] = 0
		return
	# Honest clients end up here too (the timer ran out while their shot was travelling).
	NetLog.event("command_rejected", {"seat": seat, "reason": reason})
	net.send_to_seats(NetProtocol.COMMAND_REJECTED, {"t": Time.get_ticks_msec(), "reason": reason}, true, seat)
	_send_state(seat)


func _on_remote_aim(seat: int, body: Dictionary) -> void:
	if seat != game.current_player or game.phase != MatchController.Phase.AIMING:
		return
	for key: String in ["y", "w", "s"]:
		if not NetProtocol.is_finite_number(body.get(key)):
			return
	Events.aim_changed.emit(seat, wrapf(float(body["y"]), -PI, PI),
			clampf(float(body["w"]), 0.0, 1.0), clampf(float(body["s"]), -1.0, 1.0))


# --- Presence ----------------------------------------------------------------------------

func _on_turn_timed_out(seat: int) -> void:
	if not _is_remote(seat):
		return
	_timeouts_in_a_row[seat] += 1
	NetLog.event("turn_timed_out", {"seat": seat, "in_a_row": _timeouts_in_a_row[seat]})
	var limit := _settings().afk_timeouts_to_forfeit
	if limit > 0 and _timeouts_in_a_row[seat] >= limit:
		forfeit.call_deferred(seat, "afk")


func _on_seat_dropped(seat: int, can_return: bool) -> void:
	var grace := _settings().reconnect_grace
	if not can_return or grace <= 0.0:
		forfeit.call_deferred(seat, "left")
		return
	_held_turn_time = game.turn_time_left
	_grace_deadlines[seat] = Time.get_ticks_msec() + int(grace * 1000.0)
	_send_state()


func _on_seat_returned(seat: int) -> void:
	_grace_deadlines.erase(seat)
	_send_state()


func _status_text() -> String:
	if _grace_deadlines.is_empty() or _is_over:
		return ""
	var seconds_left := maxi(ceili((_grace_deadlines.values().min() - Time.get_ticks_msec()) / 1000.0), 0)
	return "OPPONENT DROPPED - WAITING %d" % seconds_left


func _is_remote(seat: int) -> bool:
	return game.controllers[seat] is RemoteController
