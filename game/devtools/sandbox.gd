extends Node3D
## Free-play test bench: no turns, no timer, no winner. AIM is the flick direction, FACING
## is how the pen lies and FLICK POINT where along the pen the finger hits, exactly like in a match.
## Uses a real MatchController that is set up but never started, so pens, arena, cosmetics and
## Feel behave as in the game while no turn, timer or score ever runs.
## Launch: tools/play.sh <arena> <p1> <p2> sandbox, or run sandbox.tscn (F6).

enum DragMode { SHOOT, MOVE }

## Caption size of the FIRE! button, the one hero of this screen.
const FIRE_FONT_SIZE := 44
## World units of pull-back that count as a full-power shot when dragging a pen.
@export_range(1.0, 8.0, 0.1) var full_pull_distance: float = 3.0
## How close to a pen (world units) a touch must start to grab it.
@export_range(0.2, 2.0, 0.05) var grab_radius: float = 0.7
## Length of the aim arrow at full power.
@export_range(0.5, 8.0, 0.1) var arrow_length: float = 3.5
@export_range(0.05, 1.0, 0.01) var arrow_width: float = 0.22

const PLAYER_COUNT := 2
const ARROW_HEIGHT := 0.03
const ARROW_MIN_LENGTH := 0.6
const START_POWER := 70.0
## Angle between the pen and its flick for a full-width sweep.
const BROADSIDE_DEG := 90.0
const READOUT_SIZE := 22

var _match: MatchController
## Shortcuts into _match.
var _arena: Arena
var _pens: Array[PenBody] = []
var _pen_defs: Array[PenDef] = []
var _arena_def: ArenaDef
var _active: int = 0
var _drag_mode: DragMode = DragMode.SHOOT
var _grabbed: PenBody
var _orbiting: bool = false
## What REPEAT replays: {"player", "yaw", "power", "point", "spots": [[position, yaw], ...]}.
var _last_shot: Dictionary = {}

@onready var _world: Node3D = %World
@onready var _camera: SandboxCamera = %Camera
@onready var _recorder: ShotRecorder = %Recorder
@onready var _readout: Label = %Readout
@onready var _aim: HSlider = %Aim
@onready var _facing: HSlider = %Facing
@onready var _power: HSlider = %Power
@onready var _flick_point: HSlider = %FlickPoint
@onready var _arrow := FlatShapeMesh.new()


func _ready() -> void:
	add_child(_arrow)
	_read_start_setup()
	_setup_ui()
	_rebuild()


## Puts pens and props back at the arena's spawn points.
func reset_positions() -> void:
	_recorder.cancel()
	_arena.reset_props()
	for i in PLAYER_COUNT:
		_pens[i].place(_arena.get_spawn_position(i), _arena.get_spawn_yaw(i))
	aim_at_opponent()


## Fires the active pen with the current sliders.
func fire() -> void:
	if _pens[_active].is_out:
		_readout.text = "THIS PEN IS OFF THE TABLE: PRESS RESET"
		return
	var spots: Array = []
	for pen in _pens:
		spots.append([pen.global_position, pen.get_yaw()])
	_last_shot = {"player": _active, "yaw": deg_to_rad(_aim.value), "power": _power.value / 100.0, "point": _flick_point.value, "spots": spots}
	_launch(_last_shot)


## Puts everything back and fires the same shot again, to compare before/after a tweak.
func repeat_last_shot() -> void:
	if _last_shot.is_empty():
		_readout.text = "FIRE A SHOT FIRST"
		return
	_arena.reset_props()
	var spots: Array = _last_shot["spots"]
	for i in PLAYER_COUNT:
		_pens[i].place(spots[i][0], spots[i][1])
	# Let the physics engine register the teleport before launching.
	await get_tree().physics_frame
	_launch(_last_shot)


## Sets up a classic flick with the active pen: facing relative to the aim, and
## flick point (-1 = tail end, 0 = middle, 1 = tip end).
func apply_preset(facing_from_aim_deg: float, flick_point: float) -> void:
	_facing.value = rad_to_deg(wrapf(deg_to_rad(_aim.value + facing_from_aim_deg), -PI, PI))
	_flick_point.value = flick_point


## Points the flick (not the pen) at the other pen.
func aim_at_opponent() -> void:
	var to := _pens[1 - _active].global_position - _pens[_active].global_position
	_aim.value = rad_to_deg(atan2(-to.x, -to.z))


