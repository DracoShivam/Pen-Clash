shader_type sky;
render_mode use_debanding;
// Comic sunburst above a wrap-around shelf of giant book spines. Two close purples only.

uniform vec3 deep : source_color = vec3(0.1529, 0.1686, 0.3412);
uniform vec3 bright : source_color = vec3(0.2784, 0.3098, 0.6588);
uniform vec3 ink : source_color = vec3(0.1294, 0.102, 0.149);
/** Hint of colour on a few spines behind player 1 (+Z) and behind player 2 (-Z). */
uniform vec3 player_1 : source_color = vec3(0.8667, 0.2157, 0.3961);
uniform vec3 player_2 : source_color = vec3(0.3843, 0.8118, 0.7529);
/** Number of sunburst rays. */
uniform float rays : hint_range(4.0, 48.0) = 18.0;
/** Brightness of the rays. */
uniform float ray_contrast : hint_range(0.0, 1.0) = 0.42;
/** Number of book spines around the horizon. */
uniform float spines : hint_range(8.0, 120.0) = 64.0;
/** Height of the tallest book (sine of the view angle). */
uniform float shelf_height : hint_range(0.0, 1.0) = 0.34;

const float TURN = 6.2831853;

float hash(float n) {
	return fract(sin(n * 91.17) * 4375.85);
}

void sky() {
	float around = atan(EYEDIR.x, EYEDIR.z) / TURN + 0.5;
	float height = EYEDIR.y;

	// Sunburst with a halftone fade towards the horizon.
	float ray = step(0.5, fract(around * rays));
	vec2 cell = fract(vec2(around * 150.0, height * 26.0)) - 0.5;
	float dot_size = clamp(0.75 - height * 1.1, 0.0, 0.7);
	float dots = step(length(cell), dot_size);
	vec3 colour = mix(deep, bright, ray_contrast * (0.35 + 0.65 * ray));
	colour = mix(colour, mix(deep, bright, ray_contrast * 0.3), dots * 0.6);

	// Book spines.
	float slot = floor(around * spines);
	float across = fract(around * spines);
	float top = shelf_height * (0.45 + 0.55 * hash(slot));
	if (height < top) {
		float tint = hash(slot + 40.0);
		vec3 spine = mix(deep, bright, 0.15 + 0.35 * hash(slot + 7.0));
		spine = tint > 0.8 ? mix(deep, EYEDIR.z > 0.0 ? player_1 : player_2, 0.18) : spine;
		float band = step(abs(height - top * 0.78), 0.014) + step(abs(height - top * 0.7), 0.006);
		spine = mix(spine, mix(deep, bright, 0.75), min(band, 1.0));
		float border = max(step(across, 0.05), max(step(0.95, across), step(top - 0.012, height)));
		colour = mix(spine, ink, border);
	}
	COLOR = colour;
}
