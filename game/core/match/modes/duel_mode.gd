class_name DuelMode
extends GameMode
## The classic: knock the other pen off the table to win the round, first to
## MatchRules.rounds_to_win rounds wins the match.


func is_round_over() -> bool:
	return game.is_any_pen_out()


## The pen still on the table wins. If both went over, the one that went last wins.
func round_winner() -> int:
	return TurnRules.round_winner(game.get_out_ticks())


func on_round_end(winner_index: int) -> void:
	if winner_index >= 0:
		game.award_points(winner_index)


func is_match_over() -> bool:
	return match_winner() >= 0


func match_winner() -> int:
	return game.scores.find(game.rules.rounds_to_win)


func score_target() -> int:
	return game.rules.rounds_to_win
