class_name CosmeticIcon
extends Control
## Small drawn picture of a cosmetic. Idle animations and victory poses play live, so
## players see what they buy. Follows the item's own settings; nothing to draw by hand.

## Pen, trail and shape sizes as a share of the icon's height.
const PEN_HALF_LENGTH := 0.42
const PEN_HALF_WIDTH := 0.12
const SHAPE_RADIUS := 0.34
const MARK_RADIUS := 0.22
## Screen height of one world unit when a pose lifts the pen, as a share of the icon's height.
const LIFT_SCALE := 0.7
const TRAIL_MARKS := 4
## Slant of the pen and trail, rising to the right like everything else.
const SLANT := deg_to_rad(-14.0)

var _cosmetic: CosmeticDef
var _color: Color
var _phase: float = 0.0


## skin = the skin the pen wears, for items that borrow its accent colour.
static func create(cosmetic: CosmeticDef, skin: SkinDef = null) -> CosmeticIcon:
	var icon := CosmeticIcon.new()
	icon._cosmetic = cosmetic
	icon._color = cosmetic.resolve_color(0, skin)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _ready() -> void:
	set_process(_cosmetic.slot in [CosmeticDef.Slot.IDLE_ANIMATION, CosmeticDef.Slot.VICTORY_POSE])


func _process(delta: float) -> void:
	_phase += delta * (_cosmetic.idle_speed if _cosmetic.slot == CosmeticDef.Slot.IDLE_ANIMATION else _cosmetic.victory_speed)
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	match _cosmetic.slot:
		CosmeticDef.Slot.TRAIL:
			_draw_trail()
		CosmeticDef.Slot.HIT_EFFECT:
			_draw_shape(_hit_shape(), size * 0.5, size.y * SHAPE_RADIUS, _color)
			if _cosmetic.hit_shape == CosmeticDef.HitShape.SKULLS:
				for hole in VfxShapes.skull_face():
					draw_colored_polygon(_placed(hole, size * 0.5, size.y * SHAPE_RADIUS), Style.INK)
		CosmeticDef.Slot.IDLE_ANIMATION:
			_draw_pen(PenAnimator.idle_pose(_cosmetic, _phase))
		CosmeticDef.Slot.VICTORY_POSE:
			_draw_pen(PenAnimator.victory_pose(_cosmetic, _phase))
		CosmeticDef.Slot.RING_OUT_EFFECT:
			_draw_ring_out()


func _draw_trail() -> void:
	var along := Vector2.from_angle(SLANT)
	var reach := size.x * 0.4
	var start := size * 0.5 - along * reach
	var width := size.y * MARK_RADIUS
	if _cosmetic.trail_style == CosmeticDef.TrailStyle.RIBBON:
		var side := along.orthogonal() * width
		var tip := size * 0.5 + along * reach
		UiKit.draw_inked_polygon(self, PackedVector2Array([start, tip + side, tip - side]), _color, Style.OUTLINE_SMALL)
		return
	for mark in TRAIL_MARKS:
		var progress := float(mark + 1) / TRAIL_MARKS
		var at := start + along * reach * 2.0 * (mark + 0.5) / TRAIL_MARKS
		var radius := width * lerpf(0.6, 1.3, progress)
		match _cosmetic.trail_style:
			CosmeticDef.TrailStyle.DASHES:
				var dash := PackedVector2Array([Vector2(-1.0, -0.5), Vector2(1.0, -0.5), Vector2(1.0, 0.5), Vector2(-1.0, 0.5)])
				_draw_shape(Transform2D(-SLANT, Vector2.ZERO) * dash, at, radius, _color)
			CosmeticDef.TrailStyle.STARS:
				_draw_shape(VfxShapes.star(5, 0.45), at, radius, _color)
			CosmeticDef.TrailStyle.INK_DRIP:
				_draw_shape(VfxShapes.blob(6, 0.3, 0.3, mark), at, radius, _color)


func _draw_ring_out() -> void:
	var centre := size * 0.5
	match _cosmetic.ring_out_style:
		CosmeticDef.RingOutStyle.CONFETTI:
			var colors: Array[Color] = [_color, Style.PAPER, Style.player_color(0)]
			for i in 6:
				var spot := centre + Vector2.from_angle(TAU * i / 6.0) * size.y * SHAPE_RADIUS
				_draw_shape(Transform2D(i * 1.3, Vector2.ZERO) * VfxShapes.paper_slip(), spot, size.y * MARK_RADIUS * 0.8, colors[i % colors.size()])
		CosmeticDef.RingOutStyle.INK_BOMB:
			_draw_shape(VfxShapes.blob(7, 0.45, 0.35, 3), centre, size.y * SHAPE_RADIUS * 1.2, _color)
		_:
			_draw_shape(VfxShapes.blob(6, 0.25, 0.1, 1), centre, size.y * SHAPE_RADIUS, Style.PAPER)


## The real 3D pose, seen flat: yaw turns the pen, roll slides its clip, lift moves it up.
func _draw_pen(pose: Transform3D) -> void:
	var forward := pose.basis.x
	var angle := SLANT - atan2(forward.z, forward.x)
	var centre := size * 0.5 - Vector2(0.0, (pose.origin.y - 0.15) * size.y * LIFT_SCALE)
	var length := size.y * PEN_HALF_LENGTH * pose.basis.get_scale().x
	var width := size.y * PEN_HALF_WIDTH * pose.basis.get_scale().x
	var turned := Transform2D(angle, centre)
	var body := PackedVector2Array([Vector2(-length, -width), Vector2(length * 0.6, -width), Vector2(length, 0.0), Vector2(length * 0.6, width), Vector2(-length, width)])
	UiKit.draw_inked_polygon(self, turned * body, Style.player_color(0), Style.OUTLINE_SMALL)
	var roll := pose.basis.orthonormalized().get_euler().z
	if cos(roll) < 0.0:
		return
	var clip_y := -sin(roll) * width
	var clip := PackedVector2Array([Vector2(-length * 0.8, clip_y - width * 0.25), Vector2(0.0, clip_y - width * 0.25), Vector2(0.0, clip_y + width * 0.25), Vector2(-length * 0.8, clip_y + width * 0.25)])
	draw_colored_polygon(turned * clip, Style.INK)


func _hit_shape() -> PackedVector2Array:
	match _cosmetic.hit_shape:
		CosmeticDef.HitShape.BOLTS:
			return VfxShapes.bolt()
		CosmeticDef.HitShape.SPLATS:
			return VfxShapes.blob(7, 0.45, 0.35, 3)
		CosmeticDef.HitShape.HEARTS:
			return VfxShapes.heart()
		CosmeticDef.HitShape.SKULLS:
			return VfxShapes.skull()
	return VfxShapes.star(5, 0.45)


func _draw_shape(shape: PackedVector2Array, at: Vector2, radius: float, fill: Color) -> void:
	UiKit.draw_inked_polygon(self, _placed(shape, at, radius), fill, Style.OUTLINE_SMALL)


## Shapes are drawn with y up, screens have y down.
static func _placed(shape: PackedVector2Array, at: Vector2, radius: float) -> PackedVector2Array:
	return Transform2D(Vector2(radius, 0.0), Vector2(0.0, -radius), at) * shape
