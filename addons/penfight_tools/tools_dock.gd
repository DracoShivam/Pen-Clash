@tool
extends ScrollContainer
## The "Pen Fight" editor dock. Long jobs (validator, simulator, game) run as separate
## processes so the editor never freezes, and nothing here depends on game scripts.

const Cloner := preload("res://addons/penfight_tools/def_cloner.gd")
const VALIDATOR := "res://tools/validate_data.gd"
const REPORT_PATH := "user://penfight_validation.txt"
const SIM_SCRIPT := "res://tools/sim.sh"
const SIM_SUMMARY := "res://tools/sim/results/summary.md"
const DOCS_DIR := "res://docs/kb"
const MODES: Array[String] = ["bot", "hotseat", "sandbox"]
const DEFAULT_SIM_MATCHES := 20
const MAX_SIM_MATCHES := 1000
const POLL_SECONDS := 0.5
const OUTPUT_HEIGHT := 180.0

var _column: VBoxContainer
var _output: TextEdit
var _poll: Timer
var _job_pid: int = -1
var _on_job_done: Callable
var _pen_pickers: Array[OptionButton] = []
var _arena_pickers: Array[OptionButton] = []


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_column)
	_poll = Timer.new()
	_poll.wait_time = POLL_SECONDS
	_poll.timeout.connect(_check_job)
	add_child(_poll)
	_build_play_section()
	_build_create_section("pen", _pen_pickers)
	_build_create_section("arena", _arena_pickers)
	_build_check_section()
	refresh_lists()


## Re-reads the pen and arena files into every dropdown.
func refresh_lists() -> void:
	_fill(_pen_pickers, Cloner.list_ids("pen").keys())
	_fill(_arena_pickers, Cloner.list_ids("arena").keys())


func _build_play_section() -> void:
	_add_heading("Play a matchup")
	var arena := _add_picker("Arena", _arena_pickers)
	var p1 := _add_picker("P1 pen", _pen_pickers)
	var p2 := _add_picker("P2 pen", _pen_pickers)
	var mode := _add_picker("Mode", [])
	for id in MODES:
		mode.add_item(id)
	_add_button("Play", func() -> void:
		var args := ["--path", ProjectSettings.globalize_path("res://"), "--", "--quick", "--dev",
			"--arena=" + _picked(arena), "--p1=" + _picked(p1), "--p2=" + _picked(p2), "--mode=" + _picked(mode)]
		var pid := OS.create_process(OS.get_executable_path(), args)
		_say("Game started. Press F1 in the game to tune." if pid > 0 else "The game could not be started."))


func _build_create_section(kind: String, pickers: Array[OptionButton]) -> void:
	_add_heading("New " + kind)
	var id_edit := _add_text("Id", "lowercase, e.g. my_%s" % kind)
	var name_edit := _add_text("Name", "shown to players")
	var template := _add_picker("Copy from", pickers)
	_add_button("Create " + kind, func() -> void:
		var result := Cloner.clone(kind, id_edit.text.strip_edges(), _picked(template), name_edit.text.strip_edges())
		if result.has("error"):
			_say(result["error"])
			return
		_say("Created %s" % result["path"])
		id_edit.clear()
		name_edit.clear()
		refresh_lists()
		_open_new_file.call_deferred(result["path"]))


func _build_check_section() -> void:
	_add_heading("Check")
	_add_button("Validate data", _validate)
	var matches := SpinBox.new()
	matches.min_value = 1
	matches.max_value = MAX_SIM_MATCHES
	matches.value = DEFAULT_SIM_MATCHES
	var pens := _add_text("Pens", "all, or ids: classic,tank")
	var arena := _add_picker("Arena", _arena_pickers)
	_add_row("Matches", matches)
	_add_button("Run simulation", func() -> void: _simulate(pens.text.strip_edges(), _picked(arena), int(matches.value)))
	_output = TextEdit.new()
	_output.editable = false
	_output.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_output.custom_minimum_size.y = OUTPUT_HEIGHT
	_column.add_child(_output)
	_add_button("Refresh lists", refresh_lists)
	_add_button("Open docs folder", func() -> void: OS.shell_open(ProjectSettings.globalize_path(DOCS_DIR)))


func _validate() -> void:
	if not FileAccess.file_exists(VALIDATOR):
		_say("%s is missing." % VALIDATOR)
		return
	var report := ProjectSettings.globalize_path(REPORT_PATH)
	if FileAccess.file_exists(report):
		DirAccess.remove_absolute(report)
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", VALIDATOR, "--", "--out=" + report]
	_start_job("Checking the data...", OS.get_executable_path(), args, func(_exit_code: int) -> void:
		_say(FileAccess.get_file_as_string(report) if FileAccess.file_exists(report) else "The validator did not finish. Run tools/validate.sh to see why."))


func _simulate(pens: String, arena: String, matches: int) -> void:
	if not FileAccess.file_exists(SIM_SCRIPT):
		_say("%s is missing." % SIM_SCRIPT)
		return
	var args := [ProjectSettings.globalize_path(SIM_SCRIPT), "--matches=%d" % matches, "--pens=" + (pens if pens != "" else "all"), "--arena=" + arena]
	_start_job("Simulating, this can take a few minutes...", "bash", args, func(exit_code: int) -> void:
		if exit_code != 0:
			_say("The simulation failed. Run tools/sim.sh in a terminal to see why.")
			return
		_say(FileAccess.get_file_as_string(SIM_SUMMARY))
		OS.shell_open(ProjectSettings.globalize_path(SIM_SUMMARY)))


## Runs one background program at a time; on_done(exit_code) fires when it exits.
func _start_job(message: String, program: String, args: Array, on_done: Callable) -> void:
	if _job_pid > 0:
		_say("Still busy with the previous job.")
		return
	_job_pid = OS.create_process(program, PackedStringArray(args))
	if _job_pid <= 0:
		_say("Could not start %s." % program)
		return
	_on_job_done = on_done
	_say(message)
	_poll.start()


func _check_job() -> void:
	if OS.is_process_running(_job_pid):
		return
	_poll.stop()
	var exit_code := OS.get_process_exit_code(_job_pid)
	_job_pid = -1
	_on_job_done.call(exit_code)


## Makes the editor notice the new file, then shows it in the inspector.
func _open_new_file(path: String) -> void:
	var files := EditorInterface.get_resource_filesystem()
	files.update_file(path)
	EditorInterface.select_file(path)
	var res := ResourceLoader.load(path)
	if res:
		EditorInterface.edit_resource(res)


func _say(text: String) -> void:
	_output.text = text


func _picked(picker: OptionButton) -> String:
	return picker.get_item_text(picker.selected) if picker.selected >= 0 else ""


func _fill(pickers: Array[OptionButton], ids: Array) -> void:
	for picker in pickers:
		var before := _picked(picker)
		picker.clear()
		for id: String in ids:
			picker.add_item(id)
		if ids.has(before):
			picker.select(ids.find(before))


func _add_heading(text: String) -> void:
	_column.add_child(HSeparator.new())
	var label := Label.new()
	label.text = text.to_upper()
	_column.add_child(label)


func _add_picker(label: String, group: Array[OptionButton]) -> OptionButton:
	var picker := OptionButton.new()
	group.append(picker)
	_add_row(label, picker)
	return picker


func _add_text(label: String, hint: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = hint
	_add_row(label, edit)
	return edit


func _add_button(text: String, on_press: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_press)
	_column.add_child(button)


func _add_row(label: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var title := Label.new()
	title.text = label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_stretch_ratio = 0.5
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(control)
	_column.add_child(row)
