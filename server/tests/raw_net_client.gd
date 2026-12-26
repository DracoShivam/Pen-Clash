class_name RawNetClient
extends Node
## A client without the game: connects to a host in the same process or elsewhere and sends
## exactly the bytes a test tells it to, including ones an honest client never would.
## Everything it receives is kept in `inbox`.

const TICKS_PER_WAIT := 600

## [type, decoded body] per received message, oldest first.
var inbox: Array[Array] = []
var api := SceneMultiplayer.new()

var _wire: Wire


## Same name, methods and channels as the Net autoload, so remote calls match up.
class Wire:
	extends Node
	var client: RawNetClient

	@rpc("any_peer", "call_remote", "reliable", 1)
	func _receive_reliable(type: StringName, bytes: PackedByteArray) -> void:
		client.inbox.append([type, NetProtocol.decode(bytes)])

	@rpc("any_peer", "call_remote", "unreliable", 2)
	func _receive_unreliable(type: StringName, bytes: PackedByteArray) -> void:
		client.inbox.append([type, NetProtocol.decode(bytes) if type != NetProtocol.SNAPSHOT else NetSnapshot.decode(bytes)])


func _ready() -> void:
	get_tree().set_multiplayer(api, get_path())
	_wire = Wire.new()
	_wire.name = "Net"
	_wire.client = self
	add_child(_wire)


func _exit_tree() -> void:
	hang_up()


func open(port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", port)
	api.multiplayer_peer = peer


func hang_up() -> void:
	if api.multiplayer_peer:
		api.multiplayer_peer.close()


func is_open() -> bool:
	return api.multiplayer_peer != null and api.multiplayer_peer is ENetMultiplayerPeer \
			and api.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func send(type: StringName, body: Variant) -> void:
	send_bytes(type, var_to_bytes(body))


func send_bytes(type: StringName, bytes: PackedByteArray) -> void:
	if is_open():
		_wire._receive_reliable.rpc_id(1, type, bytes)


func received(type: StringName) -> bool:
	return inbox.any(func(message: Array) -> bool: return message[0] == type)


func count(type: StringName) -> int:
	return inbox.filter(func(message: Array) -> bool: return message[0] == type).size()


## Newest body of this type, or {}.
func last(type: StringName) -> Variant:
	for i in range(inbox.size() - 1, -1, -1):
		if inbox[i][0] == type:
			return inbox[i][1]
	return {}
