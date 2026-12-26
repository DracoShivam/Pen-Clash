class_name PhysicsTuning
extends Resource
## Arcade physics knobs shared by every pen. Gameplay-affecting: in online play the
## host's copy wins. Presentation-only knobs live in FeelConfig instead.

@export_group("World")
## Gravity in units/s^2. High on purpose: snappy falls.
@export_range(5.0, 80.0, 0.5) var gravity: float = 32.0

@export_group("Knockback")
## Extra shove added on top of the physics engine's own bounce. This is the "oomph".
@export_range(0.0, 5.0, 0.05) var knockback_bonus: float = 1.4
## Closing speed (units/s) that counts as a full-strength (1.0) impact.
@export_range(2.0, 40.0, 0.5) var impact_speed_for_max: float = 16.0
## Impacts slower than this are ignored (no bonus, no feel event).
@export_range(0.0, 5.0, 0.05) var min_impact_speed: float = 0.8
## 0 = victim flies along the attacker's travel direction, 1 = along the contact normal.
@export_range(0.0, 1.0, 0.05) var normal_vs_travel_blend: float = 0.35
## Spear hits only: how closely (dot product) a pen must travel along its own length to earn its tip_bonus.
@export_range(0.0, 1.0, 0.01) var tip_hit_alignment: float = 0.8
## Small hop given to the victim on big hits, purely for drama.
@export_range(0.0, 6.0, 0.1) var upward_pop: float = 1.2
## Cap on the speed any pen can reach after knockback.
@export_range(5.0, 80.0, 0.5) var max_pen_speed: float = 34.0

@export_group("Anti-stick")
## After a pen-pen hit both pens separate at least this fast.
@export_range(0.0, 8.0, 0.1) var min_separation_speed: float = 2.2
## Pens resting closer than this (surface to surface) get nudged apart.
@export_range(0.0, 1.0, 0.01) var unstick_gap: float = 0.18
## Speed of that nudge.
@export_range(0.0, 6.0, 0.1) var unstick_push_speed: float = 1.6

@export_group("Ring Out")
## true = a pen is out the moment its centre crosses the table edge (clear arcade rule).
## false = it must actually fall below the arena's fall height.
@export var ring_out_on_center_exit: bool = true
## Outward shove given to a pen that crossed the edge so it always tumbles off.
@export_range(0.0, 10.0, 0.1) var ring_out_push: float = 3.0

@export_group("Knockback Details")
## Diminishing returns on huge hits: the launch speed an average victim approaches but never passes.
## Lower = longer matches, higher = one-hit knockouts. 0 = no limit. Power, weight and sudden death raise or lower it per hit.
@export_range(0.0, 40.0, 0.5) var knockback_soft_cap: float = 13.0
## Spear hits only: how close to its leading end the pen must connect (0 = anywhere in the front half, 1 = only the very point).
@export_range(0.0, 1.0, 0.05) var tip_zone: float = 0.6
## Spin (radians/s) given to a victim per unit of closing speed on a fully off-centre hit.
@export_range(0.0, 4.0, 0.05) var spin_per_speed: float = 1.2
## Fraction of its spin the attacker keeps after a hit (low = the flick is spent on the victim, high = keeps whirling).
@export_range(0.0, 1.0, 0.05) var attacker_spin_keep: float = 0.4
## How strongly the hit twirls the attacker back (fraction of the victim-style spin). Sends BOTH pens whirling.
@export_range(0.0, 2.0, 0.05) var attacker_spin_reaction: float = 0.5
## Fastest any pen may spin (radians/s).
@export_range(2.0, 60.0, 1.0) var max_spin: float = 42.0
## Impact strength above which the victim gets the upward hop.
@export_range(0.0, 1.0, 0.05) var pop_threshold: float = 0.5
## Seconds before the same two objects can trigger another impact.
@export_range(0.02, 0.5, 0.01) var hit_cooldown: float = 0.12
## Extra shove a pushable prop gets when a pen hits it (fraction of the hit's momentum).
@export_range(0.0, 3.0, 0.05) var prop_shove_bonus: float = 0.6

@export_group("Glide")
## Constant drag (units/s^2) on top of each pen's linear_damp. Makes pens stop crisply instead of creeping.
@export_range(0.0, 10.0, 0.1) var stop_brake: float = 0.8
## Same idea for spinning (radians/s^2).
@export_range(0.0, 20.0, 0.1) var spin_brake: float = 2.0
## Table grip on loose props (0 = ice). Pens ignore this and use their own glide numbers.
@export_range(0.0, 1.0, 0.01) var prop_friction: float = 0.1
## How quickly pushed props slide to a stop (higher = sooner).
@export_range(0.1, 8.0, 0.1) var prop_damp: float = 2.0

@export_group("Ring Out Details")
## Tumbling speed (radians/s) given to a pen going over the edge.
@export_range(0.0, 20.0, 0.5) var ring_out_tumble: float = 6.0
## A pen that is out but still caught on the edge drops through after this many seconds.
@export_range(0.1, 3.0, 0.05) var ring_out_ghost_delay: float = 0.6

@export_group("Online Smoothing")
## How tightly an online client's pens follow the host (higher = tighter but jerkier).
@export_range(1.0, 60.0, 1.0) var puppet_smoothing: float = 22.0
## Jumps longer than this teleport instead of sliding (e.g. repositioning).
@export_range(0.5, 10.0, 0.5) var puppet_snap_distance: float = 2.0
