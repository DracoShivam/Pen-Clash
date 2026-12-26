extends EdgeCase
## Long random duels between every pair of pens.


## 200 random exchanges for every pair of pens: nothing glued, nothing endless.
func test_random_exchanges_never_stick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var lanes: Array[Dictionary] = []
	for a in Catalog.pens.size():
		for b in range(a, Catalog.pens.size()):
			for copy in 10:
				lanes.append({"table": make_table(ArenaDef.new(), [Catalog.pens[a], Catalog.pens[b]], lanes.size()), "left": 20, "time": -1.0, "still": 0.0, "passes": 0, "turn": 0})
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
