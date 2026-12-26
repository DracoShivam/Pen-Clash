class_name NetConditioner
extends RefCounted
## Fakes a bad connection so designers can feel one: --net-lag-ms=120 --net-loss=5
## Lag is the added round trip (half on sending, half on receiving). Loss is a percentage:
## lost position updates vanish, lost reliable messages arrive one round trip late.

var lag_ms: int = 0
var loss_percent: float = 0.0

## Two first-in-first-out lines of [due_ms, Callable]; reliable messages keep their order.
var _reliable: Array[Array] = []
var _unreliable: Array[Array] = []


func is_active() -> bool:
	return lag_ms > 0 or loss_percent > 0.0


## Delivers `action` later (or never).
func push(action: Callable, reliable: bool) -> void:
	var due := Time.get_ticks_msec() + lag_ms / 2
	var is_lost := randf() * 100.0 < loss_percent
	if not reliable:
		if not is_lost:
			_unreliable.append([due, action])
		return
	if is_lost:
		due += lag_ms
	if not _reliable.is_empty():
		due = maxi(due, _reliable[-1][0])
	_reliable.append([due, action])


## Call every frame.
func poll() -> void:
	for line: Array[Array] in [_reliable, _unreliable]:
		while not line.is_empty() and Time.get_ticks_msec() >= int(line[0][0]):
			var action: Callable = line.pop_front()[1]
			action.call()


func clear() -> void:
	_reliable.clear()
	_unreliable.clear()
