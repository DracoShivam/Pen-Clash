shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Hard flat ring on the table: coloured band with an ink rim that thins to nothing.

uniform vec3 band_color : source_color;
uniform vec3 ink_color : source_color;
uniform float thickness = 0.4;
uniform float rim = 0.07;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float inner = 1.0 - thickness;
	if (r > 1.0 || r < inner) {
		discard;
	}
	float ink_width = min(rim, thickness * 0.3);
	float band = step(inner + ink_width, r) * step(r, 1.0 - ink_width);
	ALBEDO = mix(ink_color, band_color, band);
}
