class_name PenAnimator
extends RefCounted
## Procedural idle animations and victory poses for a pen model. Returns poses only: the
## caller applies them to the model, so the physics body and the aim line never move.
## New style: add it to the enum in CosmeticDef, then add one branch here.

## What idle_amount = 1 means for each idle style.
const BOB_HEIGHT := 0.3
const WOBBLE_ANGLE := deg_to_rad(50.0)
const BREATHE_SCALE := 0.18
## Share of a cycle SPIN_SHIMMER spends rolling, at amount 0 and 1.
const SHIMMER_SHARE := Vector2(0.9, 0.25)
const HOP_HEIGHT := 0.7
const HOP_TILT := deg_to_rad(12.0)
const WHIRL_HEIGHT := 0.35
const WIGGLE_ANGLE := deg_to_rad(28.0)
const WIGGLE_HEIGHT := 0.12


## Pose of an idle animation, relative to the resting model. phase counts cycles.
static func idle_pose(cosmetic: CosmeticDef, phase: float) -> Transform3D:
	var amount := cosmetic.idle_amount
	var wave := sin(phase * TAU)
	match cosmetic.idle_style:
		CosmeticDef.IdleStyle.BOB:
			return _lifted(BOB_HEIGHT * amount * (0.5 - 0.5 * cos(phase * TAU)))
		CosmeticDef.IdleStyle.WOBBLE:
			return _rolled(WOBBLE_ANGLE * amount * wave)
		CosmeticDef.IdleStyle.SPIN_SHIMMER:
			var share := lerpf(SHIMMER_SHARE.x, SHIMMER_SHARE.y, amount)
			return _rolled(TAU * smoothstep(0.0, share, fposmod(phase, 1.0)))
		CosmeticDef.IdleStyle.BREATHE:
			return Transform3D(Basis.from_scale(Vector3.ONE * (1.0 + BREATHE_SCALE * amount * wave)), Vector3.ZERO)
	return Transform3D.IDENTITY


## Pose of a victory move, relative to the resting model. phase counts moves.
static func victory_pose(cosmetic: CosmeticDef, phase: float) -> Transform3D:
	var wave := sin(phase * TAU)
	match cosmetic.victory_style:
		CosmeticDef.VictoryStyle.HOP:
			var pose := _lifted(HOP_HEIGHT * absf(sin(phase * PI)))
			pose.basis = Basis(Vector3.RIGHT, HOP_TILT * wave)
			return pose
		CosmeticDef.VictoryStyle.SPIN:
			return Transform3D(Basis(Vector3.UP, phase * TAU), Vector3.UP * WHIRL_HEIGHT)
		CosmeticDef.VictoryStyle.WIGGLE:
			return Transform3D(Basis(Vector3.UP, WIGGLE_ANGLE * wave), Vector3.UP * WIGGLE_HEIGHT * absf(wave))
	return Transform3D.IDENTITY


static func _lifted(height: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3.UP * height)


static func _rolled(angle: float) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, angle), Vector3.ZERO)
