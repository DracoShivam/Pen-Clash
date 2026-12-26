class_name KnockoutRushMode
extends GameMode
## One round against the clock (GameModeDef.time_limit). Every pen that goes over the edge is
## a point for the opponent and comes back at its spawn. Most knockouts when the clock ends
## wins. A shot already under way still counts. On a tie, play goes on with sudden-death
## knockback until someone leads after a shot.

const DRAW := -1

## Seconds of play left in the round.
var _clock: float = 0.0
var _turns_played: int = 0
## Turn on which overtime began, 0 = not in overtime.
var _overtime_turn: int = 0


func on_match_start() -> void:
	_clock = def.time_limit


func on_round_start() -> void:
	_clock = def.time_limit
	_turns_played = 0
	_overtime_turn = 0


func on_turn_start(_player_index: int) -> void:
	if _is_time_up() and _overtime_turn == 0:
		_overtime_turn = game.turn_number


func on_turn_end(_player_index: int) -> void:
	_turns_played += 1


func on_pen_out(player_index: int) -> void:
	game.award_points(game.get_opponent_index(player_index))


func tick(delta: float) -> void:
	_clock = maxf(_clock - delta, 0.0)


func is_round_over() -> bool:
	if def.max_turns > 0 and _turns_played >= def.max_turns:
		return true
	return _is_time_up() and _leader() != DRAW


func round_winner() -> int:
	return _leader()


## There is only one round.
func is_match_over() -> bool:
	return true


func match_winner() -> int:
	return _leader()


## Normal hits until overtime, then the sudden-death ramp from its first step.
func knockback_multiplier(turn_number: int) -> float:
	if _overtime_turn == 0:
		return 1.0
	return game.rules.rage_for_turn(game.rules.sudden_death_turn + turn_number - _overtime_turn)


func score_label() -> String:
	return "KOs"


func round_title(_round_index: int) -> String:
	return def.display_name.to_upper()


func status_text() -> String:
	if _is_time_up():
		return "LAST SHOT" if _leader() != DRAW else "NEXT KO WINS"
	var seconds := ceili(_clock)
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]


func get_sync_state() -> Dictionary:
	return {"clock": _clock, "overtime": _overtime_turn}


func apply_sync_state(state: Dictionary) -> void:
	_clock = float(state.get("clock", _clock))
	_overtime_turn = int(state.get("overtime", _overtime_turn))


## A round without a time limit is only ended by max_turns.
func _is_time_up() -> bool:
	return def.time_limit > 0.0 and _clock <= 0.0


## Player with the most points, or DRAW when the top score is shared.
func _leader() -> int:
	var best := 0
	for score in game.scores:
		best = maxi(best, score)
	return game.scores.find(best) if game.scores.count(best) == 1 else DRAW
