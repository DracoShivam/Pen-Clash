class_name TurnCommand
extends RefCounted
## The one thing a player does on their turn. Every input source (touch, bot,
## network) produces one of these and hands it to MatchController.submit_command().

enum Type { ATTACK, REPOSITION }

var type: Type = Type.ATTACK
var player_index: int = 0
## ATTACK: world yaw (radians) of the direction the pen is flicked in. The pen keeps
## its own facing: it can slide sideways, end-first, or anything between.
var yaw: float = 0.0
## ATTACK: the FLICK POINT, where along the pen the finger hits: -1 = tail end,
## 0 = middle, +1 = tip end. A middle flick slides the pen without turning it. A flick
## near an end makes it spin, most when the flick direction is square to the pen
## (spin = PenDef.flick_spin x flick point x sine of the angle between pen and direction).
var spin: float = 0.0
## ATTACK: pull amount 0..1.
var power01: float = 0.0
## REPOSITION: world position to place the pen (its facing is kept).
var position: Vector3 = Vector3.ZERO


static func attack(p_player: int, p_yaw: float, p_power01: float, p_spin: float = 0.0) -> TurnCommand:
	var c := TurnCommand.new()
	c.type = Type.ATTACK
	c.player_index = p_player
	c.yaw = p_yaw
	c.power01 = clampf(p_power01, 0.0, 1.0)
	c.spin = clampf(p_spin, -1.0, 1.0)
	return c


static func reposition(p_player: int, p_position: Vector3) -> TurnCommand:
	var c := TurnCommand.new()
	c.type = Type.REPOSITION
	c.player_index = p_player
	c.position = p_position
	return c


func to_dict() -> Dictionary:
	return {"t": type, "p": player_index, "y": yaw, "w": power01, "s": spin, "pos": [position.x, position.y, position.z]}


static func from_dict(d: Dictionary) -> TurnCommand:
	var c := TurnCommand.new()
	c.type = int(d.get("t", 0)) as Type
	c.player_index = int(d.get("p", 0))
	c.yaw = float(d.get("y", 0.0))
	c.power01 = clampf(float(d.get("w", 0.0)), 0.0, 1.0)
	c.spin = clampf(float(d.get("s", 0.0)), -1.0, 1.0)
	var pos: Array = d.get("pos", [0.0, 0.0, 0.0])
	c.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	return c
