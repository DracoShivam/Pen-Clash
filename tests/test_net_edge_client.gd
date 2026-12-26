extends TestCase
## The client half against hosts that are silent, rude, broken or gone.

const PORT_ATTEMPTS := 20
## Every test run starts at its own port and skips taken ones, so parallel runs do not clash.
var _port: int = 30000 + OS.get_process_id() % 10000

var _host: RawNetHost
var _game: MatchController
var _failures: Array[String] = []
var _ended: Array = []
var _saved_settings: NetSettings


func _begin() -> void:
	_saved_settings = Net.settings
	Net.settings = Net.settings.duplicate()
	Net.settings.connect_timeout = 1.5
	Net.match_launcher = func(config: MatchConfig) -> void: _game = BareMatch.start(self, config)
	Net.connection_failed.connect(_note_failure)
	Net.disconnected.connect(_note_failure)
	Events.match_ended.connect(_note_end)
	_open_host()


func _open_host() -> void:
	_host = RawNetHost.new()
	add_child(_host)
	var error := _host.open(_port)
	for attempt in PORT_ATTEMPTS:
		if error == OK:
			break
		_port += 1
		error = _host.open(_port)
	check_eq(error, OK, "fake host")


func _note_failure() -> void:
	_failures.append(Net.last_error)


func _note_end(winner: int, _scores: PackedInt32Array) -> void:
	_ended.append(winner)


func _finish() -> void:
	Net.leave()
	Net._finish_farewell()
	_host.close()
	Net.match_launcher = Callable()
	Net.connection_failed.disconnect(_note_failure)
	Net.disconnected.disconnect(_note_failure)
	Events.match_ended.disconnect(_note_end)
	Net.settings = _saved_settings


func _join() -> void:
	Net.join("127.0.0.1", _port)
	check(await wait_until(func() -> bool: return _host.received(NetProtocol.HELLO), 300), "client says hello")


func _welcome(extra: Dictionary = {}) -> Dictionary:
	var lobby := LobbyState.new()
	lobby.claim(5)
	lobby.claim(6)
	var body := {"seat": 1, "token": "abc", "lobby": lobby.to_dict()}
	body.merge(extra, true)
	return body


func _start_message() -> Dictionary:
	var lobby := LobbyState.new()
	for i in LobbyState.SEAT_COUNT:
		lobby.apply_choice(lobby.claim(i + 5), {})
	return NetMatchSetup.make_start_message(lobby, 1)


func _start_match() -> void:
	await _join()
	_host.send(NetProtocol.WELCOME, _welcome())
	_host.send(NetProtocol.START, _start_message())
	check(await wait_until(func() -> bool: return is_instance_valid(_game) and Net.stage == Net.Stage.IN_MATCH, 200), "match runs")


func _state(changes: Dictionary = {}) -> Dictionary:
	var state := _game.get_sync_state()
	state.merge(changes, true)
	return {"t": Time.get_ticks_msec(), "s": state, "waiting": []}


func test_silent_host_times_out() -> void:
	_begin()
	await _join()
	check(await wait_until(func() -> bool: return not _failures.is_empty(), 400), "gives up")
	check(not Net.is_active() and _failures[0] != "", "with a reason")
	_finish()


func test_refusal_is_shown_once() -> void:
	_begin()
	await _join()
	_host.send(NetProtocol.REJECT, {"reason": "Nope."})
	_host.send(NetProtocol.REJECT, {"reason": 5})
	await wait_until(func() -> bool: return not _failures.is_empty(), 200)
	await wait_physics(20)
	check_eq(_failures.size(), 1, "one failure")
	_finish()


func test_nonsense_welcome_is_refused() -> void:
	for seat: Variant in [-1, 2, "0", null]:
		_begin()
		await _join()
		_host.send(NetProtocol.WELCOME, _welcome({"seat": seat}))
		check(await wait_until(func() -> bool: return not _failures.is_empty(), 200), "seat %s" % str(seat))
		_finish()
		_host.free()
		_failures.clear()