func _launch(shot: Dictionary) -> void:
	var shooter := _pens[int(shot["player"])]
	shooter.launch(shot["yaw"], shot["power"], 1.0, shot["point"])
	Events.pen_launched.emit(shooter.player_index, shot["power"])
	_recorder.begin(shooter, _pens[1 - shooter.player_index], shot["point"])
	_readout.text = "..."


func _read_start_setup() -> void:
	var config: MatchConfig = App.get("pending_config")
	_arena_def = config.arena if config and config.arena else Catalog.get_arena(StringName(Config.get_arg("arena")))
	if _arena_def == null:
		_arena_def = Catalog.default_arena()
	for i in PLAYER_COUNT:
		var pen := Catalog.get_pen(StringName(Config.get_arg("p%d" % (i + 1))))
		if config and i < config.pens.size() and config.pens[i]:
			pen = config.pens[i]
		_pen_defs.append(pen if pen else Catalog.default_pen())


func _setup_ui() -> void:
	(%Ui as Control).theme = DevtoolsTheme.get_theme()
	_readout.add_theme_font_size_override("font_size", READOUT_SIZE)
	if DevtoolsTheme.display_font():
		_readout.add_theme_font_override("font", DevtoolsTheme.display_font())
	_power.value = START_POWER
	_fill_options(%ArenaPick, Catalog.arenas, _arena_def, func(def: Resource) -> void: _arena_def = def)
	_fill_options(%P1Pick, Catalog.pens, _pen_defs[0], func(def: Resource) -> void: _pen_defs[0] = def)
	_fill_options(%P2Pick, Catalog.pens, _pen_defs[1], func(def: Resource) -> void: _pen_defs[1] = def)
	DevtoolsTheme.tint(%P1Pick, Style.player_color(0))
	DevtoolsTheme.tint(%P2Pick, Style.player_color(1))
	DevtoolsTheme.tint(%Fire, Style.YELLOW)
	(%Fire as Button).add_theme_font_size_override("font_size", FIRE_FONT_SIZE)
	(%Fire as Button).pressed.connect(fire)
	(%Repeat as Button).pressed.connect(repeat_last_shot)
	(%Reset as Button).pressed.connect(reset_positions)
	(%AimAt as Button).pressed.connect(aim_at_opponent)
	(%Tune as Button).pressed.connect(DevTools.toggle_panel)
	(%Menu as Button).pressed.connect(func() -> void: App.call("goto_menu"))
	(%Menu as Button).visible = App.has_method("goto_menu")
	(%Sweep as Button).pressed.connect(apply_preset.bind(BROADSIDE_DEG, 0.0))
	(%Spear as Button).pressed.connect(apply_preset.bind(0.0, 0.0))
	(%Helicopter as Button).pressed.connect(apply_preset.bind(BROADSIDE_DEG, 1.0))
	_facing.value_changed.connect(_on_facing_changed)
	(%Shooter as Button).pressed.connect(func() -> void: _select(1 - _active))
	(%Drag as Button).pressed.connect(_toggle_drag_mode)
	_recorder.finished.connect(func(text: String) -> void: _readout.text = text)


func _fill_options(options: OptionButton, defs: Array, current: Resource, on_pick: Callable) -> void:
	for def: Resource in defs:
		options.add_item(String(def.get("display_name")).to_upper())
	options.select(defs.find(current))
	options.item_selected.connect(func(index: int) -> void:
		on_pick.call(defs[index])
		_rebuild())


## Builds a fresh arena and pens from the current picks.
func _rebuild() -> void:
	_recorder.cancel()
	_last_shot = {}
	_grabbed = null
	if _match:
		_world.remove_child(_match)
		_match.queue_free()
	_match = MatchController.new()
	_world.add_child(_match)
	_match.setup(App.make_config(App.MODE_SANDBOX, _pen_defs[0], _pen_defs[1], _arena_def))
	_arena = _match.arena
	_pens = _match.pens
	# Lets Feel find the pens (trails, speed lines, cosmetics) without starting any turns.
	Events.match_started.emit(_match)
	reset_positions()
	_select(_active)


func _select(player_index: int) -> void:
	_active = player_index
	var button: Button = %Shooter
	button.text = "P%d SHOOTS" % (player_index + 1)
	DevtoolsTheme.tint(button, Style.player_color(player_index))
	aim_at_opponent()


func _toggle_drag_mode() -> void:
	_drag_mode = DragMode.MOVE if _drag_mode == DragMode.SHOOT else DragMode.SHOOT
	(%Drag as Button).text = "DRAG: SHOOT" if _drag_mode == DragMode.SHOOT else "DRAG: MOVE"


