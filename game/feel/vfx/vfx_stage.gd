class_name VfxStage
extends Node
## Owns every visual effect and its pools. FeelDirector says what happened, this draws it.
## Created only when there is a window.

const FONT_PATH := "res://assets/fonts/display.ttf"
const POOL_SIZE := 5
## Popups sit above the 3D view and HUD, the impact frame covers everything but the popups.
const LINES_LAYER := 3
const FRAME_LAYER := 60
const POPUP_LAYER := 61
## Popups are kept this far (share of screen) from the borders.
const POPUP_MARGIN := Vector2(0.24, 0.16)
## Popups float above the hit so they do not hide it (share of screen height).
const POPUP_LIFT := 0.13
const RING_THICK_STRENGTH := 0.12
## Cosmetic bursts are built on first use and rarely overlap.
const COSMETIC_POOL_SIZE := 2
## Ring-out bursts compared with the strongest hit: number of shapes and their size.
const CONFETTI_COUNT := 2.0
const CONFETTI_SIZE := 0.7
const CONFETTI_SPEED := 17.0
const INK_BOMB_COUNT := 0.8
const INK_BOMB_SIZE := 2.4
const INK_BOMB_SPEED := 12.0
const RING_OUT_SPREAD := 60.0

var _bursts: Array[StickerBurst] = []
var _dusts: Array[StickerBurst] = []
## Bursts for equipped cosmetics, by shape name.
var _cosmetic_bursts: Dictionary[StringName, Array] = {}
var _rings: Array[ShockRing] = []
var _popups: Array[ComicPopup] = []
var _trails: Array[PenTrail] = []
var _banner := SlamBanner.new()
var _frame := ScreenFlash.new(preload("res://game/feel/vfx/impact_frame.gdshader"))
var _lines := ScreenFlash.new(preload("res://game/feel/vfx/speed_lines.gdshader"))
var _font: Font
var _next: Dictionary[StringName, int] = {}


func _ready() -> void:
	_font = load(FONT_PATH) as Font if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	_add_layer(LINES_LAYER).add_child(_lines)
	_add_layer(FRAME_LAYER).add_child(_frame)
	var popup_layer := _add_layer(POPUP_LAYER)
	popup_layer.add_child(_banner)
	var hit_meshes: Array[ArrayMesh] = [
		VfxShapes.sticker_mesh(VfxShapes.star(5, 0.45)),
		VfxShapes.sticker_mesh(VfxShapes.bolt()),
		VfxShapes.sticker_mesh(VfxShapes.blob(7, 0.45, 0.35, 3))]
	var dust_meshes: Array[ArrayMesh] = [
		VfxShapes.sticker_mesh(VfxShapes.blob(6, 0.25, 0.1, 1)),
		VfxShapes.sticker_mesh(VfxShapes.blob(9, 0.45, 0.4, 5))]
	for i in POOL_SIZE:
		_bursts.append(_new_burst(hit_meshes))
		_dusts.append(_new_burst(dust_meshes))
		_rings.append(ShockRing.new())
		add_child(_rings[i])
		_popups.append(ComicPopup.new())
		popup_layer.add_child(_popups[i])
	for player in Style.PLAYER_COLORS.size():
		_trails.append(PenTrail.new())
		add_child(_trails[player])


## Advance real-time effects.
func tick(real_delta: float) -> void:
	_frame.tick(real_delta)
	_lines.tick(real_delta)


## Two-tone comic flash centred on a world position.
func impact_frame(world: Vector3, light: Color, dark: Color, duration: float) -> void:
	_frame.flash(to_screen(world), duration, {&"color_light": light, &"color_dark": dark},
		func(progress: float) -> void: _frame.set_param(&"invert", 1.0 if progress < 0.5 else 0.0))


## Radial lines around the screen edge that retreat outward.
func speed_lines(power: float, color: Color, duration: float) -> void:
	var start := lerpf(0.55, 0.3, power)
	_lines.flash(get_viewport().get_visible_rect().size * 0.5, duration, {&"line_color": color, &"ink_color": Style.INK},
		func(progress: float) -> void: _lines.set_param(&"inner", start + progress * 0.6))


## Stars, bolts and splats flying along the hit, plus the ring on the table.
## cosmetic = the attacker's hit effect, null for the standard one.
func impact_burst(info: ImpactInfo, colors: Array[Color], cosmetic: CosmeticDef = null) -> void:
	var feel := Config.feel
	var amount := cosmetic.hit_count if cosmetic != null else 1.0
	var count := roundi(feel.particles_at_max * info.strength * amount)
	if count > 0:
		var burst := _take_hit_burst(cosmetic)
		var direction := (info.direction + Vector3.UP * 0.9).normalized()
		burst.fire(info.position + Vector3.UP * 0.15, direction, 35.0 if info.is_tip_hit else 75.0, count,
			feel.particle_size * lerpf(0.6, 1.2, info.strength), lerpf(5.0, 22.0, info.strength), colors)
	if feel.shock_ring_radius > 0.0 and info.strength > RING_THICK_STRENGTH:
		var ring: ShockRing = _take(&"ring", _rings)
		ring.fire(info.position, feel.shock_ring_radius * info.strength, colors[0], feel.shock_ring_duration)


## Scalloped puffs and ink splats kicked up around a point.
func dust(world: Vector3, amount: float) -> void:
	var count := roundi(Config.feel.particles_at_max * 0.5 * amount)
	if count > 0:
		var burst: StickerBurst = _take(&"dust", _dusts)
		burst.fire(world + Vector3.UP * 0.1, Vector3.UP, 80.0, count, Config.feel.particle_size * 1.3, 6.0 * amount,
			[Style.PAPER])


