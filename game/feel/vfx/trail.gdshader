shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Flat colour for launch ribbons.

uniform vec3 fill_color : source_color;

void fragment() {
	ALBEDO = fill_color;
}
