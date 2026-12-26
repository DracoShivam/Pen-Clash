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


## How strongly a flick twists the pen, -1..1 (positive = counter-clockwise from above).
## Biggest when an end is flicked square to the pen; zero for a push along its length.
static func lever(flick_point: float, pen_yaw: float, flick_yaw: float) -> float:
	return clampf(flick_point, -1.0, 1.0) * sin(flick_yaw - pen_yaw)


## Slide distance with nothing in the way. 0 when the bow is not pulled.
static func travel(pen: PenBody, power01: float, signed_lever: float) -> float:
	return pen.slide_distance(pen.def.launch_speed(power01, signed_lever)) if power01 > 0.0 else 0.0


## Radians the pen has turned (positive = counter-clockwise) after sliding `distance`.
static func turned_after(def: PenDef, distance: float, power01: float, signed_lever: float, glide_mult: float) -> float:
	if is_zero_approx(signed_lever) or power01 <= 0.0:
		return 0.0
	var linear_damp := maxf(def.linear_damp * glide_mult, 0.01)
	var angular_damp := maxf(def.angular_damp * glide_mult, 0.01)
	var fraction := clampf(distance * linear_damp / def.launch_speed(power01, signed_lever), 0.0, MAX_SLIDE_FRACTION)
	var time := -log(1.0 - fraction) / linear_damp
	return def.launch_spin(power01, signed_lever) / angular_damp * (1.0 - exp(-angular_damp * time))
