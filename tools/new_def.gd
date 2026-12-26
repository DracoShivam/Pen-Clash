extends SceneTree
## Copies a pen or arena file under a new id. Run through tools/new_pen.sh or
## tools/new_arena.sh. Arguments: <pen|arena> <new_id> [template_id]

const Cloner := preload("res://addons/penfight_tools/def_cloner.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	args.resize(3)
	var result := Cloner.clone(args[0], args[1], args[2])
	if result.has("error"):
		printerr(result["error"])
		quit(1)
		return
	print("Created %s - open it in Godot, or run the game and press F1 to tune it." % String(result["path"]).trim_prefix("res://"))
	quit(0)
