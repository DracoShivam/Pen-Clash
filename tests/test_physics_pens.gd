extends TestCase
## Launch, knockback, ring-out and anti-stick behaviour of real pens on a big empty table.

const BIG_TABLE := Vector2(60.0, 60.0)
const MAX_TICKS := 1200

var _arena: Arena
var _pens: Array[PenBody] = []
var _impacts: Array[ImpactInfo] = []


func _build(size: Vector2 = BIG_TABLE) -> void:
	var def := ArenaDef.new()
	def.table_size = size
	_arena = Arena.build(def)
	add_child(_arena)
	Events.impact.connect(_on_impact)


func _exit_tree() -> void:
	if Events.impact.is_connected(_on_impact):
		Events.impact.disconnect(_on_impact)


func _on_impact(info: ImpactInfo) -> void:
	_impacts.append(info)


func _pen(id: StringName, pos: Vector3, yaw: float = 0.0) -> PenBody:
	var pen := PenBody.new()
	pen.setup(Catalog.get_pen(id), _pens.size(), null, null, _arena)
	add_child(pen)
	pen.place(pos, yaw)
	_pens.append(pen)
	return pen


func _settle() -> bool:
	await wait_physics(3)
	return await wait_until(func() -> bool: return _pens.all(func(p: PenBody) -> bool: return p.is_settled()), MAX_TICKS)


## Launches pen 0 at pen 1 and returns how far each travelled: (attacker after the hit, victim).
func _duel(attacker_id: StringName, victim_id: StringName, power: float, distance: float, victim_yaw: float = PI) -> Vector2:
	_build()
	var attacker := _pen(attacker_id, Vector3(0.0, 0.0, distance))
	var victim := _pen(victim_id, Vector3.ZERO, victim_yaw)
	await wait_physics(3)
	attacker.launch(0.0, power)
	var hit := await wait_until(func() -> bool: return not _impacts.is_empty(), MAX_TICKS)
	check(hit, "%s should reach %s" % [attacker_id, victim_id])
	var hit_pos := attacker.global_position
	check(await _settle(), "pens settle")
	check(PenSeparation.surface_gap(attacker, victim) > 0.0, "pens are not touching at rest")
	check_near(victim.global_position.y, victim.def.radius, 0.03, "victim lies flat")
	return Vector2(hit_pos.distance_to(attacker.global_position), victim.global_position.length())


func test_launch_matches_prediction() -> void:
	for def in Catalog.pens:
		for power: float in [0.2, 0.5, 1.0]:
			_build()
			var pen := _pen(def.id, Vector3.ZERO)
			await wait_physics(3)
			pen.launch(0.7, power)
			check(await _settle(), "%s settles" % def.id)
			var predicted := pen.predicted_travel_distance(power)
			var travelled := Vector2(pen.global_position.x, pen.global_position.z).length()
			print("   %s @%.1f travelled %.2f predicted %.2f" % [def.id, power, travelled, predicted])
			check_near(travelled, predicted, predicted * 0.15, "%s @%.1f" % [def.id, power])
			_clear()


func test_full_power_classic_slides_8_to_10() -> void:
	_build()
	var distance := _pen(&"classic", Vector3.ZERO).predicted_travel_distance(1.0)
	check(distance >= 8.0 and distance <= 10.0, "slid %.2f" % distance)


func test_sideways_flick_keeps_facing() -> void:
	_build()
	var pen := _pen(&"classic", Vector3.ZERO, -PI * 0.5)
	check(pen.get_forward().is_equal_approx(Vector3.RIGHT), "faces +X")
	await wait_physics(3)
	pen.launch(0.0, 0.7)
	check(await _settle(), "settles")
	check_near(pen.get_yaw(), -PI * 0.5, 0.02, "facing unchanged")
	check_near(pen.global_position.x, 0.0, 0.05, "no drift")
	check_near(-pen.global_position.z, pen.predicted_travel_distance(0.7), 0.6, "slid towards -Z")


