extends TestCase
## Attacks and accidents against a real host session in this process, over 127.0.0.1.
## RawNetClient sends whatever a test wants. Every test also proves the server is still up
## and its state is still consistent.

const PORT_ATTEMPTS := 20
## Every test run starts at its own port and skips taken ones, so parallel runs do not clash.
var _port: int = 20000 + OS.get_process_id() % 10000
const SECRET := "edge-secret"
const FAR_FUTURE := 4102444800

var _clients: Array[RawNetClient] = []
var _results: Array[Dictionary] = []
var _game: MatchController
var _saved_settings: NetSettings
var _saved_rules: Dictionary



## Dedicated host with quick rules.
func _open_server() -> void:
	_saved_settings = Net.settings
	Net.settings = Net.settings.duplicate()
	_saved_rules = NetMatchSetup.resource_to_dict(Config.rules)
	Config.rules.intro_time = 0.05
	Config.rules.round_end_delay = 0.2
	Net.match_launcher = func(config: MatchConfig) -> void: _game = BareMatch.start(self, config)
	Net.match_finished.connect(_on_finished)
	var error := Net.host(_port, true, "127.0.0.1")
	for attempt in PORT_ATTEMPTS:
		if error == OK:
			break
		_port += 1
		error = Net.host(_port, true, "127.0.0.1")
	check_eq(error, OK, "host")


func _on_finished(result: Dictionary) -> void:
	_results.append(result)


func _close_server() -> void:
	for client in _clients:
		client.hang_up()
	Net.leave()
	Net._finish_farewell()
	Net.match_finished.disconnect(_on_finished)
	Net.match_launcher = Callable()
	Net.is_single_match = false
	Net.ticket_secret = ""
	Net.settings = _saved_settings
	NetMatchSetup.apply_dict(Config.rules, _saved_rules)


func _hello(token: Variant = "", auth: Variant = {}) -> Dictionary:
	var hello := NetProtocol.make_hello({"name": "RAW"}, NetContentHash.compute())
	hello["token"] = token
	hello["auth"] = auth
	return hello


func _auth(seat: int, expires: int = FAR_FUTURE) -> Dictionary:
	var player := "p%d" % seat
	return {"player_id": player, "seat": seat, "ticket": NetTicket.make(SECRET, NetLog.match_id, player, seat, expires)}


func _connect_client() -> RawNetClient:
	var client := RawNetClient.new()
	add_child(client)
	_clients.append(client)
	client.open(_port)
	check(await wait_until(client.is_open, 300), "client could not connect")
	return client


func _join(token: Variant = "", auth: Variant = {}) -> RawNetClient:
	var client := await _connect_client()
	client.send(NetProtocol.HELLO, _hello(token, auth))
	await wait_until(func() -> bool: return client.received(NetProtocol.WELCOME) or client.received(NetProtocol.REJECT), 300)
	return client


func _is_aiming() -> bool:
	return is_instance_valid(_game) and _game.phase == MatchController.Phase.AIMING


## Two seated clients in a running match, seat 0 to move.
func _start_match(auths: Array = [{}, {}]) -> Array[RawNetClient]:
	var pair: Array[RawNetClient] = [await _join("", auths[0]), await _join("", auths[1])]
	for client in pair:
		client.send(NetProtocol.CHOOSE, {"name": "RAW", "ready": true})
	check(await wait_until(_is_aiming, 600), "match did not start")
	return pair


func _token(client: RawNetClient) -> String:
	return str(client.last(NetProtocol.WELCOME).get("token", ""))


func _command(cmd: TurnCommand) -> Dictionary:
	return NetProtocol.stamp_turn(cmd.to_dict(), _game.round_index, _game.turn_number)


## An honest player can still use this server.
func _check_alive() -> void:
	check(Net.is_active() and Net.is_host(), "server is down")


# --- Joining -----------------------------------------------------------------------------

