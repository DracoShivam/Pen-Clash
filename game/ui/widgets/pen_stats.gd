class_name PenStats
extends RefCounted
## Turns PenDef numbers into 0..1 bars, compared with the other pens in the catalog.

## Bar caption -> the PenDef field it shows.
const STATS := {
	"SPEED": &"max_launch_speed",
	"WEIGHT": &"mass",
	"POWER": &"power",
	"TOUGH": &"resistance",
	"HANDLING": &"turn_arc_deg",
	"BOUNCE": &"bounce",
}
const COLORS: Array[Color] = [Style.YELLOW, Style.ORANGE, Style.RED, Style.GREEN, Style.CYAN, Style.PINK]
## The weakest pen in a stat still shows this much, so no bar is empty.
const MIN_BAR := 0.2


## 0..1 bar length for one stat of a pen.
static func bar(pen: PenDef, field: StringName) -> float:
	var low := INF
	var high := -INF
	for other: PenDef in Catalog.pens:
		var number := float(other.get(field))
		low = minf(low, number)
		high = maxf(high, number)
	if high - low < 0.001:
		return 0.6
	return clampf(remap(float(pen.get(field)), low, high, MIN_BAR, 1.0), 0.0, 1.0)
