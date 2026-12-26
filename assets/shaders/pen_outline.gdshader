shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
stencil_mode write, write_depth_fail, compare_always, 1;
// Ink outline for pens. Same as outline.gdshader, but also marks every pixel the pen
// covers in the stencil buffer, so pen_halo.gdshader can draw around it and never on it.

#include "res://assets/shaders/outline_common.gdshaderinc"
