class_name LobbyState
extends RefCounted
## Who sits where: name, pen, skin and ready flag for both seats, plus the arena. The
## host owns the real one; clients hold a copy it sends them.

const SEAT_COUNT := 2
const NO_PEER := 0


## One player's place at the table.
class Seat:
	## Network id of whoever sits here (1 = the host itself, 0 = empty or dropped out).
	var peer_id: int = NO_PEER
	## true while the seat belongs to somebody, even if they lost connection mid-match.
	var is_taken: bool = false
	var player_name: String = ""
	var pen_id: String = ""
	var skin_id: String = ""
	## Loadout.to_dict() of what the pen wears; {} = just the skin.
	var loadout: Dictionary = {}
	var is_ready: bool = false
	## Host only, never broadcast: lets this player (and nobody else) come back.
	var token: String = ""


var seats: Array[Seat] = [Seat.new(), Seat.new()]
var arena_id: String = ""


## Gives a peer a seat: the wanted one, or the first free one when wanted is -1.
## Returns the seat index, or -1 when unavailable.
func claim(peer_id: int, wanted: int = -1) -> int:
	for i in SEAT_COUNT:
		if not seats[i].is_taken and (wanted == -1 or wanted == i):
			seats[i] = Seat.new()
			seats[i].is_taken = true
			seats[i].peer_id = peer_id
			return i
	return -1


func release(seat_index: int) -> void:
	seats[seat_index] = Seat.new()


## The seat a connected peer owns, or -1.
func seat_of(peer_id: int) -> int:
	for i in SEAT_COUNT:
		if peer_id != NO_PEER and seats[i].peer_id == peer_id:
			return i
	return -1


## The seat a reconnect token opens, or -1.
func seat_for_token(token: String) -> int:
	for i in SEAT_COUNT:
		if token != "" and seats[i].is_taken and seats[i].token == token:
			return i
	return -1


func all_ready() -> bool:
	return seats.all(func(s: Seat) -> bool: return s.is_taken and s.peer_id != NO_PEER and s.is_ready)


func clear_ready() -> void:
	for s in seats:
		s.is_ready = false


## Applies a player's own choices to their seat. Unknown ids are ignored, so a client can
## never force a pen or arena that does not exist. Only seat 0 (room owner) picks the arena.
func apply_choice(seat_index: int, choice: Dictionary) -> void:
	if seat_index < 0 or seat_index >= SEAT_COUNT:
		return
	var seat := seats[seat_index]
	seat.player_name = NetProtocol.clean_name(choice.get("name"), "PLAYER %d" % (seat_index + 1))
	var pen := NetProtocol.clean_id(choice.get("pen"))
	if Catalog.get_pen(StringName(pen)) != null:
		seat.pen_id = pen
	elif seat.pen_id == "":
		seat.pen_id = String(Catalog.default_pen().id)
	seat.skin_id = NetProtocol.clean_id(choice.get("skin"))
	# Ids are checked against the catalog, ownership is not: only the backend knows what a
	# player bought, so it must check that before online play.
	var loadout := NetProtocol.get_dict(choice, "loadout")
	seat.loadout = {} if loadout.is_empty() else Loadout.from_dict(loadout).to_dict()
	seat.is_ready = choice.get("ready") is bool and choice["ready"]
	var arena := NetProtocol.clean_id(choice.get("arena"))
	if seat_index == 0 and Catalog.get_arena(StringName(arena)) != null:
		arena_id = arena


func to_dict() -> Dictionary:
	var list: Array = []
	for s in seats:
		list.append({
			"peer": s.peer_id, "taken": s.is_taken, "name": s.player_name,
			"pen": s.pen_id, "skin": s.skin_id, "ready": s.is_ready,
		})
	return {"arena": arena_id, "seats": list}


static func from_dict(data: Dictionary) -> LobbyState:
	var out := LobbyState.new()
	out.arena_id = str(data.get("arena", ""))
	var list := NetProtocol.get_array(data, "seats")
	for i in mini(list.size(), SEAT_COUNT):
		if not list[i] is Dictionary:
			continue
		var d: Dictionary = list[i]
		var seat := out.seats[i]
		seat.peer_id = d["peer"] if d.get("peer") is int else NO_PEER
		seat.is_taken = d.get("taken") == true
		seat.player_name = str(d.get("name", ""))
		seat.pen_id = str(d.get("pen", ""))
		seat.skin_id = str(d.get("skin", ""))
		seat.is_ready = d.get("ready") == true
	return out
