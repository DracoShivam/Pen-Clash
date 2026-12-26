class_name EdgeCase
extends TestCase
## Shared bench for the edge-case tests (holds no tests itself). Runs the game many times
## faster than real time while every physics step stays exactly 1/120 s, and plays many
## tables side by side in one world.

## Must be a power of two, so the step length is bit-for-bit the normal one.
const SPEED_UP := 32
## Distance between neighbouring tables, and tables per row.
const TABLE_SPACING := 40.0
const TABLES_PER_ROW := 16

var _saved_ticks: int
var _saved_scale: float
var _saved_steps: int


func _enter_tree() -> void:
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_scale = Engine.time_scale
	_saved_steps = Engine.max_physics_steps_per_frame
	Engine.physics_ticks_per_second = _saved_ticks * SPEED_UP
	Engine.time_scale = float(SPEED_UP)
	Engine.max_physics_steps_per_frame = 8 * SPEED_UP


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.time_scale = _saved_scale
	Engine.max_physics_steps_per_frame = _saved_steps


## Ticks in this many seconds of game time.
func ticks(seconds: float) -> int:
	return roundi(seconds * _saved_ticks)


## Keeps the first few messages per test, so one systematic bug does not print thousands of lines.
func fail(message: String) -> void:
	if errors.size() < 12:
		errors.append(message)
	elif errors.size() == 12:
		errors.append("... and more")


## The first table stands on the world origin, like in the real game.
@warning_ignore("integer_division")
func table_origin(index: int) -> Vector3:
	var column := (index + TABLES_PER_ROW / 2) % TABLES_PER_ROW - TABLES_PER_ROW / 2
	return Vector3(column, 0.0, floori(float(index) / TABLES_PER_ROW)) * TABLE_SPACING


## A table with pens on it, `index` places along the bench.
func make_table(arena_def: ArenaDef, defs: Array[PenDef], index: int = 0, tuning: PhysicsTuning = null) -> Table:
	var table := Table.new()
	table.arena = Arena.build(arena_def)
	table.arena.position = table_origin(index)
	add_child(table.arena)
	for i in defs.size():
		var pen := PenBody.new()
		pen.setup(defs[i], i, null, tuning, table.arena)
		add_child(pen)
		pen.place(table.arena.get_spawn_position(i), table.arena.get_spawn_yaw(i))
		table.pens.append(pen)
	return table


## A headless match, `index` places along the bench. kind = a MatchConfig.CONTROLLER_* value.
## Seats that are not bots do nothing, so the test submits commands itself.
func make_match(arena_def: ArenaDef, defs: Array[PenDef], kind: StringName, match_seed: int, index: int = 0, rules: MatchRules = null, tuning: PhysicsTuning = null) -> MatchController:
	var config := MatchConfig.new()
	config.mode = &"sim"
	config.arena = arena_def
	config.pens = defs
	config.controllers = [MatchConfig.CONTROLLER_BOT, MatchConfig.CONTROLLER_BOT]
	config.rng_seed = match_seed
	config.rules = rules if rules else fast_rules()
	config.physics = tuning
	var game := MatchController.new()
	game.position = table_origin(index)
	add_child(game)
	game.setup(config)
	for i in 2:
		if kind == MatchConfig.CONTROLLER_BOT:
			(game.controllers[i] as BotController).instant = true
		else:
			game.controllers[i].free()
			game.controllers[i] = PlayerController.new()
			game.controllers[i].bind(game, i)
			game.add_child(game.controllers[i])
	return game


## The live rules without the pauses made for people.
func fast_rules() -> MatchRules:
	var rules := Config.rules.duplicate() as MatchRules
	rules.intro_time = 0.0
	rules.round_end_delay = 0.0
	return rules


func start_aiming(game: MatchController) -> void:
	game.start()
	await wait_phase(game, MatchController.Phase.AIMING)


func wait_phase(game: MatchController, phase: MatchController.Phase, seconds: float = 40.0) -> bool:
	return await wait_until(func() -> bool: return game.phase == phase, ticks(seconds))


## What is wrong with this pen's position right now ("" = nothing).
static func pen_problem(pen: PenBody, table: Arena) -> String:
	if not pen.global_transform.is_finite() or not pen.linear_velocity.is_finite() or not pen.angular_velocity.is_finite():
		return "has a NaN/infinite state"
	if pen.is_out:
		return ""
	if not table.is_over_table(pen.global_position):
		return "is off the table but not out"
	if absf(pen.global_position.y - pen.def.radius) > 0.04:
		return "rests at height %.3f, radius %.3f" % [pen.global_position.y, pen.def.radius]
	if absf(pen.global_basis.z.y) > 0.02:
		return "is tilted"
	return ""


## Is this pen's core (its body thinned by `slack`) inside any body on these layers?
static func is_inside(pen: PenBody, layers: int, slack: float) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = maxf(pen.def.radius - slack, 0.01)
	capsule.height = pen.def.length - slack * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = pen.global_transform * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	query.collision_mask = layers
	query.exclude = [pen.get_rid()]
	return not pen.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


class Table:
	var arena: Arena
	var pens: Array[PenBody] = []

	func free_all() -> void:
		for pen in pens:
			pen.free()
		arena.free()
