@abstract
class_name GameMode
extends RefCounted
## What makes one way of playing different from another: who scores, when a round is over,
## who wins, and what the HUD calls it. MatchController runs the turns and asks this.
## New mode: extend this, override what differs, add a GameModeDef in res://data/modes/.
## Step by step: docs/kb/game-modes.md.
##
## Runs on the host only, except the "On screen" functions, tick() and the sync functions,
## which network clients use too. Keep anything those need in get_sync_state().
##
## More than two players: the match sizes its lists from MatchConfig.PLAYER_COUNT, but
## raising that number is not enough yet. Still made for two:
## - TurnRules.round_winner() compares exactly two pens, and an eliminated pen would have
##   to stay out while the others play on (today any knockout ends the round or respawns).
## - MatchController.get_opponent_index() and get_yaw_to_opponent() mean "the other one";
##   BotBrain, the aim preview and network forfeits rely on them.
## - ArenaDef has two spawn points per table, and Style has two player colours.
## - The HUD has two player cards, and pen select picks two pens.
## - LobbyState.SEAT_COUNT and the server's results assume two seats.

const DEFAULT_SCRIPT := "res://game/core/match/modes/duel_mode.gd"

## This mode's numbers.
var def: GameModeDef
## The match being played: scores, turn number, pens, rules.
var game: MatchController


## Creates the mode a GameModeDef describes. A missing or broken script falls back to the duel.
static func create(p_def: GameModeDef, p_game: MatchController) -> GameMode:
	var script: GDScript = null
	if ResourceLoader.exists(p_def.script_path):
		script = load(p_def.script_path) as GDScript
	var mode: GameMode = null
	if script and script.can_instantiate():
		mode = script.new() as GameMode
	if mode == null:
		push_error("Game mode '%s': no usable GameMode script at '%s', playing a duel" % [p_def.id, p_def.script_path])
		mode = (load(DEFAULT_SCRIPT) as GDScript).new() as GameMode
	mode.def = p_def
	mode.game = p_game
	return mode


# --- Every mode must answer these ---------------------------------------------------

## Is the round decided? Asked after a pen went over the edge and fell, between turns, and
## all the time while a player aims. If a pen is out and this says no, the pen comes back.
@abstract func is_round_over() -> bool

## Who won the round that just ended: player index, or -1 for a draw.
@abstract func round_winner() -> int

## Asked after each round: is the whole match decided?
@abstract func is_match_over() -> bool

## Who won the match: player index, or -1 for a draw.
@abstract func match_winner() -> int


# --- Things that happen (override to react) -------------------------------------------

## The match is set up and about to begin.
func on_match_start() -> void:
	pass


## Pens are back at their spawns and a round begins (also when a drawn round is replayed).
func on_round_start() -> void:
	pass


## A player's turn begins. game.turn_number already counts it.
func on_turn_start(_player_index: int) -> void:
	pass


## A turn is over and every pen that stays in play is on the table.
func on_turn_end(_player_index: int) -> void:
	pass


## A pen went over the edge and it counts (not called during opening protection).
## Give points here with game.award_points(), or in on_round_end().
func on_pen_out(_player_index: int) -> void:
	pass


## The round was just decided. winner_index is -1 for a draw.
func on_round_end(_winner_index: int) -> void:
	pass


## Called every physics step while someone aims or pens are moving, for clocks.
func tick(_delta: float) -> void:
	pass


## Helper: the player with the most points, or -1 when the top score is shared.
func leader() -> int:
	var best := 0
	for score in game.scores:
		best = maxi(best, score)
	return game.scores.find(best) if game.scores.count(best) == 1 else -1


# --- Turn order and timing (sensible defaults) ------------------------------------------

## Who opens a round. Default: players take turns opening.
func first_player(round_index: int) -> int:
	return TurnRules.first_player(round_index)


## Who plays after this player. Default: the opponent.
func next_player(player_index: int) -> int:
	return game.get_opponent_index(player_index)


## Seconds this player gets to act. 0 = no timer.
func turn_time(_player_index: int) -> float:
	return game.rules.turn_time


## Is this turn (1-based, within the round) one where nobody can be knocked out?
func is_protected_turn(turn_number: int) -> bool:
	return game.rules.is_protected_turn(turn_number)


## After a knockout, must the rest of the shot play out before the round can end?
## Say yes when a second pen going over would still change the result.
func waits_for_all_pens() -> bool:
	return false


## Seconds before a knocked-out pen comes back, if the round goes on.
func respawn_delay() -> float:
	return def.respawn_delay


# --- On screen (also used on network clients) ---------------------------------------------

## How much harder hits are on this turn. Above 1 the HUD shows SUDDEN DEATH.
func knockback_multiplier(turn_number: int) -> float:
	return game.rules.rage_for_turn(turn_number)


## What a point is called.
func score_label() -> String:
	return "ROUNDS"


## Points that win the match, drawn as that many pips. 0 = no target: a plain number is shown.
func score_target() -> int:
	return 0


## Big words when a round starts.
func round_title(round_index: int) -> String:
	return "ROUND %d" % (round_index + 1)


## Short text under the turn timer. Empty = the turn number.
func status_text() -> String:
	return ""


# --- Network ----------------------------------------------------------------------------

## Whatever clients need for the "On screen" functions. Scores travel by themselves.
func get_sync_state() -> Dictionary:
	return {}


## Client: takes over what the host's get_sync_state() returned.
func apply_sync_state(_state: Dictionary) -> void:
	pass
