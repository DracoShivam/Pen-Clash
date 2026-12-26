class_name NetLog
extends RefCounted
## One line per network event, key=value, easy to grep or ship to a log service:
##   ts=2026-12-26T11:30:02 match=local event=player_joined peer=1234 seat=0
## Never pass tokens, tickets or secrets in here.

static var match_id: String = "local"
## Dedicated servers and --net-log runs print; a normal phone build stays quiet.
static var enabled: bool = false


static func event(name: String, fields: Dictionary = {}) -> void:
	if not enabled:
		return
	var line := "ts=%s match=%s event=%s" % [Time.get_datetime_string_from_system(true), match_id, name]
	for key: String in fields:
		var value := str(fields[key]).replace("\n", " ").replace("\"", "'")
		line += " %s=%s" % [key, "\"%s\"" % value if value.contains(" ") or value == "" else value]
	print(line)
