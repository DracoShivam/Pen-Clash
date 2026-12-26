class_name SimMatchup
extends RefCounted
## Counters for one ordered pen matchup (pen A sits in seat 0 and opens rounds 1 and 3).

## Flicks at least this far from the middle of the pen count as end flicks.
const SPIN_THRESHOLD := 0.1

var pen_a: PenDef
var pen_b: PenDef
var arena: ArenaDef
var stalls: int = 0
var _match: MatchController
var _matches: int = 0
var _a_wins: int = 0
var _rounds: int = 0
var _opener_round_wins: int = 0
var _turns: int = 0
var _attacks: int = 0
var _repositions: int = 0
var _spin_attacks: int = 0
var _hits: int = 0
var _rescues: int = 0
var _self_ring_outs: int = 0
var _resolve_timeouts: int = 0
var _resolve_ticks: int = 0
var _shot_start_tick: int = 0


static func create(a: PenDef, b: PenDef, p_arena: ArenaDef) -> SimMatchup:
	var matchup := SimMatchup.new()
	matchup.pen_a = a
	matchup.pen_b = b
	matchup.arena = p_arena
	return matchup


## Starts counting a match that is about to begin.
func watch(match_controller: MatchController) -> void:
	_match = match_controller
	_match.command_executed.connect(_on_command)
	_match.phase_changed.connect(_on_phase)
	_match.resolve_timed_out.connect(func() -> void: _resolve_timeouts += 1)
	Events.impact.connect(_on_impact)
	Events.pen_rescued.connect(_on_rescued)


## Records the result once the match is over (or was given up as a stall).
func finish(match_controller: MatchController) -> void:
	_match = null
	Events.impact.disconnect(_on_impact)
	Events.pen_rescued.disconnect(_on_rescued)
	if match_controller.phase != MatchController.Phase.MATCH_END:
		return
	_matches += 1
	if match_controller.scores[0] > match_controller.scores[1]:
		_a_wins += 1


## Share of finished matches won by pen A (0.5 when none finished).
func a_win_rate() -> float:
	return float(_a_wins) / float(_matches) if _matches > 0 else 0.5


## One row of the CSV / report.
func to_dict() -> Dictionary:
	var rounds := maxf(_rounds, 1.0)
	return {
		"pen_a": String(pen_a.id), "pen_b": String(pen_b.id), "arena": String(arena.id),
		"matches": _matches, "a_win_rate": a_win_rate(),
		"avg_turns_per_round": _turns / rounds,
		"avg_rounds": float(_rounds) / maxf(_matches, 1.0),
		"reposition_rate": _repositions / maxf(_turns, 1.0),
		"spin_usage_rate": _spin_attacks / maxf(_attacks, 1.0),
		"avg_hits_per_round": _hits / rounds,
		"rescues_per_round": _rescues / rounds,
		"self_ring_out_rate": _self_ring_outs / rounds,
		"opener_round_win_rate": _opener_round_wins / rounds,
		"stalls": stalls, "resolve_timeouts": _resolve_timeouts,
		"avg_resolve_seconds": float(_resolve_ticks) / float(Engine.physics_ticks_per_second) / maxf(_attacks, 1.0),
	}


func _on_command(cmd: TurnCommand) -> void:
	_turns += 1
	if cmd.type == TurnCommand.Type.REPOSITION:
		_repositions += 1
		return
	_attacks += 1
	if absf(cmd.spin) >= SPIN_THRESHOLD:
		_spin_attacks += 1
	_shot_start_tick = Engine.get_physics_frames()


func _on_impact(info: ImpactInfo) -> void:
	if info.kind == &"pen":
		_hits += 1


func _on_rescued(_player_index: int, _position: Vector3) -> void:
	_rescues += 1


func _on_phase(phase: MatchController.Phase) -> void:
	if phase == MatchController.Phase.ROUND_END:
		_resolve_ticks += Engine.get_physics_frames() - _shot_start_tick
		_count_round()
	elif phase == MatchController.Phase.AIMING and _shot_start_tick > 0:
		_resolve_ticks += Engine.get_physics_frames() - _shot_start_tick
	_shot_start_tick = 0 if phase != MatchController.Phase.RESOLVING else _shot_start_tick


func _count_round() -> void:
	_rounds += 1
	var winner := _match.get_round_winner()
	if winner == TurnRules.first_player(_match.round_index):
		_opener_round_wins += 1
	# The last shot was the loser's own: they knocked themselves off.
	if winner >= 0 and winner != _match.current_player:
		_self_ring_outs += 1
