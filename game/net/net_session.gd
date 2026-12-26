extends Node
## Autoload "Net": the multiplayer session. Hosts or joins, runs the lobby, starts the
## match on every device, watches the connection, and lets dropped players return.
## The match itself is mirrored by MatchNetSync, which this adds to every network match.
##
## Host-authoritative: one device (a phone on the LAN, or the dedicated server) simulates;
## the others only send wishes. Everything a client sends is treated as hostile until
## checked: size, rate, type, seat (from its connection, never from the message), values.

## Someone took a seat (host side).
signal peer_joined
## We joined a host and have a seat.
signal connected
## We could not join; the reason is in last_error.
signal connection_failed
## The session is over; the reason is in last_error (empty when we left ourselves).
signal disconnected
## Names, pens, ready flags or arena changed.
signal lobby_changed
## Mid-match: a seat lost its player. can_return = a reconnect grace period is running.
signal seat_dropped(seat: int, can_return: bool)
## Mid-match: the player is back in their seat.
signal seat_returned(seat: int)
## Client: our own connection broke / was restored during a match.
signal reconnecting
signal resumed
## Match traffic for MatchNetSync. seat is the sender's (-1 = the host).
signal match_message(seat: int, type: StringName, body: Variant, received_ms: int)
## Host: final result {winner_seat, scores, rounds, duration_s, forfeit}.
signal match_finished(result: Dictionary)

enum Stage { OFFLINE, CONNECTING, LOBBY, IN_MATCH, RECONNECTING }

const DEFAULT_PORT := 7777
const HOST_PEER := 1
const LOBBY_SCENE := "res://game/net/lobby_screen.tscn"
const MATCH_SCENE := "res://game/match_view/match.tscn"
const SETTINGS_PATH := "res://game/net/net_settings.tres"
## Spare connections, so a returning player can knock while their dead link still counts.
## Far more than needed, so junk connections cannot fill the server before they are evicted.
const SPARE_CONNECTIONS := 30
const TOKEN_BYTES := 16
## How long a refused client stays connected so the reason can reach it.
const KICK_DELAY_MS := 1000
const RTT_SMOOTHING := 0.2
## After leaving, the old connection lingers until the other side has read the goodbye and hung
## up, but at most this long. A phone that is busy loading a match reads nothing for a while.
const FAREWELL_MAX_MS := 3000
## The same when the app itself is being closed: the window must not hang.
const FAREWELL_ON_QUIT_MS := 300


## What the host remembers about one connection.
class PeerInfo:
	var joined_ms: int = 0
	var last_seen_ms: int = 0
	var rtt_ms: float = 0.0
	var is_greeted: bool = false
	var address: String = ""
	## Set when refused: the connection is cut at this time and ignored until then.
	var kick_at_ms: int = 0
	var strikes: int = 0
	var limiter: NetRateLimiter


var settings: NetSettings
var stage: Stage = Stage.OFFLINE
var lobby := LobbyState.new()
## Seat played on this device: 0, 1, or -1 (offline or dedicated server).
var local_seat: int = -1
## Port of the current or last session.
var port: int = DEFAULT_PORT
## Human-readable reason for the last failure or disconnect.
var last_error: String = ""
## true on the headless dedicated server (both seats are remote).
var is_dedicated: bool = false
## Client: the last session ended because the hosting player walked out (not a server restart).
var host_gave_up: bool = false
## When set, called with the MatchConfig instead of opening the normal match scene.
var match_launcher: Callable
## Who plays the local seat; automated tests put a bot here.
var local_controller: StringName = MatchConfig.CONTROLLER_HUMAN
## Dedicated server started by a backend: joining needs a valid ticket.
var ticket_secret: String = ""
## Client: {player_id, seat, ticket} handed out by the backend. Empty for LAN play.
var join_auth: Dictionary = {}
## Host: true = play one match, then accept no more players or matches (a server that was
## started for one match must not begin a second one while it reports the first).
var is_single_match: bool = false
## Client: {winner, scores} of a match that was decided while we were away. Empty otherwise.
var missed_result: Dictionary = {}

