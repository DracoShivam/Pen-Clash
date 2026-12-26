shader_type spatial;
render_mode unshaded;
// The far-below classroom floor: big checker with a halftone fringe, dark so it never fights the table.

uniform vec3 tone_a : source_color = vec3(0.1529, 0.1686, 0.3412);
uniform vec3 tone_b : source_color = vec3(0.2784, 0.3098, 0.6588);
/** How much of tone_b survives in the light squares. Keep low: STYLE rule 9. */
uniform float contrast : hint_range(0.0, 1.0) = 0.35;
/** Size of one checker square in world units. */
uniform float tile_size : hint_range(0.5, 10.0) = 3.0;
/** Dots per checker square. */
uniform float dots_per_tile : hint_range(2.0, 20.0) = 6.0;

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 turned = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * ground / tile_size;
	float checker = mod(floor(turned.x) + floor(turned.y), 2.0);
	vec2 cell = fract(turned * dots_per_tile) - 0.5;
	float reach = fract(turned.y);
	float dots = step(length(cell), 0.55 * reach);
	float amount = mix(0.0, mix(1.0, 0.45, dots), checker);
	// Dots would shimmer in the distance: melt them into flat tone.
	float blur = clamp(fwidth(turned.x) * dots_per_tile * 2.0, 0.0, 1.0);
	amount = mix(amount, checker * 0.75, blur);
	ALBEDO = mix(tone_a, mix(tone_a, tone_b, contrast), amount);
}
