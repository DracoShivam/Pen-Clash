extends Node
## Autoload "DevTools": opens the live tuning panel (F1 or a 4-finger tap), slow motion,
## cheats and command-line screenshots. Only active in debug builds or with `--dev`.
##
## Command line (after `--`):
##   --dev                 enable the tools in a release build
##   --tuning[=<tab>]      open the tuning panel at start, e.g. --tuning=feel
##   --shot=/abs/file.png  save a screenshot and quit
##   --shot-delay=<sec>    how long to wait before the screenshot (default 3)

const PANEL_SCENE := "res://game/devtools/tuning_panel.tscn"
const FINGERS_TO_OPEN := 4
const DEFAULT_SHOT_DELAY := 3.0
const CHEAT_COINS := 1000
const NORMAL_SPEED := 1.0

## Game speed chosen in the panel. Hit-stop and slow-mo still work on top of it.
var time_scale: float = NORMAL_SPEED:
	set(value):
		time_scale = value
		Engine.time_scale = value
## The match being played, or null. Cleared as soon as that match closes.
var running_match: MatchController

var _panel: CanvasLayer
var _fingers: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(is_enabled())
	if Config.is_headless():
		return
	if is_enabled():
		set_process(true)
		Events.match_started.connect(track_match)
		if not OS.has_feature("editor"):
			TuningTarget.apply_saved_overrides()
		if Config.has_arg("tuning"):
			_open_from_args.call_deferred()
	if Config.has_arg("shot"):
		_take_shot(Config.get_arg("shot"))


## true when designer tools may be used in this build.
func is_enabled() -> bool:
	return not Config.is_headless() and (OS.is_debug_build() or Config.has_arg("dev"))


## Remembers the match whose pens the tuning panel should list, until it leaves the tree.
func track_match(controller: MatchController) -> void:
	running_match = controller
	var on_closed := _forget_match.bind(controller)
	if not controller.tree_exiting.is_connected(on_closed):
		controller.tree_exiting.connect(on_closed)


## true while the tuning drawer covers the lower part of the screen.
func is_panel_open() -> bool:
	return _panel != null and _panel.visible


## Opens or closes the tuning drawer. tab (optional) = tab to show, e.g. "feel".
func toggle_panel(tab: String = "") -> void:
	if not is_enabled():
		return
	if _panel == null:
		_panel = (load(PANEL_SCENE) as PackedScene).instantiate()
		add_child(_panel)
		_panel.call("open", tab)
	elif is_panel_open():
		_panel.hide()
	else:
		_panel.call("open", tab)


## Tells the game that tuning values changed. Pens already on the table refresh themselves.
func notify_tuning_changed() -> void:
	Events.tuning_changed.emit()


## Restarts the current match or sandbox. Returns a message for the designer.
func restart_round() -> String:
	var scene := get_tree().current_scene
	if scene and scene.has_method("reset_positions"):
		scene.call("reset_positions")
		return "Pens are back at their spawns."
	if running_match == null:
		return "No match is running."
	running_match.restart_round()
	return "Round restarted."


## Adds test coins to the save. Returns a message for the designer.
func give_coins() -> String:
	if not SaveGame.has_method("add_coins"):
		return "No save system in this build."
	SaveGame.call("add_coins", CHEAT_COINS)
	return "+%d coins." % CHEAT_COINS


func _forget_match(closed: MatchController) -> void:
	if running_match == closed:
		running_match = null


func _process(_delta: float) -> void:
	# Hit-stop and slow-mo restore speed to 1 when they finish; put the chosen speed back.
	if time_scale != NORMAL_SPEED and Engine.time_scale == NORMAL_SPEED:
		Engine.time_scale = time_scale


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		toggle_panel()
		return
	var touch := event as InputEventScreenTouch
	if touch == null:
		return
	if not touch.pressed:
		_fingers.erase(touch.index)
		return
	_fingers[touch.index] = true
	if _fingers.size() == FINGERS_TO_OPEN:
		_fingers.clear()
		toggle_panel()


func _open_from_args() -> void:
	var tab := Config.get_arg("tuning")
	toggle_panel("" if tab == "true" else tab)


func _take_shot(path: String) -> void:
	var delay := Config.get_arg("shot-delay", str(DEFAULT_SHOT_DELAY)).to_float()
	await get_tree().create_timer(delay, true, false, true).timeout
	# Drawn on demand: a covered window is never redrawn, so waiting for a frame can hang.
	RenderingServer.force_draw()
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("Screenshot failed: %s" % error_string(error))
	get_tree().quit(0 if error == OK else 1)