var _transport: NetTransport
## The previous connection while its goodbye is travelling.
var _farewell_peer: MultiplayerPeer
var _farewell_until_ms: int = 0
var _farewell_listeners: int = 0
var _conditioner := NetConditioner.new()
var _content_hash: String = ""
var _choice: Dictionary = {}
var _peers: Dictionary[int, PeerInfo] = {}
var _address: String = ""
var _token: String = ""
var _host_seen_ms: int = 0
var _host_rtt_ms: float = 0.0
var _next_ping_ms: int = 0
var _attempt_deadline_ms: int = 0
var _reconnect_deadline_ms: int = 0
var _start_message: Dictionary = {}
var _match_config: MatchConfig
var _sync: MatchNetSync
## Match messages that arrived before the match scene finished loading.
var _pending: Array[Array] = []
## Host: seat -> can_return, for players who dropped before the match scene was ready.
var _early_drops: Dictionary[int, bool] = {}
## Host: the last decided match, for players who come back too late: {tokens, winner, scores}.
var _last_match: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings = load(SETTINGS_PATH) if ResourceLoader.exists(SETTINGS_PATH) else NetSettings.new()
	_conditioner.lag_ms = maxi(Config.get_arg("net-lag-ms", "0").to_int(), 0)
	_conditioner.loss_percent = clampf(Config.get_arg("net-loss", "0").to_float(), 0.0, 100.0)
	NetLog.enabled = Config.has_arg("server") or Config.has_arg("net-log")
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_host)
	multiplayer.connection_failed.connect(_on_attempt_failed)
	multiplayer.server_disconnected.connect(_on_host_lost)
	Events.match_started.connect(_on_match_started)
	get_tree().scene_changed.connect(_on_scene_changed)
	if NetAutopilot.is_requested():
		add_child(NetAutopilot.new())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_active():
		leave()
		OS.delay_msec(FAREWELL_ON_QUIT_MS)
		_finish_farewell()


# --- Public API -------------------------------------------------------------------

## Opens a game others can join. dedicated = nobody plays on this device.
## bind_address limits who can reach it ("127.0.0.1" = this device only).
func host(p_port: int = DEFAULT_PORT, dedicated: bool = false, bind_address: String = "*") -> Error:
	leave()
	# The port may be the one we just left.
	_finish_farewell()
	port = p_port
	_transport = _make_transport()
	var peer := _transport.open_host(port, LobbyState.SEAT_COUNT + SPARE_CONNECTIONS, bind_address)
	if peer == null:
		last_error = "Could not open port %d." % port
		NetLog.event("host_failed", {"port": port, "error": error_string(_transport.last_error)})
		return _transport.last_error
	last_error = ""
	is_dedicated = dedicated
	_content_hash = NetContentHash.compute()
	lobby = LobbyState.new()
	lobby.arena_id = String(Catalog.default_arena().id)
	if not dedicated:
		local_seat = lobby.claim(HOST_PEER)
		lobby.apply_choice(local_seat, _choice)
	multiplayer.multiplayer_peer = peer
	stage = Stage.LOBBY
	NetLog.event("hosting", {"port": port, "bind": bind_address, "dedicated": dedicated, "content": _content_hash})
	lobby_changed.emit()
	return OK


## Joins a host. Listen to `connected` / `connection_failed` for the outcome.
func join(address: String, p_port: int = DEFAULT_PORT) -> Error:
	leave()
	host_gave_up = false
	missed_result = {}
	_address = address.strip_edges()
	port = p_port
	_content_hash = NetContentHash.compute()
	stage = Stage.CONNECTING
	var error := _open_connection(settings.connect_timeout)
	if error != OK:
		stage = Stage.OFFLINE
		last_error = "That address does not work."
	return error


