shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never;
stencil_mode read, compare_not_equal, 1;
// Player-colour / active-pen ring around a pen's ink outline. Skips every pixel marked by
// pen_outline.gdshader, so only the clean silhouette is ringed.

#include "res://assets/shaders/outline_common.gdshaderinc"
