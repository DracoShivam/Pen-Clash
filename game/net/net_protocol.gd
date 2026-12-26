class_name NetProtocol
extends RefCounted
## The network language: message names, version gate, and validation of everything a
## remote device sends. Pure functions only (tests/test_net_protocol.gd).
## The full message table is documented in server/README.md.

## Bump whenever messages or match logic change in a way old builds cannot play with.
const VERSION := 2
const GAME_ID := "pen-fight"

const MAX_NAME_LENGTH := 14
const MAX_ID_LENGTH := 32
## No table is anywhere near this big; larger coordinates are garbage or an attack.
const MAX_COORDINATE := 100.0

# --- Lobby messages ---------------------------------------------------------------
const HELLO := &"hello"
const WELCOME := &"welcome"
const REJECT := &"reject"
const LOBBY := &"lobby"
const CHOOSE := &"choose"
const START := &"start"

# --- Match messages ---------------------------------------------------------------
const STATE := &"state"
const EVENT := &"event"
const SNAPSHOT := &"snapshot"
const COMMAND := &"command"
const COMMAND_REJECTED := &"command_rejected"
const AIM := &"aim"
const RESYNC := &"resync"

# --- Connection -------------------------------------------------------------------
const PING := &"ping"
const PONG := &"pong"
const BYE := &"bye"

## The only messages a host accepts from a client.
const CLIENT_MESSAGES: Array[StringName] = [HELLO, CHOOSE, COMMAND, AIM, RESYNC, PING, PONG, BYE]
## Messages handled by the running match.
const MATCH_MESSAGES: Array[StringName] = [STATE, EVENT, SNAPSHOT, COMMAND, COMMAND_REJECTED, AIM, RESYNC]


## First message of every client. token is only set when returning to a match, auth only
## when a backend handed out a join ticket.
static func make_hello(choice: Dictionary, content_hash: String, token: String = "", auth: Dictionary = {}) -> Dictionary:
	return {"game": GAME_ID, "version": VERSION, "content": content_hash, "choice": choice, "token": token, "auth": auth}


## Empty string = this client may play here, otherwise the reason to show the player.
static func check_hello(hello: Dictionary, own_content_hash: String) -> String:
	if not hello.get("game") is String or hello["game"] != GAME_ID:
		return "That is not a Pen Fight game."
	var version: Variant = hello.get("version")
	if not version is int:
		return "Unknown game version."
	if version < VERSION:
		return "Your game is out of date. Update it to play here."
	if version > VERSION:
		return "The host's game is out of date. Ask them to update."
	if not hello.get("content") is String or hello["content"] != own_content_hash:
		return "Pen or arena data differs. Both players need the same build."
	return ""


## Decodes a message body. Returns null unless it is a plain dictionary; objects are never decoded.
static func decode(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 8 or bytes.decode_u32(0) & 0xff != TYPE_DICTIONARY:
		return null
	var value: Variant = bytes_to_var(bytes)
	return value if value is Dictionary else null


## A dictionary field, or {} when it is missing or something else.
static func get_dict(data: Dictionary, key: String) -> Dictionary:
	return data[key] if data.get(key) is Dictionary else {}


## An array field, or [] when it is missing or something else.
static func get_array(data: Dictionary, key: String) -> Array:
	return data[key] if data.get(key) is Array else []


## Client: is this a match state it can show? Even a host can send nonsense.
static func is_valid_state(state: Dictionary) -> bool:
	for key: String in ["phase", "round", "turn", "player"]:
		if not state.get(key) is int:
			return false
	if not MatchController.Phase.values().has(state["phase"]) or not is_finite_number(state.get("time")):
		return false
	for key: String in ["scores", "attacks"]:
		var list := get_array(state, key)
		if list.size() != MatchConfig.PLAYER_COUNT or not list.all(func(n: Variant) -> bool: return n is int):
			return false
	return state.get("mode", {}) is Dictionary


## Client: do these arguments fit that signal of the Events bus?
static func fits_signal(bus: Object, signal_name: StringName, args: Array) -> bool:
	for info: Dictionary in bus.get_signal_list():
		if info["name"] == String(signal_name):
			var wanted: Array = info["args"]
			return wanted.size() == args.size() and range(args.size()).all(func(i: int) -> bool:
				return wanted[i]["type"] in [TYPE_NIL, typeof(args[i])])
	return false


## Cleans a player name typed on another device (length, control characters, blanks).
static func clean_name(raw: Variant, fallback: String) -> String:
	if not raw is String:
		return fallback
	var out := (raw as String).left(MAX_NAME_LENGTH * 4).strip_escapes().strip_edges().left(MAX_NAME_LENGTH)
	return out if out != "" else fallback


## Catalog ids are short strings; anything else becomes "".
static func clean_id(raw: Variant) -> String:
	return raw if raw is String and (raw as String).length() <= MAX_ID_LENGTH else ""


## Turns an untrusted dictionary into a TurnCommand for the seat the sender really owns.
## Whatever player index the client claimed is ignored. Returns null if malformed.
static func parse_command(data: Dictionary, sender_seat: int) -> TurnCommand:
	if sender_seat < 0 or not data.get("t") is int:
		return null
	if data["t"] != TurnCommand.Type.ATTACK and data["t"] != TurnCommand.Type.REPOSITION:
		return null
	for key: String in ["y", "w", "s"]:
		if not is_finite_number(data.get(key)):
			return null
	if not data.get("pos") is Array or (data["pos"] as Array).size() != 3:
		return null
	for component: Variant in (data["pos"] as Array):
		if not is_finite_number(component) or absf(float(component)) > MAX_COORDINATE:
			return null
	var cmd := TurnCommand.from_dict(data)
	cmd.player_index = sender_seat
	cmd.yaw = wrapf(cmd.yaw, -PI, PI)
	return cmd


## Empty string = this seat may act now, otherwise the reason it may not.
static func check_turn(sender_seat: int, current_player: int, is_aiming: bool) -> String:
	if sender_seat < 0:
		return "You are not playing in this match."
	if not is_aiming:
		return "Wait for the pens to stop."
	if sender_seat != current_player:
		return "It is not your turn."
	return ""


## Client: labels a command with the turn it was aimed in.
static func stamp_turn(command: Dictionary, round_index: int, turn_number: int) -> Dictionary:
	command["round"] = round_index
	command["turn"] = turn_number
	return command


## Host: was this command aimed in the turn being played now? A shot held up by a bad
## connection must not fire in a later turn, when the table looks different.
static func is_for_turn(command: Dictionary, round_index: int, turn_number: int) -> bool:
	return is_same(command.get("round"), round_index) and is_same(command.get("turn"), turn_number)


static func is_finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
