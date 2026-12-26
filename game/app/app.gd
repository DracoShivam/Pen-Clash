extends Node
## Autoload "App": moves between screens and starts matches.
## Every scene change goes through goto(), which plays the ink-wipe transition.

const MENU_SCENE := "res://game/ui/screens/main_menu.tscn"
const MATCH_SCENE := "res://game/match_view/match.tscn"
const SANDBOX_SCENE := "res://game/devtools/sandbox.tscn"
const LOBBY_SCENE := "res://game/net/lobby_screen.tscn"
const SERVER_SCENE := "res://server/server_main.tscn"
const MENU_MUSIC := &"music_menu"

const MODE_BOT := &"bot"
const MODE_HOTSEAT := &"hotseat"
const MODE_SANDBOX := &"sandbox"

## Read by the match scene when it opens. Null means "use defaults".
var pending_config: MatchConfig
## The mode picked in the main menu, carried through pen and arena select.
var draft_mode: StringName = MODE_BOT
## Pens picked so far for the next match, by player index.
var draft_pens: Array[PenDef] = []

var _wipe: InkWipe
var _changing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().quit_on_go_back = false
	Events.match_ended.connect(_on_match_ended)
	SaveGame.save_failed.connect(toast.bind("CAN'T SAVE - IS STORAGE FULL?"))
	if not Config.is_headless():
		_wipe = InkWipe.new()
		add_child(_wipe)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()


## Opens the match scene with this setup.
func start_match(config: MatchConfig) -> void:
	pending_config = config
	goto(MATCH_SCENE)


## Back to the main menu.
func goto_menu() -> void:
	goto(MENU_SCENE)


## Changes scene behind an ink wipe. Missing scenes show a toast instead of crashing.
func goto(scene_path: String) -> void:
	if _changing:
		return
	if not ResourceLoader.exists(scene_path):
		push_warning("App: scene not found: %s" % scene_path)
		toast("COMING SOON!")
		return
	_changing = true
	if _wipe:
		await _wipe.cover()
	get_tree().paused = false
	Engine.time_scale = 1.0
	var error := get_tree().change_scene_to_file(scene_path)
	if error == OK:
		await get_tree().scene_changed
	else:
		# Stay on the current screen: waiting for a change that never comes would lock the game.
		push_error("App: cannot open %s (%s)" % [scene_path, error_string(error)])
		toast("COULD NOT OPEN THAT!")
	_changing = false
	if _wipe:
		_wipe.reveal()


## Android back button / Esc. A scene can take over by having an on_back() method.
func go_back() -> void:
	var scene := get_tree().current_scene
	if scene and scene.has_method(&"on_back"):
		scene.call(&"on_back")
	else:
		goto_menu()


## Builds a match setup. mode: &"bot", &"hotseat" or &"sandbox". bot = null uses the default difficulty,
## game_mode = null the classic duel.
func make_config(mode: StringName, p1_pen: PenDef, p2_pen: PenDef, arena: ArenaDef, bot: BotProfile = null, game_mode: GameModeDef = null) -> MatchConfig:
	var config := MatchConfig.new()
	config.mode = mode
	config.game_mode = game_mode
	config.arena = arena
	config.pens = [p1_pen, p2_pen]
	config.rng_seed = randi()
	config.bot_profile = bot if bot else Catalog.default_bot()
	config.skins = [SaveGame.get_skin_for(p1_pen), _contrasting_skin(p1_pen, p2_pen)]
	config.loadouts = [SaveGame.get_loadout(p1_pen), null]
	var p1_name := str(SaveGame.get_setting("player_name", "PLAYER 1"))
	if mode == MODE_BOT:
		config.controllers = [MatchConfig.CONTROLLER_HUMAN, MatchConfig.CONTROLLER_BOT]
		config.player_names = [p1_name, "%s BOT" % config.bot_profile.display_name.to_upper()]
	else:
		config.controllers = [MatchConfig.CONTROLLER_HUMAN, MatchConfig.CONTROLLER_HUMAN]
		config.player_names = [p1_name, "PLAYER 2"]
	return config


## Plays a menu track if the audio module supports it.
func play_menu_music() -> void:
	if Audio.has_method(&"play_music"):
		Audio.call(&"play_music", MENU_MUSIC)


## Shows a short message on top of everything.
func toast(message: String) -> void:
	if not Config.is_headless():
		Toast.popup(self, message)


## Player 2's equipped skin, unless both players would look identical.
func _contrasting_skin(p1_pen: PenDef, p2_pen: PenDef) -> SkinDef:
	var p1_skin := SaveGame.get_skin_for(p1_pen)
	var p2_skin := SaveGame.get_skin_for(p2_pen)
	if p1_pen != p2_pen or p1_skin != p2_skin:
		return p2_skin
	var fallback := p2_skin
	for skin in p2_pen.skins:
		if skin == null or skin == p1_skin:
			continue
		# A pen painted in player 1's colour would look like player 1's pen.
		if not skin.primary.is_equal_approx(Style.player_color(0)):
			return skin
		fallback = skin
	return fallback


func _on_match_ended(winner_index: int, _scores: PackedInt32Array) -> void:
	if pending_config == null or pending_config.mode == MODE_SANDBOX:
		return
	var humans := pending_config.controllers.count(MatchConfig.CONTROLLER_HUMAN)
	if humans == 0:
		return
	# In pass & play both seats are on this phone, so nobody "wins" the profile stat.
	var won := humans == 1 and pending_config.controllers.find(MatchConfig.CONTROLLER_HUMAN) == winner_index
	SaveGame.record_match(won)
