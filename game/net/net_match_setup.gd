class_name NetMatchSetup
extends RefCounted
## Turns a full lobby into the START message, and that message into the MatchConfig each
## device runs. Rules and physics values travel along, so both sides always play with
## the host's tuning, even while a designer is live-tweaking it.


## Host: everything a device needs to build the same match.
static func make_start_message(lobby: LobbyState, rng_seed: int) -> Dictionary:
	var config := MatchConfig.new()
	config.arena = _arena(lobby.arena_id)
	# The lobby has no mode choice yet; a host or server can be started with --game-mode=<id>.
	config.game_mode = Catalog.get_mode(StringName(Config.get_arg("game-mode")))
	config.rng_seed = rng_seed
	var names := PackedStringArray()
	for seat in lobby.seats:
		var pen := _pen(seat.pen_id)
		config.pens.append(pen)
		var skin := find_skin(pen, seat.skin_id)
		config.skins.append(skin)
		config.loadouts.append(_loadout(seat.loadout, skin))
		names.append(seat.player_name)
	config.player_names = names
	return {
		"config": config.to_dict(),
		"rules": resource_to_dict(config.get_rules()),
		"physics": resource_to_dict(Config.physics),
	}


## Any device. local_seat is 0 or 1, or -1 on a dedicated server. local_controller is who
## plays the local seat (normally a human; a bot for automated tests).
static func make_config(message: Dictionary, local_seat: int, is_host: bool,
		local_controller: StringName = MatchConfig.CONTROLLER_HUMAN) -> MatchConfig:
	var data := NetProtocol.get_dict(message, "config")
	var config := MatchConfig.new()
	config.arena = _arena(str(data.get("arena", "")))
	config.game_mode = Catalog.get_mode(StringName(str(data.get("game_mode", ""))))
	config.rng_seed = data["seed"] if data.get("seed") is int else 0
	config.player_names = PackedStringArray(NetProtocol.get_array(data, "names"))
	var pen_ids := NetProtocol.get_array(data, "pens")
	var skin_ids := NetProtocol.get_array(data, "skins")
	var loadouts := NetProtocol.get_array(data, "loadouts")
	config.controllers = []
	for i in LobbyState.SEAT_COUNT:
		var pen := _pen(str(pen_ids[i]) if i < pen_ids.size() else "")
		config.pens.append(pen)
		var skin := find_skin(pen, str(skin_ids[i]) if i < skin_ids.size() else "")
		config.skins.append(skin)
		config.loadouts.append(_loadout(loadouts[i] if i < loadouts.size() else null, skin))
		config.controllers.append(local_controller if i == local_seat else MatchConfig.CONTROLLER_REMOTE)
	config.rules = Config.rules.duplicate(true)
	config.physics = Config.physics.duplicate(true)
	apply_dict(config.rules, NetProtocol.get_dict(message, "rules"))
	apply_dict(config.physics, NetProtocol.get_dict(message, "physics"))
	config.bot_profile = Catalog.default_bot()
	config.authoritative = is_host
	if local_seat < 0:
		config.mode = &"server"
	else:
		config.mode = &"lan_host" if is_host else &"lan_client"
	return config


## The plain values (numbers, switches, text) a designer can edit on a resource.
static func resource_to_dict(resource: Resource) -> Dictionary:
	var out := {}
	for property: Dictionary in resource.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE \
				and property["type"] in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
			out[property["name"]] = resource.get(property["name"])
	return out


## Writes values back; unknown names and wrong types are ignored.
static func apply_dict(resource: Resource, values: Dictionary) -> void:
	for key: String in resource_to_dict(resource):
		if values.has(key) and typeof(values[key]) == typeof(resource.get(key)):
			resource.set(key, values[key])


## A skin by id: the pen's own list first, then the shared catalog, then the pen's default.
static func find_skin(pen: PenDef, skin_id: String) -> SkinDef:
	for skin in pen.skins:
		if skin and skin_id != "" and String(skin.id) == skin_id:
			return skin
	var shared: SkinDef = Catalog.get_skin(StringName(skin_id)) if skin_id != "" else null
	return shared if shared else pen.default_skin


## Unknown cosmetics fall back to the standard look. The seat's skin always wins, so skin and
## loadout can never disagree. Anything malformed = just the skin.
static func _loadout(raw: Variant, skin: SkinDef) -> Loadout:
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return Loadout.from_skin(skin)
	var loadout := Loadout.from_dict(raw)
	loadout.skin = skin
	return loadout


static func _pen(id: String) -> PenDef:
	var pen: PenDef = Catalog.get_pen(StringName(id))
	return pen if pen else Catalog.default_pen()


static func _arena(id: String) -> ArenaDef:
	var arena: ArenaDef = Catalog.get_arena(StringName(id))
	return arena if arena else Catalog.default_arena()
