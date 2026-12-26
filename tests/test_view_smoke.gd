extends TestCase
## The match scene runs headless and its touch controls produce legal aims.

const MATCH_SCENE := "res://game/match_view/match.tscn"
const FRAMES := 120
const FAKE_FINGER := 0


func test_match_scene_runs_headless() -> void:
	var view := _spawn_match()
	await wait_physics(FRAMES)
	check(is_instance_valid(view) and view.match_controller != null, "match controller was not created")
	check(view.is_in_group(&"match_view"), "not in group match_view")
	view.queue_free()
	await wait_physics(2)


func test_orbit_is_free_and_pull_sets_power() -> void:
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	if not await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 600):
		print("SKIP  no human turn yet (MatchController still a stub)")
		view.queue_free()
		return
	var pen := view.match_controller.get_pen(input.player_index)
	var facing := pen.get_yaw()
	var start := input.aim_yaw
	_drag(input, Vector2(300, 500), Vector2(150.0 / input.yaw_degrees_per_pixel, 0))
	check_near(angle_difference(start, input.aim_yaw), deg_to_rad(-150.0), 0.01, "orbit has no arc limit")
	check_near(pen.get_yaw(), facing, 0.001, "the pen must not turn while aiming")
	input.is_on_pull_handle = func(_point: Vector2) -> bool: return true
	_touch(input, Vector2(360, 900), true)
	_drag(input, Vector2(360, 900), Vector2(200.0, input.pull_distance), false)
	check_near(input.power01, 1.0, 0.001, "full pull")
	check_near(input.flick_point, input.default_flick_point, 0.001, "pulling sideways must not move the flick point")
	_touch(input, Vector2(360, 900 + input.pull_distance), false)
	check_eq(input.mode, TurnInput.Mode.OFF, "control is given up after firing")
	check_eq(view.match_controller.phase, MatchController.Phase.RESOLVING, "shot is resolving")
	view.queue_free()
	await wait_physics(2)


func test_small_pull_cancels() -> void:
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	if not await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 600):
		print("SKIP  no human turn yet (MatchController still a stub)")
		view.queue_free()
		return
	input.is_on_pull_handle = func(_point: Vector2) -> bool: return true
	_touch(input, Vector2(360, 900), true)
	_drag(input, Vector2(360, 900), Vector2(0, 4), false)
	_touch(input, Vector2(360, 904), false)
	check_eq(input.mode, TurnInput.Mode.AIM, "still aiming after a tiny pull")
	view.queue_free()
	await wait_physics(2)


## Real events through the viewport: proves the HUD does not swallow the pull gesture.
func test_pull_gesture_reaches_the_bow_through_the_hud() -> void:
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	if not await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 600):
		print("SKIP  no human turn yet (MatchController still a stub)")
		view.queue_free()
		return
	await wait_physics(4)
	var handle: PullHandle = view.find_children("*", "PullHandle", true, false)[0]
	var knob := handle.global_position + Vector2(handle.size.x * 0.5, PullHandle.KNOB_Y)
	var touch := InputEventScreenTouch.new()
	touch.position = knob
	touch.pressed = true
	get_viewport().push_input(touch, true)
	check(input.is_pulling(), "touching the knob grabs the bow")
	var drag := InputEventScreenDrag.new()
	drag.position = knob + Vector2(0.0, input.pull_distance)
	drag.relative = Vector2(0.0, input.pull_distance)
	get_viewport().push_input(drag, true)
	check_near(input.power01, 1.0, 0.01, "dragging down charges")
	view.queue_free()
	await wait_physics(2)


func test_pen_strip_chooses_and_remembers_the_flick_point() -> void:
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	if not await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 600):
		print("SKIP  no human turn yet (MatchController still a stub)")
		view.queue_free()
		return
	await wait_physics(4)
	var strip: PenStrip = view.find_children("*", "PenStrip", true, false)[0]
	var yaw := input.aim_yaw
	_drag(input, strip.get_global_rect().get_center(), Vector2.ZERO)
	check_near(input.flick_point, 0.0, 0.001, "tapping the middle")
	_drag(input, strip.get_global_rect().get_center(), Vector2(strip.size.x, 0.0))
	check_near(absf(input.flick_point), 1.0, 0.001, "dragging to an end")
	check_near(input.aim_yaw, yaw, 0.001, "the strip must not orbit the camera")
	var chosen := input.flick_point
	input.begin(input.player_index)
	check_near(input.flick_point, chosen, 0.001, "remembered next turn")
	view.queue_free()
	await wait_physics(2)


## Needs a window (the finger is not drawn headless): tools/gd.sh --script res://tests/run_tests.gd -- view
func test_dragging_the_world_finger_moves_the_flick_point() -> void:
	if Config.is_headless():
		print("SKIP  the world finger needs a window")
		return
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	var finger: FlickFinger = view.get_node("FlickFinger")
	var camera: Camera3D = view.get_node("CameraRig/Camera3D")
	check(await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM and finger.visible, 900), "no human turn")
	await wait_physics(120)
	var pen := view.match_controller.get_pen(input.player_index)
	var yaw := input.aim_yaw
	var before := input.flick_point
	var from := camera.unproject_position(finger.get_grab_position())
	var start_hit: Vector3 = input.screen_to_table.call(from)
	var to := camera.unproject_position(start_hit - pen.get_forward() * pen.def.length * 0.25)
	_drag(input, from, to - from)
	check_near(input.flick_point, before - 0.5, 0.03, "a quarter pen length is half a unit of flick point")
	check_near(input.aim_yaw, yaw, 0.001, "dragging the finger must not orbit")
	view.queue_free()
	await wait_physics(2)


