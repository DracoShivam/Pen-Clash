extends EdgeCase
## Exact edge cases of the table rules: ring-outs, props, odd flicks, hit cooldown.


func _plain(size: Vector2 = Vector2(7.0, 10.0), round_table: bool = false) -> ArenaDef:
	var def := ArenaDef.new()
	def.table_size = size
	if round_table:
		def.table_shape = ArenaDef.TableShape.ROUND
	return def


func _with_props(props: Array[Dictionary], size: Vector2 = Vector2(7.0, 10.0)) -> ArenaDef:
	var def := _plain(size)
	for data in props:
		var placement := ObstaclePlacement.new()
		placement.position = data.at
		placement.pushable = data.get("pushable", false)
		placement.scene_path = data.get("scene", "")
		placement.mass = data.get("mass", 1.0)
		placement.yaw_deg = data.get("yaw", 0.0)
		def.obstacles.append(placement)
	return def


func _settled(table: Table, seconds: float = 8.0) -> bool:
	await wait_physics(3)
	return await wait_until(func() -> bool: return table.pens.all(func(p: PenBody) -> bool: return p.is_settled()), ticks(seconds))


func test_centre_on_the_edge_is_in_and_past_it_is_out() -> void:
	for round_table: bool in [false, true]:
		for def in Catalog.pens:
			var table := make_table(_plain(Vector2(8.0, 8.0), round_table), [def])
			var pen := table.pens[0]
			for yaw: float in [0.0, 0.7, PI * 0.5]:
				for direction: Vector3 in [Vector3.RIGHT, Vector3.FORWARD]:
					var edge := table.arena.global_position + direction * 4.0
					pen.place(edge - direction * 0.002, yaw)
					await wait_physics(120)
					check(not pen.is_out, "%s half off (round=%s yaw %.1f) stays in" % [def.id, round_table, yaw])
					check_eq(pen_problem(pen, table.arena), "", "%s at the edge" % def.id)
					pen.place(edge + direction * 0.02, yaw)
					check(await wait_until(func() -> bool: return pen.is_out and pen.is_settled(), 600), "%s past the edge falls (round=%s yaw %.1f)" % [def.id, round_table, yaw])
			table.free_all()


func test_exact_edge_counts_as_table() -> void:
	var arena := Arena.build(_plain())
	add_child(arena)
	check(arena.is_over_table(Vector3(3.5, 0, 5.0)), "corner itself is table")
	check(not arena.is_over_table(Vector3(3.5001, 0, 0)))
	check_near(arena.distance_to_edge(Vector3(3.5, 0, 0), Vector3.RIGHT), 0.0)
	check(is_finite(arena.distance_to_edge(Vector3(3.5, 0, 0), Vector3.FORWARD)))
	check_eq(arena.distance_to_edge(Vector3.ZERO, Vector3.ZERO), INF, "no direction")


func test_pushable_prop_can_push_a_pen_off() -> void:
	var table := make_table(_with_props([{"at": Vector2(1.0, 0.0), "pushable": true, "mass": 5.0}]), [Catalog.default_pen()])
	var pen := table.pens[0]
	pen.place(table.arena.global_position + Vector3(3.2, 0, 0), 0.0)
	await wait_physics(2)
	var prop: RigidBody3D = table.arena.find_children("*", "RigidBody3D", true, false)[0]
	prop.linear_velocity = Vector3(9.0, 0, 0)
	check(await wait_until(func() -> bool: return pen.is_out, 600), "shoved off")


func test_hard_hit_props_never_break_pens() -> void:
	# A bolted and a loose prop, hit at full power by every pen; rebounds may ring out, never glitch.
	for loose: bool in [false, true]:
		var tables: Array[Table] = []
		for def in Catalog.pens:
			tables.append(make_table(_with_props([{"at": Vector2(0, -2.0), "pushable": loose}]), [def], tables.size()))
		await wait_physics(2)
		for table in tables:
			table.pens[0].launch(0.0, 1.0, 1.0, 0.6)
		for table in tables:
			check(await _settled(table), "%s settles after a prop hit" % table.pens[0].def.id)
			check_eq(pen_problem(table.pens[0], table.arena), "", "%s after a prop hit" % table.pens[0].def.id)
			table.free_all()