## Ends the session and tells the other side goodbye. Safe to call any time.
func leave() -> void:
	if not is_active():
		return
	if is_host():
		_broadcast(NetProtocol.BYE, {"gave_up": not is_dedicated})
	elif stage != Stage.CONNECTING and stage != Stage.RECONNECTING:
		_send(HOST_PEER, NetProtocol.BYE, {}, true, true)
	_transport.flush(multiplayer.multiplayer_peer)
	if stage == Stage.LOBBY or stage == Stage.IN_MATCH:
		_finish_farewell()
		_farewell_peer = multiplayer.multiplayer_peer
		_farewell_until_ms = Time.get_ticks_msec() + FAREWELL_MAX_MS
		_farewell_listeners = multiplayer.get_peers().size()
		_farewell_peer.peer_disconnected.connect(func(_id: int) -> void: _farewell_listeners -= 1)
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	last_error = ""
	_end_session()


func is_active() -> bool:
	return stage != Stage.OFFLINE


func is_host() -> bool:
	return is_active() and stage != Stage.CONNECTING and stage != Stage.RECONNECTING and multiplayer.is_server()


## Average round trip to the other side in milliseconds (0 while unknown).
func get_rtt_ms() -> int:
	if not is_host():
		return roundi(_host_rtt_ms)
	var worst := 0.0
	for info: PeerInfo in _peers.values():
		worst = maxf(worst, info.rtt_ms)
	return roundi(worst)


## This player's lobby choices: any of name, pen, skin, ready, arena (arena: room owner only).
func set_choice(changes: Dictionary) -> void:
	_choice.merge(changes, true)
	if stage != Stage.LOBBY or is_dedicated:
		return
	if is_host():
		lobby.apply_choice(local_seat, _choice)
		_publish_lobby()
	else:
		_send(HOST_PEER, NetProtocol.CHOOSE, _choice)


## Client -> host.
func send_to_host(type: StringName, body: Dictionary, reliable: bool = true) -> void:
	if stage == Stage.LOBBY or stage == Stage.IN_MATCH:
		_send(HOST_PEER, type, body, reliable)


## Host -> one seat, or every remote seat when seat is -1. except_seat is skipped.
func send_to_seats(type: StringName, body: Variant, reliable: bool = true, seat: int = -1, except_seat: int = -1) -> void:
	for i in LobbyState.SEAT_COUNT:
		var peer_id := lobby.seats[i].peer_id
		if peer_id > HOST_PEER and i != except_seat and (seat == -1 or seat == i):
			_send(peer_id, type, body, reliable)


## Host: called by MatchNetSync when the match is decided. Everybody returns to the lobby.
func finish_match(result: Dictionary) -> void:
	if stage != Stage.IN_MATCH:
		return
	NetLog.event("match_finished", result)
	stage = Stage.LOBBY
	_last_match = {
		"tokens": lobby.seats.map(func(s: LobbyState.Seat) -> String: return s.token),
		"winner": result["winner_seat"], "scores": result["scores"],
	}
	for i in LobbyState.SEAT_COUNT:
		if lobby.seats[i].is_taken and lobby.seats[i].peer_id == LobbyState.NO_PEER:
			lobby.release(i)
	lobby.clear_ready()
	_choice["ready"] = false
	_publish_lobby()
	match_finished.emit(result)


## Host: players who dropped before MatchNetSync existed, as seat -> can_return. Asking clears it.
func take_early_drops() -> Dictionary[int, bool]:
	var drops := _early_drops
	_early_drops = {}
	return drops


## Host: smoothed round trip to the player in this seat, in milliseconds (0 while unknown).
func get_seat_rtt_ms(seat: int) -> float:
	var info: PeerInfo = _peers.get(lobby.seats[seat].peer_id)
	return info.rtt_ms if info else 0.0


## Client: the host reported the end of the match.
func note_match_over() -> void:
	if stage == Stage.IN_MATCH:
		stage = Stage.LOBBY
	_choice["ready"] = false


## Testing: cuts the connection without a goodbye, like walking into a lift.
func debug_drop_connection() -> void:
	if stage == Stage.IN_MATCH and not is_host():
		_close_connection()
		_on_host_lost()


# --- Session internals --------------------------------------------------------------

func _make_transport() -> NetTransport:
	return NetTransport.create(StringName(Config.get_arg("transport", String(NetTransport.ENET))))


