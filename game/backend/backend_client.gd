class_name BackendClient
extends Node
## Talks to the online service (server/backend). Every call is awaited and returns a
## BackendReply:
##     var reply := await backend.purchase(&"lancer", &"coins")
##     if reply.ok: ...
## Completely OFF until a base URL is set (command line --backend-url=... or the
## `base_url` field): calls then fail at once with code "backend_off", without network use.
## How to wire it into the game: game/backend/README.md.

## The player is logged in (first login, or again after the session was lost).
signal logged_in(player_id: String)
## The session ended and the server refused a new login. Show "offline" and keep playing locally.
signal session_lost
## Sent on every poll of wait_for_match(), for a "searching..." label.
signal queue_updated(waited_seconds: float, rating_window: int)
## Internal: a session renewal finished.
signal _renewed(success: bool)

const ERROR_OFF := "backend_off"
const ERROR_OFFLINE := "offline"
const ERROR_INSECURE := "insecure_url"
const ERROR_NOT_LOGGED_IN := "not_logged_in"
const RETRY_STATUSES: Array[int] = [0, 429, 502, 503, 504]
const DEVICE_ID_BYTES := 32
const IDEMPOTENCY_KEY_BYTES := 16

## Server address without a trailing slash. Empty = off. Must be https://, except in debug
## builds and on this computer.
@export var base_url: String = ""
## Seconds to wait for one answer.
@export_range(1.0, 30.0, 0.5) var request_timeout: float = 8.0
## Tries per call when the connection drops or the server is busy.
@export_range(1, 6, 1) var max_attempts: int = 3
## Seconds before the second try; doubles every time.
@export_range(0.1, 5.0, 0.1) var retry_delay: float = 0.5
## Seconds between checks while waiting for an opponent. Above 15 the server drops the ticket.
@export_range(0.5, 5.0, 0.5) var queue_poll_interval: float = 1.0

## Set after login; the game server needs it together with the join ticket.
var player_id: String = ""

# Tokens live in memory only. After an app restart the device id logs in again.
var _device_id: String = ""
var _access_token: String = ""
var _refresh_token: String = ""
var _is_renewing: bool = false


func _ready() -> void:
	# Exported games always use their own address, never one from the command line.
	if base_url == "" and OS.is_debug_build():
		base_url = Config.get_arg("backend-url")
	base_url = base_url.trim_suffix("/")


func is_enabled() -> bool:
	return base_url != ""


## The device id is the account's password, so it must never travel unencrypted.
static func is_url_allowed(url: String, is_debug: bool) -> bool:
	if url.begins_with("https://") or (is_debug and url.begins_with("http://")):
		return true
	for local: String in ["http://127.0.0.1", "http://localhost"]:
		if url == local or url.begins_with(local + ":") or url.begins_with(local + "/"):
			return not url.contains("@")
	return false


func is_logged_in() -> bool:
	return _access_token != ""


## A new random device id. Create it once, store it, and treat it like a password: it IS
## the guest account.
static func make_device_id() -> String:
	return Crypto.new().generate_random_bytes(DEVICE_ID_BYTES).hex_encode()


# --- Account -------------------------------------------------------------------

## Logs in, creating the account the first time this device id is seen.
func login(device_id: String) -> BackendReply:
	_device_id = device_id
	var reply := await _send(HTTPClient.METHOD_POST, "/v1/auth/guest", {"device_id": device_id})
	if reply.ok:
		_store_session(reply.data)
	return reply


## Name, selected pen and skin, stats.
func get_profile() -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/players/me")


## changes: any of "name", "selected_pen_id", "selected_skin_id".
func update_profile(changes: Dictionary) -> BackendReply:
	return await _call(HTTPClient.METHOD_PATCH, "/v1/players/me", changes)


## data: "top" (rows) and "me" (null before the first ranked match).
func get_leaderboard(limit: int = 50) -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/leaderboard?limit=%d" % limit)


# --- Content -------------------------------------------------------------------

