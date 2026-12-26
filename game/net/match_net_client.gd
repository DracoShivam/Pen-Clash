class_name MatchNetClient
extends MatchNetSync
## Client half. Never decides anything: it replays the host's movement, state and events
## on one shared timeline (slightly in the past, see NetSettings.interpolation_delay_ms)
## and sends the local player's wishes to the host.

var _timeline := NetInterpolator.new()
## State and event messages waiting for their moment: [type, body].
var _queue: Array[Array] = []
var _is_replaying: bool = false
var _is_over: bool = false
var _last_aim_ms: int = 0
## Seats the host is currently holding for a dropped player.
var _waiting_seats: Array = []


func _ready() -> void:
	_timeline.delay_ms = _settings().interpolation_delay_ms
	_timeline.interval_ms = 1000.0 / _settings().snapshot_rate_hz
	# Static, not kinematic: the physics engine writes a kinematic body's previous position
	# back onto the node, which makes teleports flicker.
	for body: RigidBody3D in game.pens + props:
		body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		body.freeze = true
	net.match_message.connect(_on_match_message)
	net.resumed.connect(_request_resync)
	net.disconnected.connect(_on_session_lost)
	game.command_requested.connect(_on_command_requested)
	Events.aim_changed.connect(_on_aim_changed)
	_request_resync()


func _process(delta: float) -> void:
	super(delta)
	var now := Time.get_ticks_msec()
	var snapshot := _timeline.sample(now)
	if snapshot:
		_show(snapshot)
	_play_until(_timeline.render_time(now))


func _status_text() -> String:
	if net.stage == net.Stage.RECONNECTING:
		return "CONNECTION LOST - RECONNECTING..."
	return "OPPONENT DROPPED - HOLD ON..." if not _waiting_seats.is_empty() and not _is_over else ""


# --- Incoming --------------------------------------------------------------------------

func _on_match_message(_seat: int, type: StringName, body: Variant, received_ms: int) -> void:
	match type:
		NetProtocol.SNAPSHOT:
			var snapshot := body as NetSnapshot
			_timeline.observe_time(snapshot.time_ms, received_ms)
			_timeline.push(snapshot)
		NetProtocol.AIM:
			_emit_event(&"aim_changed", [body.get("p", 0), body.get("y", 0.0), body.get("w", 0.0), body.get("s", 0.0)])
		_:
			_timeline.observe_time(int(body.get("t", 0)), received_ms)
			_queue.append([type, body])


func _play_until(host_time: float) -> void:
	while not _queue.is_empty() and int(_queue[0][1].get("t", 0)) <= host_time:
		var message: Array = _queue.pop_front()
		var body: Dictionary = message[1]
		match message[0]:
			NetProtocol.STATE:
				_apply_state(body, host_time)
			NetProtocol.EVENT:
				_replay_event(StringName(body.get("e", "")), body.get("a", []))
			NetProtocol.COMMAND_REJECTED:
				Events.ui_sound.emit(&"error")
				_reopen_local_turn()


func _apply_state(body: Dictionary, host_time: float) -> void:
	var state := NetProtocol.get_dict(body, "s")
	_waiting_seats = body.get("waiting", [])
	if state.has("time") and is_finite(host_time):
		state["time"] = maxf(float(state["time"]) - (host_time - int(body.get("t", 0))) / 1000.0, 0.0)
	game.apply_sync_state(state)


func _replay_event(event_name: StringName, args: Array) -> void:
	if not RELAYED_EVENTS.has(event_name) or _is_over:
		return
	if event_name == &"impact":
		args = [ImpactInfo.from_dict(args[0])]
	if event_name == &"match_ended":
		_is_over = true
		net.note_match_over()
	NetLog.event("replay_" + event_name)
	_emit_event(event_name, args)


## Re-emits on the local bus without sending it straight back to the host.
func _emit_event(event_name: StringName, args: Array) -> void:
	_is_replaying = true
	Events.callv(&"emit_signal", [event_name] + args)
	_is_replaying = false


func _show(snapshot: NetSnapshot) -> void:
	for i in mini(snapshot.pens.size(), game.pens.size()):
		var state := snapshot.pens[i]
		if snapshot.is_cut:
			game.pens[i].global_transform = Transform3D(Basis(state[1] as Quaternion), state[0])
		game.pens[i].apply_net_state(state)
	if snapshot.props.size() != props.size():
		return
	for i in props.size():
		var body := props[i]
		body.global_transform = Transform3D(
				Basis(snapshot.props[i][1] as Quaternion).scaled_local(body.global_basis.get_scale()), snapshot.props[i][0])


# --- Outgoing --------------------------------------------------------------------------

func _on_command_requested(cmd: TurnCommand) -> void:
	net.send_to_host(NetProtocol.COMMAND, cmd.to_dict())


func _on_aim_changed(seat: int, yaw: float, power01: float, spin: float) -> void:
	if _is_replaying or seat != net.local_seat:
		return
	var now := Time.get_ticks_msec()
	if now - _last_aim_ms >= 1000.0 / _settings().aim_rate_hz:
		_last_aim_ms = now
		net.send_to_host(NetProtocol.AIM, {"y": yaw, "w": power01, "s": spin}, false)


## Joined late or came back: forget the past and ask for the present.
func _request_resync() -> void:
	_timeline.clear()
	net.send_to_host(NetProtocol.RESYNC, {})
	_reopen_local_turn()


## The host did not play our last command: hand the turn back to the local player.
func _reopen_local_turn() -> void:
	if game.phase == MatchController.Phase.AIMING and game.current_player == net.local_seat:
		game.controllers[game.current_player].end_turn()
		game.controllers[game.current_player].begin_turn()


## Session ended for good. If the result was already on its way, show it; otherwise nobody
## can say who would have won, except when the host walked out: then we win.
func _on_session_lost() -> void:
	_play_until(INF)
	if _is_over or net.last_error == "":
		return
	_is_over = true
	var winner: int = game.config.controllers.find(net.local_controller) if net.host_gave_up else -1
	game.apply_sync_state({"phase": MatchController.Phase.MATCH_END})
	_emit_event(&"match_ended", [winner, game.scores])
