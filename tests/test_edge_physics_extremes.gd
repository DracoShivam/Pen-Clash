extends EdgeCase
## Hard flicks of every pen on every arena, from everywhere, in every direction. Each lane plays
## its own queue of shots exactly like a match would: flick, settle, un-stick nudges, check.
## EDGE_FULL=1 in the environment plays every combination (minutes) instead of a spread sample.

const LANES_PER_COMBO := 6
const DIRECTIONS := 16
const RANDOM_SPOTS := 12
## Shots per random spot in the quick version; the sample rotates through all 48 flicks.
const SHOTS_PER_SPOT := 3
const PROP_SLACK := 0.04


func test_every_pen_on_every_arena() -> void:
	var full := OS.get_environment("EDGE_FULL") == "1"
	var lanes: Array[Lane] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var total := 0
	for arena_def in Catalog.arenas:
		for p in Catalog.pens.size():
			var shots: Array[Dictionary] = []
			for flick in DIRECTIONS * 3:
				shots.append({"flick": flick, "spot": -1, "seed": 0})
			for spot in RANDOM_SPOTS:
				var spot_seed := rng.randi()
				for n in (DIRECTIONS * 3 if full else SHOTS_PER_SPOT):
					var flick := n if full else (spot * SHOTS_PER_SPOT * 5 + n * 17 + p) % (DIRECTIONS * 3)
					shots.append({"flick": flick, "spot": spot, "seed": spot_seed})
			total += shots.size()
			var combo: Array[Lane] = []
			for i in LANES_PER_COMBO:
				var foe := Catalog.pens[(p + i) % Catalog.pens.size()]
				var lane := Lane.new()
				lane.test = self
				lane.table = make_table(arena_def, [Catalog.pens[p], foe], lanes.size())
				combo.append(lane)
				lanes.append(lane)
			for i in shots.size():
				combo[i % LANES_PER_COMBO].queue.append(shots[i])
	await wait_physics(2)
	var guard := ticks(3000.0 if full else 400.0)
	while not lanes.all(func(l: Lane) -> bool: return l.is_done) and guard > 0:
		for lane in lanes:
			lane.step()
		guard -= 1
		await get_tree().physics_frame
	check(guard > 0, "all shots finished")
	var longest := 0.0
	var passes := 0
	for lane in lanes:
		longest = maxf(longest, lane.longest)
		passes = maxi(passes, lane.most_passes)
	print("   %d shots, longest %.2f s, most un-stick passes %d" % [total, longest, passes])


class Lane:
	enum Step { PLACE, FLICK, RUN }
	var test: EdgeCase
	var table: EdgeCase.Table
	var queue: Array[Dictionary] = []
	var is_done := false
	var longest := 0.0
	var most_passes := 0
	var _step := Step.PLACE
	var _wait := 0
	var _shot: Dictionary
	var _time := 0.0
	var _still := 0.0
	var _passes := 0

	func step() -> void:
		if is_done:
			return
		if _wait > 0:
			_wait -= 1
			return
		match _step:
			Step.PLACE:
				_place()
			Step.FLICK:
				_flick()
			Step.RUN:
				_run()

	func _place() -> void:
		if queue.is_empty():
			is_done = true
			# Finished lanes stop costing time.
			for pen in table.pens:
				pen.process_mode = Node.PROCESS_MODE_DISABLED
			return
		_shot = queue.pop_back()
		table.arena.reset_props()
		for i in 2:
			table.pens[i].place(table.arena.get_spawn_position(i), table.arena.get_spawn_yaw(i))
		_step = Step.FLICK
		_wait = 2

	func _flick() -> void:
		if int(_shot.spot) >= 0:
			_scatter()
		var direction := TAU * float(int(_shot.flick) % DIRECTIONS) / DIRECTIONS
		table.pens[0].launch(direction, 1.0, 1.0, float(floori(int(_shot.flick) / float(DIRECTIONS)) - 1))
		_time = 0.0
		_still = 0.0
		_passes = 0
		_step = Step.RUN

	func _scatter() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_shot.seed)
		var half := table.arena.def.table_size * 0.5
		if table.arena.def.table_shape == ArenaDef.TableShape.ROUND:
			half.y = half.x
		var taken := Vector3.INF
		for pen in table.pens:
			for attempt in 200:
				var spot := table.arena.global_position + Vector3(rng.randf_range(-half.x, half.x), 0.0, rng.randf_range(-half.y, half.y))
				var yaw := rng.randf_range(-PI, PI)
				if table.arena.is_over_table(spot, Config.rules.reposition_edge_margin) and spot.distance_to(taken) > 2.0 \
						and table.arena.is_spot_free(spot, yaw, pen):
					pen.place(spot, yaw)
					taken = spot
					break

	func _run() -> void:
		var delta := 1.0 / 120.0
		_time += delta
		var tuning := table.pens[0].tuning
		var all_still := true
		for pen in table.pens:
			if not pen.global_transform.is_finite():
				test.fail(_label(pen) + " NaN in flight")
				is_done = true
				return
			# The cap covers sliding; over the edge gravity may add to it.
			if not pen.is_out and pen.linear_velocity.length() > tuning.max_pen_speed + 0.5:
				test.fail(_label(pen) + " moves at %.1f" % pen.linear_velocity.length())
			all_still = all_still and pen.is_settled()
		_still = _still + delta if all_still else 0.0
		if _time > Config.rules.max_resolve_time:
			test.fail("%s never settles: %s" % [_label(table.pens[0]), _state()])
		elif _still < Config.rules.settle_hold_time:
			return
		elif _passes < Config.rules.max_unstick_passes and PenSeparation.nudge_apart(table.pens, tuning):
			_passes += 1
			longest = maxf(longest, _time)
			_time = 0.0
			_still = 0.0
			return
		else:
			longest = maxf(longest, _time)
			most_passes = maxi(most_passes, _passes)
			_check_rest()
		_step = Step.PLACE

	func _check_rest() -> void:
		var pens := table.pens
		for pen in pens:
			var problem := EdgeCase.pen_problem(pen, table.arena)
			if problem != "":
				test.fail("%s %s" % [_label(pen), problem])
			elif not pen.is_out and EdgeCase.is_inside(pen, PenBody.LAYER_PROPS | PenBody.LAYER_TABLE, PROP_SLACK):
				test.fail(_label(pen) + " ended inside a prop or the table")
		if not pens[0].is_out and not pens[1].is_out and PenSeparation.surface_gap(pens[0], pens[1]) < pens[0].tuning.unstick_gap:
			test.fail("%s pens glued, gap %.3f %s" % [_label(pens[0]), PenSeparation.surface_gap(pens[0], pens[1]), _state()])

	func _state() -> String:
		var parts := PackedStringArray()
		for pen in table.pens:
			parts.append("%s out=%s at %s v=%.2f w=%.2f" % [pen.def.id, pen.is_out, pen.global_position - table.arena.global_position, pen.linear_velocity.length(), pen.angular_velocity.length()])
		return "; ".join(parts)

	func _label(pen: PenBody) -> String:
		return "%s: %s vs %s, flick %d, spot %d: pen %d (%s)" % [table.arena.def.id, table.pens[0].def.id, table.pens[1].def.id, _shot.flick, _shot.spot, pen.player_index, pen.def.id]