func test_wedged_pens_come_free() -> void:
	# Two bolted boxes with a gap barely wider than a pen, and two pens jammed into it.
	var tables: Array[Table] = []
	for def in Catalog.pens:
		var gap := def.radius * 2.0 + 0.06
		var arena_def := _with_props([{"at": Vector2(-0.4 - gap * 0.5, 0)}, {"at": Vector2(0.4 + gap * 0.5, 0)}])
		var table := make_table(arena_def, [def, Catalog.default_pen()], tables.size())
		table.pens[0].place(table.arena.global_position, 0.0)
		table.pens[1].place(table.arena.global_position + Vector3(0, 0, 0.9), PI * 0.5)
		tables.append(table)
	await wait_physics(2)
	for table in tables:
		table.pens[1].launch(0.0, 1.0)
	for table in tables:
		check(await _settled(table), "%s settles in the gap" % table.pens[0].def.id)
		for i in Config.rules.max_unstick_passes:
			if not PenSeparation.nudge_apart(table.pens, Config.physics):
				break
			await _settled(table)
		var label := String(table.pens[0].def.id)
		check(PenSeparation.surface_gap(table.pens[0], table.pens[1]) >= Config.physics.unstick_gap, "%s is not left touching" % label)
		# Still playable: a flick along the gap gets out.
		var pen := table.pens[0]
		var start := pen.global_position
		pen.launch(PI if table.pens[1].global_position.z < start.z else 0.0, 1.0)
		await _settled(table)
		check(start.distance_to(pen.global_position) > 1.0, "%s can leave the gap" % label)


func test_pens_never_rest_on_flat_props() -> void:
	var tables: Array[Table] = []
	for def in Catalog.pens:
		for yaw: float in [0.0, PI * 0.5]:
			var table := make_table(_with_props([{"at": Vector2(1.5, 0), "scene": "res://assets/props/ruler.tscn"}]), [def], tables.size())
			table.pens[0].place(table.arena.global_position + Vector3(1.5, 0, 0.3), yaw)
			table.pens[0].global_position.y = def.radius + 0.12
			tables.append(table)
	for table in tables:
		check(await _settled(table), "%s settles" % table.pens[0].def.id)
		check_eq(pen_problem(table.pens[0], table.arena), "", "%s dropped on the ruler" % table.pens[0].def.id)


func test_odd_flicks() -> void:
	for def in Catalog.pens:
		var table := make_table(_plain(Vector2(60, 60)), [def])
		var pen := table.pens[0]
		await wait_physics(2)
		pen.launch(0.0, 0.0)
		check_near(pen.linear_velocity.length(), def.min_launch_speed, 0.01, "zero power is the weakest shot")
		check(await _settled(table), "zero power settles")
		pen.launch(0.0, 0.0001, 1.0, 1.0)
		check(await _settled(table), "tiny power settles")
		pen.launch(0.0, 99.0)
		check(pen.linear_velocity.length() <= def.max_launch_speed + 0.01, "power is clamped")
		pen.launch(0.0, -5.0)
		check(pen.linear_velocity.length() >= def.min_launch_speed - 0.01, "negative power is clamped")
		pen.place(table.arena.global_position, 0.0)
		for spin: float in [-1.0, 1.0]:
			for yaw: float in [0.0, PI]:
				pen.launch(yaw, 1.0, 1.0, spin)
				check_near(pen.angular_velocity.length(), 0.0, 0.001, "along the pen: no spin")
			pen.launch(PI * 0.5, 1.0, 1.0, spin)
			check_near(absf(pen.angular_velocity.y), def.flick_spin, 0.001, "square: full spin")
			pen.launch(PI * 0.5, 1.0, 1.0, spin * 50.0)
			check_near(absf(pen.angular_velocity.y), def.flick_spin, 0.001, "flick point beyond the end is clamped")
		table.free_all()


## Hit-stop slows the game right when pens touch. The cooldown has to slow down with it,
## or one contact would count several times on screen and once in the simulator.
func test_hit_cooldown_follows_game_time() -> void:
	var table := make_table(_plain(), [PenDef.new(), PenDef.new()])
	# Speed changes only apply from the next frame on, so change it between frames.
	await get_tree().process_frame
	check(table.pens[0].claim_hit(table.pens[1]), "first hit counts")
	var normal_scale := Engine.time_scale
	Engine.time_scale = normal_scale * 0.03
	await wait_physics(60)
	check(not table.pens[0].claim_hit(table.pens[1]), "still cooling down during hit-stop")
	check(not table.pens[1].claim_hit(table.pens[0]), "for both pens")
	await get_tree().process_frame
	Engine.time_scale = normal_scale
	await wait_physics(ticks(Config.physics.hit_cooldown) + 1)
	check(table.pens[1].claim_hit(table.pens[0]), "ready again")


