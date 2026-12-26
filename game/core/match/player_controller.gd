class_name PlayerController
extends Node
## Base class for whoever decides a seat's moves: a human (touch), a bot, or a
## remote player. Subclasses call match_controller.submit_command(cmd) during their turn.

var player_index: int = 0
var match_controller: MatchController


func bind(p_match: MatchController, p_player_index: int) -> void:
	match_controller = p_match
	player_index = p_player_index


## Called when this seat's turn begins (AIMING phase).
func begin_turn() -> void:
	pass


## Called when the turn is over or interrupted (command applied, timeout, round end).
func end_turn() -> void:
	pass


## true if a person on THIS device plays this seat (drives camera and HUD).
func is_local_human() -> bool:
	return false
