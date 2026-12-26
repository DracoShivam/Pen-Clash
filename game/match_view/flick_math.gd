class_name FlickMath
extends RefCounted
## Pure geometry for showing a flick before it happens: how wide the pen sweeps, how far
## it goes and how much it has turned along the way. Hints only; the physics decides.

## Never evaluate the very end of the slide, where the time to get there is infinite.
const MAX_SLIDE_FRACTION := 0.98


## World direction of a yaw (radians).
static func direction(yaw: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


## Yaw that points from one spot to another, flat on the table.
static func yaw_towards(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


## Half the width the pen covers when it slides along flick_yaw while facing pen_yaw.
## Broadside = half its length, end-first = its radius.
static func half_width(def: PenDef, pen_yaw: float, flick_yaw: float) -> float:
	return def.length * 0.5 * absf(sin(pen_yaw - flick_yaw)) + def.radius


## How far the pen reaches ahead of its centre along the flick.
static func half_depth(def: PenDef, pen_yaw: float, flick_yaw: float) -> float:
	return def.length * 0.5 * absf(cos(pen_yaw - flick_yaw)) + def.radius


## Slide distance with nothing in the way. 0 when the bow is not pulled.
static func travel(pen: PenBody, power01: float, spin: float) -> float:
	return pen.predicted_travel_distance(power01, spin) if power01 > 0.0 else 0.0


## Radians the pen has turned (positive = counter-clockwise) after sliding `distance`.
static func turned_after(def: PenDef, distance: float, power01: float, spin: float, glide_mult: float) -> float:
	if is_zero_approx(spin) or power01 <= 0.0:
		return 0.0
	var linear_damp := maxf(def.linear_damp * glide_mult, 0.01)
	var angular_damp := maxf(def.angular_damp * glide_mult, 0.01)
	var fraction := clampf(distance * linear_damp / def.launch_speed(power01, spin), 0.0, MAX_SLIDE_FRACTION)
	var time := -log(1.0 - fraction) / linear_damp
	return def.launch_spin(power01, spin) / angular_damp * (1.0 - exp(-angular_damp * time))
