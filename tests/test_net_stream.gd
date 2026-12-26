extends TestCase
## Position stream: packing, ordering, smoothing, and flood protection.


func _snapshot(sequence: int, time_ms: int, x: float, is_cut: bool = false) -> NetSnapshot:
	var s := NetSnapshot.new()
	s.sequence = sequence
	s.time_ms = time_ms
	s.is_cut = is_cut
	s.pens.append([Vector3(x, 0.1, -3.0), Quaternion(Vector3.UP, 0.5), Vector3(20, 0, -5), Vector3.ZERO, false])
	s.props.append([Vector3(0, 0, x), Quaternion.IDENTITY])
	return s


func _timeline() -> NetInterpolator:
	var t := NetInterpolator.new()
	t.delay_ms = 100.0
	t.interval_ms = 50.0
	t.observe_time(1000, 0)
	return t


func test_snapshot_round_trip() -> void:
	var bytes := _snapshot(9, 1234, 1.5, true).encode()
	check_eq(bytes.size(), NetSnapshot.HEADER_BYTES + NetSnapshot.PEN_BYTES + NetSnapshot.PROP_BYTES)
	var copy := NetSnapshot.decode(bytes)
	check_eq(copy.sequence, 9)
	check_eq(copy.time_ms, 1234)
	check(copy.is_cut)
	check((copy.pens[0][0] as Vector3).distance_to(Vector3(1.5, 0.1, -3.0)) < 0.005, "position")
	check((copy.pens[0][1] as Quaternion).angle_to(Quaternion(Vector3.UP, 0.5)) < 0.002, "rotation")
	check((copy.pens[0][2] as Vector3).distance_to(Vector3(20, 0, -5)) < 0.01, "velocity")


func test_broken_snapshot_is_refused() -> void:
	var bytes := _snapshot(1, 0, 0.0).encode()
	check_eq(NetSnapshot.decode(bytes.slice(0, 20)), null)
	check_eq(NetSnapshot.decode(PackedByteArray()), null)


func test_stale_snapshots_are_dropped() -> void:
	var t := _timeline()
	check(t.push(_snapshot(5, 1000, 0.0)))
	check(not t.push(_snapshot(4, 950, 0.0)), "older")
	check(not t.push(_snapshot(5, 1000, 0.0)), "duplicate")


func test_positions_are_blended() -> void:
	var t := _timeline()
	t.push(_snapshot(1, 1000, 0.0))
	t.push(_snapshot(2, 1050, 1.0))
	check_eq(t.sample(50), null, "still in the future")
	check_near((t.sample(125).pens[0][0] as Vector3).x, 0.5, 0.01)
	check_near((t.sample(200).pens[0][0] as Vector3).x, 1.0, 0.01)
	check_eq(t.sample(210), null, "nothing new")


func test_long_pause_is_not_slow_motion() -> void:
	var t := _timeline()
	t.push(_snapshot(1, 1000, 0.0))
	t.push(_snapshot(2, 9000, 1.0))
	check_near((t.sample(5000).pens[0][0] as Vector3).x, 0.0, 0.01)


func test_teleport_does_not_slide() -> void:
	var t := _timeline()
	t.push(_snapshot(1, 1000, 0.0))
	t.push(_snapshot(2, 1050, 4.0, true))
	check_near((t.sample(140).pens[0][0] as Vector3).x, 0.0, 0.01)
	var shown := t.sample(160)
	check_near((shown.pens[0][0] as Vector3).x, 4.0, 0.01)
	check(shown.is_cut)


func test_relayed_events_exist() -> void:
	for event_name in MatchNetSync.RELAYED_EVENTS:
		check(Events.has_signal(event_name), "Events.%s is gone" % event_name)


func test_rate_limiter() -> void:
	var limiter := NetRateLimiter.new(10.0, 5.0, 0)
	var passed := 0
	for i in 50:
		passed += 1 if limiter.allow(0) else 0
	check_eq(passed, 5, "burst")
	check(limiter.allow(100), "refills")
	check(not limiter.allow(100), "one token per 100 ms")
