class_name TutorialSteps
extends RefCounted
## Which lesson the first-match tutorial shows right now. Pure logic without nodes: feed it
## what happened in the match, read `current`. The drawing lives in coach_marks.gd.

## The step on show changed. Empty = nothing to say at the moment.
signal changed(step: StringName)
## Every lesson was taught, or the player skipped the rest.
signal finished(skipped: bool)

const NONE := &""
const AIM := &"aim"
const POINT := &"point"
const PULL := &"pull"
const WIN := &"win"
const MOVE := &"move"
const RESCUED := &"rescued"
## Taught in this order on the player's own turn, before anything else.
const TRAINING: Array[StringName] = [AIM, POINT, PULL]
const ALL: Array[StringName] = [AIM, POINT, PULL, WIN, MOVE]

## How far the player must orbit before the aim lesson counts as understood.
var aim_degrees: float = 20.0
## How far the flick point must move (the whole pen is 2.0 long).
var point_distance: float = 0.2

var current: StringName = NONE
var is_finished: bool = false

var _done: Dictionary[StringName, bool] = {}
var _my_turn: bool = false
var _can_move: bool = false
var _has_hit: bool = false
var _was_rescued: bool = false
var _timed_out: bool = false
var _has_baseline: bool = false
var _start_yaw: float = 0.0
var _start_point: float = 0.0


func is_done(step: StringName) -> bool:
	return _done.has(step)


func is_training_done() -> bool:
	return TRAINING.all(is_done)


## Marks one step as taught: the player did it, or its control does not exist.
func complete(step: StringName) -> void:
	_done[step] = true
	_refresh()


## Jumps to a step as if everything before it was done (screenshots). Unknown = no change.
func start_at(step: StringName) -> void:
	for earlier in ALL.slice(0, maxi(ALL.find(step), 0)):
		_done[earlier] = true
	_refresh()


func skip() -> void:
	_finish(true)


func on_turn_started(is_mine: bool, can_move: bool) -> void:
	# The winning tip stays up through the opponent's turn, then makes room.
	if is_mine and current == WIN:
		_done[WIN] = true
	_my_turn = is_mine
	_can_move = can_move
	_timed_out = false
	_has_baseline = false
	_refresh()


## The player's live aim: direction in radians, flick point -1..1.
func on_aim(yaw: float, flick_point: float) -> void:
	if not _my_turn:
		return
	if not _has_baseline:
		_has_baseline = true
		_start_yaw = yaw
		_start_point = flick_point
		return
	if absf(angle_difference(_start_yaw, yaw)) >= deg_to_rad(aim_degrees):
		_done[AIM] = true
	if absf(flick_point - _start_point) >= point_distance:
		_done[POINT] = true
	_refresh()


## The clock ran out: the shot that follows is not the player's doing.
func on_timed_out() -> void:
	_timed_out = true


func on_launched(is_mine: bool) -> void:
	_was_rescued = false
	if is_mine and not _timed_out:
		# Whoever fires from the first bubble has not met the flick point yet: teach it next turn.
		if is_done(AIM):
			_done[POINT] = true
		_done[AIM] = true
		_done[PULL] = true
		if current == MOVE:
			_done[MOVE] = true
	_my_turn = false
	_refresh()


func on_repositioned(is_mine: bool) -> void:
	_was_rescued = false
	if is_mine:
		_done[MOVE] = true
		_my_turn = false
	_refresh()


func on_pen_hit() -> void:
	_has_hit = true
	_refresh()


func on_rescued() -> void:
	_was_rescued = true
	_refresh()


## The match is over. Somebody who never fired gets the tutorial again next time.
func on_match_ended() -> void:
	if is_training_done():
		_finish(false)
	else:
		_show(NONE)


func _refresh() -> void:
	if is_finished:
		return
	if ALL.all(is_done):
		_finish(false)
		return
	_show(_pick())


func _pick() -> StringName:
	if _my_turn:
		for step in TRAINING:
			if not is_done(step):
				return step
	if _was_rescued:
		return RESCUED
	if _my_turn:
		return MOVE if _can_move and not is_done(MOVE) else NONE
	return WIN if _has_hit and is_done(PULL) and not is_done(WIN) else NONE


func _show(step: StringName) -> void:
	if step == current:
		return
	current = step
	changed.emit(step)


func _finish(skipped: bool) -> void:
	if is_finished:
		return
	is_finished = true
	_show(NONE)
	finished.emit(skipped)
