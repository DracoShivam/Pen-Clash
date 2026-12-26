class_name PenPreview
extends SubViewportContainer
## Shows one pen in 3D: it rolls and sways so the whole silhouette stays readable.
## Uses PenDef.model_scene_path, or an inked capsule while the model does not exist.

const CAMERA_FOV := 20.0

## Turns of the barrel per second.
@export_range(0.0, 2.0, 0.05) var roll_speed: float = 0.25
## How far the pen swings left and right (degrees).
@export_range(0.0, 90.0, 1.0) var sway_deg: float = 22.0
@export_range(0.0, 5.0, 0.1) var sway_speed: float = 1.1
## Resting slant on screen (degrees).
@export_range(-90.0, 90.0, 1.0) var slant_deg: float = 32.0
## Fraction of the view the longest pen fills.
@export_range(0.3, 1.2, 0.05) var fill: float = 0.9
## Smallest length used for framing, so short pens still look shorter than long ones.
@export var reference_length: float = 1.55

var _viewport: SubViewport
var _camera: Camera3D
var _slant: Node3D
var _pivot: Node3D
var _model: Node3D
var _pen: PenDef
var _time: float = 0.0


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_camera = Camera3D.new()
	# The ink outline shader skips orthographic views, so use a long-lens perspective instead.
	_camera.fov = CAMERA_FOV
	_viewport.add_child(_camera)
	_viewport.add_child(_make_light())
	_viewport.add_child(_make_environment())
	_slant = Node3D.new()
	_viewport.add_child(_slant)
	_pivot = Node3D.new()
	_slant.add_child(_pivot)


func _ready() -> void:
	resized.connect(_frame_pen)
	_frame_pen()


func _process(delta: float) -> void:
	_time += delta
	_pivot.rotation.y = deg_to_rad(sin(_time * sway_speed) * sway_deg)
	_pivot.rotation.x = deg_to_rad(cos(_time * sway_speed * 0.7) * sway_deg * 0.3)
	if _model:
		_model.rotation.z = _time * TAU * roll_speed


## Swaps the pen on show. A null skin means the pen's default skin.
func show_pen(pen: PenDef, skin: SkinDef) -> void:
	if pen != _pen:
		_pen = pen
		if _model:
			_model.queue_free()
		_model = _load_model(pen)
		_pivot.add_child(_model)
		_frame_pen()
	if _model.has_method(&"apply_loadout"):
		_model.call(&"apply_loadout", SaveGame.get_loadout(pen))
	set_skin(skin if skin else pen.default_skin)


## Recolours the pen on show.
func set_skin(skin: SkinDef) -> void:
	if skin == null or _model == null:
		return
	if _model.has_method(&"apply_skin"):
		_model.call(&"apply_skin", skin)
	elif _model is MeshInstance3D:
		((_model as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = skin.primary


func _load_model(pen: PenDef) -> Node3D:
	if pen.model_scene_path != "" and ResourceLoader.exists(pen.model_scene_path):
		var scene := load(pen.model_scene_path) as PackedScene
		var visual := scene.instantiate() as Node3D if scene else null
		if visual:
			return visual
	return _make_capsule(pen)


func _frame_pen() -> void:
	if _pen == null or size.y <= 0.0:
		return
	var length := maxf(_pen.length, reference_length)
	var slant := deg_to_rad(slant_deg)
	# The pen lies along Z; turn it to face right, then slant it up.
	_slant.basis = Basis(Vector3.BACK, slant) * Basis(Vector3.UP, -PI * 0.5)
	var aspect := size.x / size.y
	# The barrel's thickness counts too, or short stages cut off the ends.
	var thickness := _pen.radius * 2.0
	var tall := length * sin(absf(slant)) + thickness * cos(slant)
	var wide := length * cos(slant) + thickness * sin(absf(slant))
	var needed := maxf(tall, wide / aspect)
	_camera.position.z = needed / fill * 0.5 / tan(deg_to_rad(CAMERA_FOV * 0.5))


func _make_capsule(pen: PenDef) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = pen.radius
	mesh.height = pen.length
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Style.INK
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = Style.WORLD_OUTLINE
	var flat := StandardMaterial3D.new()
	flat.albedo_color = Style.PINK
	flat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	flat.next_pass = ink
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = flat
	# Capsules stand along Y; pens lie along Z.
	out.rotation.x = PI * 0.5
	out.rotation_order = EULER_ORDER_ZXY
	return out


func _make_light() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	return light


func _make_environment() -> WorldEnvironment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Style.PURPLE
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Style.PAPER
	environment.ambient_light_energy = 0.4
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var out := WorldEnvironment.new()
	out.environment = environment
	return out