func _open_connection(timeout: float) -> Error:
	_transport = _make_transport()
	var peer := _transport.open_client(_address, port)
	if peer == null:
		return _transport.last_error
	multiplayer.multiplayer_peer = peer
	_attempt_deadline_ms = Time.get_ticks_msec() + int(timeout * 1000.0)
	return OK


func _close_connection() -> void:
	_conditioner.clear()
	_peers.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


## true while a goodbye is still travelling; do not end the process before it is false.
func is_saying_goodbye() -> bool:
	return _farewell_peer != null


func _finish_farewell() -> void:
	if _farewell_peer:
		_farewell_peer.close()
	_farewell_peer = null


func _end_session() -> void:
	var old_stage := stage
	stage = Stage.OFFLINE
	_close_connection()
	lobby = LobbyState.new()
	local_seat = -1
	is_dedicated = false
	_token = ""
	_choice["ready"] = false
	_pending.clear()
	_early_drops.clear()
	_last_match = {}
	_sync = null
	NetLog.event("session_closed", {"reason": last_error})
	if old_stage == Stage.CONNECTING:
		connection_failed.emit()
	else:
		disconnected.emit()


func _fail(reason: String) -> void:
	if not is_active():
		return
	last_error = reason
	_end_session()


func _process(_delta: float) -> void:
	_conditioner.poll()
	if _farewell_peer:
		_farewell_peer.poll()
		if _farewell_listeners <= 0 or Time.get_ticks_msec() >= _farewell_until_ms:
			_finish_farewell()
	if stage == Stage.OFFLINE:
		return
	var now := Time.get_ticks_msec()
	match stage:
		Stage.CONNECTING:
			if now > _attempt_deadline_ms:
				_fail("No answer from %s." % _address)
		Stage.RECONNECTING:
			_tick_reconnect(now)
		_:
			_tick_heartbeat(now)


func _tick_heartbeat(now: int) -> void:
	var silence_ms := int(settings.silence_timeout * 1000.0)
	var ping_due := now >= _next_ping_ms
	if ping_due:
		_next_ping_ms = now + int(settings.ping_interval * 1000.0)
	if not is_host():
		if now - _host_seen_ms > silence_ms:
			_on_host_lost()
		elif ping_due:
			_send(HOST_PEER, NetProtocol.PING, {"t": now}, false)
		return
	var hello_timeout := settings.hello_timeout_in_match if stage == Stage.IN_MATCH else settings.hello_timeout
	for peer_id: int in _peers.keys():
		var info := _peers[peer_id]
		var is_mute := not info.is_greeted and now - info.joined_ms > int(hello_timeout * 1000.0)
		if (info.kick_at_ms > 0 and now >= info.kick_at_ms) or is_mute or now - info.last_seen_ms > silence_ms:
			_cut(peer_id)
		elif ping_due and info.is_greeted:
			_send(peer_id, NetProtocol.PING, {"t": now}, false)


func _cut(peer_id: int) -> void:
	NetLog.event("peer_cut", {"peer": peer_id, "silent_ms": Time.get_ticks_msec() - _peers[peer_id].last_seen_ms})
	multiplayer.multiplayer_peer.disconnect_peer(peer_id)
	_on_peer_disconnected(peer_id)


# --- Wire ----------------------------------------------------------------------------

## body is a Dictionary, or a PackedByteArray that is already packed (snapshots).
func _send(peer_id: int, type: StringName, body: Variant, reliable: bool = true, skip_conditioner: bool = false) -> void:
	var bytes: PackedByteArray = body if body is PackedByteArray else var_to_bytes(body)
	if _conditioner.is_active() and not is_host() and not skip_conditioner:
		_conditioner.push(_transmit.bind(peer_id, type, bytes, reliable), reliable)
	else:
		_transmit(peer_id, type, bytes, reliable)


func _transmit(peer_id: int, type: StringName, bytes: PackedByteArray, reliable: bool) -> void:
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED \
			or not multiplayer.get_peers().has(peer_id):
		return
	if reliable:
		_receive_reliable.rpc_id(peer_id, type, bytes)
	else:
		_receive_unreliable.rpc_id(peer_id, type, bytes)


