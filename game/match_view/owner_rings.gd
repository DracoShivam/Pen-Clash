class_name OwnerRings
extends Node3D
## Flat ring under every pen in its player's colour, so you always know whose pen is
## whose no matter the skin. The pen whose turn it is gets a pulsing YELLOW outer ring.

@export_range(0.02, 0.5, 0.01) var ring_width: float = 0.11
## Gap between the pen's ends and the ring.
@export_range(0.0, 1.0, 0.01) var ring_gap: float = 0.04
@export_range(0.02, 0.5, 0.01) var active_width: float = 0.08
@export_range(0.0, 0.5, 0.01) var active_pulse: float = 0.06
@export_range(0.0, 20.0, 0.5) var active_pulse_speed: float = 7.0
@export_range(0.0, 0.2, 0.005) var ink_width: float = 0.04
@export_range(12, 96, 1) var segments: int = 48
## Height above the table (below the aim preview).
@export_range(0.001, 0.05, 0.001) var lift: float = 0.006

var _match: MatchController
## One ring and one active ring per pen. Built once, then only moved, shown and scaled.
var _rings: Array[FlatShapeMesh] = []
var _active_rings: Array[FlatShapeMesh] = []
var _time: float = 0.0


func setup(match_controller: MatchController) -> void:
	_match = match_controller
	set_process(not Config.is_headless())
	if Config.is_headless():
		return
	for pen in _match.pens:
		var inner := pen.def.length * 0.5 + ring_gap
		var outer := inner + ring_width
		_active_rings.append(_build_ring(outer, outer + active_width, Style.YELLOW))
		_rings.append(_build_ring(inner, outer, Style.player_color(pen.player_index)))


func _process(delta: float) -> void:
	if _match == null:
		return
	_time += delta
	for i in _rings.size():
		var pen := _match.pens[i]
		# A lifted or falling pen has no ring: it is not standing on the table.
		var is_shown := pen.visual != null and pen.visual.visible and not pen.is_out
		var is_active := _match.phase == MatchController.Phase.AIMING and pen.player_index == _match.current_player
		_rings[i].visible = is_shown
		_active_rings[i].visible = is_shown and is_active
		if not is_shown:
			continue
		var spot := Vector3(pen.global_position.x, 0.0, pen.global_position.z)
		# Half steps keep the two rings from flickering into each other.
		_rings[i].position = spot + Vector3.UP * lift * 1.5
		_active_rings[i].position = spot
		if is_active:
			var radius := pen.def.length * 0.5 + ring_gap + ring_width + active_width
			var grow := 1.0 + active_pulse * (0.5 + 0.5 * sin(_time * active_pulse_speed)) / radius
			_active_rings[i].scale = Vector3(grow, 1.0, grow)


## An inked ring lying flat around the origin.
func _build_ring(inner: float, outer: float, color: Color) -> FlatShapeMesh:
	var ring := FlatShapeMesh.new()
	ring.visible = false
	add_child(ring)
	ring.begin()
	ring.arc(Vector3.UP * lift, inner - ink_width, outer + ink_width, 0.0, TAU, segments, Style.INK)
	ring.arc(Vector3.UP * lift * 2.0, inner, outer, 0.0, TAU, segments, color)
	ring.finish()
	return ring
