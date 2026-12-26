class_name ScreenShooter
extends Node
## Saves the window to the --shot path after a short wait, then quits. For automated checks.

## Frames to wait so pop-in animations have finished.
const SHOT_FRAMES := 90


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in SHOT_FRAMES:
		await get_tree().process_frame
	# Drawn on demand: a covered window is never redrawn, so waiting for a frame can hang.
	RenderingServer.force_draw()
	var error := get_viewport().get_texture().get_image().save_png(Config.get_arg("shot"))
	if error != OK:
		push_error("Screenshot failed: %s" % error_string(error))
	get_tree().quit(0 if error == OK else 1)
