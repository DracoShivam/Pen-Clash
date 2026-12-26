class_name ResultReporter
extends HTTPRequest
## Tells the backend who won: a signed POST, retried with growing pauses.

@export_range(1, 10, 1) var max_attempts: int = 5
## Seconds before the second attempt; doubles every time.
@export_range(0.1, 10.0, 0.1) var first_retry_delay: float = 0.5
## Seconds to wait for an answer per attempt.
@export_range(1.0, 30.0, 0.5) var request_timeout: float = 5.0

const HTTP_SERVER_ERROR := 500
const HTTP_TOO_MANY_REQUESTS := 429


## Returns true once the backend accepted the result.
func report(backend_url: String, match_id: String, secret: String, result: Dictionary) -> bool:
	timeout = request_timeout
	var url := "%s/internal/matches/%s/result" % [backend_url.trim_suffix("/"), match_id.uri_encode()]
	var raw_body := JSON.stringify(result)
	var headers := PackedStringArray([
		"Content-Type: application/json", "X-Signature: " + NetTicket.sign_text(secret, raw_body),
	])
	var delay := first_retry_delay
	for attempt in range(1, max_attempts + 1):
		var status := 0
		if request(url, headers, HTTPClient.METHOD_POST, raw_body) == OK:
			var answer: Array = await request_completed
			status = answer[1]
		NetLog.event("result_report", {"attempt": attempt, "status": status})
		if status >= 200 and status < 300:
			return true
		var is_final := status > 0 and status < HTTP_SERVER_ERROR and status != HTTP_TOO_MANY_REQUESTS
		if is_final or attempt == max_attempts:
			break
		await get_tree().create_timer(delay).timeout
		delay *= 2.0
	NetLog.event("result_report_failed")
	return false
