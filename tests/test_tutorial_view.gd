extends TestCase
## The tutorial overlay in a real bot match, when it runs, and the "seen" flag.

const MATCH_SCENE := "res://game/match_view/match.tscn"
const TEMP_PATH := "user://test_tutorial_save.json"

var _save: Node


func _ready() -> void:
	_delete_files()
	_save = _open_save()


func _exit_tree() -> void:
	Config.args.erase(CoachMarks.FORCE_ARG)
	_save._dirty = false
	_delete_files()


func _open_save() -> Node:
	var save: Node = load("res://game/meta/save_game.gd").new()
	save.path_override = TEMP_PATH
	add_child(save)
	return save


func _delete_files() -> void:
	for path: String in [TEMP_PATH, TEMP_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _bot_config() -> MatchConfig:
	var pen := Catalog.default_pen()
	return App.make_config(App.MODE_BOT, pen, pen, Catalog.default_arena(), Catalog.get_bot(&"hard"))


func _start_tutorial() -> MatchView:
	Config.args[CoachMarks.FORCE_ARG] = "true"
	App.pending_config = _bot_config()
	var view: MatchView = load(MATCH_SCENE).instantiate()
	add_child(view)
	App.pending_config = null
	return view


func _coach_of(view: MatchView) -> CoachMarks:
	var found := view.find_children("*", "CoachMarks", true, false)
	return found[0] if not found.is_empty() else null


func test_runs_only_for_one_human_against_a_bot() -> void:
	var config := _bot_config()
	check(CoachMarks.is_wanted(config, true, _save), "bot match")
	check(not CoachMarks.is_wanted(config, false, _save) or not Config.is_headless(), "never headless by itself")
	for mode: StringName in [&"hotseat", &"lan_host", &"lan_client", &"server", &"sandbox", &"sim"]:
		config.mode = mode
		check(not CoachMarks.is_wanted(config, true, _save), "not in %s" % mode)
	config = _bot_config()
	config.controllers = [MatchConfig.CONTROLLER_BOT, MatchConfig.CONTROLLER_BOT]
	check(not CoachMarks.is_wanted(config, true, _save), "not in autoplay")


func test_overlay_teaches_in_a_real_match_with_the_easy_bot() -> void:
	var view := _start_tutorial()
	var config := view.config
	var coach := _coach_of(view)
	check(coach != null, "overlay exists")
	if coach == null:
		return
	check_eq(config.bot_profile.id, &"easy", "gentle bot")
	var input: TurnInput = view.get_node("TurnInput")
	check(await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 900), "my turn")
	check_eq(coach.steps.current, TutorialSteps.AIM, "first lesson")
	input._swing(5.0)
	input._swing(30.0)
	check_eq(coach.steps.current, TutorialSteps.POINT, "real aiming counts")
	for step in [TutorialSteps.POINT, TutorialSteps.PULL, TutorialSteps.MOVE]:
		check(coach._find_control(step) != null, "HUD still has the control for %s" % step)
	input._set_flick_point(-1.0)
	check_eq(coach.steps.current, TutorialSteps.PULL, "real flick point counts")
	input.fire_requested.emit(input.aim_yaw, 0.3, input.flick_point)
	check(coach.steps.is_training_done(), "real shot counts")
	coach.steps.skip()
	await wait_physics(4)
	check(_coach_of(view) == null, "overlay is gone after skipping")
	check_eq(config.bot_profile.id, &"hard", "a rematch gets the chosen bot back")
	view.queue_free()
	await wait_physics(2)


func test_a_missing_control_skips_its_step() -> void:
	var view := _start_tutorial()
	var coach := _coach_of(view)
	var input: TurnInput = view.get_node("TurnInput")
	check(await wait_until(func() -> bool: return input.mode == TurnInput.Mode.AIM, 900), "my turn")
	# Taken out of the HUD, as if a redesign had dropped them.
	for step: StringName in [TutorialSteps.POINT, TutorialSteps.PULL]:
		coach._find_control(step).reparent(self)
	coach.steps.complete(TutorialSteps.AIM)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	check(coach.steps.is_training_done(), "point and pull were stepped over")
	view.queue_free()
	await wait_physics(2)


func test_flag_survives_a_restart_and_can_be_cleared() -> void:
	var coach := CoachMarks.new()
	coach.save = _save
	add_child(coach)
	coach.steps.skip()
	var reopened := _open_save()
	check_eq(reopened.get_setting(CoachMarks.DONE_SETTING, false), true, "remembered on disk")
	CoachMarks.forget(reopened)
	var again := _open_save()
	check_eq(again.get_setting(CoachMarks.DONE_SETTING, true), false, "replay tutorial")


func test_forced_runs_are_not_remembered() -> void:
	var coach := CoachMarks.new()
	coach.save = _save
	coach.remembers = false
	add_child(coach)
	coach.steps.skip()
	check_eq(_save.get_setting(CoachMarks.DONE_SETTING, false), false, "profile untouched")