func test_full_spin_turns() -> void:
	for def in Catalog.pens:
		_build()
		var pen := _pen(def.id, Vector3.ZERO, -PI * 0.5)
		await wait_physics(3)
		# Facing +X, tip end pushed towards -Z: square to the pen, so maximum spin.
		pen.launch(0.0, 1.0, 1.0, 1.0)
		check(pen.angular_velocity.y > 0.0, "tip pushed to the left of the facing turns counter-clockwise")
		var turned := [0.0, pen.get_yaw()]
		var stopped := await wait_until(func() -> bool:
			turned[0] += angle_difference(turned[1], pen.get_yaw())
			turned[1] = pen.get_yaw()
			return pen.is_settled(), MAX_TICKS)
		var turns: float = turned[0] / TAU
		print("   %s full-spin flick: %.2f turns, %.2f units" % [def.id, turns, pen.global_position.length()])
		check(stopped, "%s stops" % def.id)
		check(turns > 0.7 and turns < 6.5, "%s made %.2f turns" % [def.id, turns])
		check_near(pen.global_position.length(), pen.predicted_travel_distance(1.0, 1.0), 1.0, "spin costs distance")
		_clear()


func test_end_flick_along_the_pen_is_a_spear() -> void:
	_build()
	var pen := _pen(&"classic", Vector3.ZERO, 0.6)
	await wait_physics(3)
	pen.launch(0.6, 1.0, 1.0, 1.0)
	check_near(pen.angular_velocity.y, 0.0, 0.01, "no spin")
	check_near(pen.linear_velocity.length(), pen.def.max_launch_speed, 0.01, "no speed lost")


func test_spinning_end_whacks_neighbour() -> void:
	_build()
	var spinner := _pen(&"spinner", Vector3.ZERO)
	var victim := _pen(&"classic", Vector3(0.7, 0.0, 0.0))
	await wait_physics(3)
	spinner.angular_velocity = Vector3.UP * 20.0
	spinner.approach_spin = 20.0
	var turned := [0.0]
	await wait_until(func() -> bool:
		turned[0] = maxf(turned[0], absf(victim.angular_velocity.y))
		return not _impacts.is_empty() and turned[0] > 3.0, 240)
	check(await _settle(), "settles")
	check_near(victim.global_position.y, victim.def.radius, 0.03, "victim lies flat")
	var moved := victim.global_position.distance_to(Vector3(0.7, 0.0, 0.0))
	print("   spinning end moved the victim %.2f, strength %.2f" % [moved, _impacts[0].strength if _impacts else 0.0])
	check(moved > 1.5, "victim moved %.2f" % moved)
	check(turned[0] > 3.0, "victim picked up spin (%.1f rad/s)" % turned[0])
	check(not _impacts.is_empty() and _impacts[0].attacker_index == spinner.player_index, "spinner is the attacker")
	check(PenSeparation.surface_gap(spinner, victim) > 0.0, "not touching")


func test_broadside_sweep_hits_hard() -> void:
	_build()
	var attacker := _pen(&"classic", Vector3(0.0, 0.0, 4.0), PI * 0.5)
	var victim := _pen(&"classic", Vector3.ZERO, -PI * 0.5)
	await wait_physics(3)
	attacker.launch(0.0, 0.5)
	check(await _settle(), "settles")
	print("   half-power broadside from 4: victim %.2f" % victim.global_position.length())
	check(victim.global_position.length() >= 2.0, "victim moved %.2f" % victim.global_position.length())
	check(_impacts.size() > 0 and not _impacts[0].is_tip_hit, "a sweep is not a spear")
	check(absf(victim.global_position.x) < 0.3, "square hit pushes straight")


func test_half_power_hit_from_six_units() -> void:
	var moved: Vector2 = await _duel(&"classic", &"classic", 0.5, 6.0)
	print("   half power from 6: attacker %.2f victim %.2f" % [moved.x, moved.y])
	check(moved.y >= 2.0 and moved.y <= 3.5, "victim moved %.2f" % moved.y)
	check(moved.y > moved.x * 1.5, "victim flies clearly further than the attacker (%.2f vs %.2f)" % [moved.y, moved.x])
	check_eq(_impacts.size(), 1, "one impact per hit")
	check(_impacts[0].is_tip_hit, "nose-first counts as a tip hit")


