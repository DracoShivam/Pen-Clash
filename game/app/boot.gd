extends Node
## First scene. Decides where to go from the command line (after the "--" separator):
##   --server                       dedicated server
##   --quick [--arena= --p1= --p2= --mode=bot|hotseat|sandbox --game-mode=<id>]   straight into a match
##   --screen=<name>                open res://game/ui/screens/<name>.tscn
##   --shot=/abs/path.png           save a screenshot after SHOT_FRAMES frames, then quit
## With none of these it opens the main menu.

const SCREENS_DIR := "res://game/ui/screens"


func _ready() -> void:
	# Autoloads are ready, but the tree is still busy adding this scene.
	_route.call_deferred()


func _route() -> void:
	if Config.has_arg("server"):
		get_tree().change_scene_to_file(App.SERVER_SCENE)
		return
	if Config.has_arg("quick"):
		_quick_launch()
		return
	if Config.has_arg("shot"):
		get_tree().root.add_child(ScreenShooter.new())
	var path := SCREENS_DIR.path_join(Config.get_arg("screen", "main_menu") + ".tscn")
	get_tree().change_scene_to_file(path if ResourceLoader.exists(path) else App.MENU_SCENE)


func _quick_launch() -> void:
	var mode := StringName(Config.get_arg("mode", String(App.MODE_BOT)))
	var p1 := _pen_or_default("p1")
	var p2 := _pen_or_default("p2")
	var arena: ArenaDef = Catalog.get_arena(StringName(Config.get_arg("arena")))
	App.pending_config = App.make_config(mode, p1, p2, arena if arena else Catalog.default_arena())
	App.pending_config.game_mode = Catalog.get_mode(StringName(Config.get_arg("game-mode")))
	var sandbox := mode == App.MODE_SANDBOX and ResourceLoader.exists(App.SANDBOX_SCENE)
	get_tree().change_scene_to_file(App.SANDBOX_SCENE if sandbox else App.MATCH_SCENE)


func _pen_or_default(arg: String) -> PenDef:
	var pen: PenDef = Catalog.get_pen(StringName(Config.get_arg(arg)))
	return pen if pen else Catalog.default_pen()