func _broadcast(type: StringName, body: Variant) -> void:
	send_to_seats(type, body)


@rpc("any_peer", "call_remote", "reliable", 1)
func _receive_reliable(type: StringName, bytes: PackedByteArray) -> void:
	_receive(multiplayer.get_remote_sender_id(), type, bytes, true)


## Ordering is handled by sequence numbers, so late packets never block newer ones.
@rpc("any_peer", "call_remote", "unreliable", 2)
func _receive_unreliable(type: StringName, bytes: PackedByteArray) -> void:
	_receive(multiplayer.get_remote_sender_id(), type, bytes, false)


func _receive(sender: int, type: StringName, bytes: PackedByteArray, reliable: bool) -> void:
	if is_host():
		_handle_from_client(sender, type, bytes)
	elif sender != HOST_PEER:
		return
	elif _conditioner.is_active():
		_conditioner.push(_handle_from_host.bind(type, bytes), reliable)
	else:
		_handle_from_host(type, bytes)


# --- Host side -------------------------------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	if not is_host():
		return
	var info := PeerInfo.new()
	info.joined_ms = Time.get_ticks_msec()
	info.last_seen_ms = info.joined_ms
	info.limiter = NetRateLimiter.new(settings.rate_limit_per_second, settings.rate_limit_burst, info.joined_ms)
	info.address = _transport.get_peer_address(multiplayer.multiplayer_peer, peer_id)
	_peers[peer_id] = info
	NetLog.event("peer_connected", {"peer": peer_id})
	_evict_strangers(info.address)


## Connections that never introduced themselves make room for new ones, oldest first, so
## nobody can fill the server with silent connections and lock a returning player out.
func _evict_strangers(address: String) -> void:
	var strangers := _peers.keys().filter(func(id: int) -> bool: return not _peers[id].is_greeted)
	var neighbours := strangers.filter(func(id: int) -> bool: return _peers[id].address == address)
	# Dictionaries keep insertion order, so the first entry is the oldest connection.
	if neighbours.size() > settings.max_strangers_per_address:
		_cut.call_deferred(neighbours[0])
	elif strangers.size() > settings.max_strangers:
		_cut.call_deferred(strangers[0])


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host() or not _peers.has(peer_id):
		return
	_peers.erase(peer_id)
	_vacate(peer_id, true)


## Empties a seat in the lobby, or holds it for a returning player during a match.
func _vacate(peer_id: int, can_return: bool) -> void:
	var seat := lobby.seat_of(peer_id)
	if seat < 0:
		return
	NetLog.event("player_left", {"peer": peer_id, "seat": seat, "can_return": can_return})
	if stage == Stage.IN_MATCH:
		lobby.seats[seat].peer_id = LobbyState.NO_PEER
		if _has_sync():
			seat_dropped.emit(seat, can_return)
		else:
			_early_drops[seat] = can_return
	else:
		lobby.release(seat)
		_publish_lobby()


func _handle_from_client(peer_id: int, type: StringName, bytes: PackedByteArray) -> void:
	var info: PeerInfo = _peers.get(peer_id)
	if info == null or info.kick_at_ms > 0:
		return
	var now := Time.get_ticks_msec()
	info.last_seen_ms = now
	if not info.limiter.allow(now):
		_strike(peer_id, "flood")
		return
	if bytes.size() > settings.max_client_message_bytes or not NetProtocol.CLIENT_MESSAGES.has(type):
		_strike(peer_id, "bad_message")
		return
	var body: Variant = NetProtocol.decode(bytes)
	if body == null:
		_strike(peer_id, "malformed")
		return
	if type == NetProtocol.HELLO:
		_on_hello(peer_id, body)
		return
	if not info.is_greeted:
		_strike(peer_id, "no_hello")
		return
	var seat := lobby.seat_of(peer_id)
	match type:
		NetProtocol.PING:
			_send(peer_id, NetProtocol.PONG, body, false)
		NetProtocol.PONG:
			info.rtt_ms = _smooth_rtt(info.rtt_ms, body, now)
		NetProtocol.BYE:
			info.kick_at_ms = now
			_vacate(peer_id, false)
		NetProtocol.CHOOSE:
			if stage == Stage.LOBBY:
				lobby.apply_choice(seat, body)
				_publish_lobby()
		_:
			_deliver_match_message(seat, type, body, now)


