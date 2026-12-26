extends Node
## Balance simulator: bot-vs-bot matches, headless, as fast as the machine allows.
## Start it with tools/sim.sh (see tools/sim/README.md). One process plays one "shard"
## of the matchups; when every shard is done a last run with --merge writes the report.

const DEFAULT_OUT := "tools/sim/results"

var _out_dir: String
var _matches_per_matchup: int
var _max_turns: int
var _seed: int
var _bot: BotProfile
## Plays seat 2; the same as _bot unless --bot-b is given.
var _bot_b: BotProfile
var _mode: GameModeDef


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_out_dir = _absolute_path(Config.get_arg("out", DEFAULT_OUT))
	_matches_per_matchup = maxi(int(Config.get_arg("matches", "20")), 1)
	_max_turns = int(Config.get_arg("max-turns", "60"))
	_seed = int(Config.get_arg("seed", "1"))
	_bot = _find_bot(Config.get_arg("bot", "normal"))
	_bot_b = _find_bot(Config.get_arg("bot-b", Config.get_arg("bot", "normal")))
	_mode = Catalog.get_mode(StringName(Config.get_arg("mode", String(Catalog.default_mode().id))))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	# Stops the Godot editor from importing results.csv as a translation table.
	FileAccess.open(_out_dir.path_join(".gdignore"), FileAccess.WRITE)
	if Config.has_arg("merge"):
		get_tree().quit(_merge(int(Config.get_arg("merge"))))
		return
	var matchups := _build_matchups()
	if matchups.is_empty():
		get_tree().quit(1)
		return
	await _play_shard(matchups)
	get_tree().quit(0)


# --- What to play -------------------------------------------------------------------

## Every ordered pair of pens on every arena, so each pen plays both seats.
func _build_matchups() -> Array[SimMatchup]:
	var pens := _pick(Catalog.pens, "pens")
	var arenas := _pick(Catalog.arenas, "arena")
	if _bot == null or _bot_b == null:
		push_error("Unknown --bot or --bot-b. Available: %s" % ", ".join(_ids(Catalog.bots)))
		return []
	if _mode == null:
		push_error("Unknown --mode. Available: %s" % ", ".join(_ids(Catalog.modes)))
		return []
	var out: Array[SimMatchup] = []
	for arena: ArenaDef in arenas:
		for a: PenDef in pens:
			for b: PenDef in pens:
				out.append(SimMatchup.create(a, b, arena))
	return out


## Reads "--key=all" or "--key=id1,id2". Without the option: all pens, first arena.
func _pick(available: Array, key: String) -> Array:
	var wanted := Config.get_arg(key, "all" if key == "pens" else "")
	if available.is_empty():
		push_error("No data found for --%s" % key)
		return []
	if wanted == "":
		return [available[0]]
	if wanted == "all":
		return available
	var out: Array = []
	for id in wanted.split(",", false):
		var found := available.filter(func(item: Resource) -> bool: return String(item.get("id")) == id)
		if found.is_empty():
			push_error("Unknown id '%s' for --%s. Available: %s" % [id, key, ", ".join(_ids(available))])
			return []
		out.append(found[0])
	return out


## A bot by id, or a draft BotProfile by file path (so it can be tried before shipping it).
func _find_bot(id_or_path: String) -> BotProfile:
	if id_or_path.ends_with(".tres"):
		return load(id_or_path) as BotProfile
	return Catalog.get_bot(StringName(id_or_path))


func _ids(list: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for item: Resource in list:
		out.append(String(item.get("id")))
	return out


# --- Playing --------------------------------------------------------------------------

func _play_shard(matchups: Array[SimMatchup]) -> void:
	var shard := int(Config.get_arg("shard", "0"))
	var shards := maxi(int(Config.get_arg("shards", "1")), 1)
	var rules := _sim_rules()
	var rows: Array[Dictionary] = []
	for i in matchups.size():
		if i % shards != shard:
			continue
		var matchup := matchups[i]
		for n in _matches_per_matchup:
			await _play_match(matchup, rules, hash([_seed, i, n]))
		rows.append(matchup.to_dict())
		print("  %s vs %s on %s: %s wins %.0f%%" % [matchup.pen_a.id, matchup.pen_b.id, matchup.arena.id, matchup.pen_a.id, matchup.a_win_rate() * 100.0])
	var file := FileAccess.open(_shard_path(shard), FileAccess.WRITE)
	file.store_string(JSON.stringify(rows))


## The live rules without the pauses that only exist for people. Skipping the fall never
## changes a duel: once a pen is out, the other has won or goes out later and still wins.
## Modes where every pen counts keep it.
func _sim_rules() -> MatchRules:
	var config := MatchConfig.new()
	config.game_mode = _mode
	var rules := config.get_rules().duplicate() as MatchRules
	rules.intro_time = 0.0
	rules.round_end_delay = 0.0
	if not GameMode.create(_mode, null).waits_for_all_pens():
		rules.fall_wait_time = 0.0
	return rules


func _play_match(matchup: SimMatchup, rules: MatchRules, match_seed: int) -> void:
	var config := MatchConfig.new()
	config.mode = &"sim"
	config.game_mode = _mode
	config.arena = matchup.arena
	config.pens = [matchup.pen_a, matchup.pen_b]
	config.controllers = [MatchConfig.CONTROLLER_BOT, MatchConfig.CONTROLLER_BOT]
	config.bot_profile = _bot
	config.rules = rules
	config.rng_seed = match_seed
	var match_controller := MatchController.new()
	add_child(match_controller)
	match_controller.setup(config)
	for controller: BotController in match_controller.controllers:
		controller.instant = true
	(match_controller.controllers[1] as BotController).profile = _bot_b
	matchup.watch(match_controller)
	match_controller.start()
	while match_controller.phase != MatchController.Phase.MATCH_END:
		if match_controller.turn_number > _max_turns:
			matchup.stalls += 1
			break
		await get_tree().physics_frame
	matchup.finish(match_controller)
	# Leave the physics step, then delete at once: a queued delete would let the old pens
	# share the table with the next match for a few physics steps.
	await get_tree().process_frame
	match_controller.free()


# --- Report ---------------------------------------------------------------------------

func _merge(shards: int) -> int:
	var rows: Array[Dictionary] = []
	for shard in shards:
		var parsed: Variant = null
		if FileAccess.file_exists(_shard_path(shard)):
			parsed = JSON.parse_string(FileAccess.get_file_as_string(_shard_path(shard)))
			DirAccess.remove_absolute(_shard_path(shard))
		if not parsed is Array:
			push_error("Simulation part %d produced no results" % shard)
			return 1
		for row: Dictionary in parsed:
			rows.append(row)
	var report := SimReport.new(rows, _bot.id, _bot_b.id)
	report.write_csv(_out_dir.path_join("results.csv"))
	var summary_path := _out_dir.path_join("summary.md")
	report.write_summary(summary_path)
	print("\nSummary: %s" % summary_path)
	return 0


func _shard_path(shard: int) -> String:
	return _out_dir.path_join(".shard_%d.json" % shard)


func _absolute_path(path: String) -> String:
	return path if path.is_absolute_path() and not path.begins_with("res://") \
			else ProjectSettings.globalize_path("res://" + path.trim_prefix("res://"))
