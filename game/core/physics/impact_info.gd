class_name ImpactInfo
extends RefCounted
## Describes one collision worth reacting to. Emitted through Events.impact so the
## feel layer (shake, hit-stop, sound, popups) never has to know about physics.

## &"pen" (pen hit pen), &"prop" (pen hit obstacle), &"land" (something hit the floor)
var kind: StringName = &"pen"
var position: Vector3 = Vector3.ZERO
var normal: Vector3 = Vector3.UP
## 0..1, already normalised by PhysicsTuning.impact_speed_for_max.
var strength: float = 0.0
## Travel direction of the attacker at the moment of impact (flat, normalised).
var direction: Vector3 = Vector3.FORWARD
var is_tip_hit: bool = false
## Player index of the pen that did the hitting / got hit (-1 if not a pen).
var attacker_index: int = -1
var victim_index: int = -1


func to_dict() -> Dictionary:
	return {
		"k": String(kind), "s": strength, "tip": is_tip_hit, "a": attacker_index, "v": victim_index,
		"pos": [position.x, position.y, position.z], "n": [normal.x, normal.y, normal.z],
		"d": [direction.x, direction.y, direction.z],
	}


static func from_dict(d: Dictionary) -> ImpactInfo:
	var i := ImpactInfo.new()
	i.kind = StringName(d.get("k", "pen"))
	i.strength = float(d.get("s", 0.0))
	i.is_tip_hit = bool(d.get("tip", false))
	i.attacker_index = int(d.get("a", -1))
	i.victim_index = int(d.get("v", -1))
	var p: Array = d.get("pos", [0, 0, 0])
	var n: Array = d.get("n", [0, 1, 0])
	var dir: Array = d.get("d", [0, 0, -1])
	i.position = Vector3(p[0], p[1], p[2])
	i.normal = Vector3(n[0], n[1], n[2])
	i.direction = Vector3(dir[0], dir[1], dir[2])
	return i
