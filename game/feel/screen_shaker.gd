class_name ScreenShaker
extends RefCounted
## Turns hits into camera shake, roll and field-of-view punches. Pure maths, no nodes:
## the camera reads offset / roll / fov every frame. All numbers come from FeelConfig.

## Below this the motion is invisible, so it snaps to exactly zero.
const REST_EPSILON := 0.002
## How much a hit adds on top of shake that is already running.
const STACKING := 0.35

## World-space camera offset.
var offset: Vector3 = Vector3.ZERO
## Radians.
var roll: float = 0.0
## Degrees added to the camera field of view.
var fov: float = 0.0

var _amount: float = 0.0
var _direction: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _noise := FastNoiseLite.new()


func _init() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0


## amount 0..1; direction = where the hit was going (may be zero).
func kick(amount: float, direction: Vector3 = Vector3.ZERO) -> void:
	_amount = clampf(maxf(_amount, amount) + minf(_amount, amount) * STACKING, 0.0, 1.0)
	_direction = direction


func kick_fov(degrees: float) -> void:
	if absf(degrees) > absf(fov):
		fov = degrees


## Advance by real seconds. player_scale is the player's own shake setting (0..1).
func tick(real_delta: float, feel: FeelConfig, player_scale: float) -> void:
	_time += real_delta
	_amount *= exp(-feel.shake_decay * real_delta)
	fov *= exp(-feel.fov_kick_recover * real_delta)
	if absf(fov) < REST_EPSILON:
		fov = 0.0
	if _amount < REST_EPSILON or not feel.shake_enabled:
		_amount = 0.0
		offset = Vector3.ZERO
		roll = 0.0
		return
	var size := _amount * feel.shake_intensity * player_scale
	var at := _time * feel.shake_frequency
	var jitter := Vector3(_sample(at, 0.0), _sample(at, 40.0), _sample(at, 80.0) * 0.5)
	offset = (jitter + _direction * feel.shake_direction_bias) * size * feel.shake_max_offset
	roll = _sample(at, 120.0) * size * deg_to_rad(feel.shake_max_roll_deg)


func reset() -> void:
	_amount = 0.0
	offset = Vector3.ZERO
	roll = 0.0
	fov = 0.0


## Simplex rarely reaches +-1, so boost it to use the full range.
func _sample(at: float, lane: float) -> float:
	return clampf(_noise.get_noise_2d(at, lane) * 1.6, -1.0, 1.0)
