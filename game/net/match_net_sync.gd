class_name MatchNetSync
extends Node
## Keeps one running match identical on every device. Net adds it to the MatchController
## when a network match starts. The two halves: MatchNetHost (tells) and MatchNetClient
## (listens). Works the same with or without a camera and HUD.

const PROP_LAYER := 4

## Events the host repeats on every client, so HUD, sound and feel work unchanged there.
const RELAYED_EVENTS: Array[StringName] = [
	&"round_started", &"turn_started", &"sudden_death_started", &"pen_launched", &"pen_repositioned",
	&"impact", &"pen_ring_out", &"pen_fell", &"pen_rescued", &"resolve_finished", &"round_ended", &"match_ended",
	&"score_changed", &"pen_respawned",
]

var net: Node
var game: MatchController
## Props that can be pushed around, in the same order on every device.
var props: Array[RigidBody3D] = []

var _banner: NetBanner


static func create(p_net: Node, is_host: bool) -> MatchNetSync:
	var sync: MatchNetSync = MatchNetHost.new() if is_host else MatchNetClient.new()
	sync.net = p_net
	sync.name = "NetSync"
	return sync


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = get_parent() as MatchController
	for node in game.arena.find_children("*", "RigidBody3D", true, false):
		var body := node as RigidBody3D
		if body.collision_layer & PROP_LAYER and not body.freeze:
			props.append(body)
	if not Config.is_headless():
		_banner = NetBanner.new()
		add_child(_banner)


func _process(_delta: float) -> void:
	if _banner:
		_banner.show_status(_status_text(), net.get_rtt_ms())


## Override: what the player should know about the connection ("" = all good).
func _status_text() -> String:
	return ""


func _settings() -> NetSettings:
	return net.settings
