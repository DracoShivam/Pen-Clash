class_name RawNetHost
extends Node
## A host without the game: accepts a real client (the Net autoload) and sends it exactly the
## bytes a test tells it to. Counterpart of RawNetClient.

## [type, decoded body] per received message, oldest first.
var inbox: Array[Array] = []
var api := SceneMultiplayer.new()

var _wire: Wire


## Same name, methods and channels as the Net autoload, so remote calls match up.
class Wire:
	extends Node
	var host: RawNetHost

	@rpc("any_peer", "call_remote", "reliable", 1)
	func _receive_reliable(type: StringName, bytes: PackedByteArray) -> void:
		host.inbox.append([type, NetProtocol.decode(bytes)])

	@rpc("any_peer", "call_remote", "unreliable", 2)
	func _receive_unreliable(type: StringName, bytes: PackedByteArray) -> void:
		host.inbox.append([type, NetProtocol.decode(bytes)])


func _ready() -> void:
	get_tree().set_multiplayer(api, get_path())
	_wire = Wire.new()
	_wire.name = "Net"
	_wire.host = self
	add_child(_wire)


func _exit_tree() -> void:
	close()


func open(port: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	var error := peer.create_server(port)
	if error == OK:
		api.multiplayer_peer = peer
	return error


func close() -> void:
	if api.multiplayer_peer:
		api.multiplayer_peer.close()


func send(type: StringName, body: Variant) -> void:
	send_bytes(type, var_to_bytes(body))


func send_bytes(type: StringName, bytes: PackedByteArray) -> void:
	for peer_id in api.get_peers():
		_wire._receive_reliable.rpc_id(peer_id, type, bytes)


func received(type: StringName) -> bool:
	return inbox.any(func(message: Array) -> bool: return message[0] == type)
