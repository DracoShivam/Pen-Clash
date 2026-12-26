class_name WebSocketTransport
extends NetTransport
## TCP transport (WebSocket) for networks that block UDP, web builds, and relays behind
## an HTTPS load balancer. Everything arrives reliably and in order, so the position
## stream can lag behind on bad connections: prefer ENet when it works.
## Not encrypted by itself: terminate TLS in front of it and join with a wss:// address.


func open_host(port: int, _max_clients: int, bind_address: String) -> MultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	last_error = peer.create_server(port, bind_address)
	return peer if last_error == OK else null


func open_client(address: String, port: int) -> MultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	var url := address if address.contains("://") else "ws://%s:%d" % [address, port]
	last_error = peer.create_client(url)
	return peer if last_error == OK else null


## Behind a load balancer every player has its address: raise max_strangers_per_address there.
func get_peer_address(peer: MultiplayerPeer, peer_id: int) -> String:
	return (peer as WebSocketMultiplayerPeer).get_peer_address(peer_id)
