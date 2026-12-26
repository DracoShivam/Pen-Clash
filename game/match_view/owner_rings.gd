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
var _shapes := FlatShapeMesh.new()
var _time: float = 0.0


func _ready() -> void:
	add_child(_shapes)


func setup(match_controller: MatchController) -> void:
	_match = match_controller
	set_process(not Config.is_headless())


func _process(delta: float) -> void:
	if _match == null:
		return
	_time += delta
	_shapes.begin()
	for pen in _match.pens:
		# A lifted or falling pen has no ring: it is not standing on the table.
		var is_shown := pen.visual != null and pen.visual.visible
		if pen.def and is_shown and not pen.is_out:
			_draw_ring(pen)
	_shapes.finish()


func _draw_ring(pen: PenBody) -> void:
	var center := pen.global_position
	center.y = lift
	var inner := pen.def.length * 0.5 + ring_gap
	var outer := inner + ring_width
	var above := center + Vector3.UP * lift
	if _match.phase == MatchController.Phase.AIMING and pen.player_index == _match.current_player:
		var active := outer + active_width + active_pulse * (0.5 + 0.5 * sin(_time * active_pulse_speed))
		_shapes.arc(center, inner - ink_width, active + ink_width, 0.0, TAU, segments, Style.INK)
		_shapes.arc(above, outer + ink_width, active, 0.0, TAU, segments, Style.YELLOW)
	else:
		_shapes.arc(center, inner - ink_width, outer + ink_width, 0.0, TAU, segments, Style.INK)
	_shapes.arc(above, inner, outer, 0.0, TAU, segments, Style.player_color(pen.player_index))
