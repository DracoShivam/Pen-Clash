// Comic speed lines: tapered wedges pointing at a focus point.

float ink_hash(float n) {
	return fract(sin(n * 91.345 + 4.123) * 47453.545);
}

// 1 inside a wedge, 0 outside. p = position relative to the focus, 1 unit = screen width.
// inner = radius where the longest wedges start, thickness 0..1 of each slot.
float ink_wedges(vec2 p, float count, float inner, float thickness, float seed) {
	float turn = atan(p.y, p.x) / TAU + 0.5;
	float slot = floor(turn * count);
	float across = abs(fract(turn * count) - 0.5) * 2.0;
	float start = inner + ink_hash(slot + seed) * 0.45;
	float width = thickness * (0.35 + 0.65 * ink_hash(slot * 1.7 + seed + 9.0));
	float grow = clamp((length(p) - start) / 0.7, 0.0, 1.0);
	return step(across, width * grow) * step(0.001, grow);
}