func test_bad_hellos_are_refused() -> void:
	await _open_server()
	Net.settings.max_strangers_per_address = 30
	for change: Dictionary in [
		{"version": 0}, {"version": 999}, {"version": 1.0}, {"content": "x"}, {"content": null}, {"game": []}, {"game": &"pen-fight"},
	]:
		var client := await _connect_client()
		var hello := _hello()
		hello.merge(change, true)
		client.send(NetProtocol.HELLO, hello)
		await wait_until(func() -> bool: return client.received(NetProtocol.REJECT) or client.received(NetProtocol.WELCOME), 200)
		check(client.received(NetProtocol.REJECT), "should refuse %s" % change)
		client.hang_up()
	check(not Net.lobby.seats[0].is_taken, "a refused client got a seat")
	var weird := await _connect_client()
	var hello := _hello(["no"], "text")
	hello["choice"] = {"name": 5, "pen": [], "skin": {}, "ready": "yes", "arena": NAN}
	weird.send(NetProtocol.HELLO, hello)
	check(await wait_until(weird.received.bind(NetProtocol.WELCOME), 200), "odd fields fall back to defaults")
	check(not Net.lobby.seats[0].is_ready and Catalog.get_pen(StringName(Net.lobby.seats[0].pen_id)) != null, "clean seat")
	_check_alive()
	_close_server()


func test_third_client_is_refused() -> void:
	await _open_server()
	await _start_match()
	var third := await _join()
	check(third.received(NetProtocol.REJECT), "third player should be refused")
	check(_is_aiming() and _results.is_empty(), "match goes on")
	_close_server()


func test_tickets() -> void:
	await _open_server()
	Net.ticket_secret = SECRET
	Net.settings.max_strangers_per_address = 30
	var now := int(Time.get_unix_time_from_system())
	var other_seat := _auth(0)
	other_seat["seat"] = 1
	for bad: Variant in [{}, "ticket", _auth(0, now - 1), other_seat, {"player_id": "p0", "seat": 0, "ticket": "%d.%s" % [FAR_FUTURE, "0".repeat(64)]}]:
		check((await _join("", bad)).received(NetProtocol.REJECT), "should refuse ticket %s" % str(bad).left(60))
	check((await _join("", _auth(1))).last(NetProtocol.WELCOME).get("seat") == 1, "ticket decides the seat")
	check((await _join("", _auth(1))).received(NetProtocol.REJECT), "reused ticket while its owner is here")
	_close_server()


func test_expired_ticket_with_good_token_returns() -> void:
	await _open_server()
	Net.ticket_secret = SECRET
	var pair := await _start_match([_auth(0), _auth(1)])
	pair[1].hang_up()
	check(await wait_until(func() -> bool: return Net.lobby.seats[1].peer_id == 0, 300), "drop noticed")
	var stale := _auth(1, int(Time.get_unix_time_from_system()) - 1)
	check((await _join("wrong token", stale)).received(NetProtocol.REJECT), "old ticket alone is not enough")
	var back := await _join(_token(pair[1]), stale)
	check(back.last(NetProtocol.WELCOME).has("start"), "session token must be enough to return")
	back.hang_up()
	await wait_until(func() -> bool: return Net.lobby.seats[1].peer_id == 0, 300)
	check((await _join("", _auth(1))).last(NetProtocol.WELCOME).has("start"), "a fresh ticket covers an app restart")
	_close_server()


func test_silent_connections_are_evicted() -> void:
	await _open_server()
	var pair := await _start_match()
	pair[1].hang_up()
	await wait_until(func() -> bool: return Net.lobby.seats[1].peer_id == 0, 300)
	for i in 12:
		await _connect_client()
	await wait_physics(20)
	var strangers: int = Net._peers.values().filter(func(info: Object) -> bool: return not info.is_greeted).size()
	check(strangers <= Net.settings.max_strangers_per_address, "%d silent connections kept" % strangers)
	check((await _join(_token(pair[1]))).last(NetProtocol.WELCOME).has("start"), "rival gets back in through the crowd")
	_close_server()


# --- Messages ------------------------------------------------------------------------------

