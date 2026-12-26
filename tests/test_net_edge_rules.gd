extends TestCase
## Small network rules that need no connection.


func test_commands_belong_to_one_turn() -> void:
	var command := NetProtocol.stamp_turn(TurnCommand.attack(0, 0.0, 1.0).to_dict(), 1, 5)
	check(NetProtocol.is_for_turn(command, 1, 5), "same turn")
	check(not NetProtocol.is_for_turn(command, 1, 6), "later turn")
	check(not NetProtocol.is_for_turn(command, 2, 5), "later round")
	for junk: Variant in [null, "5", 5.0, NAN, []]:
		check(not NetProtocol.is_for_turn({"round": 1, "turn": junk}, 1, 5), "turn %s" % str(junk))


func test_signal_arguments_are_checked() -> void:
	check(NetProtocol.fits_signal(Events, &"turn_started", [0, 1]), "good")
	check(not NetProtocol.fits_signal(Events, &"turn_started", [0]), "too few")
	check(not NetProtocol.fits_signal(Events, &"turn_started", [0, "1"]), "wrong type")
	check(not NetProtocol.fits_signal(Events, &"no_such_signal", []), "unknown")


func test_result_retry_rules() -> void:
	for status: int in [0, 408, 425, 429, 500, 503]:
		check(ResultReporter.is_temporary(status), "retry %d" % status)
	for status: int in [400, 401, 404, 409, 422]:
		check(not ResultReporter.is_temporary(status), "give up on %d" % status)
	var reporter := ResultReporter.new()
	var total := 0.0
	for attempt in range(1, reporter.max_attempts):
		check(reporter.retry_delay(attempt) <= reporter.max_retry_delay, "pause is capped")
		total += reporter.retry_delay(attempt)
	check(total >= 60.0, "keeps trying for at least a minute, got %f" % total)
	reporter.free()


func test_modes_are_part_of_the_fingerprint() -> void:
	var before := NetContentHash.compute()
	var mode: GameModeDef = Catalog.default_mode()
	mode.time_limit += 5.0
	var changed := NetContentHash.compute()
	mode.time_limit -= 5.0
	check(before != changed, "a mode's clock decides matches")
	check_eq(NetContentHash.compute(), before)


func test_flood_limit_recovers() -> void:
	var limiter := NetRateLimiter.new(10.0, 5.0, 0)
	var passed := 0
	for i in 100:
		passed += int(limiter.allow(0))
	check_eq(passed, 5, "burst")
	check(limiter.allow(1000), "recovers after a second")


func test_cosmetics_travel_to_both_devices() -> void:
	var worn := Loadout.new()
	for cosmetic in Catalog.cosmetics:
		worn.wear(cosmetic)
	var lobby := LobbyState.new()
	for i in LobbyState.SEAT_COUNT:
		lobby.claim(i + 5)
	var choice := {"name": "ANN", "pen": String(Catalog.default_pen().id), "loadout": worn.to_dict()}
	lobby.apply_choice(0, choice)
	lobby.apply_choice(1, {"loadout": {"skin": [], "cosmetics": {"trail": "no_such", "hit_effect": 5}}})
	var message: Dictionary = bytes_to_var(var_to_bytes(NetMatchSetup.make_start_message(lobby, 1)))
	for seat: int in [-1, 0, 1]:
		var config := NetMatchSetup.make_config(message, seat, seat < 0)
		check_eq(config.get_loadout(0).to_dict()["cosmetics"], worn.to_dict()["cosmetics"], "seat %d sees the cosmetics" % seat)
		check_eq(config.get_loadout(1).to_dict()["cosmetics"], {}, "unknown ids are the standard look")
		check(config.get_loadout(0).skin == config.skins[0], "one skin, not two")
	var auth := {"player_id": "x".repeat(36), "seat": 1, "ticket": "x".repeat(80)}
	var hello := NetProtocol.make_hello(choice, "x".repeat(16), "x".repeat(32), auth)
	var limit := (load(Net.SETTINGS_PATH) as NetSettings).max_client_message_bytes
	check(var_to_bytes(hello).size() < limit, "the biggest hello fits, %d bytes" % var_to_bytes(hello).size())


func test_malformed_loadouts_become_the_plain_skin() -> void:
	for raw: Variant in [null, 5, "x", [], {}, {"cosmetics": 3}, {"cosmetics": {"trail": []}}]:
		var skin: SkinDef = Catalog.default_pen().default_skin
		check(NetMatchSetup._loadout(raw, skin).skin == skin, "loadout %s" % str(raw))
