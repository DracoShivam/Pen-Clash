extends Node
## Headless dedicated server (server/run_server.sh, or the game started with --server).
## Waits for two players, runs the lobby and the match, then either waits for the next
## pair or, when a backend started it for one match, reports the result and exits.
##   --port=<n>             port to listen on (default 7777)
##   --bind=<address>       network interface (default all)
##   --match-id=<id>        one-match mode; players need a ticket signed with the
##                          PENFIGHT_SERVER_SECRET environment variable
##   --backend-url=<url>    where to POST the result
##   --once                 exit after one match, without a backend
##   --stop-file=<path>     say goodbye to players and exit when this file appears
##                          (server/serve.sh turns SIGTERM into this)

const SECRET_ENV := "PENFIGHT_SERVER_SECRET"
const EXIT_OK := 0
const EXIT_BAD_SETUP := 2
const EXIT_NOBODY_CAME := 3

## Seconds a finished match stays up so both players receive the result.
@export_range(0.0, 30.0, 0.5) var linger_after_match: float = 3.0
## One-match mode: give up when no match has started after this many seconds.
@export_range(10.0, 600.0, 5.0) var start_timeout: float = 120.0

## Seconds between looks at the stop file.
@export_range(0.1, 5.0, 0.1) var stop_check_interval: float = 0.5

var _is_single_match: bool = false
var _match: MatchController


func _ready() -> void:
	NetLog.enabled = true
	_is_single_match = Config.has_arg("match-id") or Config.has_arg("once")
	if Config.has_arg("match-id"):
		NetLog.match_id = Config.get_arg("match-id")
		Net.ticket_secret = OS.get_environment(SECRET_ENV)
		if Net.ticket_secret == "":
			NetLog.event("setup_failed", {"reason": "%s is not set" % SECRET_ENV})
			get_tree().quit(EXIT_BAD_SETUP)
			return
	Net.match_launcher = _run_match
	Net.match_finished.connect(_on_match_finished)
	var port := Config.get_arg("port", str(Net.DEFAULT_PORT)).to_int()
	if Net.host(port, true, Config.get_arg("bind", "*")) != OK:
		get_tree().quit(EXIT_BAD_SETUP)
		return
	if Config.has_arg("stop-file"):
		_watch_stop_file(Config.get_arg("stop-file"))
	if _is_single_match:
		get_tree().create_timer(start_timeout).timeout.connect(_on_start_timeout)


func _watch_stop_file(path: String) -> void:
	while not FileAccess.file_exists(path):
		await get_tree().create_timer(stop_check_interval).timeout
	NetLog.event("shutdown_requested")
	_shut_down(EXIT_OK)


func _run_match(config: MatchConfig) -> void:
	_clear_match()
	_match = BareMatch.start(self, config)


func _clear_match() -> void:
	if is_instance_valid(_match):
		_match.queue_free()
	_match = null


func _on_start_timeout() -> void:
	if Net.stage == Net.Stage.LOBBY and _match == null:
		NetLog.event("start_timeout")
		_shut_down(EXIT_NOBODY_CAME)


func _on_match_finished(result: Dictionary) -> void:
	if Config.has_arg("match-id") and Config.has_arg("backend-url"):
		var reporter := ResultReporter.new()
		add_child(reporter)
		await reporter.report(Config.get_arg("backend-url"), NetLog.match_id, Net.ticket_secret, result)
		reporter.queue_free()
	if _is_single_match:
		await get_tree().create_timer(linger_after_match).timeout
		_shut_down(EXIT_OK)
	else:
		_clear_match()


## Says goodbye to everyone, then exits.
func _shut_down(exit_code: int) -> void:
	Net.leave()
	await get_tree().create_timer(Net.FAREWELL_MS / 1000.0).timeout
	get_tree().quit(exit_code)
