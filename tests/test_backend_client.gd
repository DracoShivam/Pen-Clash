extends TestCase
## Backend client and the ticket format shared with server/backend.
## The live test needs a running backend, otherwise it only prints that it was skipped:
##   server/backend/run.sh dev
##   tools/test.sh backend --backend-url=http://127.0.0.1:8000

# The same vector is in server/backend/README.md and server/backend/tests/test_platform.py.
const VECTOR_SECRET := "penfight-test-secret"
const VECTOR_MATCH := "match-0001"
const VECTOR_PLAYER := "player-0001"
const VECTOR_EXPIRES := 1893456000
const VECTOR_TICKET := "1893456000.9783327beb83c74a52f192601fbcfb091b5ffd741dcca1012f8bd73667ff302a"


func test_ticket_matches_the_published_vector() -> void:
	check_eq(NetTicket.make(VECTOR_SECRET, VECTOR_MATCH, VECTOR_PLAYER, 0, VECTOR_EXPIRES), VECTOR_TICKET)
	var auth := {"player_id": VECTOR_PLAYER, "seat": 0, "ticket": VECTOR_TICKET}
	check_eq(NetTicket.check(VECTOR_SECRET, VECTOR_MATCH, auth, VECTOR_EXPIRES - 1), "", "valid")
	check(NetTicket.check(VECTOR_SECRET, VECTOR_MATCH, auth, VECTOR_EXPIRES) != "", "expired ticket accepted")
	auth["seat"] = 1
	check(NetTicket.check(VECTOR_SECRET, VECTOR_MATCH, auth, VECTOR_EXPIRES - 1) != "", "wrong seat accepted")


func test_client_is_off_without_a_url() -> void:
	var client := BackendClient.new()
	add_child(client)
	client.base_url = ""
	check(not client.is_enabled(), "enabled without a url")
	for reply: BackendReply in [await client.login("x"), await client.get_wallet(), await client.get_config()]:
		check_eq(reply.code, BackendClient.ERROR_OFF)
	check_eq(client.find_children("*", "HTTPRequest", true, false).size(), 0, "requests made")


func test_replies_are_parsed() -> void:
	var good := BackendReply.from_http(200, '{"coins": 5}'.to_utf8_buffer())
	check(good.ok and good.data["coins"] == 5.0, "good reply")
	var bad := BackendReply.from_http(402, '{"error": {"code": "insufficient_funds", "message": "No"}}'.to_utf8_buffer())
	check(not bad.ok, "error reply is ok")
	check_eq(bad.code, "insufficient_funds")
	check_eq(BackendReply.from_http(502, "<html>".to_utf8_buffer()).code, "http_error")
	check(BackendReply.from_http(204, PackedByteArray()).ok, "empty 204")


func test_join_auth_types() -> void:
	var client := BackendClient.new()
	add_child(client)
	client.player_id = "p1"
	var auth := client.make_join_auth({"seat": 1.0, "ticket": "t"})
	check(auth["seat"] is int, "seat must be int, JSON gives float")
	check_eq(auth, {"player_id": "p1", "seat": 1, "ticket": "t"})


func test_live_backend() -> void:
	if not Config.has_arg("backend-url"):
		print("      (live backend test skipped: no --backend-url)")
		return
	var one := await _new_live_player()
	var two := await _new_live_player()
	check_eq((await one.get_wallet()).data.get("coins"), 300.0, "starting coins")

	# An expired session is renewed behind the scenes, also for several calls at once.
	one._access_token = "expired"
	var results: Array[bool] = []
	for i in 3:
		_collect_wallet(one, results)
	while results.size() < 3:
		await get_tree().process_frame
	check_eq(results, [true, true, true] as Array[bool], "calls with an expired token")
	one._access_token = "expired"
	one._refresh_token = "not-a-real-refresh-token"
	check((await one.get_profile()).ok, "falls back to device login")

	check_eq((await one.purchase(&"no_such_item", &"coins")).code, "unknown_item")
	var receipt := "fake:coins_small:" + BackendClient.make_device_id()
	check((await one.validate_receipt(&"fake", &"coins_small", receipt)).ok, "receipt")
	check((await one.update_profile({"name": "Ink Lord"})).ok, "rename")
	check((await one.get_catalog()).data.has("pens"), "catalog")
	check((await one.get_config()).data.has("rules"), "config")
	check((await one.get_leaderboard()).data.has("top"), "leaderboard")

	var code: String = (await one.create_room()).data["code"]
	check((await two.join_room(code)).ok, "join room")
	check_eq((await one.get_room(code)).data["players"].size(), 2, "players in room")
	check((await two.leave_room(code)).ok, "leave room")

	var ticket: String = (await one.join_queue()).data["ticket_id"]
	check((await one.leave_queue(ticket)).ok, "leave queue")
	check_eq((await one.wait_for_match(ticket)).data["status"], "cancelled")


func _new_live_player() -> BackendClient:
	var client := BackendClient.new()
	add_child(client)
	check((await client.login(BackendClient.make_device_id())).ok, "login")
	return client


func _collect_wallet(client: BackendClient, results: Array[bool]) -> void:
	results.append((await client.get_wallet()).ok)
