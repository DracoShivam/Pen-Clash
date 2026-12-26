class_name NetTicket
extends RefCounted
## Join tickets and signatures shared with the backend service (server/backend).
## Ticket: "<exp_unix>.<hex hmac_sha256(secret, "match_id|player_id|seat|exp_unix")>"


## Lowercase hex HMAC-SHA256 of a text.
static func sign_text(secret: String, text: String) -> String:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, secret.to_utf8_buffer(), text.to_utf8_buffer()).hex_encode()


static func make(secret: String, match_id: String, player_id: String, seat: int, expires_unix: int) -> String:
	return "%d.%s" % [expires_unix, sign_text(secret, "%s|%s|%d|%d" % [match_id, player_id, seat, expires_unix])]


## Empty string = valid, otherwise why not. auth is {player_id, seat, ticket} from the client.
static func check(secret: String, match_id: String, auth: Dictionary, now_unix: int) -> String:
	var player_id: Variant = auth.get("player_id")
	var seat: Variant = auth.get("seat")
	var ticket: Variant = auth.get("ticket")
	if not (player_id is String and seat is int and ticket is String):
		return "This match needs a join ticket."
	if player_id == "" or seat < 0 or seat >= LobbyState.SEAT_COUNT:
		return "Join ticket is invalid."
	var parts := (ticket as String).split(".")
	if parts.size() != 2 or not parts[0].is_valid_int():
		return "Join ticket is invalid."
	var expires := parts[0].to_int()
	var expected := make(secret, match_id, player_id, seat, expires)
	if not Crypto.new().constant_time_compare(expected.to_utf8_buffer(), (ticket as String).to_utf8_buffer()):
		return "Join ticket is invalid."
	if now_unix >= expires:
		return "Join ticket has expired."
	return ""
