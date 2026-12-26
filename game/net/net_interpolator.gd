class_name NetInterpolator
extends RefCounted
## Client side: replays the host's snapshots smoothly, a fixed moment in the past.
## Keeps a running guess of the host's clock, so events (hits, turns) can be played at the
## same moment as the movement they belong to.

## Gaps longer than this many update intervals mean "nothing moved", not "slow motion".
const MAX_BLEND_INTERVALS := 4.0
## How fast the clock guess may drift back towards later arrivals (ms per message).
const CLOCK_RELAX := 0.25

var delay_ms: float = 100.0
var interval_ms: float = 33.0

var _buffer: Array[NetSnapshot] = []
var _latest_sequence: int = -1
var _clock_offset: float = 0.0
var _has_clock: bool = false


## Feed the host timestamp of every message. The least-delayed message wins.
func observe_time(host_ms: int, local_ms: int) -> void:
	var sample := float(host_ms - local_ms)
	if not _has_clock:
		_clock_offset = sample
		_has_clock = true
	else:
		_clock_offset = maxf(sample, _clock_offset - CLOCK_RELAX)


## The moment on the host's timeline that should be on screen now.
func render_time(local_ms: int) -> float:
	return local_ms + _clock_offset - delay_ms


## Adds a snapshot. Returns false when it is older than one we already have.
func push(snapshot: NetSnapshot) -> bool:
	if snapshot.sequence <= _latest_sequence:
		return false
	_latest_sequence = snapshot.sequence
	_buffer.append(snapshot)
	return true


## What to show now, or null when nothing changed since the last call.
func sample(local_ms: int) -> NetSnapshot:
	var now := render_time(local_ms)
	while _buffer.size() >= 2 and _buffer[1].time_ms <= now:
		_buffer.pop_front()
	if _buffer.is_empty():
		return null
	var from := _buffer[0]
	if from.time_ms > now:
		return null
	if _buffer.size() == 1:
		# Newest update reached: show it once, then remember it as the next starting point.
		if from.has_meta(&"shown"):
			return null
		from.set_meta(&"shown", true)
		return from
	var to := _buffer[1]
	if to.is_cut:
		return from
	var start := maxf(from.time_ms, to.time_ms - interval_ms * MAX_BLEND_INTERVALS)
	return NetSnapshot.blend(from, to, clampf((now - start) / maxf(to.time_ms - start, 1.0), 0.0, 1.0))


## Forget all movement (after a resync).
func clear() -> void:
	_buffer.clear()