func test_garbage_gets_a_client_kicked() -> void:
	await _open_server()
	var pair := await _start_match()
	pair[1].send_bytes(NetProtocol.AIM, PackedByteArray())
	pair[1].send_bytes(NetProtocol.AIM, PackedByteArray([27, 0, 0, 0, 255, 255, 255, 127]))
	pair[1].send(NetProtocol.CHOOSE, {"name": "x".repeat(5000)})
	pair[1].send(&"format_disk", {})
	pair[1].send(NetProtocol.STATE, {"s": {"phase": 5}})
	pair[1].send(NetProtocol.AIM, {"y": NAN, "w": INF, "s": "x"})
	pair[1].send(NetProtocol.AIM, {})
	pair[1].send(NetProtocol.PONG, {"t": "soon"})
	pair[1].send(NetProtocol.PONG, {"t": -9223372036854775807})
	pair[1].send(NetProtocol.HELLO, _hello())
	await wait_physics(30)
	check(_is_aiming() and _results.is_empty(), "a few bad messages change nothing")
	check(Net.get_seat_rtt_ms(1) <= Net.settings.silence_timeout * 1000.0, "forged round trip is capped")
	for i in 200:
		pair[1].send(NetProtocol.COMMAND, {"t": i})
	check(await wait_until(func() -> bool: return not _results.is_empty(), 300), "kicked mid-match is a forfeit")
	check_eq(_results[0]["winner_seat"], 0)
	check(pair[1].received(NetProtocol.REJECT), "the reason was sent")
	_check_alive()
	_close_server()


func test_commands_that_must_not_play() -> void:
	await _open_server()
	var pair := await _start_match()
	var pen: Vector3 = _game.pens[0].global_position
	var foe: Vector3 = _game.pens[1].global_position
	pair[1].send(NetProtocol.COMMAND, _command(TurnCommand.attack(0, 0.0, 1.0)))
	var props := _game.arena.find_children("*", "RigidBody3D", true, false)
	check(not props.is_empty(), "this test needs a table with a prop")
	var book: Vector3 = (props[0] as Node3D).global_position
	for spot: Vector3 in [Vector3(50, 0, 0), foe, book]:
		pair[0].send(NetProtocol.COMMAND, _command(TurnCommand.reposition(0, spot)))
	var old := TurnCommand.attack(0, 0.0, 1.0).to_dict()
	pair[0].send(NetProtocol.COMMAND, old)
	pair[0].send(NetProtocol.COMMAND, NetProtocol.stamp_turn(old.duplicate(), 0, 0))
	pair[0].send(NetProtocol.COMMAND, NetProtocol.stamp_turn(old.duplicate(), 0, 2))
	await wait_until(func() -> bool: return pair[0].count(NetProtocol.COMMAND_REJECTED) >= 6, 200)
	check_eq(pair[0].count(NetProtocol.COMMAND_REJECTED), 6, "refusals for seat 0")
	check_eq(pair[1].count(NetProtocol.COMMAND_REJECTED), 1, "refusals for seat 1")
	check(_is_aiming() and _game.turn_number == 1 and _game.current_player == 0, "still the first turn")
	check(_game.pens[0].global_position.distance_to(pen) < 0.05, "pen has not moved")
	_close_server()


func test_duplicates_play_once() -> void:
	await _open_server()
	var pair := await _start_match()
	var shot := _command(TurnCommand.attack(0, _game.get_yaw_to_opponent(0) + PI * 0.5, 0.1))
	var launches := [0]
	var on_launch := func(_seat: int, _power: float) -> void: launches[0] += 1
	Events.pen_launched.connect(on_launch)
	for i in 5:
		pair[0].send(NetProtocol.COMMAND, shot)
	await wait_until(func() -> bool: return _game.turn_number == 2 and _is_aiming(), 1500)
	pair[0].send(NetProtocol.COMMAND, shot)
	await wait_physics(20)
	Events.pen_launched.disconnect(on_launch)
	check_eq(launches[0], 1, "launches")
	check_eq(_game.current_player, 1, "turn moved on once")
	_close_server()


func test_resync_spam_does_not_starve_the_opponent() -> void:
	await _open_server()
	var pair := await _start_match()
	pair[0].send(NetProtocol.COMMAND, _command(TurnCommand.attack(0, _game.get_yaw_to_opponent(0), 0.6)))
	pair[1].inbox.clear()
	pair[0].inbox.clear()
	var until := Time.get_ticks_msec() + 700
	while Time.get_ticks_msec() < until:
		pair[0].send(NetProtocol.RESYNC, {})
		await wait_physics(3)
	check(pair[1].count(NetProtocol.SNAPSHOT) >= 10, "opponent got %d updates" % pair[1].count(NetProtocol.SNAPSHOT))
	check(_results.is_empty(), "resyncs below the rate limit are no crime")
	_close_server()