func popup(word: String, world: Vector3, strength: float, word_color: Color, burst: Color, burst_inner: Color) -> void:
	var screen := get_viewport().get_visible_rect().size
	var margin := POPUP_MARGIN * screen
	var at := (to_screen(world) - Vector2(0.0, screen.y * POPUP_LIFT)).clamp(margin, screen - margin)
	var size := roundi(lerpf(Config.feel.popup_size_min, Config.feel.popup_size_max, strength))
	var comic: ComicPopup = _take(&"popup", _popups)
	comic.shout(word, at, size, word_color, burst, burst_inner, Config.feel.popup_duration,
		screen.x * lerpf(Config.feel.popup_width_weak, Config.feel.popup_width_strong, strength), _font)


func ring_out_banner(text: String, color: Color, duration: float) -> void:
	_banner.slam(text, color, duration, get_viewport().get_visible_rect().size, _font)


## Extra show for a pen going over the edge with a ring-out cosmetic. POOF adds nothing here.
func ring_out_burst(world: Vector3, cosmetic: CosmeticDef, colors: Array[Color]) -> void:
	var count := Config.feel.particles_at_max * cosmetic.ring_out_size
	var size := Config.feel.particle_size * cosmetic.ring_out_size
	match cosmetic.ring_out_style:
		CosmeticDef.RingOutStyle.CONFETTI:
			var slips: Array[ArrayMesh] = [VfxShapes.sticker_mesh(VfxShapes.paper_slip())]
			_take_cosmetic_burst(&"confetti", slips).fire(world, Vector3.UP, RING_OUT_SPREAD, roundi(count * CONFETTI_COUNT),
				size * CONFETTI_SIZE, CONFETTI_SPEED, colors)
		CosmeticDef.RingOutStyle.INK_BOMB:
			var splats := _hit_meshes(CosmeticDef.HitShape.SPLATS)
			_take_cosmetic_burst(&"ink_bomb", splats).fire(world, Vector3.UP, RING_OUT_SPREAD, roundi(count * INK_BOMB_COUNT),
				size * INK_BOMB_SIZE, INK_BOMB_SPEED, colors)


func cancel_ring_out() -> void:
	_banner.stop()
	_frame.visible = false
	for kind: StringName in [&"confetti", &"ink_bomb"]:
		for burst: StickerBurst in _cosmetic_bursts.get(kind, []):
			burst.stop()


## cosmetic = the pen's trail item (null = standard ribbon), color = its main colour.
func trail(pen: PenBody, player_index: int, cosmetic: CosmeticDef = null, color: Color = Style.player_color(player_index)) -> void:
	if player_index >= 0 and player_index < _trails.size():
		_trails[player_index].follow(pen, color, cosmetic, Style.player_color(player_index))


## Removes everything at once (scene change).
func clear() -> void:
	_banner.stop()
	_frame.visible = false
	_lines.visible = false
	for popup_node in _popups:
		popup_node.stop()
	for ring in _rings:
		ring.stop()
	for trail_node in _trails:
		trail_node.stop()
	for burst: StickerBurst in _bursts + _dusts:
		burst.stop()
	for pool: Array in _cosmetic_bursts.values():
		for burst: StickerBurst in pool:
			burst.stop()


## Screen position of a world point; the middle of the screen without a camera.
func to_screen(world: Vector3) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(world):
		return get_viewport().get_visible_rect().size * 0.5
	return camera.unproject_position(world)


func _take_hit_burst(cosmetic: CosmeticDef) -> StickerBurst:
	if cosmetic == null or cosmetic.hit_shape == CosmeticDef.HitShape.CLASSIC:
		return _take(&"burst", _bursts)
	var shape_name: String = CosmeticDef.HitShape.find_key(cosmetic.hit_shape)
	return _take_cosmetic_burst(StringName(shape_name), _hit_meshes(cosmetic.hit_shape))


## meshes are only used the first time a kind is needed.
func _take_cosmetic_burst(kind: StringName, meshes: Array[ArrayMesh]) -> StickerBurst:
	if not _cosmetic_bursts.has(kind):
		var pool: Array = []
		for i in COSMETIC_POOL_SIZE:
			pool.append(_new_burst(meshes))
		_cosmetic_bursts[kind] = pool
	return _take(kind, _cosmetic_bursts[kind])


## New hit shape: add it to CosmeticDef.HitShape, then draw it here.
static func _hit_meshes(shape: CosmeticDef.HitShape) -> Array[ArrayMesh]:
	match shape:
		CosmeticDef.HitShape.BOLTS:
			return [VfxShapes.sticker_mesh(VfxShapes.bolt())]
		CosmeticDef.HitShape.SPLATS:
			return [VfxShapes.sticker_mesh(VfxShapes.blob(7, 0.45, 0.35, 3)), VfxShapes.sticker_mesh(VfxShapes.blob(9, 0.45, 0.4, 5))]
		CosmeticDef.HitShape.HEARTS:
			return [VfxShapes.sticker_mesh(VfxShapes.heart())]
		CosmeticDef.HitShape.SKULLS:
			return [VfxShapes.sticker_mesh(VfxShapes.skull(), VfxShapes.skull_face())]
	return [VfxShapes.sticker_mesh(VfxShapes.star(5, 0.45))]


func _take(kind: StringName, pool: Array) -> Variant:
	var index: int = _next.get(kind, 0)
	_next[kind] = (index + 1) % pool.size()
	return pool[index]


func _new_burst(meshes: Array[ArrayMesh]) -> StickerBurst:
	var burst := StickerBurst.new()
	burst.setup(meshes)
	add_child(burst)
	return burst


func _add_layer(index: int) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = index
	add_child(layer)
	return layer
