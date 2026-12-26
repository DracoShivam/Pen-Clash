extends TestCase
## Feel: API, rest state, and that game speed always comes back to normal.


func _strong_hit() -> ImpactInfo:
	var info := ImpactInfo.new()
	info.strength = 1.0
	info.is_tip_hit = true
	info.attacker_index = 0
	info.victim_index = 1
	return info


func _wait_real(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func test_at_rest_is_zero() -> void:
	Feel.reset()
	await get_tree().process_frame
	check_eq(Feel.get_shake_offset(), Vector3.ZERO, "offset")
	check_eq(Feel.get_shake_roll(), 0.0, "roll")
	check_eq(Feel.get_fov_kick(), 0.0, "fov")


func test_headless_impact_does_nothing() -> void:
	Feel.play_impact(_strong_hit())
	check_eq(Engine.time_scale, 1.0, "time_scale")


func test_impact_freezes_shakes_and_recovers() -> void:
	Feel.force_active = true
	Feel.play_impact(_strong_hit())
	check(Engine.time_scale < 0.5, "hit-stop should slow the game")
	await get_tree().process_frame
	await get_tree().process_frame
	check(Feel.get_shake_offset() != Vector3.ZERO, "should shake")
	check(Feel.get_fov_kick() > 0.0, "should kick the fov")
	await _wait_real(1.0)
	check_eq(Engine.time_scale, 1.0, "time_scale after a second")
	await _wait_real(1.0)
	check_eq(Feel.get_shake_offset(), Vector3.ZERO, "offset after two seconds")
	Feel.force_active = false


func test_reset_during_ring_out_restores_speed() -> void:
	Feel.force_active = true
	Events.pen_ring_out.emit(1, Vector3.ZERO)
	check(Engine.time_scale < 1.0, "ring-out should be slow motion")
	Feel.reset()
	check_eq(Engine.time_scale, 1.0, "time_scale after reset")
	Feel.force_active = false


func test_dilator_nesting_keeps_designer_speed() -> void:
	Engine.time_scale = 0.5
	var dilator := TimeDilator.new()
	dilator.slow(0.2, 0.5)
	dilator.freeze(0.02, 0.1)
	check_near(Engine.time_scale, 0.01, 0.0001, "freeze inside slow-mo")
	dilator.tick(0.2)
	check_near(Engine.time_scale, 0.1, 0.0001, "back to slow-mo")
	dilator.tick(0.4)
	check_near(Engine.time_scale, 0.5, 0.0001, "back to the original speed")
	Engine.time_scale = 1.0


func test_dilator_watchdog() -> void:
	var dilator := TimeDilator.new()
	dilator.freeze(0.02, 999.0)
	dilator.tick(TimeDilator.WATCHDOG_SECONDS + 0.1)
	check_eq(Engine.time_scale, 1.0, "watchdog")


func test_presets_load() -> void:
	for path: String in ["res://data/feel/default_feel.tres", "res://data/feel/feel_calm.tres"]:
		check(load(path) is FeelConfig, path)


func test_old_match_jingles_are_dropped() -> void:
	var played: Array[bool] = []
	var old_match := MatchController.new()
	add_child(old_match)
	Events.match_started.emit(old_match)
	Feel._jingles_free_at = Feel._now + 0.1
	Feel._after_jingles(func() -> void: played.append(true))
	old_match.free()
	await _wait_real(0.3)
	check(played.is_empty(), "a closed match must not play its queued jingles")


func test_rescue_calls_off_ring_out_slowmo() -> void:
	Feel.force_active = true
	Events.pen_ring_out.emit(1, Vector3.ZERO)
	Events.pen_rescued.emit(1, Vector3.ZERO)
	check_eq(Engine.time_scale, 1.0, "time_scale after rescue")
	Feel.reset()
	Feel.force_active = false
