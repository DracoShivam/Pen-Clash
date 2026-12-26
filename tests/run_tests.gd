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
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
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
	print("\n%d tests, %d failed" % [total, failures])
	quit(1 if failures > 0 else 0)
