shader_type spatial;
render_mode cull_back, unshaded, depth_draw_always;
#include "yard_light.gdshaderinc"
#include "figure_pose.gdshaderinc"
// Animals, their gear and their carts, drawn through a MultiMesh. Fur is
// soft at its edge and lets the light creep around it; gear is wood, cloth,
// paint and steel.
//
// Figures are solid, yet they are drawn among the see-through things, by
// writing ALPHA: that puts them after the shadows and rings on the ground,
// which would run over their feet otherwise (see UnitLayer.materials for
// the order).

// The way each corner faces in each frame (half and half around the
// middle), and in alpha how much of the light around reaches it.
uniform sampler2D vat_side : filter_nearest, repeat_disable;
// Colours; alpha is how much of a texel is paint of the gang.
uniform sampler2D albedo_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 gang_colors[4] : source_color;

varying float v_gang;
varying float v_flash;
// 1 on gear, 0 on fur.
varying float v_gear;
// 1 in the sun, 0 where the corner lies in the shadow of the yard.
varying float v_lit;
varying float v_open;
varying vec3 v_pos;
varying vec3 v_way;

void vertex() {
	vec3 way = NORMAL;
	v_open = 1.0;
	if (vat_enabled) {
		VERTEX = pose_read(vat_tex, UV2.x, INSTANCE_CUSTOM).xyz;
		vec4 side = pose_read(vat_side, UV2.x, INSTANCE_CUSTOM);
		way = side.xyz * 2.0 - 1.0;
		v_open = side.a;
	} else if (parts_enabled) {
		part_turn(UV2.x, INSTANCE_CUSTOM, VERTEX, way);
		v_open = UV2.y;
	}
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_way = mat3(MODEL_MATRIX) * way;
	v_lit = yard_sunlit_quick(v_pos);
	v_gear = parts_enabled ? 1.0 : UV2.y;
	v_gang = floor(INSTANCE_CUSTOM.w + 0.001);
	v_flash = fract(INSTANCE_CUSTOM.w + 0.001);
}

void fragment() {
	// A little sharper than the engine would take it: figures are small.
	vec4 tex = texture(albedo_tex, UV, -0.5);
	float top = max(max(tex.r, tex.g), tex.b);
	float low = min(min(tex.r, tex.g), tex.b);
	float paint = tex.a;
	vec3 gang = gang_colors[int(clamp(v_gang, 0.0, 3.0) + 0.5)];
	vec3 col = mix(tex.rgb, gang * (0.35 + 0.75 * top), paint);
	col = mix(col, vec3(1.0), v_flash);
	// Grey gear is bare steel, as on everything else in the yard (see
	// tools/assets/bake_maps.py).
	float steel = v_gear * (1.0 - paint) * smoothstep(0.26, 0.10, (top - low) / max(top, 0.02)) * smoothstep(0.22, 0.34, top);
	float rough = mix(mix(0.80, 0.62, v_gear), 0.48, steel);

	vec3 n = normalize(v_way);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_pos);
	vec4 soft = yard_soft(v_pos, n);
	// What hardly sees the sky hardly sees the sun either.
	float lit = v_lit * smoothstep(0.10, 0.50, v_open);
	vec3 linear = yard_to_linear(col);
	vec3 light = yard_shine_with(soft, linear, rough, steel * 0.7, v_open, n, v, lit);
	float fur = 1.0 - v_gear;
	float edge = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float nl = dot(n, yard_sun_dir);
	float around = max((nl + 0.35) / 1.35, 0.0) - max(nl, 0.0);
	vec3 sun = yard_sun * (booth.y > 0.0 ? booth.y : 1.0) * lit;
	light += linear * fur * (soft.rgb * v_open * edge * edge * 1.4 + sun * around);
	ALBEDO = yard_show(light + vec3(0.40, 0.36, 0.28) * v_flash);
	ALPHA = 1.0;
}
