class_name MiniMap
extends Control
## Top-down drawing of an arena: table shape, props and both spawn points.

## Rough footprint (x, z) of each prop scene in world units, keyed by file name.
const PROP_SIZES := {
	"book": Vector2(2.2, 3.0), "eraser": Vector2(0.9, 0.5), "mug": Vector2(1.1, 1.1),
	"sharpener": Vector2(0.6, 0.6), "ruler": Vector2(0.5, 4.0), "sticky_notes": Vector2(0.9, 0.9),
	"tape_roll": Vector2(1.1, 1.1), "pencil_cup": Vector2(1.0, 1.0),
}
const ROUND_PROPS: Array[String] = ["mug", "tape_roll", "pencil_cup"]
## Main colour of each prop model, so the map matches what stands on the table.
const PROP_COLORS := {
	"book": Style.RED, "eraser": Style.RED, "mug": Style.PURPLE, "sharpener": Style.GREEN,
	"ruler": Style.PAPER, "sticky_notes": Style.PAPER, "tape_roll": Style.ORANGE, "pencil_cup": Style.ORANGE,
}
const DEFAULT_PROP_SIZE := Vector2(1.0, 1.0)
const ROUND_POINTS := 40
const EDGE := 26.0
## Width of the hazard-striped rim in pixels, and the length of one stripe.
const RIM := 18.0
const STRIPE := 20.0
## Radius of the centre emblem in world units.
const EMBLEM_RADIUS := 1.2

## Slant that makes the map sit like a sticker.
@export var tilt_deg: float = -4.0

var _arena: ArenaDef


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 330)


## Chooses the arena to draw.
func show_arena(arena: ArenaDef) -> void:
	_arena = arena
	queue_redraw()


func _draw() -> void:
	if _arena == null:
		return
	var is_round := _arena.table_shape == ArenaDef.TableShape.ROUND
	var table := Vector2(_arena.table_size.x, _arena.table_size.x) if is_round else _arena.table_size
	# Upright (player 1 at the bottom) on tall phones, on its side when the card is wide.
	var room := size - Vector2.ONE * EDGE * 2.0
	var upright := minf(room.x / table.x, room.y / table.y)
	var sideways := minf(room.y / table.x, room.x / table.y)
	var fit := maxf(upright, sideways)
	var turn := deg_to_rad(tilt_deg + (0.0 if upright >= sideways else 90.0))
	var center := size * 0.5
	draw_set_transform(center + Vector2(10, 12), turn, Vector2.ONE)
	draw_colored_polygon(_table_shape(table * fit, is_round), Style.INK)
	draw_set_transform(center, turn, Vector2.ONE)
	UiKit.draw_inked_polygon(self, _table_shape(table * fit, is_round), Style.ORANGE, 9.0)
	_draw_hazard_rim(table * fit, is_round)
	var inner := _table_shape(table * fit - Vector2.ONE * RIM * 2.0, is_round)
	UiKit.draw_inked_polygon(self, inner, _arena.table_color, 5.0)
	# Same emblem as the real table: accent ring with an inked paper star.
	draw_circle(Vector2.ZERO, fit * EMBLEM_RADIUS + 5.0, Style.INK)
	draw_circle(Vector2.ZERO, fit * EMBLEM_RADIUS, _arena.accent_color)
	draw_circle(Vector2.ZERO, fit * EMBLEM_RADIUS * 0.78, Style.INK)
	draw_circle(Vector2.ZERO, fit * EMBLEM_RADIUS * 0.78 - 4.0, _arena.table_color)
	UiKit.draw_inked_polygon(self, UiKit.burst(Vector2.ZERO, Vector2.ONE * fit * EMBLEM_RADIUS * 0.35, Vector2.ONE * fit * EMBLEM_RADIUS * 0.8, 5), Style.PAPER, 4.0)
	for i in _arena.obstacles.size():
		_draw_prop(_arena.obstacles[i], fit, turn, center)
	for i in mini(_arena.spawn_positions.size(), 2):
		draw_set_transform(center, turn, Vector2.ONE)
		var at := _arena.spawn_positions[i] * fit
		var yaw := deg_to_rad(_arena.spawn_yaws_deg[i]) if i < _arena.spawn_yaws_deg.size() else 0.0
		_draw_spawn(at, Vector2.UP.rotated(-yaw), Style.player_color(i))
	draw_set_transform(Vector2.ZERO)


## Ink dashes over the orange rim, like the danger stripes on the real table.
func _draw_hazard_rim(extent: Vector2, is_round: bool) -> void:
	var outline := _table_shape(extent - Vector2.ONE * RIM, is_round)
	outline.append(outline[0])
	var travelled := 0.0
	for i in outline.size() - 1:
		var side := outline[i + 1] - outline[i]
		var along := side.normalized()
		var step := STRIPE - fposmod(travelled, STRIPE * 2.0)
		if step < 0.0:
			step += STRIPE * 2.0
		while step + STRIPE * 0.5 <= side.length():
			var at := outline[i] + along * step
			var across := along.orthogonal() * RIM * 0.5
			var lean := along * RIM * 0.4
			draw_colored_polygon(PackedVector2Array([at + across + lean, at + across + lean + along * STRIPE * 0.6, at - across - lean + along * STRIPE * 0.6, at - across - lean]), Style.INK)
			step += STRIPE * 2.0
		travelled += side.length()


func _draw_prop(prop: ObstaclePlacement, fit: float, turn: float, center: Vector2) -> void:
	if prop == null:
		return
	var id := prop.scene_path.get_file().get_basename()
	var extent: Vector2 = PROP_SIZES.get(id, DEFAULT_PROP_SIZE) * prop.scale * fit
	var at := center + (prop.position * fit).rotated(turn)
	draw_set_transform(at, turn - deg_to_rad(prop.yaw_deg), Vector2.ONE)
	UiKit.draw_inked_polygon(self, _table_shape(extent, ROUND_PROPS.has(id)), PROP_COLORS.get(id, Style.PURPLE), 5.0)


func _draw_spawn(at: Vector2, forward: Vector2, color: Color) -> void:
	var side := forward.orthogonal()
	var shape := PackedVector2Array([at + forward * 30.0, at + side * 11.0, at - forward * 26.0 + side * 11.0, at - forward * 26.0 - side * 11.0, at - side * 11.0])
	UiKit.draw_inked_polygon(self, shape, color, 5.0)


func _table_shape(extent: Vector2, is_round: bool) -> PackedVector2Array:
	var half := extent * 0.5
	if not is_round:
		return PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	var out := PackedVector2Array()
	for i in ROUND_POINTS:
		out.append(Vector2.from_angle(TAU * i / ROUND_POINTS) * half)
	return out