## Knockback soft cap (0 = off): the cap must hold hits back, and no cap must not break anything.
func test_soft_cap_on_and_off() -> void:
	var speeds: Array[float] = []
	for cap: float in [6.4, 0.0]:
		var tuning := Config.physics.duplicate() as PhysicsTuning
		tuning.knockback_soft_cap = cap
		var table := make_table(_plain(Vector2(60, 60)), [PenDef.new(), PenDef.new()], 0, tuning)
		table.pens[0].place(table.arena.global_position + Vector3(0, 0, 2.0), PI * 0.5)
		table.pens[1].place(table.arena.global_position, PI * 0.5)
		await wait_physics(2)
		table.pens[0].launch(0.0, 1.0, Config.rules.rage_max)
		var top: Array[float] = [0.0]
		for i in ticks(1.0):
			await get_tree().physics_frame
			top[0] = maxf(top[0], table.pens[1].linear_velocity.length())
		speeds.append(top[0])
		check(top[0] <= tuning.max_pen_speed + 0.5, "cap %.1f: speed %.1f" % [cap, top[0]])
		check(await _settled(table), "cap %.1f settles" % cap)
		table.free_all()
	print("   victim top speed at full rage: capped %.1f, uncapped %.1f" % [speeds[0], speeds[1]])
	check(speeds[0] < speeds[1], "the cap holds hits back")


## The bot and the aim preview must use the same leverage as the physics on every angle.
func test_lever_agrees_everywhere() -> void:
	var table := make_table(_plain(), [PenDef.new()])
	var pen := table.pens[0]
	for facing in 8:
		pen.place(table.arena.global_position, facing * 0.9)
		await wait_physics(1)
		for direction in 8:
			for point: float in [-1.0, -0.4, 0.5, 1.0]:
				var yaw := direction * 0.8
				check_near(FlickMath.lever(point, pen.get_yaw(), yaw), pen.flick_lever(yaw, point), 0.001, "aim preview")


## 200 random exchanges for every pair of pens: nothing glued, nothing endless.
func test_random_exchanges_never_stick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var lanes: Array[Dictionary] = []
	for a in Catalog.pens.size():
		for b in range(a, Catalog.pens.size()):
			for copy in 10:
				lanes.append({"table": make_table(_plain(), [Catalog.pens[a], Catalog.pens[b]], lanes.size()), "left": 20, "time": -1.0, "still": 0.0, "passes": 0, "turn": 0})
	var tuning := Config.physics
	var running := true
	while running:
		running = false
		for lane in lanes:
			if int(lane.left) <= 0:
				continue
			running = true
			var pens: Array[PenBody] = (lane.table as Table).pens
			if float(lane.time) < 0.0:
				for i in 2:
					if pens[i].is_out:
						pens[i].place((lane.table as Table).arena.get_spawn_position(i), rng.randf_range(-PI, PI))
				lane.turn = 1 - int(lane.turn)
				var shooter := pens[int(lane.turn)]
				var to_foe := pens[1 - int(lane.turn)].global_position - shooter.global_position
				shooter.launch(atan2(-to_foe.x, -to_foe.z) + rng.randf_range(-0.15, 0.15), rng.randf(), 1.0, rng.randf_range(-1.0, 1.0))
				lane.time = 0.0
				lane.still = 0.0
				lane.passes = 0
				continue
			lane.time = float(lane.time) + 1.0 / 120.0
			lane.still = float(lane.still) + 1.0 / 120.0 if pens[0].is_settled() and pens[1].is_settled() else 0.0
			var label := "%s vs %s" % [pens[0].def.id, pens[1].def.id]
			if float(lane.time) > Config.rules.max_resolve_time:
				fail(label + " grinds on forever")
			elif float(lane.still) < Config.rules.settle_hold_time:
				continue
			elif int(lane.passes) < Config.rules.max_unstick_passes and PenSeparation.nudge_apart(pens, tuning):
				lane.passes = int(lane.passes) + 1
				lane.time = 0.0
				lane.still = 0.0
				continue
			elif not pens[0].is_out and not pens[1].is_out and PenSeparation.surface_gap(pens[0], pens[1]) < tuning.unstick_gap:
				fail("%s left glued, gap %.3f" % [label, PenSeparation.surface_gap(pens[0], pens[1])])
			for pen in pens:
				var problem := pen_problem(pen, (lane.table as Table).arena)
				if problem != "":
					fail("%s: pen %d %s" % [label, pen.player_index, problem])
			lane.left = int(lane.left) - 1
			lane.time = -1.0
		await get_tree().physics_frame
