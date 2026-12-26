class_name PenCard
extends PanelContainer
## Big trading card for one pen: 3D preview, class sticker, one-liner, stats and skins.

## Emitted when the player taps a skin (owned or not).
signal skin_tapped(skin: SkinDef)

## Modulate that leaves the preview as rendered; locked pens are darkened instead.
const UNTINTED := Color(1, 1, 1)
const PREVIEW_HEIGHT := 270.0

## Hide the stat block for a shorter card (locker).
@export var show_stats: bool = true

var _pen: PenDef
var _skin: SkinDef
var _preview: PenPreview
var _name: Label
var _archetype: Sticker
var _rarity: Sticker
var _description: Label
var _bars: Dictionary = {}
var _swatches: HBoxContainer


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := Style.box(Style.PURPLE_DEEP, UiKit.TALL_SKEW)
	box.set_content_margin_all(22)
	add_theme_stylebox_override(&"panel", box)


func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 10)
	add_child(column)
	column.add_child(_make_heading())
	var stage := MarginContainer.new()
	stage.custom_minimum_size.y = PREVIEW_HEIGHT
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.draw.connect(_draw_burst.bind(stage))
	column.add_child(stage)
	_preview = PenPreview.new()
	stage.add_child(_preview)
	_description = UiKit.paragraph("", 25)
	_description.custom_minimum_size.y = 72
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_description)
	if show_stats:
		column.add_child(_make_stats())
	_swatches = HBoxContainer.new()
	_swatches.alignment = BoxContainer.ALIGNMENT_CENTER
	_swatches.add_theme_constant_override(&"separation", 6)
	column.add_child(_swatches)
	if _pen:
		show_pen(_pen, _skin)


## Fills the card. skin = the colours to preview.
func show_pen(pen: PenDef, skin: SkinDef) -> void:
	_pen = pen
	_skin = skin
	if not is_node_ready():
		return
	_name.text = pen.display_name.to_upper()
	_archetype.text = pen.archetype
	_rarity.text = ["COMMON", "RARE", "EPIC", "LEGENDARY"][pen.rarity]
	_description.text = pen.description
	_preview.show_pen(pen, skin)
	_preview.modulate = UNTINTED if SaveGame.owns(pen.id) else Style.shade(Style.PAPER)
	for field: StringName in _bars:
		(_bars[field] as StatBar).set_value(PenStats.bar(pen, field))
	_rebuild_swatches()


## Quick kick-in from the side when the carousel moves. direction: -1 or 1.
func slide_in(direction: int) -> void:
	pivot_offset = size * 0.5
	rotation_degrees = direction * Style.TILT_DEG * 2.0
	scale = Vector2.ONE * 0.86
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", 0.0, Style.POP_TIME)
	tween.tween_property(self, "scale", Vector2.ONE, Style.POP_TIME)


func _make_heading() -> Control:
	var row := HBoxContainer.new()
	_name = UiKit.label("", &"TitleLabel", 68, Style.PAPER)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_name)
	var tags := VBoxContainer.new()
	tags.alignment = BoxContainer.ALIGNMENT_CENTER
	tags.add_theme_constant_override(&"separation", 4)
	_archetype = Sticker.create("", Style.PAPER, -4.0, 32)
	_rarity = Sticker.create("", Style.PAPER, -2.0, 22)
	tags.add_child(_archetype)
	tags.add_child(_rarity)
	row.add_child(tags)
	return row


func _make_stats() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 24)
	grid.add_theme_constant_override(&"v_separation", 6)
	for caption: String in PenStats.STATS:
		var bar := StatBar.new()
		bar.caption = caption
		grid.add_child(bar)
		_bars[PenStats.STATS[caption]] = bar
	return grid


func _rebuild_swatches() -> void:
	UiKit.clear(_swatches)
	for skin in _pen.skins:
		if skin:
			_swatches.add_child(SkinSwatch.create(skin, skin == _skin, skin_tapped.emit.bind(skin)))


func _draw_burst(stage: Control) -> void:
	var outer := stage.size * 0.5
	UiKit.draw_inked_polygon(stage, UiKit.burst(outer, outer * 0.72, outer, 14), Style.PURPLE, 7.0)
