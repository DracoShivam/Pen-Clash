extends TestCase
## The first-match tutorial as pure logic: what is taught when, without a match.


func _on_my_turn(can_move: bool = true) -> TutorialSteps:
	var steps := TutorialSteps.new()
	steps.on_turn_started(true, can_move)
	steps.on_aim(0.0, 0.35)
	return steps


func test_the_three_controls_are_taught_in_order() -> void:
	var steps := _on_my_turn()
	check_eq(steps.current, TutorialSteps.AIM, "first")
	steps.on_aim(deg_to_rad(15.0), 0.35)
	check_eq(steps.current, TutorialSteps.AIM, "15 degrees is not enough")
	steps.on_aim(deg_to_rad(-21.0), 0.35)
	check_eq(steps.current, TutorialSteps.POINT, "turned either way")
	steps.on_aim(0.0, 0.3)
	check_eq(steps.current, TutorialSteps.POINT, "a nudge is not enough")
	steps.on_aim(0.0, 0.0)
	check_eq(steps.current, TutorialSteps.PULL, "flick point moved")
	steps.on_launched(true)
	check_eq(steps.current, TutorialSteps.NONE, "fired")
	check(steps.is_training_done(), "training done")


func test_aim_counts_across_the_half_turn_seam() -> void:
	var steps := TutorialSteps.new()
	steps.on_turn_started(true, true)
	steps.on_aim(PI - 0.05, 0.0)
	steps.on_aim(-PI + 0.05, 0.0)
	check_eq(steps.current, TutorialSteps.AIM, "six degrees, not 354")


func test_tips_after_the_first_shot() -> void:
	var results: Array[bool] = []
	var steps := _on_my_turn()
	steps.finished.connect(func(skipped: bool) -> void: results.append(skipped))
	steps.start_at(TutorialSteps.PULL)
	steps.on_launched(true)
	steps.on_pen_hit()
	check_eq(steps.current, TutorialSteps.WIN, "first hit")
	steps.on_turn_started(false, true)
	check_eq(steps.current, TutorialSteps.WIN, "stays during the bot's turn")
	steps.on_launched(false)
	steps.on_turn_started(true, true)
	check_eq(steps.current, TutorialSteps.MOVE, "my next turn")
	steps.on_repositioned(true)
	check_eq(results, [false] as Array[bool], "finished once, not skipped")


func test_move_waits_until_it_is_allowed() -> void:
	var steps := _on_my_turn()
	steps.start_at(TutorialSteps.WIN)
	steps.on_turn_started(true, false)
	check_eq(steps.current, TutorialSteps.NONE, "not allowed now")
	steps.on_turn_started(true, true)
	check_eq(steps.current, TutorialSteps.MOVE, "allowed later")


func test_rescue_tip_interrupts_and_leaves() -> void:
	var steps := _on_my_turn()
	steps.start_at(TutorialSteps.PULL)
	steps.on_launched(true)
	steps.on_pen_hit()
	steps.on_rescued()
	check_eq(steps.current, TutorialSteps.RESCUED, "rescue")
	steps.on_turn_started(false, true)
	check_eq(steps.current, TutorialSteps.RESCUED, "readable while the bot thinks")
	steps.on_launched(false)
	check_eq(steps.current, TutorialSteps.WIN, "back to the interrupted tip")


func test_a_timed_out_turn_teaches_nothing() -> void:
	var steps := _on_my_turn()
	steps.on_timed_out()
	steps.on_launched(true)
	steps.on_turn_started(false, true)
	steps.on_turn_started(true, true)
	check_eq(steps.current, TutorialSteps.AIM, "same lesson next turn")


func test_firing_straight_away_still_teaches_the_flick_point() -> void:
	var steps := _on_my_turn()
	steps.on_launched(true)
	steps.on_turn_started(true, true)
	check_eq(steps.current, TutorialSteps.POINT, "next turn")
	steps.on_launched(true)
	check(steps.is_training_done(), "asked once is enough")


func test_bot_actions_never_count() -> void:
	var steps := TutorialSteps.new()
	steps.on_turn_started(false, true)
	steps.on_aim(0.0, 0.0)
	steps.on_aim(2.0, 1.0)
	steps.on_launched(false)
	steps.on_pen_hit()
	check_eq(steps.current, TutorialSteps.NONE, "nothing to say yet")
	check(not steps.is_done(TutorialSteps.AIM), "aim untouched")


func test_skip_and_match_end() -> void:
	var results: Array[bool] = []
	var steps := _on_my_turn()
	steps.finished.connect(func(skipped: bool) -> void: results.append(skipped))
	steps.on_match_ended()
	check(not steps.is_finished, "a player who never fired is taught again")
	steps.skip()
	steps.skip()
	steps.on_turn_started(true, true)
	check_eq(steps.current, TutorialSteps.NONE, "silent after skipping")
	check_eq(results, [true] as Array[bool], "reported once")


func test_a_missing_control_is_stepped_over() -> void:
	var steps := _on_my_turn()
	steps.complete(TutorialSteps.AIM)
	steps.complete(TutorialSteps.POINT)
	check_eq(steps.current, TutorialSteps.PULL, "next one")
