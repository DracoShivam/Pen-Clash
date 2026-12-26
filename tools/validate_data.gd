extends SceneTree
## Command-line entry for the data validator. Run through tools/validate.sh.
##   --out=/abs/file.txt   also write the report to a file (used by the editor dock)

const VALIDATOR_PATH := "res://game/devtools/data_validator.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Loaded late so autoloads exist before any game script compiles.
	var validator: RefCounted = (load(VALIDATOR_PATH) as GDScript).call("validate_project")
	var report: String = validator.call("report")
	print(report)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			var file := FileAccess.open(arg.trim_prefix("--out="), FileAccess.WRITE)
			if file:
				file.store_string(report)
	quit(1 if validator.call("has_errors") else 0)