func test_lobby_spam() -> void:
	await _open_server()
	var one := await _join()
	var two := await _join()
	for i in 15:
		one.send(NetProtocol.CHOOSE, {"ready": i % 2 == 0, "name": "\n\t"})
		one.send(NetProtocol.CHOOSE, {"ready": false, "arena": "no_such", "pen": "x".repeat(400)})
	two.send(NetProtocol.BYE, {})
	await wait_until(func() -> bool: return not Net.lobby.seats[1].is_taken, 200)
	check(Net.stage == Net.Stage.LOBBY and Net.lobby.seats[0].is_taken and not Net.lobby.seats[1].is_taken, "one left")
	check(not (await _join()).received(NetProtocol.REJECT), "the free seat can be taken again")
	_close_server()


# --- Leaving and returning -----------------------------------------------------------------

func test_both_drop_and_one_returns() -> void:
	await _open_server()
	Net.settings.reconnect_grace = 1.5
	var pair := await _start_match()
	pair[0].hang_up()
	pair[1].hang_up()
	await wait_until(func() -> bool: return Net.lobby.seats[0].peer_id == 0 and Net.lobby.seats[1].peer_id == 0, 300)
	var back := await _join(_token(pair[1]))
	check(back.last(NetProtocol.WELCOME).has("start"), "one is back")
	check(await wait_until(func() -> bool: return not _results.is_empty(), 600), "grace ran out for the other")
	check(_results[0]["winner_seat"] == 1 and _results[0]["forfeit"], "the one who came back wins")
	_check_alive()
	_close_server()


func test_leaving_while_the_other_is_held() -> void:
	await _open_server()
	var pair := await _start_match()
	pair[1].hang_up()
	await wait_until(func() -> bool: return Net.lobby.seats[1].peer_id == 0, 300)
	pair[0].send(NetProtocol.BYE, {})
	check(await wait_until(func() -> bool: return not _results.is_empty(), 200), "match ended")
	check_eq(_results[0]["winner_seat"], 1, "walking out loses, even against a dropped player")
	var late := await _join(_token(pair[1]))
	check_eq(NetProtocol.get_dict(late.last(NetProtocol.REJECT), "result").get("winner"), 1, "latecomer is told the result")
	_close_server()


func test_drops_share_one_grace_budget() -> void:
	await _open_server()
	Net.settings.max_reconnects = 2
	var pair := await _start_match()
	var token := _token(pair[0])
	var client := pair[0]
	for i in 3:
		client.hang_up()
		await wait_until(func() -> bool: return Net.lobby.seats[0].peer_id == 0, 300)
		if i < 2:
			client = await _join(token)
			check(_is_aiming() and _game.turn_time_left > 0.0, "return %d keeps the turn" % i)
	check(await wait_until(func() -> bool: return not _results.is_empty(), 200), "the third drop is a forfeit")
	check_eq(_results[0]["winner_seat"], 1)
	_close_server()


func test_clocks_stand_still_while_waiting() -> void:
	await _open_server()
	Config.rules.turn_time = 1.0
	Net.settings.return_turn_time = 0.8
	var pair := await _start_match()
	pair[0].hang_up()
	await wait_until(func() -> bool: return Net.lobby.seats[0].peer_id == 0, 300)
	var held := _game.turn_time_left
	await wait_physics(240)
	check(_game.is_mode_clock_held, "a timed mode's clock waits too")
	check(_is_aiming() and _game.turn_number == 1, "no timeout while the player is away")
	check_near(_game.turn_time_left, held, 0.05, "timer")
	await _join(_token(pair[0]))
	check(_game.turn_time_left > 0.6, "time to look before the shot fires, got %f" % _game.turn_time_left)
	_close_server()


func test_slow_players_get_their_travel_time() -> void:
	await _open_server()
	Config.rules.turn_time = 5.0
	var pair := await _start_match()
	Net._peers[Net.lobby.seats[1].peer_id].rtt_ms = 400.0
	pair[0].send(NetProtocol.COMMAND, _command(TurnCommand.reposition(0, _game.pens[0].global_position)))
	await wait_until(func() -> bool: return _game.current_player == 1, 200)
	check(_game.turn_time_left > 5.4 and _game.turn_time_left <= 5.5, "400 ms player got %f" % _game.turn_time_left)
	Net._peers[Net.lobby.seats[1].peer_id].rtt_ms = 8000.0
	_game._begin_turn(1)
	check(_game.turn_time_left <= 6.0, "claiming a huge delay is capped, got %f" % _game.turn_time_left)
	check(pair[1].last(NetProtocol.STATE)["s"]["time"] <= 5.0, "players see the normal timer")
	_close_server()


