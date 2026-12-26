@tool
extends EditorPlugin
## Adds the "Pen Fight" dock to the editor. All behaviour lives in tools_dock.gd.

const DOCK_SCRIPT := "res://addons/penfight_tools/tools_dock.gd"
const DOCK_TITLE := "Pen Fight"

var _dock: EditorDock


func _enter_tree() -> void:
	if not ResourceLoader.exists(DOCK_SCRIPT):
		push_warning("Pen Fight Tools: %s is missing, the dock is not available." % DOCK_SCRIPT)
		return
	var content := (load(DOCK_SCRIPT) as GDScript).new() as Control
	if content == null:
		return
	_dock = EditorDock.new()
	_dock.title = DOCK_TITLE
	_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	_dock.add_child(content)
	add_dock(_dock)


func _exit_tree() -> void:
	if _dock:
		remove_dock(_dock)
		_dock.queue_free()
		_dock = null
