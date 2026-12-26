class_name SimReport
extends RefCounted
## Turns simulator rows into results.csv and a plain-language summary.md.

## "Healthy" ranges. Anything outside gets a flag in the summary.
const FAIR_MIN := 0.45
const FAIR_MAX := 0.55
const LOPSIDED := 0.65
const TURNS_MIN := 5.0
const TURNS_MAX := 12.0
const SELF_RING_OUT_MAX := 0.10
const OPENER_WIN_MIN := 0.40
const OPENER_WIN_MAX := 0.60
const COLUMNS: Array[String] = [
	"pen_a", "pen_b", "arena", "matches", "a_win_rate", "avg_turns_per_round", "avg_rounds",
	"reposition_rate", "spin_usage_rate", "avg_hits_per_round", "rescues_per_round", "self_ring_out_rate",
	"opener_round_win_rate", "stalls", "resolve_timeouts", "avg_resolve_seconds",
]

var _rows: Array[Dictionary]
var _bot_a: StringName
var _bot_b: StringName


func _init(rows: Array[Dictionary], bot_a: StringName, bot_b: StringName) -> void:
	_rows = rows
	_bot_a = bot_a
	_bot_b = bot_b
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _sort_key(a) < _sort_key(b))


## One line per ordered matchup; opens in any spreadsheet.
func write_csv(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_csv_line(PackedStringArray(COLUMNS))
	for row in _rows:
		var line := PackedStringArray()
		for column in COLUMNS:
			var value: Variant = row[column]
			var is_fraction: bool = value is float and not is_equal_approx(value, roundf(value))
			line.append("%.3f" % value if is_fraction else str(int(value)) if value is float else str(value))
		file.store_csv_line(line)


func write_summary(path: String) -> void:
	var text := "# Balance report\n\n"
	text += "Bot: **%s**. %d finished matches, %d stalled.\n\n" % [_bot_a, int(_sum("matches")), int(_sum("stalls"))]
	if _bot_a != _bot_b:
		text += "Bot test: **%s** (seat 1) beat **%s** (seat 2) in %s of matches. Pen numbers below are skewed by the bots.\n\n" % [_bot_a, _bot_b, _percent(_seat_a_win_rate())]
	text += _flags_section()
	text += _overall_section()
	for arena in _unique("arena"):
		text += _matrix_section(arena)
	text += _pace_section()
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func _sort_key(row: Dictionary) -> String:
	return "%s|%s|%s" % [row["arena"], row["pen_a"], row["pen_b"]]


# --- Sections -------------------------------------------------------------------------

func _flags_section() -> String:
	var flags := PackedStringArray()
	for arena in _unique("arena"):
		flags.append_array(_matchup_flags(arena))
	var pens := _unique("pen_a")
	if pens.size() > 1:
		for pen in pens:
			var rate := _overall_win_rate(pen)
			if rate > FAIR_MAX:
				flags.append("**%s is strong overall** (%s): consider less power, speed or resistance." % [pen, _percent(rate)])
			elif rate < FAIR_MIN:
				flags.append("**%s is weak overall** (%s): consider more power, speed or resistance." % [pen, _percent(rate)])
	for arena in _unique("arena"):
		flags.append_array(_pace_flags(arena))
	if flags.is_empty():
		return "## Flags\n\nNothing to worry about: every number is in its healthy range.\n\n"
	return "## Flags\n\n- %s\n\n" % "\n- ".join(flags)


func _matchup_flags(arena: String) -> PackedStringArray:
	var flags := PackedStringArray()
	for pen: String in _unique("pen_a"):
		for other: String in _unique("pen_b"):
			var rate := _win_rate(pen, other, arena)
			if pen != other and rate >= LOPSIDED:
				flags.append("%s wins %s vs %s on %s: consider toning %s down or helping %s." % [pen, _percent(rate), other, arena, pen, other])
	return flags


func _pace_flags(arena: String) -> PackedStringArray:
	var flags := PackedStringArray()
	var turns := _average("avg_turns_per_round", arena)
	if turns > TURNS_MAX:
		flags.append("%s: average round lasts %.1f turns, too slow. Raise knockback or start sudden death earlier." % [arena, turns])
	elif turns < TURNS_MIN:
		flags.append("%s: average round lasts %.1f turns, over too quickly. Lower knockback or enlarge the table." % [arena, turns])
	var self_outs := _average("self_ring_out_rate", arena)
	if self_outs > SELF_RING_OUT_MAX:
		flags.append("%s: %s of rounds end with a pen knocking itself off. Raise glide damping, recoil loss or bot caution." % [arena, _percent(self_outs)])
	var opener := _average("opener_round_win_rate", arena)
	if opener > OPENER_WIN_MAX:
		flags.append("%s: whoever shoots first wins %s of rounds. Start the pens further apart or lower knockback." % [arena, _percent(opener)])
	elif opener < OPENER_WIN_MIN:
		flags.append("%s: whoever shoots first wins only %s of rounds. The opening shot leaves them exposed: start the pens closer together or raise launch speeds." % [arena, _percent(opener)])
	var cut := _sum("resolve_timeouts", arena)
	if cut > 0.0:
		flags.append("%s: %d shots were cut off by max_resolve_time. Something keeps moving too long." % [arena, int(cut)])
	var stalls := _sum("stalls", arena)
	if stalls > 0.0:
		flags.append("%s: %d matches stalled (turn limit reached) and were not counted." % [arena, int(stalls)])
	return flags


func _overall_section() -> String:
	var pens := _unique("pen_a")
	if pens.size() < 2:
		return ""
	pens.sort_custom(func(a: String, b: String) -> bool: return _overall_win_rate(a) > _overall_win_rate(b))
	var text := "## Overall win rate per pen\n\nMirror matches excluded. Healthy: 45-55%.\n\n| Pen | Win rate |\n|---|---|\n"
	for pen in pens:
		text += "| %s | %s |\n" % [pen, _percent(_overall_win_rate(pen))]
	return text + "\n"


func _matrix_section(arena: String) -> String:
	var pens := _unique("pen_a")
	var text := "## Win rates on %s\n\nRow pen's win rate against the column pen, both seats combined.\n\n| | %s |\n|---%s|\n" % [arena, " | ".join(PackedStringArray(pens)), "|---".repeat(pens.size())]
	for pen in pens:
		text += "| **%s** |" % pen
		for other in pens:
			text += " %s |" % ("-" if pen == other else _percent(_win_rate(pen, other, arena)))
		text += "\n"
	return text + "\n"


func _pace_section() -> String:
	var text := "## Pace\n\n| Arena | Turns per round | Rounds per match | Repositions | End flicks | Hits per round | Self ring-outs | First shooter wins | Seconds per shot |\n|---|---|---|---|---|---|---|---|---|\n"
	for arena in _unique("arena"):
		text += "| %s | %.1f | %.1f | %s | %s | %.1f | %s | %s | %.1f |\n" % [
			arena, _average("avg_turns_per_round", arena), _average("avg_rounds", arena),
			_percent(_average("reposition_rate", arena)), _percent(_average("spin_usage_rate", arena)),
			_average("avg_hits_per_round", arena), _percent(_average("self_ring_out_rate", arena)),
			_percent(_average("opener_round_win_rate", arena)), _average("avg_resolve_seconds", arena),
		]
	return text


# --- Maths ----------------------------------------------------------------------------

## Win rate of `pen` against `other`, averaged over both seats. 0.5 without data.
func _win_rate(pen: String, other: String, arena: String) -> float:
	var wins := 0.0
	var matches := 0.0
	for row in _rows:
		if row["arena"] != arena:
			continue
		if row["pen_a"] == pen and row["pen_b"] == other:
			wins += row["matches"] * row["a_win_rate"]
			matches += row["matches"]
		if row["pen_b"] == pen and row["pen_a"] == other:
			wins += row["matches"] * (1.0 - row["a_win_rate"])
			matches += row["matches"]
	return wins / matches if matches > 0.0 else 0.5


func _seat_a_win_rate() -> float:
	var wins := 0.0
	for row in _rows:
		wins += row["matches"] * row["a_win_rate"]
	return wins / maxf(_sum("matches"), 1.0)


func _overall_win_rate(pen: String) -> float:
	var total := 0.0
	var count := 0
	for arena in _unique("arena"):
		for other in _unique("pen_b"):
			if other != pen:
				total += _win_rate(pen, other, arena)
				count += 1
	return total / count if count > 0 else 0.5


func _average(column: String, arena: String) -> float:
	var total := 0.0
	var weight := 0.0
	for row in _rows:
		if row["arena"] == arena:
			total += row[column] * row["matches"]
			weight += row["matches"]
	return total / weight if weight > 0.0 else 0.0


## Total of a column, for one arena or (empty) all of them.
func _sum(column: String, arena: String = "") -> float:
	var total := 0.0
	for row in _rows:
		if arena == "" or row["arena"] == arena:
			total += row[column]
	return total


func _unique(column: String) -> Array[String]:
	var out: Array[String] = []
	for row in _rows:
		if not out.has(row[column]):
			out.append(row[column])
	return out


func _percent(value: float) -> String:
	return "%.0f%%" % (value * 100.0)