## Prices, products and rewards the server uses. Works without login.
func get_catalog() -> BackendReply:
	return await _send(HTTPClient.METHOD_GET, "/v1/catalog")


## Live tuning. Pass reply.data straight to Config.apply_overrides(). Works without
## login; logged-in players also get their A/B test values.
func get_config() -> BackendReply:
	if is_logged_in():
		return await _call(HTTPClient.METHOD_GET, "/v1/config")
	return await _send(HTTPClient.METHOD_GET, "/v1/config")


# --- Economy -------------------------------------------------------------------

## data: "coins", "gems".
func get_wallet() -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/wallet")


## data: "item_ids", everything the player may use.
func get_inventory() -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/inventory")


## Buys a pen, skin or arena. currency is &"coins" or &"gems". Pass the price shown to
## the player as expected_price to be refused ("price_changed") instead of surprised.
func purchase(item_id: StringName, currency: StringName, expected_price: int = -1) -> BackendReply:
	var body := {"item_id": String(item_id), "currency": String(currency)}
	if expected_price >= 0:
		body["expected_price"] = expected_price
	return await _call(HTTPClient.METHOD_POST, "/v1/store/purchase", body, _new_idempotency_key())


## Hands a store receipt to the server, which checks it and grants the product. Finish
## (consume/acknowledge) the purchase on the device only when this succeeds.
func validate_receipt(platform: StringName, product_id: StringName, receipt: String) -> BackendReply:
	var body := {"platform": String(platform), "product_id": String(product_id), "receipt": receipt}
	return await _call(HTTPClient.METHOD_POST, "/v1/iap/validate", body, _new_idempotency_key())


# --- Finding a match -----------------------------------------------------------

## Opens a private room. data["code"] is what the friend types in.
func create_room(region: String = "local") -> BackendReply:
	return await _call(HTTPClient.METHOD_POST, "/v1/rooms", {"region": region})


func join_room(code: String) -> BackendReply:
	return await _call(HTTPClient.METHOD_POST, "/v1/rooms/%s/join" % code.uri_encode())


## Poll once a second while in a room. data["allocation"] is set once both are ready.
func get_room(code: String) -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/rooms/%s" % code.uri_encode())


func set_room_ready(code: String, is_ready: bool = true) -> BackendReply:
	return await _call(HTTPClient.METHOD_POST, "/v1/rooms/%s/ready" % code.uri_encode(), {"ready": is_ready})


func leave_room(code: String) -> BackendReply:
	return await _call(HTTPClient.METHOD_POST, "/v1/rooms/%s/leave" % code.uri_encode())


## Enters quick match. data["ticket_id"] is needed by the calls below.
func join_queue(region: String = "local") -> BackendReply:
	return await _call(HTTPClient.METHOD_POST, "/v1/matchmaking/tickets", {"region": region})


## One status check, which also tells the server the player is still waiting.
func poll_queue(ticket_id: String) -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/matchmaking/tickets/" + ticket_id.uri_encode())


func leave_queue(ticket_id: String) -> BackendReply:
	return await _call(HTTPClient.METHOD_DELETE, "/v1/matchmaking/tickets/" + ticket_id.uri_encode())


## Polls until an opponent is found, the ticket is cancelled (leave_queue) or a call fails.
## data["status"] is "matched" or "cancelled"; when matched, use data["allocation"].
func wait_for_match(ticket_id: String) -> BackendReply:
	while true:
		var reply := await poll_queue(ticket_id)
		if not reply.ok or reply.data["status"] != "queued":
			return reply
		queue_updated.emit(float(reply.data["waited_s"]), int(reply.data["rating_window"]))
		await get_tree().create_timer(queue_poll_interval).timeout
	return null


## After an app restart: data["allocation"] is the match still running, or null.
func get_current_match() -> BackendReply:
	return await _call(HTTPClient.METHOD_GET, "/v1/matches/current")


## What Net.join_auth needs before Net.join(), built from an "allocation".
func make_join_auth(allocation: Dictionary) -> Dictionary:
	return {
		"player_id": player_id,
		"seat": int(allocation["seat"]),
		"ticket": String(allocation["ticket"]),
	}


