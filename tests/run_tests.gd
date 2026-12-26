extends SceneTree
## Tiny headless test runner (no plugins needed).
##   tools/test.sh            -> run everything
##   tools/test.sh physics    -> only test files whose name contains "physics"
##   tools/test.sh slow       -> only the long sweeps and fuzzers in tests/slow/
##   tools/test.sh slow match -> the same, only file names containing "match"
##   tools/test.sh all        -> everything, tests/slow/ included
## tests/slow/ is skipped unless asked for, so the normal run stays quick.
## A test file is tests/test_*.gd (or tests/slow/test_*.gd) extending TestCase; every method named test_* runs.
## Tests may use `await` (e.g. to let physics run).

## Files that only simulate play run this many times faster than real time. Each physics step
## stays exactly 1/120 s (the number must be a power of two), so results are the same.
const SPEED_UP := 32
const SPED_UP_FILES: Array[String] = ["test_physics_", "test_match_", "test_bot_"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var name_filter := ""
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		name_filter = user_args[0]
	var folders: Array[String] = ["res://tests"]
	if name_filter == "slow":
		folders = ["res://tests/slow"]
	elif name_filter == "all":
		folders.append("res://tests/slow")
	if name_filter in ["slow", "all"]:
		name_filter = user_args[1] if user_args.size() > 1 else ""
	var failures := 0
	var total := 0
	var paths: Array[String] = []
	for folder in folders:
		var files := Array(DirAccess.get_files_at(folder))
		files.sort()
		for file: String in files:
			paths.append(folder.path_join(file))
	var own_nodes := root.get_children()
	for path in paths:
		var file_name := path.get_file()
		if not (file_name.begins_with("test_") and file_name.ends_with(".gd")):
			continue
		if name_filter != "" and not file_name.contains(name_filter):
			continue
		var script: GDScript = load(path)
		if script == null:
			print("LOAD FAIL  %s" % file_name)
			failures += 1
			continue
		var speed := SPEED_UP if SPED_UP_FILES.any(func(prefix: String) -> bool: return file_name.begins_with(prefix)) else 1
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			_set_speed(speed)
			var test: Node = script.new()
			root.add_child(test)
			total += 1
			await test.call(method_name)
			var errors: Array = test.get("errors")
			if errors.is_empty():
				print("ok    %s :: %s" % [file_name, method_name])
			else:
				failures += 1
				print("FAIL  %s :: %s" % [file_name, method_name])
				for e: String in errors:
					print("        " + e)
			test.queue_free()
			await process_frame
			await _clean_up(own_nodes)
	print("\n%d tests, %d failed" % [total, failures])
	quit(1 if failures > 0 else 0)


## Undoes what a test left behind, so it cannot break the next one: pause, and nodes under the
## root such as a screen opened by App.goto(). Game speed is set again before every test.
func _clean_up(own_nodes: Array[Node]) -> void:
	paused = false
	var found_stray := false
	for node in root.get_children():
		if node not in own_nodes and not node.is_queued_for_deletion():
			print("STRAY  %s was left under the root" % node.name)
			node.queue_free()
			found_stray = true
	if found_stray:
		await process_frame


func _set_speed(times: int) -> void:
	Engine.physics_ticks_per_second = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")) * times
	Engine.max_physics_steps_per_frame = 8 * times
	Engine.time_scale = float(times)
