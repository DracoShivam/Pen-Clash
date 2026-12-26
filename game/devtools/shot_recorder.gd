class_name ShotRecorder
extends Node
## Measures one sandbox shot: how fast, how far, how much it turned, how hard, and who fell off.

## Everything has stopped (or the shot took too long). text is ready to display.
signal finished(text: String)

var _shooter: PenBody
var _victim: PenBody
var _shooter_start: Vector3
var _victim_start: Vector3
var _launch_speed: float = 0.0
var _flick_point: float = 0.0
## Total turning of the shooter in radians, whichever way it goes.
var _turned: float = 0.0
var _peak_strength: float = 0.0
var _hits: int = 0
var _tip_hit: bool = false
var _elapsed: float = 0.0
var _still_time: float = 0.0


func _ready() -> void:
	set_physics_process(false)
	Events.impact.connect(_on_impact)


## Call right after launching. flick_point is what the shot was launched with (-1..1).
func begin(shooter: PenBody, victim: PenBody, flick_point: float) -> void:
	_shooter = shooter
	_victim = victim
	_shooter_start = shooter.global_position
	_victim_start = victim.global_position
	_launch_speed = shooter.linear_velocity.length()
	_flick_point = flick_point
	_turned = 0.0
	_peak_strength = 0.0
	_hits = 0
	_tip_hit = false
	_elapsed = 0.0
	_still_time = 0.0
	set_physics_process(true)


## Forget the current shot (pens were teleported or replaced).
func cancel() -> void:
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_turned += absf(_shooter.angular_velocity.y) * delta
	_still_time = _still_time + delta if _shooter.is_settled() and _victim.is_settled() else 0.0
	if _still_time >= Config.rules.settle_hold_time or _elapsed >= Config.rules.max_resolve_time:
		set_physics_process(false)
		finished.emit(_describe())


func _on_impact(info: ImpactInfo) -> void:
	if not is_physics_processing() or info.kind != &"pen":
		return
	_hits += 1
	_peak_strength = maxf(_peak_strength, info.strength)
	_tip_hit = _tip_hit or info.is_tip_hit


func _describe() -> String:
	var hit := "MISS"
	if _hits > 0:
		hit = "HIT %d%%%s" % [roundi(_peak_strength * 100.0), " TIP" if _tip_hit else ""]
	return "SPEED %.1f   TRAVEL %.1f   TIME %.1fs\nFLICK POINT %+.2f   ROTATIONS %.1f\n%s   KNOCKBACK %.1f   RING-OUT %s" % [
		_launch_speed, _flat_distance(_shooter, _shooter_start), _elapsed,
		_flick_point, _turned / TAU,
		hit, _flat_distance(_victim, _victim_start), _ring_out_text()]


func _ring_out_text() -> String:
	var out: PackedStringArray = []
	for pen: PenBody in [_shooter, _victim]:
		if pen.is_out:
			out.append("P%d" % (pen.player_index + 1))
	return "NO" if out.is_empty() else " + ".join(out)


static func _flat_distance(pen: PenBody, start: Vector3) -> float:
	return Vector2(pen.global_position.x - start.x, pen.global_position.z - start.z).length()