## Weight itself, independent of roster balance: identical pens except for mass.
func test_heavy_beats_light() -> void:
	var heavy_on_light := await _mass_duel(2.4, 0.5)
	var light_on_heavy := await _mass_duel(0.5, 2.4)
	print("   mass 2.4->0.5 moved it %.2f, 0.5->2.4 moved it %.2f" % [heavy_on_light, light_on_heavy])
	check(heavy_on_light > light_on_heavy * 2.0, "heavy shoves light at least twice as far as the reverse")


func test_roster_tank_shrugs_off_what_launches_needle() -> void:
	var needle_moved: Vector2 = await _duel(&"classic", &"needle", 0.6, 3.0)
	_clear()
	var tank_moved: Vector2 = await _duel(&"classic", &"tank", 0.6, 3.0)
	print("   same classic shot: needle %.2f, tank %.2f" % [needle_moved.y, tank_moved.y])
	check(needle_moved.y > tank_moved.y * 1.15, "needle flies further than tank")


func _mass_duel(attacker_mass: float, victim_mass: float) -> float:
	_build()
	var masses: Array[float] = [attacker_mass, victim_mass]
	for i in 2:
		var pen := PenBody.new()
		var pen_def := PenDef.new()
		pen_def.mass = masses[i]
		pen.setup(pen_def, i, null, null, _arena)
		add_child(pen)
		pen.place(Vector3(0.0, 0.0, 3.0 if i == 0 else 0.0), PI * 0.5)
		_pens.append(pen)
	await wait_physics(3)
	_pens[0].launch(0.0, 0.6)
	check(await _settle(), "settles")
	var moved := _pens[1].global_position.length()
	_clear()
	return moved


func test_full_power_near_edge_rings_out() -> void:
	_build(Vector2(7.0, 10.0))
	var attacker := _pen(&"classic", Vector3(0.0, 0.0, 1.0))
	var victim := _pen(&"classic", Vector3(0.0, 0.0, -3.0), PI * 0.5)
	await wait_physics(3)
	attacker.launch(0.0, 1.0)
	check(await wait_until(func() -> bool: return victim.is_out, MAX_TICKS), "victim rings out")
	check(not attacker.is_out, "attacker stays on")


func test_off_centre_hit_spins_victim() -> void:
	_build()
	var attacker := _pen(&"spinner", Vector3(0.6, 0.0, 3.0))
	var victim := _pen(&"classic", Vector3.ZERO, PI * 0.5)
	await wait_physics(3)
	attacker.launch(0.0, 0.6)
	await wait_until(func() -> bool: return not _impacts.is_empty(), MAX_TICKS)
	check(absf(victim.angular_velocity.y) > 5.0, "spin was %.2f" % victim.angular_velocity.y)
	check(await _settle(), "settles after spinning")


func test_ring_out_then_fell() -> void:
	_build(Vector2(7.0, 10.0))
	var order: Array[String] = []
	var pen := _pen(&"classic", Vector3(0.0, 0.0, -3.0))
	pen.ring_out.connect(func(_p: PenBody) -> void: order.append("ring_out"))
	pen.fell.connect(func(_p: PenBody) -> void: order.append("fell"))
	await wait_physics(3)
	pen.launch(0.0, 1.0)
	check(await wait_until(func() -> bool: return order.size() >= 2, MAX_TICKS), "falls off")
	await wait_physics(120)
	check_eq(order, ["ring_out", "fell"] as Array[String], "signal order, once each")
	check(pen.is_out and pen.is_settled(), "out and done")
	pen.place(Vector3.ZERO, 0.5)
	await wait_physics(30)
	check(not pen.is_out and pen.is_settled(), "place() brings it back")
	check_near(pen.global_position.y, pen.def.radius, 0.02, "flat on the table again")
	check_near(pen.get_yaw(), 0.5, 0.01, "keeps the yaw")


