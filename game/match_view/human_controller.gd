class_name HumanController
extends PlayerController
## A seat played by a person on this device. It owns no input code itself: it asks the
## match view (group "match_view") to turn touches into a decision, then submits it.
## Without a view (headless tests) it simply waits for the turn timer.

const VIEW_GROUP := &"match_view"


func begin_turn() -> void:
	var view := _get_view()
	if view:
		view.begin_human_turn(self)


func end_turn() -> void:
	var view := _get_view()
	if view:
		view.end_human_turn(self)


func is_local_human() -> bool:
	return true


## Flicks the pen along a world yaw (radians) at pull amount 0..1.
## flick_point: -1 = tail end, 0 = middle, 1 = tip end. Returns false if refused.
func submit_attack(yaw: float, power01: float, flick_point: float) -> bool:
	return match_controller.submit_command(TurnCommand.attack(player_index, yaw, power01, flick_point))


## Picks the pen up and drops it at a world position. Returns false if refused.
func submit_reposition(world_position: Vector3) -> bool:
	return match_controller.submit_command(TurnCommand.reposition(player_index, world_position))


func _get_view() -> MatchView:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(VIEW_GROUP) as MatchView