func test_afk_forfeits() -> void:
	await _open_server()
	Net.settings.afk_timeouts_to_forfeit = 1
	Config.rules.turn_time = 0.2
	Config.rules.no_knockout_turns = 1
	await _start_match()
	check(await wait_until(func() -> bool: return not _results.is_empty(), 600), "AFK ends the match")
	check(_results[0]["winner_seat"] == 1 and _results[0]["forfeit"], "the sleeper loses")
	_close_server()


func test_leaving_after_the_deciding_point() -> void:
	await _open_server()
	Config.rules.round_end_delay = 2.0
	var pair := await _start_match()
	_game.scores = PackedInt32Array([_game.rules.rounds_to_win, 0])
	_game._set_phase(MatchController.Phase.ROUND_END)
	pair[0].send(NetProtocol.BYE, {})
	check(await wait_until(func() -> bool: return not _results.is_empty(), 200), "match ended")
	check(_results[0]["winner_seat"] == 0 and not _results[0]["forfeit"], "the winner stays the winner")
	_close_server()


func test_single_match_server_never_starts_a_second() -> void:
	await _open_server()
	Net.is_single_match = true
	var pair := await _start_match()
	pair[1].send(NetProtocol.BYE, {})
	await wait_until(func() -> bool: return not _results.is_empty(), 200)
	check((await _join()).received(NetProtocol.REJECT), "no new players afterwards")
	pair[0].send(NetProtocol.CHOOSE, {"ready": true})
	await wait_physics(20)
	check(Net.stage == Net.Stage.LOBBY and _results.size() == 1, "no second match")
	_close_server()


func test_leaving_before_the_match_scene_is_ready() -> void:
	await _open_server()
	var started: Array[MatchConfig] = []
	Net.match_launcher = func(config: MatchConfig) -> void: started.append(config)
	var pair: Array[RawNetClient] = [await _join(), await _join()]
	for client in pair:
		client.send(NetProtocol.CHOOSE, {"ready": true})
	await wait_until(func() -> bool: return not started.is_empty(), 200)
	pair[1].send(NetProtocol.BYE, {})
	await wait_until(func() -> bool: return Net.lobby.seats[1].peer_id == 0, 200)
	_game = BareMatch.start(self, started[0])
	check(await wait_until(func() -> bool: return not _results.is_empty(), 200), "the early leaver forfeits")
	check_eq(_results[0]["winner_seat"], 0)
	_close_server()


func test_host_closing_mid_match_says_goodbye() -> void:
	await _open_server()
	var pair := await _start_match()
	Net.leave()
	check(await wait_until(func() -> bool: return pair[0].received(NetProtocol.BYE) and pair[1].received(NetProtocol.BYE), 200), "goodbye")
	check_eq(pair[0].last(NetProtocol.BYE).get("gave_up"), false, "a server restart has no winner")
	_close_server()


# --- Rules reaching clients ------------------------------------------------------------------

func _event_names(client: RawNetClient) -> Array:
	return client.inbox.filter(func(m: Array) -> bool: return m[0] == NetProtocol.EVENT).map(
			func(m: Array) -> Array: return [String(m[1]["e"]), m[1]["a"]])


func test_rescue_and_double_ring_out_reach_both() -> void:
	await _open_server()
	var pair := await _start_match()
	# Turn 1 is protected: both pens over the edge come back.
	for protected: bool in [true, false]:
		_game.is_knockout_protected = protected
		for pen in _game.pens:
			pen.ring_out.emit(pen)
			pen.fell.emit(pen)
		var expected := "pen_rescued" if protected else "round_ended"
		await wait_until(func() -> bool:
			return pair.all(func(c: RawNetClient) -> bool:
				return _event_names(c).any(func(e: Array) -> bool: return e[0] == expected)), 900)
		if protected:
			await wait_until(_is_aiming, 1500)
	for client in pair:
		var names := _event_names(client)
		check_eq(names.filter(func(e: Array) -> bool: return e[0] == "pen_rescued").size(), 2, "rescues")
		var ended := names.filter(func(e: Array) -> bool: return e[0] == "round_ended")
		check(ended.size() == 1 and ended[0][1][0] == -1, "same-tick double ring-out is a draw: %s" % str(ended))
	check(_event_names(pair[0]) == _event_names(pair[1]), "both clients saw the same story")
	_close_server()
