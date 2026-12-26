shader_type spatial;
render_mode ambient_light_disabled;
// The battlefield. All graphics are painted from world-space XZ, so it works on a
// BoxMesh or CylinderMesh of any size centred on the origin with its top at y = 0.

/** Main table colour (ArenaDef.table_color). */
uniform vec3 base_color : source_color = vec3(0.957, 0.635, 0.349);
/** Emblem and centre line (ArenaDef.accent_color). */
uniform vec3 accent_color : source_color = vec3(0.18, 0.769, 0.714);
/** x = width, y = depth. Round tables: x = diameter. */
uniform vec2 table_size = vec2(7.0, 10.0);
/** true = circular table, false = rectangle. */
uniform bool round = false;

group_uniforms edge;
/** Width of the hazard-striped danger border in world units. */
uniform float hazard_width : hint_range(0.0, 1.5) = 0.48;
/** Length of one stripe pair in world units. */
uniform float hazard_period : hint_range(0.1, 2.0) = 0.62;
uniform vec3 hazard_color : source_color = vec3(1.0, 0.624, 0.11);
/** Used instead of hazard_color when the table itself is too close to it. */
uniform vec3 hazard_alternate : source_color = vec3(1.0, 0.882, 0.302);
uniform vec3 ink : source_color = vec3(0.078, 0.071, 0.122);
uniform vec3 paper : source_color = vec3(1.0, 0.969, 0.902);
/** Thickness of painted ink lines in world units. */
uniform float line_width : hint_range(0.01, 0.2) = 0.07;

group_uniforms emblem;
/** Centre ring radius as a fraction of the table's shorter side. */
uniform float emblem_scale : hint_range(0.05, 0.5) = 0.2;
/** Strength of the printed two-tone pattern on the play surface. */
uniform float print_strength : hint_range(0.0, 0.5) = 0.13;
group_uniforms;

#include "res://assets/shaders/toon_common.gdshaderinc"

// Colour distance under which stripes would melt into the table.
const float HAZARD_CLASH = 0.45;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Crisp 0..1 mask for "d is negative", anti-aliased over one pixel.
float fill(float d) {
	float w = max(fwidth(d), 0.0001);
	return clamp(0.5 - d / w, 0.0, 1.0);
}

// Distance to a five-pointed star outline (negative inside).
float star_distance(vec2 p, float radius) {
	const float SECTOR = 1.2566371;
	float a = mod(atan(p.x, -p.y) + SECTOR * 0.5, SECTOR) - SECTOR * 0.5;
	vec2 q = length(p) * vec2(cos(a), abs(sin(a)));
	vec2 outer = vec2(radius, 0.0);
	vec2 inner = radius * 0.48 * vec2(0.80902, 0.58779);
	vec2 side = inner - outer;
	vec2 rel = q - outer;
	return (side.y * rel.x - side.x * rel.y) / length(side);
}

vec3 paint_top(vec2 p) {
	vec2 half_size = 0.5 * table_size;
	vec2 from_edge = half_size - abs(p);
	float edge = round ? half_size.x - length(p) : min(from_edge.x, from_edge.y);
	float short_side = round ? table_size.x : min(table_size.x, table_size.y);

	// Printed surface: wide diagonal bands plus a dot field growing towards the edge.
	vec3 print_tone = mix(base_color, shade_color, print_strength);
	vec3 pale_tone = mix(base_color, paper, print_strength * 0.8);
	float diagonal = abs(fract((p.x + p.y) / 2.4) - 0.5) * 2.4 / 1.4142;
	vec3 colour = mix(base_color, pale_tone, fill(0.42 - diagonal));
	vec2 cell = fract(DOT_ROTATION * p / 0.14) - 0.5;
	float dot_size = 0.4 * (1.0 - smoothstep(hazard_width, short_side * 0.36, edge));
	colour = mix(colour, print_tone, fill((length(cell) - dot_size) * 0.14) * step(0.02, dot_size));

	// Centre line and emblem.
	float ring = length(p);
	float radius = short_side * emblem_scale;
	float centre_line = abs(p.y);
	colour = mix(colour, ink, fill(centre_line - line_width * 1.5));
	colour = mix(colour, accent_color, fill(centre_line - line_width * 0.6));
	colour = mix(colour, ink, fill(ring - radius - line_width));
	colour = mix(colour, accent_color, fill(ring - radius));
	colour = mix(colour, ink, fill(ring - radius * 0.8));
	colour = mix(colour, base_color, fill(ring - radius * 0.8 + line_width));
	float star = star_distance(p, radius * 0.86);
	colour = mix(colour, ink, fill(star - line_width * 0.9));
	colour = mix(colour, paper, fill(star));

	// Danger border: hazard stripes framed in ink.
	float along = round ? atan(p.y, p.x) * half_size.x : p.x + p.y;
	float slanted = round ? along + edge : along;
	float period = round ? 6.2831853 * half_size.x / max(floor(6.2831853 * half_size.x / hazard_period + 0.5), 1.0) : hazard_period;
	float stripe = (abs(fract(slanted / period) - 0.5) - 0.25) * period;
	vec3 warning = distance(base_color, hazard_color) < HAZARD_CLASH ? hazard_alternate : hazard_color;
	vec3 hazard = mix(warning, ink, fill(stripe));
	colour = mix(colour, ink, fill(edge - hazard_width - line_width));
	colour = mix(colour, hazard, fill(edge - hazard_width));
	colour = mix(colour, ink, fill(edge - line_width));
	return colour;
}

void fragment() {
	vec3 colour;
	if (world_normal.y > 0.5) {
		colour = paint_top(world_position.xz);
	} else {
		// Rim: accent band with an ink lip.
		colour = mix(accent_color, ink, fill(-world_position.y - line_width));
	}
	TOON_SURFACE(colour);
}