func test_garbage_in_the_lobby_and_match() -> void:
	_begin()
	await _join()
	_host.send(NetProtocol.STATE, {"t": 1})
	_host.send(NetProtocol.WELCOME, _welcome({"lobby": {"arena": 5, "seats": [3, {"peer": "x", "name": []}]}}))
	_host.send(NetProtocol.LOBBY, {"seats": "none"})
	_host.send(NetProtocol.START, {"config": {"pens": "x", "names": 4, "skins": [1], "seed": "y"}, "rules": 3, "physics": {"gravity": "up"}})
	check(await wait_until(func() -> bool: return is_instance_valid(_game), 200), "falls back to defaults")
	for body: Dictionary in [
		{}, {"t": []}, {"t": 1}, {"t": 1, "s": 4}, {"t": 1, "s": {"phase": 99}},
		_state({"player": 9}), _state({"player": "one"}), _state({"scores": [1]}), _state({"scores": ["a", "b"]}),
		_state({"time": NAN}), _state({"mode": 3}),
		{"t": 1, "e": "queue_free", "a": []}, {"t": 1, "e": 4, "a": 4}, {"t": 1, "e": "impact", "a": []},
		{"t": 1, "e": "turn_started", "a": ["x"]}, {"t": 1, "e": "match_ended", "a": []},
	]:
		_host.send(NetProtocol.EVENT if body.has("e") else NetProtocol.STATE, body)
	_host.send(NetProtocol.AIM, {"p": "me"})
	_host.send_bytes(NetProtocol.SNAPSHOT, PackedByteArray([1, 2, 3]))
	var zeros := PackedByteArray()
	zeros.resize(NetSnapshot.HEADER_BYTES)
	_host.send_bytes(NetProtocol.SNAPSHOT, zeros)
	_host.send(NetProtocol.STATE, _state({"scores": [1, 0]}))
	check(await wait_until(func() -> bool: return _game.scores[0] == 1, 300), "good messages still get through")
	check(_ended.is_empty() and Net.stage == Net.Stage.IN_MATCH, "still playing")
	_finish()


func test_host_walking_out_and_server_restart() -> void:
	for gave_up: bool in [true, false]:
		_begin()
		_ended.clear()
		await _start_match()
		_host.send(NetProtocol.BYE, {"gave_up": gave_up})
		check(await wait_until(func() -> bool: return not _ended.is_empty(), 200), "the match ends")
		check_eq(_ended, [1 if gave_up else -1], "winner")
		_finish()
		_host.free()
		_game.free()


func test_returning_too_late_shows_the_result() -> void:
	_begin()
	await _start_match()
	Net.debug_drop_connection()
	_host.inbox.clear()
	check(await wait_until(func() -> bool: return _host.received(NetProtocol.HELLO), 600), "client comes back by itself")
	check_eq(_host.inbox.filter(func(m: Array) -> bool: return m[0] == NetProtocol.HELLO)[0][1]["token"], "abc", "with its token")
	_host.send(NetProtocol.REJECT, {"reason": "The match is already over.", "result": {"winner": 0, "scores": [2, 1]}})
	check(await wait_until(func() -> bool: return not _ended.is_empty(), 200), "the match ends")
	check_eq(_ended, [0], "winner")
	check_eq(_game.scores, PackedInt32Array([2, 1]), "scores")
	_finish()


func test_missed_turn_is_announced_once() -> void:
	_begin()
	await _start_match()
	var turns: Array[int] = []
	var on_turn := func(_seat: int, turn: int) -> void: turns.append(turn)
	Events.turn_started.connect(on_turn)
	var full := _state({"phase": MatchController.Phase.AIMING, "turn": 4, "player": 1, "scores": [0, 1]})
	full["full"] = true
	_host.send(NetProtocol.STATE, full)
	full["t"] = Time.get_ticks_msec()
	_host.send(NetProtocol.STATE, full)
	await wait_until(func() -> bool: return not turns.is_empty(), 200)
	await wait_physics(30)
	Events.turn_started.disconnect(on_turn)
	check_eq(turns, [4] as Array[int], "announced turns")
	_finish()
