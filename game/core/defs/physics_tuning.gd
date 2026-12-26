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
## How aligned (dot product) the attacker's nose must be with its travel to count as a tip hit.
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
