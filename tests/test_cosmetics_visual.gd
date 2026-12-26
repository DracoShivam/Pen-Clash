extends TestCase
## Cosmetic animations and effects on real pen models and effect nodes.

const PEN_SCENE := "res://assets/pens/classic.tscn"
const FRAMES := 30


func _make_visual() -> PenVisual:
	var visual := (load(PEN_SCENE) as PackedScene).instantiate() as PenVisual
	add_child(visual)
	return visual


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func test_every_idle_style_runs_and_leaves_the_root_alone() -> void:
	for style: CosmeticDef.IdleStyle in CosmeticDef.IdleStyle.values():
		var cosmetic := CosmeticDef.new()
		cosmetic.slot = CosmeticDef.Slot.IDLE_ANIMATION
		cosmetic.idle_style = style
		cosmetic.idle_speed = 4.0
		cosmetic.idle_amount = 1.0
		var loadout := Loadout.new()
		loadout.wear(cosmetic)
		var visual := _make_visual()
		var model := visual.get_child(0) as Node3D
		var rest := model.transform
		visual.set_highlight(true)
		visual.apply_loadout(loadout)
		var moved := false
		for i in FRAMES:
			await get_tree().process_frame
			moved = moved or not model.transform.is_equal_approx(rest)
			check(model.transform.is_finite(), "finite pose")
		var style_name: String = CosmeticDef.IdleStyle.find_key(style)
		check_eq(moved, style != CosmeticDef.IdleStyle.NONE, "%s moves the model" % style_name)
		check_eq(visual.transform, Transform3D.IDENTITY, "%s keeps the root still" % style_name)
		visual.apply_loadout(null)
		check(model.transform.is_equal_approx(rest), "%s returns to rest" % style_name)
		visual.free()


func test_victory_poses_end_at_rest() -> void:
	for style: CosmeticDef.VictoryStyle in CosmeticDef.VictoryStyle.values():
		var cosmetic := CosmeticDef.new()
		cosmetic.victory_style = style
		cosmetic.victory_duration = 0.5
		var visual := _make_visual()
		var model := visual.get_child(0) as Node3D
		var rest := model.transform
		visual.play_victory(cosmetic)
		await wait_physics(90)
		await _wait_frames(2)
		check(model.transform.is_equal_approx(rest), "%s settles" % CosmeticDef.VictoryStyle.find_key(style))
		visual.free()


func test_every_trail_style_draws() -> void:
	for style: CosmeticDef.TrailStyle in CosmeticDef.TrailStyle.values():
		var cosmetic := CosmeticDef.new()
		cosmetic.trail_style = style
		cosmetic.trail_length = 3.0
		var pen := PenBody.new()
		pen.def = PenDef.new()
		pen.freeze = true
		add_child(pen)
		var trail := PenTrail.new()
		add_child(trail)
		trail.follow(pen, Style.YELLOW, cosmetic, Style.PINK)
		var drawn := 0
		for i in FRAMES:
			pen.position.x += 0.3
			pen.rotate_y(0.4)
			await get_tree().process_frame
			drawn = maxi(drawn, (trail.mesh as ImmediateMesh).get_surface_count())
		check(drawn > 0, "%s draws" % CosmeticDef.TrailStyle.find_key(style))
		trail.free()
		pen.free()


func test_every_cosmetic_effect_fires() -> void:
	var stage := VfxStage.new()
	add_child(stage)
	var colors: Array[Color] = [Style.PINK, Style.YELLOW, Style.PAPER]
	var info := ImpactInfo.new()
	info.strength = 1.0
	for cosmetic: CosmeticDef in Catalog.cosmetics:
		if cosmetic.slot == CosmeticDef.Slot.HIT_EFFECT:
			stage.impact_burst(info, colors, cosmetic)
		elif cosmetic.slot == CosmeticDef.Slot.RING_OUT_EFFECT:
			stage.ring_out_burst(Vector3.ZERO, cosmetic, colors)
	await _wait_frames(2)
	stage.cancel_ring_out()
	stage.clear()
	check(stage.get_child_count() > 0, "stage survives")
	stage.free()


func test_locker_section_buys_equips_and_falls_back_to_the_bundle() -> void:
	SaveGame.reset()
	var pen: PenDef = Catalog.get_pen(&"needle")
	var picker := CosmeticPicker.new()
	add_child(picker)
	for slot: CosmeticDef.Slot in CosmeticDef.Slot.values():
		picker.show_pen(pen)
		picker._open_slot(slot)
		for cosmetic: CosmeticDef in Catalog.cosmetics_in_slot(slot):
			if cosmetic.price_gems > 0:
				continue
			SaveGame.add_coins(cosmetic.price_coins)
			picker._on_tile_pressed(cosmetic, picker)
			check_eq(SaveGame.get_loadout(pen).get_cosmetic(slot), cosmetic, "%s bought and worn" % cosmetic.id)
	var skin: SkinDef = Catalog.get_skin(&"needle_deep_ink")
	SaveGame.unlock(skin.id)
	SaveGame.set_skin_for(pen, skin)
	picker._open_slot(CosmeticDef.Slot.TRAIL)
	picker._on_tile_pressed(skin.bundled_cosmetics[0], picker)
	check_eq(SaveGame.get_equipped_cosmetic(pen.id, CosmeticDef.Slot.TRAIL), null, "the skin's own trail clears the slot")
	check_eq(SaveGame.get_loadout(pen).get_cosmetic(CosmeticDef.Slot.TRAIL), skin.bundled_cosmetics[0], "and is worn")
	picker.free()
	SaveGame.reset()
