extends Node3D
## Feel Lab: fire fake hits and tune data/feel/*.tres without playing a match.
## Open this scene and press F6. F1 opens the tuning panel for live edits.
## Screenshot: tools/gd.sh res://game/feel/feel_lab.tscn -- --shot=/abs/out.png [--case=strong]
## Dress both pens in cosmetics with --cosmetics=trail_starstruck,hit_love_tap (ids, comma separated).
## Cases: weak, medium, strong, tip, prop, ring_out, launch, rescue. --delay=seconds picks the moment.

const FONT_PATH := "res://assets/fonts/display.ttf"
const BACKDROP_PATH := "res://assets/environment/backdrop_default.tscn"
const TABLE_MATERIAL_PATH := "res://assets/materials/table_toon.tres"
const PEN_MODEL_PATH := "res://assets/pens/classic.tscn"
const BUTTON_FONT_SIZE := 30
## Real seconds between the ring-out and the rescue in the "rescue" case.
const RESCUE_DELAY := 0.3
const LAUNCH_DISTANCE := 6.0

## Hit strength of the three hit buttons (0..1).
@export_range(0.0, 1.0, 0.01) var weak_strength: float = 0.2
@export_range(0.0, 1.0, 0.01) var medium_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var strong_strength: float = 1.0
@export_range(0.0, 1.0, 0.01) var tip_strength: float = 0.6
## Speed of the stand-in pen when testing the launch (units/second).
@export_range(1.0, 40.0, 0.5) var launch_speed: float = 14.0
## Full turns the pen makes during a test launch (0 = no spin).
@export_range(0.0, 5.0, 0.25) var launch_spins: float = 1.5
## Real seconds between firing and the screenshot.
@export_range(0.0, 2.0, 0.01) var shot_delay: float = 0.2

var _attacker: int = 0
var _fake_match: MatchController
var _camera_home: Vector3
var _camera_fov: float
var _camera_roll_home: Basis

@onready var _camera: Camera3D = $Camera3D
@onready var _impact_point: Marker3D = $ImpactPoint
@onready var _buttons: GridContainer = $UI/Buttons


func _ready() -> void:
	_camera_home = _camera.position
	_camera_fov = _camera.fov
	_camera_roll_home = _camera.basis
	_paint_table()
	_dress_pen($PenP1, Style.PINK)
	_dress_pen($PenP2, Style.CYAN)
	_add_backdrop()
	_make_fake_match()
	for case: StringName in [&"weak", &"medium", &"strong", &"tip", &"prop", &"launch", &"ring_out", &"rescue"]:
		_add_button(case)
	if Config.has_arg("shot"):
		_take_shot.call_deferred()


func _process(_delta: float) -> void:
	_camera.position = _camera_home + Feel.get_shake_offset()
	_camera.basis = _camera_roll_home * Basis(Vector3.BACK, Feel.get_shake_roll())
	_camera.fov = _camera_fov + Feel.get_fov_kick()


## Fires one test case by name. The attacker alternates so both player colours show.
func fire(case: StringName) -> void:
	match case:
		&"weak": _hit(weak_strength)
		&"medium": _hit(medium_strength)
		&"strong": _hit(strong_strength)
		&"tip": _hit(tip_strength, true)
		&"prop": _hit(strong_strength, false, &"prop")
		&"ring_out": Events.pen_ring_out.emit(1 - _attacker, _impact_point.global_position)
		&"launch": _launch()
		&"rescue":
			Events.pen_ring_out.emit(_attacker, _impact_point.global_position)
			await get_tree().create_timer(RESCUE_DELAY, true, false, true).timeout
			Events.pen_rescued.emit(_attacker, _impact_point.global_position)
	_attacker = 1 - _attacker


func _hit(strength: float, is_tip: bool = false, kind: StringName = &"pen") -> void:
	var info := ImpactInfo.new()
	info.kind = kind
	info.strength = strength
	info.is_tip_hit = is_tip
	info.position = _impact_point.global_position
	info.direction = Vector3.FORWARD if _attacker == 0 else Vector3.BACK
	info.attacker_index = _attacker
	info.victim_index = 1 - _attacker if kind == &"pen" else -1
	Events.impact.emit(info)