## Counts a rejected message; too many get the client kicked.
func _strike(peer_id: int, reason: String) -> void:
	var info := _peers[peer_id]
	info.strikes += 1
	if info.strikes == 1:
		NetLog.event("message_dropped", {"peer": peer_id, "reason": reason})
	if info.strikes >= settings.strikes_to_kick:
		NetLog.event("peer_kicked", {"peer": peer_id, "reason": reason, "strikes": info.strikes})
		_refuse(peer_id, "Kicked: too many invalid messages.")
		_vacate(peer_id, false)


## MatchNetSync reports commands that could not have come from an honest client.
func report_bad_command(seat: int) -> void:
	var peer_id := lobby.seats[seat].peer_id
	if _peers.has(peer_id):
		_strike(peer_id, "bad_command")


func _refuse(peer_id: int, reason: String, result: Dictionary = {}) -> void:
	_send(peer_id, NetProtocol.REJECT, {"reason": reason, "result": result})
	_peers[peer_id].kick_at_ms = Time.get_ticks_msec() + KICK_DELAY_MS


func _on_hello(peer_id: int, hello: Dictionary) -> void:
	var info := _peers[peer_id]
	if info.is_greeted:
		_strike(peer_id, "repeated_hello")
		return
	var auth := NetProtocol.get_dict(hello, "auth")
	var reason := NetProtocol.check_hello(hello, _content_hash)
	# The session token comes first: it alone proves who this is, however old the ticket got.
	if reason == "" and _handle_known_token(peer_id, hello.get("token")):
		return
	if reason == "" and ticket_secret != "":
		reason = NetTicket.check(ticket_secret, NetLog.match_id, auth, int(Time.get_unix_time_from_system()))
	if reason == "" and is_single_match and not _last_match.is_empty():
		reason = "The match is already over."
	var wanted_seat: int = auth["seat"] if reason == "" and ticket_secret != "" else -1
	var seat := -1
	if reason == "":
		if stage == Stage.IN_MATCH and wanted_seat >= 0 and lobby.seats[wanted_seat].is_taken:
			# A valid ticket for this seat covers an app restart, where the token is gone.
			_welcome_back(peer_id, wanted_seat)
			return
		if stage == Stage.LOBBY:
			seat = lobby.claim(peer_id, wanted_seat)
		if seat < 0:
			reason = "This match is already full."
	if reason != "":
		NetLog.event("join_refused", {"peer": peer_id, "reason": reason})
		_refuse(peer_id, reason)
		return
	info.is_greeted = true
	lobby.seats[seat].token = Crypto.new().generate_random_bytes(TOKEN_BYTES).hex_encode()
	lobby.apply_choice(seat, NetProtocol.get_dict(hello, "choice"))
	NetLog.event("player_joined", {"peer": peer_id, "seat": seat, "name": lobby.seats[seat].player_name})
	_send(peer_id, NetProtocol.WELCOME, {"seat": seat, "token": lobby.seats[seat].token, "lobby": lobby.to_dict()})
	peer_joined.emit()
	_publish_lobby()


## A returning player: back into the running match, or told how it ended if they are too
## late. Returns false when the token means nothing here.
func _handle_known_token(peer_id: int, token: Variant) -> bool:
	if not token is String or token == "":
		return false
	if stage == Stage.IN_MATCH:
		var seat := lobby.seat_for_token(token)
		if seat >= 0:
			_welcome_back(peer_id, seat)
		return seat >= 0
	if _last_match.is_empty() or not (_last_match["tokens"] as Array).has(token):
		return false
	NetLog.event("join_refused", {"peer": peer_id, "reason": "match is over"})
	_refuse(peer_id, "The match is already over.", {"winner": _last_match["winner"], "scores": _last_match["scores"]})
	return true


