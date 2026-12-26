class_name RemoteController
extends PlayerController
## A seat played by someone on another device. On the host it lets that player's
## commands through during their turn only; on a client it simply waits for the host.

var _is_my_turn: bool = false


func begin_turn() -> void:
	_is_my_turn = true


func end_turn() -> void:
	_is_my_turn = false


## Host only: a command arrived from the device that owns this seat. Returns "" when it
## was played, otherwise why it was refused.
func submit_remote(cmd: TurnCommand) -> String:
	if not _is_my_turn:
		return "It is not your turn."
	cmd.player_index = player_index
	var reason := match_controller.validate_command(cmd)
	if reason != "":
		return reason
	return "" if match_controller.submit_command(cmd) else "That move is not allowed."
