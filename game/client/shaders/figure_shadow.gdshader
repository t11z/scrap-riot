shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never;
stencil_mode read, write, compare_not_equal, 1;
#include "yard_light.gdshaderinc"
#include "figure_pose.gdshaderinc"
#include "flat_shadow.gdshaderinc"
// The shadows of the figures.
//
// Per instance (COLOR): the rise of the ground per metre along x and z, how
// high above the ground the figure's origin is, and the strength.

varying vec3 v_pos;
varying vec3 v_shade;

void vertex() {
	vec3 at = VERTEX;
	if (vat_enabled) {
		at = pose_read(vat_tex, UV2.x, INSTANCE_CUSTOM).xyz;
	} else if (parts_enabled) {
		vec3 way = vec3(0.0);
		part_turn(UV2.x, INSTANCE_CUSTOM, at, way);
	}
	vec3 foot = MODEL_MATRIX[3].xyz - vec3(0.0, COLOR.b, 0.0);
	v_pos = flat_spot((MODEL_MATRIX * vec4(at, 1.0)).xyz, foot, COLOR.rg);
	v_shade = flat_shade(v_pos, COLOR.rg, COLOR.a);
	POSITION = flat_position(v_pos, CAMERA_POSITION_WORLD, VIEW_MATRIX, PROJECTION_MATRIX);
}

void fragment() {
	ALBEDO = flat_factor(v_pos, v_shade);
}
