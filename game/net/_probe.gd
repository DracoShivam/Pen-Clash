extends Node
# raw client that speaks through /root/Net rpc but sends garbage
var mode := ""
func _ready() -> void:
	mode = Config.get_arg("probe")
	var out := func(s: String) -> void: print("PROBE ", mode, " ", s, " err=", Net.last_error)
	Net.connection_failed.connect(func() -> void: out.call("failed"); get_tree().quit())
	Net.disconnected.connect(func() -> void: out.call("disconnected"); get_tree().quit())
	Net.connected.connect(func() -> void: out.call("connected"); _go())
	Net.match_launcher = func(c: MatchConfig) -> void: BareMatch.start(self, c)
	if mode == "badversion":
		Net.multiplayer.connected_to_server.disconnect(Net._on_connected_to_host)
		Net.multiplayer.connected_to_server.connect(func() -> void:
			var h := NetProtocol.make_hello({}, Net._content_hash); h["version"] = 99
			Net._send(1, NetProtocol.HELLO, h))
	if mode == "mute":
		Net.multiplayer.connected_to_server.disconnect(Net._on_connected_to_host)
	if mode == "afk":
		Net.local_controller = MatchConfig.CONTROLLER_REMOTE
	Events.match_ended.connect(func(w: int, _s: PackedInt32Array) -> void: out.call("ended winner=%d seat=%d" % [w, Net.local_seat]))
	Net.join("127.0.0.1", Config.get_arg("port").to_int())
func _go() -> void:
	if mode == "flood":
		for n in 600:
			Net._send(1, NetProtocol.AIM, {"y": NAN})
	if mode in ["afk", "leaver", "stay"]:
		Net.set_choice({"ready": true})
	if mode == "leaver":
		await get_tree().create_timer(6.0).timeout
		print("PROBE leaver leaving"); Net.leave()
	if mode == "badcmd":
		pass