## Rotates the active pen on the spot.
func _on_facing_changed(degrees: float) -> void:
	if not _can_flick():
		return
	_recorder.cancel()
	_pens[_active].place(_pens[_active].global_position, deg_to_rad(degrees))


func _process(_delta: float) -> void:
	_facing.editable = _can_flick()
	_facing.set_value_no_signal(rad_to_deg(_pens[_active].get_yaw()))
	(%FacingLabel as Label).text = "FACING %d" % roundi(_facing.value)
	(%FlickPointLabel as Label).text = "FLICK POINT %+.2f" % _flick_point.value
	(%AimLabel as Label).text = "AIM %d" % roundi(_aim.value)
	(%PowerLabel as Label).text = "POWER %d%%" % roundi(_power.value)
	_camera.drawer_open = DevTools.is_panel_open()
	_draw_arrow()


## Mouse events also cover touch: Godot emulates them for the first finger.
func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button:
		_on_button(button)
	elif event is InputEventMouseMotion:
		_on_drag(event as InputEventMouseMotion)


func _on_button(button: InputEventMouseButton) -> void:
	if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
		_camera.zoom(1.0)
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
		_camera.zoom(-1.0)
	elif button.button_index != MOUSE_BUTTON_LEFT:
		return
	elif button.pressed:
		_grabbed = _pen_near(_camera.screen_to_table(button.position))
		_orbiting = _grabbed == null
		if _grabbed:
			_select(_grabbed.player_index)
	else:
		if _grabbed and _drag_mode == DragMode.SHOOT and _pull(button.position).length() > grab_radius:
			fire()
		_grabbed = null
		_orbiting = false


func _on_drag(motion: InputEventMouseMotion) -> void:
	if _orbiting:
		_camera.orbit(motion.relative)
	elif _grabbed and _drag_mode == DragMode.MOVE:
		_recorder.cancel()
		_grabbed.place(_arena.clamp_to_table(_camera.screen_to_table(motion.position)), _grabbed.get_yaw())
	elif _grabbed:
		var pull := _pull(motion.position)
		if pull.length() > grab_radius:
			_aim.value = rad_to_deg(atan2(pull.x, pull.z))
			_power.value = clampf(pull.length() / full_pull_distance, 0.0, 1.0) * 100.0


## Flat vector from the grabbed pen to the pointer. The shot goes the opposite way.
func _pull(screen_pos: Vector2) -> Vector3:
	var pull := _camera.screen_to_table(screen_pos) - _grabbed.global_position
	pull.y = 0.0
	return pull


func _pen_near(point: Vector3) -> PenBody:
	var best: PenBody = null
	var best_distance := grab_radius
	for pen in _pens:
		var spine := pen.get_forward() * pen.def.length * 0.5
		var closest := Geometry3D.get_closest_point_to_segment(point, pen.global_position - spine, pen.global_position + spine)
		var distance := Vector2(closest.x - point.x, closest.z - point.z).length()
		if not pen.is_out and distance < best_distance:
			best = pen
			best_distance = distance
	return best


## The active pen is lying still on the table.
func _can_flick() -> bool:
	return not _pens[_active].is_out and _pens[_active].is_settled()


## The arrow runs through the flick point and starts where that line leaves the pen.
func _draw_arrow() -> void:
	var pen := _pens[_active]
	_arrow.visible = _can_flick()
	if not _arrow.visible:
		return
	var direction := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(_aim.value))
	var spine := pen.get_forward() * pen.def.length * 0.5
	var offset := spine * _flick_point.value
	var to_edge := maxf(absf(spine.dot(direction)) - offset.dot(direction), pen.def.radius)
	var start := pen.global_position + offset + direction * to_edge
	start.y = ARROW_HEIGHT
	var length := maxf(arrow_length * _power.value / 100.0, ARROW_MIN_LENGTH)
	_arrow.begin()
	_add_arrow(start, direction, length, Style.WORLD_OUTLINE * 2.0, Style.INK)
	_add_arrow(start + Vector3.UP * ARROW_HEIGHT, direction, length, 0.0, Style.player_color(_active))
	_arrow.finish()


func _add_arrow(start: Vector3, direction: Vector3, length: float, grow: float, color: Color) -> void:
	var neck := start + direction * length
	var head := arrow_width * 2.5
	_arrow.strip(start - direction * grow, neck, arrow_width + grow * 2.0, color)
	_arrow.arrow_head(neck - direction * grow, direction, head + grow * 3.0, head + grow * 4.0, color)
