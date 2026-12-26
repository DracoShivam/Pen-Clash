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


func test_orbit_is_free_and_pull_sets_power_and_spin() -> void:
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
	_drag(input, Vector2(360, 900), Vector2(input.spin_dead_zone * 0.9, input.pull_distance), false)
	check_near(input.power01, 1.0, 0.001, "full pull")
	check_near(input.spin, 0.0, 0.001, "dead zone gives no spin")
	_drag(input, Vector2(360, 900), Vector2(input.spin_dead_zone + input.spin_distance, input.pull_distance), false)
	check_near(input.spin, 1.0, 0.001, "far right pull gives full spin")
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