func test_slow_edge_crossing_always_falls() -> void:
	_build(Vector2(7.0, 10.0))
	var pen := _pen(&"classic", Vector3(3.4, 0.0, 0.0))
	await wait_physics(3)
	pen.linear_velocity = Vector3(0.7, 0.0, 0.0)
	check(await wait_until(func() -> bool: return pen.is_out and pen.is_settled(), 360), "topples within 3 s")


func test_nudge_separates_overlapping_pens() -> void:
	for yaws: Vector2 in [Vector2(0.0, 0.0), Vector2(0.0, PI * 0.5), Vector2(0.3, -0.4)]:
		_build()
		var pen_a := _pen(&"classic", Vector3.ZERO, yaws.x)
		var pen_b := _pen(&"tank", Vector3(0.22, 0.0, 0.1), yaws.y)
		check(PenSeparation.nudge_apart(_pens, Config.physics), "needs a nudge")
		check(await _settle(), "settles")
		var gap := PenSeparation.surface_gap(pen_a, pen_b)
		check(gap >= Config.physics.unstick_gap, "gap %.3f" % gap)
		check(not PenSeparation.nudge_apart(_pens, Config.physics), "no second nudge")
		_clear()


func test_nudge_does_not_push_over_the_edge() -> void:
	_build(Vector2(7.0, 10.0))
	var edge_pen := _pen(&"classic", Vector3(3.4, 0.0, 0.0))
	_pen(&"classic", Vector3(3.15, 0.0, 0.0))
	PenSeparation.nudge_apart(_pens, Config.physics)
	await _settle()
	check(not edge_pen.is_out, "stays on the table")


func test_puppet_follows_net_state() -> void:
	_build()
	var source := _pen(&"classic", Vector3(1.0, 0.0, 1.0), 0.4)
	var puppet := _pen(&"classic", Vector3(-1.0, 0.0, 1.0))
	puppet.set_puppet(true)
	# In a real match both devices have their own world; here they share one, so keep them apart.
	puppet.collision_layer = 0
	puppet.collision_mask = 0
	source.collision_mask = PenBody.LAYER_TABLE
	for i in 60:
		puppet.apply_net_state(source.get_net_state())
		await get_tree().physics_frame
	check(puppet.global_position.distance_to(source.global_position) < 0.05, "reaches the host position")


func _clear() -> void:
	Events.impact.disconnect(_on_impact)
	for pen in _pens:
		pen.free()
	_pens.clear()
	_impacts.clear()
	_arena.free()


## Random messy hits: every shot must settle flat, on time and without pens left touching.
func test_random_flicks_never_stick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 24:
		_build()
		var ids: Array = Catalog.pens.map(func(d: PenDef) -> StringName: return d.id)
		var attacker := _pen(ids[i % 6], Vector3(0.0, 0.0, 2.5), rng.randf_range(-PI, PI))
		var victim := _pen(ids[(i / 6 + i) % 6], Vector3.ZERO, rng.randf_range(-PI, PI))
		await wait_physics(3)
		attacker.launch(rng.randf_range(-0.2, 0.2), rng.randf_range(0.4, 1.0), 1.0, rng.randf_range(-1.0, 1.0))
		var highest := [0.0]
		await wait_physics(3)
		var stopped := await wait_until(func() -> bool:
			highest[0] = maxf(highest[0], maxf(attacker.global_position.y, victim.global_position.y))
			return attacker.is_settled() and victim.is_settled(), 720)
		var label := "%s->%s #%d" % [attacker.def.id, victim.def.id, i]
		check(stopped, label + " settles within 6 s")
		if PenSeparation.nudge_apart(_pens, Config.physics):
			await _settle()
		check(PenSeparation.surface_gap(attacker, victim) >= Config.physics.unstick_gap, label + " ends up apart")
		check(highest[0] < 0.8, label + " hopped %.2f" % highest[0])
		for pen in _pens:
			check_near(pen.global_position.y, pen.def.radius, 0.03, label + " lies flat")
		_clear()
