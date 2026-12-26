class_name UiScreen
extends Control
## Base for every menu screen: theme, halftone backdrop, safe area, header row and a
## `body` column. Subclasses override _build() and, if needed, on_back().

## Text in the header. Empty = no header row.
@export var title: String = ""
@export var background_tint: Color = Style.PURPLE
@export var show_back: bool = true
@export var show_wallet: bool = true
## Vertical gap between blocks in the body.
@export var body_gap: int = 18

## Add the screen's content here.
var body: VBoxContainer

var _title_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var background := HalftoneBackground.new()
	background.tint = background_tint
	add_child(background)
	var safe := SafeArea.new()
	add_child(safe)
	body = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", body_gap)
	safe.add_child(body)
	if title != "" or show_back or show_wallet:
		body.add_child(_make_header())
	_build()
	App.play_menu_music()


## Override: add controls to `body`.
func _build() -> void:
	pass


## Back button, Android back and Esc. Override for multi-step screens.
func on_back() -> void:
	App.goto_menu()


## Override to put an extra button at the left of the header.
func _make_header_button() -> PunkButton:
	return null


## Changes the header text.
func set_title(text: String) -> void:
	title = text
	if _title_label:
		_title_label.text = text.to_upper()


## A gap that pushes what follows towards the bottom of the screen.
func add_spacer() -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(spacer)


## A vertical scroll area filling the rest of the body; returns its column.
func add_scroll_column(gap: int = 22) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	body.add_child(scroll)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Room for slanted corners, hard shadows and pop-in overshoot, which the scroll area clips.
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inset.add_theme_constant_override(side, 16)
	scroll.add_child(inset)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", gap)
	inset.add_child(column)
	return column


func _make_header() -> Control:
	var row := HBoxContainer.new()
	if show_back:
		var back := PunkButton.create_icon(&"left", &"GhostButton", on_back)
		back.sound = &"back"
		row.add_child(back)
	var extra := _make_header_button()
	if extra:
		row.add_child(extra)
	_title_label = UiKit.label(title.to_upper(), &"HeaderLabel")
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.clip_text = false
	row.add_child(_title_label)
	if show_wallet:
		row.add_child(WalletCounter.new())
	return row
