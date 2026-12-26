class_name NetTransport
extends RefCounted
## The seam between the game and "how bytes travel". Game code only talks to the Net
## autoload; Net only talks to one of these. To add a relay, Steam or console transport:
## subclass this, return your MultiplayerPeer, and register it in create().

const ENET := &"enet"
const WEBSOCKET := &"ws"

## Why the last open_* call returned null.
var last_error: Error = OK


## Factory. The id comes from the --transport=enet|ws option (default enet).
static func create(id: StringName) -> NetTransport:
	if id == WEBSOCKET:
		return WebSocketTransport.new()
	return EnetTransport.new()


## Opens a listening peer. bind_address "*" = every network interface on this device.
## Returns null and sets last_error when the port cannot be opened.
func open_host(_port: int, _max_clients: int, _bind_address: String) -> MultiplayerPeer:
	return null


## Starts connecting to a host. Returns null and sets last_error on immediate failure.
func open_client(_address: String, _port: int) -> MultiplayerPeer:
	return null


## Network address of a connected client, "" when unknown (used to limit junk connections).
func get_peer_address(_peer: MultiplayerPeer, _peer_id: int) -> String:
	return ""


## Pushes queued packets out right now (used for the goodbye message before closing).
func flush(_peer: MultiplayerPeer) -> void:
	pass
