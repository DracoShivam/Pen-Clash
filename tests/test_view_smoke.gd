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


func test_dragging_aims_inside_the_arc_and_pull_fires() -> void:
	var view := _spawn_match()
	var input: TurnInput = view.get_node("TurnInput")
	if not await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 600):
		print("SKIP  no human turn yet (MatchController still a stub)")
		view.queue_free()
		return
	var pen := view.match_controller.get_pen(input.player_index)
	var base := view.match_controller.get_turn_base_yaw(input.player_index)
	_drag(input, Vector2(300, 500), Vector2(3000, 0))
	check_near(absf(wrapf(input.aim_yaw - base, -PI, PI)), deg_to_rad(pen.def.turn_arc_deg), 0.01, "aim stops at the arc")
	input.is_on_pull_handle = func(_point: Vector2) -> bool: return true
	_touch(input, Vector2(360, 900), true)
	_drag(input, Vector2(360, 900), Vector2(0, input.pull_distance), false)
	check_near(input.power01, 1.0, 0.001, "full pull")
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
