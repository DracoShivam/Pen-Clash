class_name EnetTransport
extends NetTransport
## UDP transport (ENet). Lowest latency; used for LAN play and dedicated servers.


func open_host(port: int, max_clients: int, bind_address: String) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	last_error = peer.create_server(port, max_clients)
	return peer if last_error == OK else null


func open_client(address: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	last_error = peer.create_client(address, port)
	return peer if last_error == OK else null


func get_peer_address(peer: MultiplayerPeer, peer_id: int) -> String:
	var packet_peer := (peer as ENetMultiplayerPeer).get_peer(peer_id)
	return packet_peer.get_remote_address() if packet_peer else ""


func flush(peer: MultiplayerPeer) -> void:
	var enet := peer as ENetMultiplayerPeer
	if enet and enet.host:
		enet.host.flush()
