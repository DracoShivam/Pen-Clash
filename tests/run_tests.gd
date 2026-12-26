extends SceneTree
## Tiny headless test runner (no plugins needed).
##   tools/test.sh            -> run everything
##   tools/test.sh physics    -> only test files whose name contains "physics"
## A test file is tests/test_*.gd extending TestCase; every method named test_* runs.
## Tests may use `await` (e.g. to let physics run).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var name_filter := ""
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		name_filter = user_args[0]
	var failures := 0
	var total := 0
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for file_name: String in files:
		if not (file_name.begins_with("test_") and file_name.ends_with(".gd")):
			continue
		if name_filter != "" and not file_name.contains(name_filter):
			continue
		var script: GDScript = load("res://tests/" + file_name)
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
