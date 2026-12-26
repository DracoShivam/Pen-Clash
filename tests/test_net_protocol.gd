extends TestCase
## Network language: versions, untrusted input, dictionary round-trips.

const CONTENT := "abc"


func test_hello_accepts_same_build() -> void:
	check_eq(NetProtocol.check_hello(NetProtocol.make_hello({}, CONTENT), CONTENT), "")


func test_hello_rejects_mismatches() -> void:
	for change: Dictionary in [
		{"version": NetProtocol.VERSION - 1}, {"version": NetProtocol.VERSION + 1}, {"version": "1"},
		{"content": "other"}, {"content": 5}, {"game": "chess"}, {"game": null},
	]:
		var hello := NetProtocol.make_hello({}, CONTENT)
		hello.merge(change, true)
		check(NetProtocol.check_hello(hello, CONTENT) != "", "should reject %s" % change)
	check(NetProtocol.check_hello({}, CONTENT) != "", "should reject an empty hello")


func test_command_round_trip() -> void:
	var attack := NetProtocol.parse_command(TurnCommand.attack(1, 0.75, 0.5, -0.4).to_dict(), 1)
	check_eq(attack.type, TurnCommand.Type.ATTACK)
	check_near(attack.yaw, 0.75)
	check_near(attack.power01, 0.5)
	check_near(attack.spin, -0.4)
	var move := NetProtocol.parse_command(TurnCommand.reposition(0, Vector3(1, 0, -2)).to_dict(), 0)
	check_eq(move.type, TurnCommand.Type.REPOSITION)
	check_eq(move.position, Vector3(1, 0, -2))


func test_command_seat_comes_from_connection() -> void:
	check_eq(NetProtocol.parse_command(TurnCommand.attack(0, 0.0, 1.0).to_dict(), 1).player_index, 1)
	check_eq(NetProtocol.parse_command(TurnCommand.attack(0, 0.0, 1.0).to_dict(), -1), null)


func test_command_rejects_garbage() -> void:
	for change: Dictionary in [
		{"t": 7}, {"t": "0"}, {"y": NAN}, {"y": INF}, {"w": "full"}, {"w": NAN}, {"s": INF}, {"s": null}, {"pos": [0, 0]},
		{"pos": "here"}, {"pos": [0, NAN, 0]}, {"pos": [1e9, 0, 0]}, {"pos": [0, [], 0]},
	]:
		var data := TurnCommand.attack(0, 0.0, 1.0).to_dict()
		data.merge(change, true)
		check_eq(NetProtocol.parse_command(data, 0), null, "command with %s" % change)
	check_eq(NetProtocol.parse_command({}, 0), null)


func test_command_values_are_clamped() -> void:
	var data := TurnCommand.attack(0, 0.0, 1.0).to_dict()
	data["w"] = 50.0
	data["s"] = -9.0
	check_near(NetProtocol.parse_command(data, 0).power01, 1.0)
	check_near(NetProtocol.parse_command(data, 0).spin, -1.0)


func test_check_turn() -> void:
	check_eq(NetProtocol.check_turn(0, 0, true), "")
	check(NetProtocol.check_turn(1, 0, true) != "", "other player's turn")
	check(NetProtocol.check_turn(0, 0, false) != "", "pens still moving")
	check(NetProtocol.check_turn(-1, 0, true) != "", "spectator")


func test_decode_only_accepts_dictionaries() -> void:
	check_eq(NetProtocol.decode(var_to_bytes({"a": 1})), {"a": 1})
	check_eq(NetProtocol.decode(var_to_bytes([1, 2, 3])), null)
	check_eq(NetProtocol.decode(PackedByteArray()), null)
	check_eq(NetProtocol.decode(PackedByteArray([1, 2, 3])), null)


func test_names_are_cleaned() -> void:
	check_eq(NetProtocol.clean_name("  Ann\n ", "X"), "Ann")
	check_eq(NetProtocol.clean_name("", "X"), "X")
	check_eq(NetProtocol.clean_name(42, "X"), "X")
	check_eq(NetProtocol.clean_name("a".repeat(500), "X").length(), NetProtocol.MAX_NAME_LENGTH)


func test_impact_round_trip() -> void:
	var info := ImpactInfo.new()
	info.kind = &"prop"
	info.strength = 0.7
	info.is_tip_hit = true
	info.attacker_index = 1
	info.position = Vector3(1, 2, 3)
	var copy := ImpactInfo.from_dict(bytes_to_var(var_to_bytes(info.to_dict())))
	check_eq(copy.to_dict(), info.to_dict())


func test_ticket() -> void:
	var secret := "test-secret"
	var auth := {"player_id": "p1", "seat": 1, "ticket": NetTicket.make(secret, "m1", "p1", 1, 1000)}
	check_eq(NetTicket.check(secret, "m1", auth, 999), "")
	check(NetTicket.check(secret, "m1", auth, 1000) != "", "expired")
	check(NetTicket.check(secret, "m2", auth, 999) != "", "other match")
	check(NetTicket.check("wrong", "m1", auth, 999) != "", "other secret")
	for change: Dictionary in [{"seat": 0}, {"player_id": "p2"}, {"ticket": "junk"}, {"ticket": "9999.00"}, {"seat": 5}, {"seat": "1"}]:
		var forged := auth.duplicate()
		forged.merge(change, true)
		check(NetTicket.check(secret, "m1", forged, 999) != "", "forged %s" % change)
	check(NetTicket.check(secret, "m1", {}, 999) != "", "no ticket")


## Known answer (RFC 4231 test case 2), so the backend's Python hmac gives the same text.
func test_signature_matches_standard() -> void:
	check_eq(NetTicket.sign_text("Jefe", "what do ya want for nothing?"),
			"5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
