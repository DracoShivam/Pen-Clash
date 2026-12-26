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
	check(not arena.is_over_table(Vector3(3.501, 0, 0)))
	check_near(arena.distance_to_edge(Vector3(3.5, 0, 0), Vector3.RIGHT), 0.0)
	check(is_finite(arena.distance_to_edge(Vector3(3.5, 0, 0), Vector3.FORWARD)))
	check_eq(arena.distance_to_edge(Vector3.ZERO, Vector3.ZERO), INF, "no direction")


## Dragging a pen past the edge clamps it; the clamped spot itself has to be legal.
func test_clamped_spots_are_on_the_table() -> void:
	for arena_def in Catalog.arenas:
		var arena := Arena.build(arena_def)
		add_child(arena)
		var refused := 0
		for i in 720:
			for margin: float in [0.0, 0.3, 0.6]:
				var spot := arena.clamp_to_table(Vector3.FORWARD.rotated(Vector3.UP, i * 0.0087) * 50.0, margin)
				refused += 0 if arena.is_over_table(spot, margin) else 1
		check_eq(refused, 0, "%s: refused rim spots" % arena_def.id)
		arena.free()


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


func test_pens_slide_off_props_anywhere() -> void:
	var tables: Array[Table] = []
	for at: Vector2 in [Vector2.ZERO, Vector2(1.5, 0.0), Vector2(3.0, 4.4)]:
		for def in Catalog.pens:
			var table := make_table(_with_props([{"at": at, "scene": "res://assets/props/sticky_notes.tscn"}]), [def], tables.size())
			table.pens[0].place(table.arena.global_position + Vector3(at.x, 0, at.y), 0.4)
			table.pens[0].global_position.y = 0.6
			tables.append(table)
	for table in tables:
		var label := "%s on sticky notes at %s" % [table.pens[0].def.id, table.arena.def.obstacles[0].position]
		check(await _settled(table), label + " settles")
		check(not table.pens[0].is_out, label + " stays on the table")
		check_eq(pen_problem(table.pens[0], table.arena), "", label)


## The same shot must hit equally hard whoever fires it.
func test_hits_do_not_depend_on_the_seat() -> void:
	for ids: Array in [[&"classic", &"classic"], [&"bouncer", &"needle"], [&"tank", &"spinner"]]:
		for power: float in [0.1, 0.3, 1.0]:
			var peaks: Array[float] = []
			var ends: Array[Vector3] = []
			for shooter: int in [0, 1]:
				var defs: Array[PenDef] = [Catalog.get_pen(ids[shooter]), Catalog.get_pen(ids[1 - shooter])]
				var table := make_table(_plain(Vector2(60, 60)), defs)
				var victim := table.pens[1 - shooter]
				table.pens[shooter].place(Vector3(0, 0, 1.0), PI * 0.5)
				victim.place(Vector3.ZERO, PI * 0.5)
				await wait_physics(2)
				table.pens[shooter].launch(0.0, power)
				var peak: Array[float] = [0.0]
				for i in ticks(0.5):
					await get_tree().physics_frame
					peak[0] = maxf(peak[0], victim.linear_velocity.length())
				await _settled(table)
				peaks.append(peak[0])
				ends.append(victim.global_position)
				table.free_all()
			var label := "%s into %s at %.1f" % [ids[0], ids[1], power]
			check(peaks[0] > 0.5, label + " hits")
			check_near(peaks[1], peaks[0], peaks[0] * 0.01, label + ": P2 against P1")
			check(ends[0].distance_to(ends[1]) < 0.05, "%s: ends %s and %s" % [label, ends[0], ends[1]])


func test_pens_use_the_rules_they_are_given() -> void:
	var rules := MatchRules.new()
	rules.settle_linear_speed = 1.0
	var game := make_match(_plain(), [PenDef.new(), PenDef.new()], &"idle", 1, 0, rules)
	game.pens[0].linear_velocity = Vector3(0.9, 0, 0)
	check(game.pens[0].is_settled(), "the match's own settle speed counts")
	var table := make_table(_plain(), [PenDef.new()], 1)
	check_eq(table.pens[0].rules, Config.rules, "the normal rules without a match")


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
