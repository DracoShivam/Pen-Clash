class_name TuningRow
extends HBoxContainer
## One editable line in the tuning panel: name on the left, the right control for the
## value's type on the right. An orange chip shows while it differs from disk.

## The live value was edited.
signal edited(field: TuningField)
## The name was tapped: show what this value does.
signal help_requested(field: TuningField)

const NAME_WIDTH := 236.0
const NUMBER_WIDTH := 124.0
const CHIP_WIDTH := 12.0
## Limits for numbers that have no range on their export.
const FREE_LIMIT := 100000.0

var field: TuningField
var _live: Resource
var _saved: Resource
var _chip: Panel


## Builds the row for one field of `live`; `saved` is the on-disk copy to compare with.
func setup(p_field: TuningField, live: Resource, saved: Resource) -> void:
	field = p_field
	_live = live
	_saved = saved
	add_theme_constant_override("separation", 8)
	_chip = Panel.new()
	_chip.custom_minimum_size.x = CHIP_WIDTH
	add_child(_chip)
	var name_button := Button.new()
	name_button.text = field.label
	name_button.tooltip_text = field.help
	name_button.flat = true
	name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_button.custom_minimum_size = Vector2(NAME_WIDTH, DevtoolsTheme.TOUCH_HEIGHT)
	name_button.add_theme_font_override("font", get_theme_default_font())
	for state in DevtoolsTheme.TEXT_STATES:
		name_button.add_theme_color_override(state, Style.PAPER)
	name_button.pressed.connect(func() -> void: help_requested.emit(field))
	add_child(name_button)
	_add_editor(live.get(field.name))
	_refresh_chip()


func _add_editor(value: Variant) -> void:
	match field.kind:
		TuningField.Kind.BOOL:
			_add_toggle(value)
		TuningField.Kind.INT, TuningField.Kind.FLOAT:
			_add_number(value)
		TuningField.Kind.ENUM:
			_add_options(value)
		TuningField.Kind.COLOR:
			var picker := ColorPickerButton.new()
			picker.color = value
			picker.color_changed.connect(_write)
			_add_wide(picker)
		TuningField.Kind.VECTOR2:
			_add_vector(value)
		TuningField.Kind.WORDS:
			_add_text(", ".join(value), func(text: String) -> void: _write(_split_words(text)))
		TuningField.Kind.TEXT:
			_add_text(String(value), _write)


func _add_toggle(value: bool) -> void:
	var toggle := Button.new()
	toggle.toggle_mode = true
	toggle.button_pressed = value
	toggle.text = "ON" if value else "OFF"
	toggle.toggled.connect(func(on: bool) -> void:
		toggle.text = "ON" if on else "OFF"
		_write(on))
	_add_wide(toggle)


func _add_number(value: float) -> void:
	var box := _number_box(value)
	if field.has_range:
		var slider := HSlider.new()
		slider.scrollable = false
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_add_wide(slider)
		box.share(slider)
	else:
		var spacer := Control.new()
		_add_wide(spacer)
	add_child(box)
	box.value_changed.connect(_write_number)


func _add_vector(value: Vector2) -> void:
	for axis in 2:
		var box := _number_box(value[axis])
		box.value_changed.connect(func(number: float) -> void:
			var next: Vector2 = _live.get(field.name)
			next[axis] = number
			_write(next))
		_add_wide(box)


func _add_options(value: int) -> void:
	var options := OptionButton.new()
	for label: String in field.options:
		options.add_item(label, field.options[label])
	options.select(options.get_item_index(value))
	options.item_selected.connect(func(index: int) -> void: _write(options.get_item_id(index)))
	_add_wide(options)


func _add_text(text: String, on_change: Callable) -> void:
	var edit := LineEdit.new()
	edit.text = text
	edit.text_changed.connect(on_change)
	_add_wide(edit)


func _number_box(value: float) -> SpinBox:
	var box := SpinBox.new()
	box.step = field.step
	box.allow_greater = true
	box.allow_lesser = true
	box.min_value = field.min_value if field.has_range else -FREE_LIMIT
	box.max_value = field.max_value if field.has_range else FREE_LIMIT
	box.set_value_no_signal(value)
	box.custom_minimum_size.x = NUMBER_WIDTH
	return box


func _add_wide(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.y = DevtoolsTheme.TOUCH_HEIGHT
	add_child(control)


func _write_number(value: float) -> void:
	if field.kind == TuningField.Kind.INT:
		_write(int(value))
	else:
		_write(value)


func _write(value: Variant) -> void:
	_live.set(field.name, value)
	_refresh_chip()
	edited.emit(field)


func _refresh_chip() -> void:
	var changed := not TuningSpec.same_value(_live.get(field.name), _saved.get(field.name))
	var fill := Style.ORANGE if changed else Style.PURPLE_DEEP
	_chip.add_theme_stylebox_override("panel", Style.box(fill, 0.0, DevtoolsTheme.OUTLINE if changed else 0, Vector2.ZERO))


static func _split_words(text: String) -> PackedStringArray:
	var words: PackedStringArray = []
	for word in text.split(",", false):
		if word.strip_edges() != "":
			words.append(word.strip_edges())
	return words
