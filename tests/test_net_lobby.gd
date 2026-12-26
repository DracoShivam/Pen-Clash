extends TestCase
## Seats, choices and the config each device builds from the START message.


func test_seats_fill_and_free() -> void:
	var lobby := LobbyState.new()
	check_eq(lobby.claim(10), 0)
	check_eq(lobby.claim(20), 1)
	check_eq(lobby.claim(30), -1, "third player")
	check_eq(lobby.seat_of(20), 1)
	check_eq(lobby.seat_of(30), -1)
	check_eq(lobby.seat_of(LobbyState.NO_PEER), -1)
	lobby.release(0)
	check_eq(lobby.claim(30, 1), -1, "taken seat")
	check_eq(lobby.claim(30, 0), 0)


func test_token_opens_only_its_seat() -> void:
	var lobby := LobbyState.new()
	lobby.claim(10)
	lobby.seats[0].token = "secret"
	check_eq(lobby.seat_for_token("secret"), 0)
	check_eq(lobby.seat_for_token("guess"), -1)
	check_eq(lobby.seat_for_token(""), -1, "empty seat has an empty token")
	check(not str(lobby.to_dict()).contains("secret"), "tokens must never be broadcast")


func test_ready_needs_both_players() -> void:
	var lobby := LobbyState.new()
	lobby.claim(10)
	lobby.apply_choice(0, {"ready": true})
	check(not lobby.all_ready())
	lobby.claim(20)
	lobby.apply_choice(1, {"ready": true})
	check(lobby.all_ready())
	lobby.apply_choice(1, {"ready": "yes"})
	check(not lobby.all_ready(), "only a real true counts")


func test_unknown_choices_are_ignored() -> void:
	var lobby := LobbyState.new()
	lobby.claim(10)
	lobby.apply_choice(0, {"pen": "nuke", "arena": "moon"})
	check(Catalog.get_pen(StringName(lobby.seats[0].pen_id)) != null or Catalog.pens.is_empty(), "pen exists")
	check_eq(lobby.arena_id, "")


func test_only_room_owner_picks_arena() -> void:
	if Catalog.arenas.is_empty():
		return
	var id := String(Catalog.arenas[0].id)
	var lobby := LobbyState.new()
	lobby.claim(10)
	lobby.claim(20)
	lobby.apply_choice(1, {"arena": id})
	check_eq(lobby.arena_id, "")
	lobby.apply_choice(0, {"arena": id})
	check_eq(lobby.arena_id, id)


func test_lobby_dict_round_trip() -> void:
	var lobby := LobbyState.new()
	lobby.claim(10)
	lobby.apply_choice(0, {"name": "Ann", "ready": true})
	check_eq(LobbyState.from_dict(lobby.to_dict()).to_dict(), lobby.to_dict())


func test_config_seats_per_device() -> void:
	var message := _start_message()
	var human := MatchConfig.CONTROLLER_HUMAN
	var remote := MatchConfig.CONTROLLER_REMOTE
	var on_host := NetMatchSetup.make_config(message, 0, true)
	check_eq(on_host.controllers, [human, remote] as Array[StringName])
	check(on_host.authoritative)
	var on_client := NetMatchSetup.make_config(message, 1, false)
	check_eq(on_client.controllers, [remote, human] as Array[StringName])
	check(not on_client.authoritative)
	var on_server := NetMatchSetup.make_config(message, -1, true)
	check_eq(on_server.controllers, [remote, remote] as Array[StringName])
	check_eq(on_client.rng_seed, 77)
	check_eq(on_client.pens[1].id, on_host.pens[1].id)
	check_eq(on_client.player_names, on_host.player_names)


func test_host_tuning_wins() -> void:
	var message := _start_message()
	message["rules"]["turn_time"] = 7.0
	message["rules"]["rounds_to_win"] = "lots"
	message["physics"]["knockback_bonus"] = 3.5
	var before := Config.rules.turn_time
	var config := NetMatchSetup.make_config(message, 1, false)
	check_near(config.rules.turn_time, 7.0)
	check_near(config.physics.knockback_bonus, 3.5)
	check_eq(config.rules.rounds_to_win, Config.rules.rounds_to_win, "wrong type ignored")
	check_near(Config.rules.turn_time, before, 0.001, "the player's own rules stay untouched")


func test_content_hash_is_stable() -> void:
	check_eq(NetContentHash.compute(), NetContentHash.compute())
	check_eq(NetContentHash.compute().length(), NetContentHash.LENGTH)
	var pen := PenDef.new()
	var before := var_to_str(NetContentHash.to_plain(pen))
	pen.price_coins = 500
	check_eq(var_to_str(NetContentHash.to_plain(pen)), before, "price is cosmetic")
	pen.mass = 5.0
	check(var_to_str(NetContentHash.to_plain(pen)) != before, "mass is gameplay")


func _start_message() -> Dictionary:
	var lobby := LobbyState.new()
	lobby.claim(10)
	lobby.claim(20)
	lobby.apply_choice(0, {"name": "Ann"})
	lobby.apply_choice(1, {"name": "Bob"})
	# Through the wire format, exactly like a real client receives it.
	return bytes_to_var(var_to_bytes(NetMatchSetup.make_start_message(lobby, 77)))