func _welcome_back(peer_id: int, seat: int) -> void:
	var old_peer := lobby.seats[seat].peer_id
	if _peers.has(old_peer):
		_peers[old_peer].kick_at_ms = Time.get_ticks_msec()
	lobby.seats[seat].peer_id = peer_id
	_peers[peer_id].is_greeted = true
	NetLog.event("player_returned", {"peer": peer_id, "seat": seat})
	_send(peer_id, NetProtocol.WELCOME, {
		"seat": seat, "token": lobby.seats[seat].token, "lobby": lobby.to_dict(), "start": _start_message,
	})
	_early_drops.erase(seat)
	seat_returned.emit(seat)


func _publish_lobby() -> void:
	_broadcast(NetProtocol.LOBBY, lobby.to_dict())
	lobby_changed.emit()
	if stage == Stage.LOBBY and lobby.all_ready() and not (is_single_match and not _last_match.is_empty()):
		_start_message = NetMatchSetup.make_start_message(lobby, randi())
		_broadcast(NetProtocol.START, _start_message)
		_launch_match()


# --- Client side -----------------------------------------------------------------------

func _on_connected_to_host() -> void:
	_host_seen_ms = Time.get_ticks_msec()
	# The line works, so give a slow connection time to answer before trying again.
	_attempt_deadline_ms = _host_seen_ms + int(settings.connect_timeout * 1000.0)
	_send(HOST_PEER, NetProtocol.HELLO, NetProtocol.make_hello(_choice, _content_hash, _token, join_auth))


func _on_attempt_failed() -> void:
	if stage == Stage.CONNECTING:
		_fail.call_deferred("Could not reach %s." % _address)


func _on_host_lost() -> void:
	match stage:
		Stage.IN_MATCH:
			stage = Stage.RECONNECTING
			_reconnect_deadline_ms = Time.get_ticks_msec() + int(settings.reconnect_grace * 1000.0)
			_attempt_deadline_ms = 0
			NetLog.event("connection_lost", {"seat": local_seat})
			reconnecting.emit()
		Stage.LOBBY, Stage.CONNECTING:
			_fail.call_deferred("Lost the connection to the host.")


func _tick_reconnect(now: int) -> void:
	if now > _reconnect_deadline_ms:
		_fail("Lost the connection to the host.")
	elif now > _attempt_deadline_ms:
		_close_connection()
		if _open_connection(settings.reconnect_interval) != OK:
			_attempt_deadline_ms = now + int(settings.reconnect_interval * 1000.0)


func _handle_from_host(type: StringName, bytes: PackedByteArray) -> void:
	var now := Time.get_ticks_msec()
	_host_seen_ms = now
	var body: Variant = NetSnapshot.decode(bytes) if type == NetProtocol.SNAPSHOT else NetProtocol.decode(bytes)
	if body == null or not is_active():
		return
	match type:
		NetProtocol.WELCOME:
			_on_welcome(body)
		NetProtocol.REJECT:
			missed_result = NetProtocol.get_dict(body, "result")
			_fail.call_deferred(str(body.get("reason", "The host said no.")))
		NetProtocol.LOBBY:
			lobby = LobbyState.from_dict(body)
			lobby_changed.emit()
		NetProtocol.START:
			if stage == Stage.LOBBY:
				_start_message = body
				_launch_match()
		NetProtocol.PING:
			_send(HOST_PEER, NetProtocol.PONG, body, false)
		NetProtocol.PONG:
			_host_rtt_ms = _smooth_rtt(_host_rtt_ms, body, now)
		NetProtocol.BYE:
			host_gave_up = body.get("gave_up") == true
			_fail.call_deferred("The host closed the game.")
		_:
			_deliver_match_message(-1, type, body, now)


