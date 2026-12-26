class_name MatchConfig
extends RefCounted
## Everything needed to start a match. Built by menus, the quick-launch command
## line, the simulator or the network lobby, then given to MatchController.setup().

## Players in every match. The one place this number lives; see game_mode.gd for what still
## stands in the way of raising it.
const PLAYER_COUNT := 2

## Who drives each seat.
const CONTROLLER_HUMAN := &"human"
const CONTROLLER_BOT := &"bot"
const CONTROLLER_REMOTE := &"remote"

## &"bot", &"hotseat", &"lan_host", &"lan_client", &"server", &"sim", &"sandbox"
var mode: StringName = &"bot"
## How the match is scored and won (res://data/modes/). Null = the classic duel.
var game_mode: GameModeDef
var arena: ArenaDef
var pens: Array[PenDef] = []
var skins: Array[SkinDef] = []
## Skin plus cosmetics per player. Missing or null entries = the skin and what comes with it.
var loadouts: Array[Loadout] = []
var controllers: Array[StringName] = [CONTROLLER_HUMAN, CONTROLLER_BOT]
var player_names: PackedStringArray = ["Player 1", "Player 2"]
var bot_profile: BotProfile
## Left null to use the game mode's own rules, or else Config.rules / Config.physics.
var rules: MatchRules
var physics: PhysicsTuning
## false on network clients: the match only mirrors the host.
var authoritative: bool = true
## Seed for anything random in the match (bot aim error etc).
var rng_seed: int = 0


## What a player's pen wears. Never null.
func get_loadout(player_index: int) -> Loadout:
	if player_index >= 0 and player_index < loadouts.size() and loadouts[player_index] != null:
		return loadouts[player_index]
	var has_skin := player_index >= 0 and player_index < skins.size()
	return Loadout.from_skin(skins[player_index] if has_skin else null)


## The rules this match is played by: set here, else by the game mode, else the normal ones.
func get_rules() -> MatchRules:
	if rules:
		return rules
	if game_mode and game_mode.rules_override:
		return game_mode.rules_override
	return Config.rules


func to_dict() -> Dictionary:
	var pen_ids: Array = []
	for p in pens:
		pen_ids.append(String(p.id))
	var skin_ids: Array = []
	for s in skins:
		skin_ids.append(String(s.id) if s else "")
	var loadout_dicts: Array = []
	for i in pens.size():
		loadout_dicts.append(get_loadout(i).to_dict())
	return {
		"mode": String(mode), "game_mode": String(game_mode.id) if game_mode else "",
		"arena": String(arena.id) if arena else "",
		"pens": pen_ids, "skins": skin_ids, "names": Array(player_names), "seed": rng_seed,
		"loadouts": loadout_dicts,
	}