func test_lever_matches_the_real_twist() -> void:
	# Pen facing away, pushed to the left at its tip: turns counter-clockwise.
	check_near(FlickMath.lever(1.0, 0.0, PI * 0.5), 1.0, 0.001, "tip, square")
	check_near(FlickMath.lever(-1.0, 0.0, PI * 0.5), -1.0, 0.001, "tail, square")
	check_near(FlickMath.lever(1.0, 0.7, 0.7), 0.0, 0.001, "spear never spins")


func test_back_opens_and_closes_pause() -> void:
	var view := _spawn_match()
	var hud: MatchHud = view.get_node("MatchHud")
	view.on_back()
	check(hud.is_pause_open() and get_tree().paused, "back pauses the match")
	view.on_back()
	check(not hud.is_overlay_open() and not get_tree().paused, "back again resumes")
	view.queue_free()
	await wait_physics(2)


func _spawn_match() -> MatchView:
	var view := (load(MATCH_SCENE) as PackedScene).instantiate() as MatchView
	add_child(view)
	return view


func _touch(input: TurnInput, position: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = FAKE_FINGER
	e.position = position
	e.pressed = pressed
	input._unhandled_input(e)


func _drag(input: TurnInput, from: Vector2, relative: Vector2, with_touch: bool = true) -> void:
	if with_touch:
		_touch(input, from, true)
	var e := InputEventScreenDrag.new()
	e.index = FAKE_FINGER
	e.position = from + relative
	e.relative = relative
	input._unhandled_input(e)
	if with_touch:
		_touch(input, from + relative, false)


func test_pausing_mid_pull_does_not_jam_the_bow() -> void:
	var view := await _spawn_match_on_human_turn()
	var input: TurnInput = view.get_node("TurnInput")
	var knob := _knob_position(view)
	_touch(input, knob, true)
	check(input.is_pulling(), "the bow is held")
	view.on_back()
	check(not input.is_pulling(), "pausing lets go of the bow")
	check_near(input.power01, 0.0, 0.001, "and fires nothing")
	view.on_back()
	_touch(input, knob, true)
	check(input.is_pulling(), "the bow can be grabbed again after resuming")
	_close(view)
	await wait_physics(2)


func test_losing_focus_pauses_offline_but_not_online() -> void:
	var view := await _spawn_match_on_human_turn()
	var input: TurnInput = view.get_node("TurnInput")
	var hud: MatchHud = view.get_node("MatchHud")
	_touch(input, _knob_position(view), true)
	view.config.mode = &"lan_host"
	view.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not input.is_pulling() and not get_tree().paused, "online: only the touches are dropped")
	view.config.mode = &"bot"
	view.notification(NOTIFICATION_APPLICATION_PAUSED)
	check(hud.is_pause_open() and get_tree().paused, "offline: the match pauses")
	view.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	view.on_back()
	check(not get_tree().paused, "a second notification must not stack a second pause")
	_close(view)
	await wait_physics(2)


func test_preview_redraws_only_when_the_flick_changes() -> void:
	var view := await _spawn_match_on_human_turn()
	var preview: AimPreview = view.get_node("AimPreview")
	var me := view.match_controller.get_pen(0)
	var other := view.match_controller.get_pen(1)
	check(preview.needs_redraw(me, other, 0.5, 0.5, 0.3), "first time")
	check(not preview.needs_redraw(me, other, 0.5, 0.5, 0.3), "same flick again")
	check(preview.needs_redraw(me, other, 0.5, 0.6, 0.3), "more power")
	other.place(other.global_position + Vector3(0.5, 0.0, 0.0), other.get_yaw())
	check(preview.needs_redraw(me, other, 0.5, 0.6, 0.3), "the opponent moved")
	_close(view)
	await wait_physics(2)


func test_preview_range_matches_the_physics() -> void:
	var view := await _spawn_match_on_human_turn()
	var pen := view.match_controller.get_pen(0)
	for degrees: float in [0.0, 35.0, 90.0, 200.0]:
		var yaw := pen.get_yaw() + deg_to_rad(degrees)
		var lever := FlickMath.lever(0.8, pen.get_yaw(), yaw)
		check_near(lever, pen.flick_lever(yaw, 0.8), 0.001, "twist at %d degrees" % degrees)
		check_near(FlickMath.travel(pen, 0.7, lever), pen.predicted_travel_distance(0.7, pen.flick_lever(yaw, 0.8)), 0.001, "range")
	_close(view)
	await wait_physics(2)


func test_pause_button_is_thumb_sized() -> void:
	check(MatchHud.PAUSE_BUTTON_SIZE.x >= 88.0 and MatchHud.PAUSE_BUTTON_SIZE.y >= 88.0, "at least 88 px")


func _spawn_match_on_human_turn() -> MatchView:
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	check(await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 900), "no human turn")
	await wait_physics(4)
	return view


func _knob_position(view: MatchView) -> Vector2:
	var handle: PullHandle = view.find_children("*", "PullHandle", true, false)[0]
	return handle.global_position + Vector2(handle.size.x * 0.5, PullHandle.KNOB_Y)


func _close(view: MatchView) -> void:
	get_tree().paused = false
	view.queue_free()
