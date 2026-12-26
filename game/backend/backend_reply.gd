class_name BackendReply
extends RefCounted
## The answer to one BackendClient call. Check `ok` first; on failure `code` says why
## ("insufficient_funds", "offline", ...) and `message` is a sentence for logs or a toast.

## true when the server did what was asked.
var ok: bool = false
## HTTP status, or 0 when the server could not be reached.
var status: int = 0
## Stable error name to branch on. Empty on success.
var code: String = ""
var message: String = ""
## The JSON object the server sent. Empty on failure. Whole numbers arrive as float.
var data: Dictionary = {}


static func failure(error_code: String, text: String, http_status: int = 0) -> BackendReply:
	var reply := BackendReply.new()
	reply.status = http_status
	reply.code = error_code
	reply.message = text
	return reply


## Turns a raw HTTP answer into a reply.
static func from_http(http_status: int, body: PackedByteArray) -> BackendReply:
	var json := JSON.new()  # unlike JSON.parse_string() it stays quiet about non-JSON bodies
	var is_json := json.parse(body.get_string_from_utf8()) == OK
	var content: Dictionary = json.data if is_json and json.data is Dictionary else {}
	if http_status >= 200 and http_status < 300:
		var reply := BackendReply.new()
		reply.ok = true
		reply.status = http_status
		reply.data = content
		return reply
	var error: Variant = content.get("error")
	if error is Dictionary:
		return failure(str(error.get("code", "http_error")), str(error.get("message", "")), http_status)
	return failure("http_error", "The server answered with status %d" % http_status, http_status)
