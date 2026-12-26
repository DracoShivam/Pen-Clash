class_name NetAutopilot
extends Node
## Drives a network session from the command line, for tests and quick two-window checks:
##   --join=<address> or --host   open the lobby and connect
##   --port=<n>                   port (default 7777)
##   --name=<text> --pen=<id> --arena=<id>
##   --auto-ready                 press READY by itself
##   --autoplay                   a bot plays the local seat
##   --bare                       no match view (headless test client)
##   --drop-after=<seconds>       pull the plug once mid-match, to test reconnecting
##   --leave-after=<seconds>      walk out politely once mid-match, like pressing QUIT
##   --quit-after-match           print "NET_RESULT ..." and exit (0 = finished, 1 = failed)
##   --player-id= --seat= --ticket=   join ticket from the backend

## Time for the last messages to arrive before the process exits.
const EXIT_DELAY := 0.5
const BOOT_SCENE := "res://game/app/boot.tscn"

var _net: Node


static func is_requested() -> bool:
	return Config.has_arg("join") or Config.has_arg("host")


func _ready() -> void:
	_net = get_parent()
	_net.connection_failed.connect(_on_failed)
	_net.disconnected.connect(_on_failed)
	_net.lobby_changed.connect(_on_lobby_changed)
	Events.match_started.connect(_on_match_started)
	Events.match_ended.connect(_on_match_ended)
	if Config.has_arg("autoplay"):
		_net.local_controller = MatchConfig.CONTROLLER_BOT
	if Config.has_arg("bare"):
		_net.match_launcher = func(config: MatchConfig) -> void: BareMatch.start(self, config)
	_begin.call_deferred()


func _begin() -> void:
	# The boot scene opens the main menu first; wait until that has settled.
	await get_tree().process_frame
	while get_tree().current_scene == null or get_tree().current_scene.scene_file_path == BOOT_SCENE \
			or App.get(&"_changing") == true:
		await get_tree().process_frame
	if not Config.has_arg("bare") and get_tree().current_scene.scene_file_path != _net.LOBBY_SCENE:
		await App.call(&"goto", _net.LOBBY_SCENE)
	var choice := {}
	for key: String in ["name", "pen", "arena"]:
		if Config.has_arg(key):
			choice[key] = Config.get_arg(key)
	_net.set_choice(choice)
	if Config.has_arg("ticket"):
		_net.join_auth = {
			"player_id": Config.get_arg("player-id"), "seat": Config.get_arg("seat", "0").to_int(),
			"ticket": Config.get_arg("ticket"),
		}
	var port := Config.get_arg("port", str(_net.DEFAULT_PORT)).to_int()
	if Config.has_arg("join"):
		_net.join(Config.get_arg("join"), port)
	else:
		_net.host(port, false, Config.get_arg("bind", "*"))
		_on_lobby_changed()


func _on_lobby_changed() -> void:
	if not Config.has_arg("auto-ready") or _net.stage != _net.Stage.LOBBY or _net.local_seat < 0:
		return
	var is_full: bool = _net.lobby.seats.all(func(s: LobbyState.Seat) -> bool: return s.is_taken)
	if is_full and not _net.lobby.seats[_net.local_seat].is_ready:
		_net.set_choice.call_deferred({"ready": true})


func _on_match_started(_game: MatchController) -> void:
	var leave_after := Config.get_arg("leave-after", "0").to_float()
	if leave_after > 0.0:
		get_tree().create_timer(leave_after).timeout.connect(_net.leave)
	var seconds := Config.get_arg("drop-after", "0").to_float()
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
		_net.debug_drop_connection()


func _on_match_ended(winner: int, scores: PackedInt32Array) -> void:
	print("NET_RESULT seat=%d winner=%d scores=%d-%d rtt=%d" % [_net.local_seat, winner, scores[0], scores[1], _net.get_rtt_ms()])
	_quit(0)


func _on_failed() -> void:
	if _net.last_error != "":
		print("NET_FAILED %s" % _net.last_error)
		_quit(1)


func _quit(code: int) -> void:
	if not Config.has_arg("quit-after-match"):
		return
	await get_tree().create_timer(EXIT_DELAY, true, false, true).timeout
	get_tree().quit(code)
