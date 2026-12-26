extends UiScreen
## The rules on one page: five cards with an animated picture each.

## Picture id, heading, text. Edit the wording here.
const STEPS: Array = [
	[&"aim", "1. DRAG TO AIM", "Swipe to turn. Your flick goes where you look. The pen stays how it lies: hit it side-on to sweep, end-on to spear."],
	[&"spin", "2. PICK WHERE TO FLICK", "Slide along the pen strip, from TAIL to TIP. The middle slides, the ends spin like a helicopter."],
	[&"power", "3. PULL BACK AND LET GO", "Drag the PULL! knob down like a bow. Longer pull, harder flick."],
	[&"move", "4. STUCK? TAP MOVE", "Pick your pen up and drop it anywhere, same facing. It uses your turn. Not twice in a row!"],
	[&"win", "5. KNOCK THEM OFF", "Knock them off the table to win the round. No knockouts on the first turn."],
]


func _build() -> void:
	set_title("HOW TO PLAY")
	var column := add_scroll_column(18)
	for i in STEPS.size():
		var card := _make_step(STEPS[i])
		column.add_child(card)
		UiKit.pop(card, i * 0.05)


func _make_step(step: Array) -> Control:
	var card := UiKit.card(Style.PURPLE_DEEP, 14)
	var row := HBoxContainer.new()
	card.add_child(row)
	row.add_child(HowToPicture.create(step[0]))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override(&"separation", 2)
	texts.add_child(UiKit.label(step[1], &"HeaderLabel", 44, Style.YELLOW))
	texts.add_child(UiKit.paragraph(step[2], 23))
	row.add_child(texts)
	return card
