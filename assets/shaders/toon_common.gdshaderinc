// INK PUNK lighting shared by every lit shader in the game (see docs/STYLE.md rule 2).
// Usage: include this file, then end fragment() with TOON_SURFACE(colour);
// light() below adds the lit band on top. Only the sun (DirectionalLight3D) is used,
// and its colour/energy are ignored on purpose: colours stay exactly on the palette.

group_uniforms toon;
/** Colour the shadow band is pushed towards (Style.PURPLE_DEEP). */
uniform vec3 shade_color : source_color = vec3(0.1529, 0.1686, 0.3412);
/** 0 = no shadow tint, 1 = shadow band is a flat shade_color. */
uniform float shade_amount : hint_range(0.0, 1.0) = 0.55;
/** Where light turns to shadow. Higher = more of the model in shadow. */
uniform float band_threshold : hint_range(-1.0, 1.0) = 0.22;
/** How far the halftone dots reach into the shadow band. */
uniform float halftone_reach : hint_range(0.0, 1.5) = 0.6;
/** Dot spacing in pixels on a 1280 px tall screen. */
uniform float halftone_size : hint_range(3.0, 24.0) = 9.0;
/** Size of the hard highlight blob. 0 = none. */
uniform float specular_size : hint_range(0.0, 0.3) = 0.05;
uniform vec3 specular_color : source_color = vec3(0.9686, 0.9255, 0.8314);
group_uniforms;

const float REFERENCE_HEIGHT = 1280.0;
const mat2 DOT_ROTATION = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071));

varying vec3 toon_lit_tone;
varying vec3 toon_shadow_tone;
varying float toon_dot;

// Small per-dot size difference, like a print pulled by hand.
float hand_wobble(vec2 cell) {
	return 0.88 + 0.24 * fract(sin(dot(cell, vec2(12.99, 78.23))) * 43758.55);
}

// 0 at a dot centre, about 1 at the farthest point between dots.
float halftone_distance(vec2 pixel, float spacing) {
	vec2 grid = DOT_ROTATION * pixel / spacing;
	return length(fract(grid) - 0.5) * 1.4142 / hand_wobble(floor(grid));
}

// Mixes two palette colours the way light does, with the same result under every renderer:
// the Compatibility renderer (web builds) hands shaders sRGB colours, the others linear ones.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
vec3 to_srgb(vec3 c) {
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}
vec3 mix_tones(vec3 a, vec3 b, float amount) {
	return to_srgb(mix(to_linear(a), to_linear(b), amount));
}
// That renderer also adds a shadow-casting sun in a second pass, where shadow + (lit - shadow)
// does not add up to lit. So nothing is emitted there and light() paints the whole colour.
#define TOON_EMISSION vec3(0.0)
#else
vec3 mix_tones(vec3 a, vec3 b, float amount) {
	return mix(a, b, amount);
}
#define TOON_EMISSION toon_shadow_tone
#endif

// A macro because Godot only allows varyings to be written inside fragment() itself.
#define TOON_SURFACE(colour) \
	toon_lit_tone = colour; \
	toon_shadow_tone = mix_tones(colour, shade_color, shade_amount); \
	toon_dot = halftone_distance(FRAGCOORD.xy, halftone_size * VIEWPORT_SIZE.y / REFERENCE_HEIGHT); \
	ALBEDO = vec3(1.0); \
	EMISSION = TOON_EMISSION; \
	ROUGHNESS = 1.0

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float facing = dot(NORMAL, LIGHT);
		// Cast shadows are hard-edged and count as "just past the terminator" so they get dots too.
		float sun = step(0.5, ATTENUATION);
		float depth = max(band_threshold - facing, (1.0 - sun) * halftone_reach * 0.72);
		float in_light = step(depth, 0.0);
		// Dots of the lit colour that shrink the deeper we go into the shadow.
		float dot_radius = 0.85 * clamp(1.0 - depth / max(halftone_reach, 0.001), 0.0, 1.0);
		float band = max(in_light, step(toon_dot, dot_radius));
		float gloss = dot(NORMAL, normalize(LIGHT + VIEW));
		float highlight = step(1.0 - specular_size, gloss) * in_light * step(0.001, specular_size);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		DIFFUSE_LIGHT += to_linear(mix(mix(toon_shadow_tone, toon_lit_tone, band), specular_color, highlight));
#else
		DIFFUSE_LIGHT += (toon_lit_tone - toon_shadow_tone) * band;
		SPECULAR_LIGHT += (specular_color - toon_lit_tone) * highlight;
#endif
	}
}