func _launch() -> void:
	var pen := _fake_match.pens[_attacker]
	var side := 1.0 if _attacker == 0 else -1.0
	pen.position = Vector3(-1.2 * side, 0.12, 3.5 * side)
	var glide := pen.create_tween()
	glide.tween_property(pen, "position:z", -LAUNCH_DISTANCE * side, LAUNCH_DISTANCE / launch_speed).as_relative()
	glide.parallel().tween_property(pen, "rotation:y", launch_spins * TAU * side, LAUNCH_DISTANCE / launch_speed).as_relative()
	Events.pen_launched.emit(_attacker, 1.0)


## Uses the real scenery and lights when they exist.
func _add_backdrop() -> void:
	if ResourceLoader.exists(BACKDROP_PATH):
		add_child((load(BACKDROP_PATH) as PackedScene).instantiate())


## A match with two plain bodies, just enough for Feel to find the pens.
func _make_fake_match() -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.12
	capsule.height = 1.5
	_fake_match = MatchController.new()
	_fake_match.set_process(false)
	_fake_match.set_physics_process(false)
	_fake_match.config = _make_config()
	add_child(_fake_match)
	for i in 2:
		var pen := PenBody.new()
		pen.freeze = true
		pen.def = PenDef.new()
		pen.position = Vector3(20.0, 0.12, 0.0)
		var body := MeshInstance3D.new()
		body.mesh = capsule
		body.rotation.x = -PI / 2.0
		_dress_pen(body, Style.player_color(i))
		pen.add_child(body)
		_fake_match.add_child(pen)
		_fake_match.pens.append(pen)
	Events.match_started.emit(_fake_match)


## Both pens wear the cosmetics named on the command line.
func _make_config() -> MatchConfig:
	var config := MatchConfig.new()
	for i in 2:
		config.pens.append(PenDef.new())
		var loadout := Loadout.new()
		for id in Config.get_arg("cosmetics").split(",", false):
			loadout.wear(Catalog.get_cosmetic(StringName(id)))
		config.loadouts.append(loadout)
	return config


func _paint_table() -> void:
	var table: MeshInstance3D = $Table
	if not ResourceLoader.exists(TABLE_MATERIAL_PATH):
		_paint(table, Style.PURPLE)
		return
	var material := (load(TABLE_MATERIAL_PATH) as ShaderMaterial).duplicate() as ShaderMaterial
	material.set_shader_parameter(&"table_size", (table.mesh as PlaneMesh).size)
	table.material_override = material


## Shows the real pen model when it exists, else a plain capsule in the player colour.
func _dress_pen(stand_in: MeshInstance3D, color: Color) -> void:
	if not ResourceLoader.exists(PEN_MODEL_PATH):
		_paint(stand_in, color)
		return
	var model := (load(PEN_MODEL_PATH) as PackedScene).instantiate() as Node3D
	# The capsule stands along Y; pen models lie along Z.
	model.rotation.x = PI / 2.0
	stand_in.add_child(model)
	stand_in.mesh = null


func _paint(target: MeshInstance3D, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	target.material_override = material


func _add_button(case: StringName) -> void:
	var button := Button.new()
	button.text = String(case).replace("_", " ").to_upper()
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fill := Style.ORANGE if case == &"ring_out" else Style.PAPER
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, Style.box(fill if state == "normal" else Style.YELLOW))
		button.add_theme_color_override("font_%scolor" % ("" if state == "normal" else state + "_"), Style.INK)
	if ResourceLoader.exists(FONT_PATH):
		button.add_theme_font_override("font", load(FONT_PATH) as Font)
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(fire.bind(case))
	button.pressed.connect(func() -> void: Style.press(button))
	_buttons.add_child(button)


func _take_shot() -> void:
	await get_tree().create_timer(0.5).timeout
	fire(StringName(Config.get_arg("case", "strong")))
	var delay := float(Config.get_arg("delay", str(shot_delay)))
	await get_tree().create_timer(delay, true, false, true).timeout
	# Drawn on demand: a covered window is never redrawn, so waiting for a frame can hang.
	RenderingServer.force_draw()
	var error := get_viewport().get_texture().get_image().save_png(Config.get_arg("shot"))
	get_tree().quit(0 if error == OK else 1)
