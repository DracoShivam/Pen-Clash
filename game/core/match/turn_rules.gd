class_name TurnRules
extends RefCounted
## The rulebook as pure functions: no scene access, so every rule can be unit-tested
## and the client, host and bot all agree on what is legal.


## Keeps an aim inside the turn arc. `arc_deg` is how far the pen may swing left OR
## right of `base_yaw`. Works across the -180/180 wrap; the result is in -PI..PI.
static func clamp_yaw(base_yaw: float, wanted_yaw: float, arc_deg: float) -> float:
	var arc := deg_to_rad(clampf(arc_deg, 0.0, 180.0))
	return wrapf(base_yaw + clampf(angle_difference(base_yaw, wanted_yaw), -arc, arc), -PI, PI)


## true if `yaw` is already inside the turn arc.
static func is_yaw_in_arc(base_yaw: float, yaw: float, arc_deg: float) -> bool:
	return absf(angle_difference(base_yaw, yaw)) <= deg_to_rad(clampf(arc_deg, 0.0, 180.0)) + 0.0001


## May a player reposition, given how many attacks they made since their last one?
static func can_reposition(rules: MatchRules, attacks_since_reposition: int) -> bool:
	return rules.reposition_enabled and attacks_since_reposition >= rules.attacks_between_repositions


## Checks everything that does not need the table: whose turn it is, garbage numbers
## from the network, and the reposition cooldown. "" = legal, otherwise the reason.
static func validate(cmd: TurnCommand, rules: MatchRules, is_aiming: bool, current_player: int, attacks_since_reposition: int) -> String:
	if cmd == null:
		return "No command given"
	if not is_aiming:
		return "Not accepting moves right now"
	if cmd.player_index != current_player:
		return "It is not your turn"
	match cmd.type:
		TurnCommand.Type.ATTACK:
			if not is_finite(cmd.yaw) or not is_finite(cmd.power01):
				return "Invalid aim"
		TurnCommand.Type.REPOSITION:
			if not cmd.position.is_finite():
				return "Invalid position"
			if not rules.reposition_enabled:
				return "Repositioning is turned off"
			if not can_reposition(rules, attacks_since_reposition):
				return "You must attack before moving again"
		_:
			return "Unknown move"
	return ""


## Round winner from the physics tick each pen went out on (-1 = still on the table).
## The pen still in wins; if both fell, the one that went out last wins; same tick = draw (-1).
static func round_winner(out_ticks: PackedInt64Array) -> int:
	var a := out_ticks[0]
	var b := out_ticks[1]
	if a == b:
		return -1
	if a == -1:
		return 0
	if b == -1:
		return 1
	return 0 if a > b else 1


## Who shoots first: players take turns opening rounds.
static func first_player(round_index: int) -> int:
	return round_index % 2
