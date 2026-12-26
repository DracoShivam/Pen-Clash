extends UiScreen
## The rules on one page: five cards with an animated picture each.

## Picture id, heading, text. Edit the wording here.
const STEPS: Array = [
	[&"aim", "1. AIM", "Drag to orbit the camera: that is the angle your flick goes. The pen stays how it lies, so hit it side-on to sweep or end-on to spear."],
	[&"spin", "2. FLICK POINT", "Slide the finger along the pen strip. Middle flicks fly straight, flicks near an end spin like a helicopter."],
	[&"power", "3. PULL", "Drag the PULL! knob down like a bow. More pull, more power. Let go to flick!"],
	[&"move", "4. OR MOVE", "Tap MOVE to pick your pen up and drop it anywhere, same facing. You must attack next turn."],
	[&"win", "5. KNOCK 'EM OFF", "Fall off the table and you lose the round. Stay on, stay loud."],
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
