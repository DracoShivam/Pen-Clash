class_name MatchConfig
extends RefCounted
## Everything needed to start a match. Built by menus, the quick-launch command
## line, the simulator or the network lobby, then given to MatchController.setup().

## Who drives each seat.
const CONTROLLER_HUMAN := &"human"
const CONTROLLER_BOT := &"bot"
const CONTROLLER_REMOTE := &"remote"

## &"bot", &"hotseat", &"lan_host", &"lan_client", &"server", &"sim", &"sandbox"
var mode: StringName = &"bot"
var arena: ArenaDef
var pens: Array[PenDef] = []
var skins: Array[SkinDef] = []
var controllers: Array[StringName] = [CONTROLLER_HUMAN, CONTROLLER_BOT]
var player_names: PackedStringArray = ["Player 1", "Player 2"]
var bot_profile: BotProfile
## Left null to use Config.rules / Config.physics.
var rules: MatchRules
var physics: PhysicsTuning
## false on network clients: the match only mirrors the host.
var authoritative: bool = true
## Seed for anything random in the match (bot aim error etc).
var rng_seed: int = 0


func to_dict() -> Dictionary:
	var pen_ids: Array = []
	for p in pens:
		pen_ids.append(String(p.id))
	var skin_ids: Array = []
	for s in skins:
		skin_ids.append(String(s.id) if s else "")
	return {
		"mode": String(mode), "arena": String(arena.id) if arena else "",
		"pens": pen_ids, "skins": skin_ids, "names": Array(player_names), "seed": rng_seed,
	}
