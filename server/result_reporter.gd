class_name ResultReporter
extends HTTPRequest
## Tells the backend who won: a signed POST, retried with growing pauses. The signed result
## is on disk from before the first attempt until the backend accepts it, so neither a dead
## backend nor a killed server loses it. Each file is a ready-to-send request:
## {url, body, signature}. Set --result-dir=<path> to a volume that outlives the server.

@export_range(1, 20, 1) var max_attempts: int = 10
## Seconds before the second attempt; doubles every time.
@export_range(0.1, 10.0, 0.1) var first_retry_delay: float = 0.5
## Pauses never grow beyond this many seconds.
@export_range(1.0, 120.0, 1.0) var max_retry_delay: float = 30.0
## Random part of every pause, so many servers do not all knock at the same moment.
@export_range(0.0, 1.0, 0.05) var jitter: float = 0.25
## Seconds to wait for an answer per attempt.
@export_range(1.0, 30.0, 0.5) var request_timeout: float = 5.0

const DEFAULT_RESULT_DIR := "user://undelivered_results"
const HTTP_SERVER_ERROR := 500
## 4xx answers that mean "later", not "never".
const TEMPORARY_ERRORS: Array[int] = [408, 425, 429]


## Returns true once the backend accepted the result.
func report(backend_url: String, match_id: String, secret: String, result: Dictionary) -> bool:
	timeout = request_timeout
	var url := "%s/internal/matches/%s/result" % [backend_url.trim_suffix("/"), match_id.uri_encode()]
	var raw_body := JSON.stringify(result)
	var signature := NetTicket.sign_text(secret, raw_body)
	var headers := PackedStringArray(["Content-Type: application/json", "X-Signature: " + signature])
	var file_path := _store(match_id, {"url": url, "body": raw_body, "signature": signature})
	for attempt in range(1, max_attempts + 1):
		var status := 0
		if request(url, headers, HTTPClient.METHOD_POST, raw_body) == OK:
			var answer: Array = await request_completed
			status = answer[1]
		NetLog.event("result_report", {"attempt": attempt, "status": status})
		if status >= 200 and status < 300:
			if file_path != "":
				DirAccess.remove_absolute(file_path)
			return true
		if not is_temporary(status) or attempt == max_attempts:
			break
		await get_tree().create_timer(retry_delay(attempt) * randf_range(1.0 - jitter, 1.0 + jitter)).timeout
	NetLog.event("result_report_failed", {"stored": file_path != ""})
	return false


## Is trying again worth it after this answer? 0 = no answer at all.
static func is_temporary(status: int) -> bool:
	return status < 400 or status >= HTTP_SERVER_ERROR or TEMPORARY_ERRORS.has(status)


## Seconds to pause after a failed attempt (1 = the first), before jitter.
func retry_delay(attempt: int) -> float:
	return minf(first_retry_delay * pow(2.0, attempt - 1), max_retry_delay)


## Returns the absolute path of the written file, or "" when the disk refused.
func _store(match_id: String, request_data: Dictionary) -> String:
	var folder := ProjectSettings.globalize_path(Config.get_arg("result-dir", DEFAULT_RESULT_DIR))
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(match_id.uri_encode() + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		NetLog.event("result_store_failed", {"error": error_string(FileAccess.get_open_error())})
		return ""
	file.store_string(JSON.stringify(request_data))
	return path
