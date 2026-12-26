extends TestCase
## Game mode data, how a match picks its mode, and that the duel is still the duel.

const ROLL_TICKS := 240
const ROLL_SPEED := 1.0


func _match_with(mode: GameModeDef, arena: ArenaDef = null) -> MatchController:
	var config := MatchConfig.new()
	config.mode = &"sim"
	config.game_mode = mode
	config.arena = arena if arena else ArenaDef.new()
	config.rules = config.get_rules()
	config.pens = [PenDef.new(), PenDef.new()]
	config.controllers = [MatchConfig.CONTROLLER_REMOTE, MatchConfig.CONTROLLER_REMOTE]
	var game := MatchController.new()
	add_child(game)
	game.setup(config)
	return game


func test_every_mode_file_works() -> void:
	check(Catalog.modes.size() >= 2, "duel and rush")
	check_eq(Catalog.default_mode().id, &"duel")
	for def in Catalog.modes:
		check(ResourceLoader.exists(def.script_path), "%s script exists" % def.id)
		check(def.display_name != "" and def.description != "", "%s has texts" % def.id)
		var game := _match_with(def)
		check_eq((game.game_mode.get_script() as Script).resource_path, def.script_path, "runs its own script")


func test_no_mode_and_unknown_id_play_the_duel() -> void:
	check(Catalog.get_mode(&"no_such_mode") == null)
	check(_match_with(Catalog.get_mode(&"no_such_mode")).game_mode is DuelMode)
	var message := {"config": {"game_mode": "no_such_mode"}}
	check(_match_with(NetMatchSetup.make_config(message, 0, true).game_mode).game_mode is DuelMode, "over the network")


func test_duel_parity() -> void:
	var game := _match_with(null)
	var mode := game.game_mode
	check(game.rules == Config.rules, "normal rules")
	check_eq(mode.score_target(), game.rules.rounds_to_win)
	check_eq(mode.status_text(), "")
	check_eq(mode.round_title(1), "ROUND 2")
	check_near(mode.turn_time(0), game.rules.turn_time)
	for turn in range(1, 30):
		check_near(mode.knockback_multiplier(turn), game.rules.rage_for_turn(turn))
		check_eq(mode.is_protected_turn(turn), game.rules.is_protected_turn(turn))
	for round_index in 4:
		check_eq(mode.first_player(round_index), round_index % 2)
	check_eq(mode.next_player(0), 1)
	check(not mode.is_round_over() and not mode.is_match_over())
	mode.on_round_end(-1)
	check_eq(game.scores, PackedInt32Array([0, 0]), "a draw scores nothing")
	for i in game.rules.rounds_to_win:
		check(not mode.is_match_over())
		mode.on_round_end(1)
	check(mode.is_match_over())
	check_eq(mode.match_winner(), 1)


func test_lowering_rounds_to_win_mid_match() -> void:
	var game := _match_with(null)
	game.rules = game.rules.duplicate()
	game.rules.rounds_to_win = 3
	game.scores = PackedInt32Array([1, 2])
	check(not game.game_mode.is_match_over())
	game.rules.rounds_to_win = 1
	check_eq(game.game_mode.match_winner(), 1, "the leader wins, not the first seat past the target")
	game.scores = PackedInt32Array([1, 1])
	check(not game.game_mode.is_match_over(), "level: one more round decides")


func test_broken_mode_script_plays_the_duel() -> void:
	var def := GameModeDef.new()
	def.script_path = "res://game/core/match/turn_rules.gd"
	check(_match_with(def).game_mode is DuelMode, "not a GameMode")
	def.script_path = ""
	check(_match_with(def).game_mode is DuelMode, "no script")


## A prop still rolling keeps the turn open, but never past max_resolve_time.
func test_next_turn_waits_for_rolling_props() -> void:
	for max_time: float in [8.0, 1.0]:
		var placement := ObstaclePlacement.new()
		placement.position = Vector2(-1.0, 0.0)
		placement.pushable = true
		var arena := ArenaDef.new()
		arena.obstacles.append(placement)
		var game := _match_with(null, arena)
		game.rules = game.rules.duplicate()
		game.rules.max_resolve_time = max_time
		game.start()
		var is_aiming := func() -> bool: return game.phase == MatchController.Phase.AIMING
		check(await wait_until(is_aiming, 600))
		var prop: RigidBody3D = game.arena.find_children("*", "RigidBody3D", true, false)[0]
		game.submit_command(TurnCommand.attack(0, game.get_yaw_to_opponent(0), 0.0))
		for i in ROLL_TICKS:
			if is_aiming.call():
				break
			prop.linear_velocity = Vector3.RIGHT * ROLL_SPEED
			await get_tree().physics_frame
		if max_time > 1.0:
			check_eq(game.phase, MatchController.Phase.RESOLVING, "waits for the prop")
			check(await wait_until(is_aiming, 1200), "goes on once it stops")
		else:
			check(is_aiming.call(), "but not for ever")
		check(prop.linear_velocity.length() < 1.0, "prop at rest")
		game.free()


func test_rules_come_from_the_config_then_the_mode() -> void:
	var rush := Catalog.get_mode(&"knockout_rush")
	var config := MatchConfig.new()
	check(config.get_rules() == Config.rules)
	config.game_mode = rush
	check(config.get_rules() == rush.rules_override)
	config.rules = MatchRules.new()
	check(config.get_rules() == config.rules)


func test_start_message_carries_the_mode() -> void:
	var config := MatchConfig.new()
	config.game_mode = Catalog.get_mode(&"knockout_rush")
	var message := {"config": config.to_dict(), "rules": NetMatchSetup.resource_to_dict(config.get_rules())}
	var on_client := NetMatchSetup.make_config(message, 1, false)
	check_eq(on_client.game_mode, config.game_mode)
	check_near(on_client.rules.turn_time, config.game_mode.rules_override.turn_time, 0.001, "with the mode's rules")
