class_name LanDiscovery
extends Node
## Finds games on the same Wi-Fi: a host shouts "I am here" by UDP broadcast, players on
## the JOIN screen listen. Separate from the match connection; typing an IP always works.
## Android needs CHANGE_WIFI_MULTICAST_STATE and iOS a multicast entitlement for this.

signal games_changed

const PORT := 7776
const MAX_PACKET_BYTES := 512
const MAX_GAMES := 6

## Seconds between shouts.
@export_range(0.2, 5.0, 0.1) var announce_interval: float = 1.0
## A game not heard from for this long disappears from the list.
@export_range(1.0, 20.0, 0.5) var forget_after: float = 4.0

## Address -> {name, port, seen_ms}.
var games: Dictionary[String, Dictionary] = {}

var _socket: PacketPeerUDP
var _announcement: PackedByteArray
var _next_announce_ms: int = 0


## Host: start shouting.
func announce(player_name: String, game_port: int) -> void:
	stop()
	_socket = PacketPeerUDP.new()
	_socket.set_broadcast_enabled(true)
	_socket.set_dest_address("255.255.255.255", PORT)
	_announcement = JSON.stringify({
		"game": NetProtocol.GAME_ID, "version": NetProtocol.VERSION, "name": player_name, "port": game_port,
	}).to_utf8_buffer()


## Player looking for a game: start listening.
func listen() -> void:
	stop()
	_socket = PacketPeerUDP.new()
	if _socket.bind(PORT) != OK:
		# Another copy of the game on this device is already listening.
		_socket = null


func stop() -> void:
	if _socket:
		_socket.close()
	_socket = null
	_announcement = PackedByteArray()
	if not games.is_empty():
		games.clear()
		games_changed.emit()


func _exit_tree() -> void:
	stop()


func _process(_delta: float) -> void:
	if _socket == null:
		return
	var now := Time.get_ticks_msec()
	if not _announcement.is_empty():
		if now >= _next_announce_ms:
			_next_announce_ms = now + int(announce_interval * 1000.0)
			_socket.put_packet(_announcement)
		return
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		_hear(_socket.get_packet_ip(), packet, now)
	for address: String in games.keys():
		if now - int(games[address]["seen_ms"]) > forget_after * 1000.0:
			games.erase(address)
			games_changed.emit()


## Anyone on the network can send anything here, so everything is checked.
func _hear(address: String, packet: PackedByteArray, now: int) -> void:
	if packet.size() > MAX_PACKET_BYTES:
		return
	var parser := JSON.new()
	if parser.parse(packet.get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return
	var info: Dictionary = parser.data
	var port: Variant = info.get("port")
	if str(info.get("game")) != NetProtocol.GAME_ID or not port is float or port < 1 or port > 65535:
		return
	if not games.has(address) and games.size() >= MAX_GAMES:
		return
	var is_new := not games.has(address)
	games[address] = {"name": NetProtocol.clean_name(info.get("name"), "SOMEONE"), "port": int(port), "seen_ms": now}
	if is_new:
		games_changed.emit()
