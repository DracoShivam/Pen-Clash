class_name TimeDilator
extends RefCounted
## The only place feel code touches Engine.time_scale: short freezes (hit-stop) and
## slow motion, measured in REAL seconds. Always puts back the speed it found, so a
## designer's own time-scale slider survives.

## Nothing may bend time longer than this, whatever the data says (seconds).
const WATCHDOG_SECONDS := 3.0

var _freeze_scale: float = 1.0
var _freeze_left: float = 0.0
var _slow_scale: float = 1.0
var _slow_left: float = 0.0
var _active_for: float = 0.0
var _base_scale: float = 1.0


func is_active() -> bool:
	return _freeze_left > 0.0 or _slow_left > 0.0


## Near-stop for a moment. A second hit during a freeze extends it.
func freeze(time_scale: float, seconds: float) -> void:
	_begin()
	_freeze_scale = time_scale
	_freeze_left = maxf(_freeze_left, seconds)
	_apply()


## Slow motion. Freezes can happen inside it.
func slow(time_scale: float, seconds: float) -> void:
	_begin()
	_slow_scale = time_scale
	_slow_left = maxf(_slow_left, seconds)
	_apply()


## Advance by real (unscaled) seconds.
func tick(real_delta: float) -> void:
	if not is_active():
		return
	_active_for += real_delta
	_freeze_left = maxf(0.0, _freeze_left - real_delta)
	_slow_left = maxf(0.0, _slow_left - real_delta)
	if _active_for >= WATCHDOG_SECONDS or not is_active():
		cancel()
	else:
		_apply()


## Back to normal speed right now.
func cancel() -> void:
	if _active_for < 0.0:
		return
	_freeze_left = 0.0
	_slow_left = 0.0
	_active_for = -1.0
	Engine.time_scale = _base_scale


func _init() -> void:
	_active_for = -1.0


func _begin() -> void:
	if _active_for < 0.0:
		_base_scale = Engine.time_scale
		_active_for = 0.0


func _apply() -> void:
	Engine.time_scale = _base_scale * (_freeze_scale if _freeze_left > 0.0 else _slow_scale)