# --- Internals -----------------------------------------------------------------

## A call that needs login. When the access token has expired it is renewed and the call
## repeated once, so callers never see it.
func _call(
	method: HTTPClient.Method, path: String, body: Variant = null, idempotency_key: String = ""
) -> BackendReply:
	if is_enabled() and not is_logged_in():
		return BackendReply.failure(ERROR_NOT_LOGGED_IN, "Log in first")
	var token := _access_token
	var reply := await _send(method, path, body, idempotency_key)
	if reply.status != HTTPClient.RESPONSE_UNAUTHORIZED:
		return reply
	# Another call may already have renewed the session while this one was in flight.
	if token == _access_token and not await _renew_session():
		return reply
	return await _send(method, path, body, idempotency_key)


## Sends a request, repeating it when the connection fails or the server is busy. Safe for
## every call: the server treats repeats (same body, same idempotency key) as one.
func _send(
	method: HTTPClient.Method,
	path: String,
	body: Variant = null,
	idempotency_key: String = "",
	attempts: int = max_attempts
) -> BackendReply:
	if not is_enabled():
		return BackendReply.failure(ERROR_OFF, "No backend is configured")
	if not is_url_allowed(base_url, OS.is_debug_build()):
		return BackendReply.failure(ERROR_INSECURE, "The backend address must start with https://")
	var delay := retry_delay
	var reply: BackendReply
	for attempt in attempts:
		if attempt > 0:
			await get_tree().create_timer(delay).timeout
			delay *= 2.0
		reply = await _send_once(method, path, body, idempotency_key)
		if reply.status not in RETRY_STATUSES:
			break
	return reply


func _send_once(
	method: HTTPClient.Method, path: String, body: Variant, idempotency_key: String
) -> BackendReply:
	var headers := PackedStringArray(["Accept: application/json"])
	var text := ""
	if body != null:
		headers.append("Content-Type: application/json")
		text = JSON.stringify(body)
	if _access_token != "":
		headers.append("Authorization: Bearer " + _access_token)
	if idempotency_key != "":
		headers.append("Idempotency-Key: " + idempotency_key)
	var http := HTTPRequest.new()
	http.timeout = request_timeout
	add_child(http)
	var reply := BackendReply.failure(ERROR_OFFLINE, "The server could not be reached")
	if http.request(base_url + path, headers, method, text) == OK:
		var answer: Array = await http.request_completed
		if answer[0] == HTTPRequest.RESULT_SUCCESS:
			reply = BackendReply.from_http(answer[1], answer[3])
	http.queue_free()
	return reply


## Gets new tokens: with the refresh token, else by logging in with the device id.
## Calls that fail at the same moment share one renewal.
func _renew_session() -> bool:
	if _is_renewing:
		return await _renewed
	_is_renewing = true
	# A refresh token works once, so an unanswered refresh must not be repeated.
	var reply := await _send(
		HTTPClient.METHOD_POST, "/v1/auth/refresh", {"refresh_token": _refresh_token}, "", 1
	)
	if not reply.ok:
		reply = await _send(HTTPClient.METHOD_POST, "/v1/auth/guest", {"device_id": _device_id})
	# No connection or a busy server does not end the session; the next call tries again.
	var is_refused := not reply.ok and reply.status not in RETRY_STATUSES
	if reply.ok:
		_store_session(reply.data)
	elif is_refused:
		_access_token = ""
	_is_renewing = false
	_renewed.emit(reply.ok)
	if is_refused:
		session_lost.emit()
	return reply.ok


func _store_session(tokens: Dictionary) -> void:
	player_id = tokens["player_id"]
	_access_token = tokens["access_token"]
	_refresh_token = tokens["refresh_token"]
	logged_in.emit(player_id)


static func _new_idempotency_key() -> String:
	return Crypto.new().generate_random_bytes(IDEMPOTENCY_KEY_BYTES).hex_encode()
