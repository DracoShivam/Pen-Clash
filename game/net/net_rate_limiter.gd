class_name NetRateLimiter
extends RefCounted
## Token bucket: allows short bursts but caps the long-run message rate of one client.

var _per_second: float
var _burst: float
var _tokens: float
var _last_ms: int


func _init(per_second: float, burst: float, now_ms: int) -> void:
	_per_second = per_second
	_burst = burst
	_tokens = burst
	_last_ms = now_ms


## true = let this message through.
func allow(now_ms: int) -> bool:
	_tokens = minf(_burst, _tokens + _per_second * (now_ms - _last_ms) / 1000.0)
	_last_ms = now_ms
	if _tokens < 1.0:
		return false
	_tokens -= 1.0
	return true