func _on_welcome(body: Dictionary) -> void:
	var was_reconnecting := stage == Stage.RECONNECTING
	if not was_reconnecting and stage != Stage.CONNECTING:
		return
	if not body.get("seat") is int or not body["seat"] in range(LobbyState.SEAT_COUNT):
		_fail.call_deferred("The host sent an answer this game does not understand.")
		return
	local_seat = body["seat"]
	_token = str(body.get("token", ""))
	lobby = LobbyState.from_dict(NetProtocol.get_dict(body, "lobby"))
	NetLog.event("joined", {"seat": local_seat, "returned": was_reconnecting})
	if body.has("start"):
		stage = Stage.IN_MATCH
		if is_instance_valid(_sync):
			resumed.emit()
		else:
			_start_message = NetProtocol.get_dict(body, "start")
			_launch_match()
	else:
		stage = Stage.LOBBY
	if not was_reconnecting:
		connected.emit()
	lobby_changed.emit()


# --- Match -----------------------------------------------------------------------------

func _launch_match() -> void:
	stage = Stage.IN_MATCH
	_pending.clear()
	_early_drops.clear()
	_sync = null
	_match_config = NetMatchSetup.make_config(_start_message, local_seat, is_host(), local_controller)
	NetLog.event("match_starting", {
		"arena": _match_config.arena.id, "pens": "%s,%s" % [_match_config.pens[0].id, _match_config.pens[1].id],
	})
	if match_launcher.is_valid():
		match_launcher.call(_match_config)
	else:
		_open_match_scene(_match_config)


func _open_match_scene(config: MatchConfig) -> void:
	# A screen transition may still be running; App ignores requests until it is done.
	while App.get(&"_changing") == true:
		await get_tree().process_frame
	if not is_active() or config != _match_config:
		return
	if App.has_method(&"start_match"):
		App.call(&"start_match", config)
	else:
		App.set(&"pending_config", config)
		get_tree().change_scene_to_file(MATCH_SCENE)


func _on_match_started(controller: MatchController) -> void:
	if not is_active():
		# A match without a config is never ours (null would equal an unset _match_config).
		if controller.config != null and controller.config == _match_config:
			# The other side left while this was loading, or before REMATCH was pressed.
			_open_lobby.call_deferred()
		return
	if stage == Stage.IN_MATCH and controller.config == _match_config:
		_sync = MatchNetSync.create(self, is_host())
		controller.add_child(_sync)
		for message in _pending:
			match_message.emit(message[0], message[1], message[2], message[3])
		_pending.clear()
	elif stage == Stage.LOBBY and controller.config.mode in [&"lan_host", &"lan_client"]:
		# REMATCH was pressed on the result screen: both players must agree, so go back to
		# the lobby already marked as ready.
		_request_rematch.call_deferred()


func _request_rematch() -> void:
	set_choice({"ready": true})
	if stage == Stage.LOBBY:
		_open_lobby()


func _open_lobby() -> void:
	while App.get(&"_changing") == true:
		await get_tree().process_frame
	if stage == Stage.LOBBY or stage == Stage.OFFLINE:
		App.call(&"goto", LOBBY_SCENE)


func _deliver_match_message(seat: int, type: StringName, body: Variant, now: int) -> void:
	if not NetProtocol.MATCH_MESSAGES.has(type):
		return
	if _has_sync():
		match_message.emit(seat, type, body, now)
	elif stage == Stage.IN_MATCH and not is_host():
		_pending.append([seat, type, body, now])


func _has_sync() -> bool:
	return is_instance_valid(_sync) and _sync.is_inside_tree()


## Walking out of the match or lobby to any other screen leaves the session.
func _on_scene_changed() -> void:
	if not is_active() or is_dedicated or match_launcher.is_valid():
		return
	var scene := get_tree().current_scene
	if scene and not scene.scene_file_path in [LOBBY_SCENE, MATCH_SCENE]:
		leave()


func _smooth_rtt(old: float, body: Dictionary, now: int) -> float:
	if not body.get("t") is int:
		return old
	var sample := clampf(now - int(body["t"]), 0.0, settings.silence_timeout * 1000.0)
	return sample if old == 0.0 else lerpf(old, sample, RTT_SMOOTHING)
