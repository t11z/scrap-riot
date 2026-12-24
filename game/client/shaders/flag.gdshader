shader_type spatial;
render_mode cull_disabled, unshaded;
#include "yard_light.gdshaderinc"
#include "flag_wave.gdshaderinc"
// The cloth of a flag: canvas in the colour of its gang, patched, with the
// shape that stands for the gang and the face of the gang in it. One side
// is as good as the other, the paint has soaked through.

// See tools/assets/bake_flag.py for what each channel holds.
uniform sampler2D cloth_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 team_color : source_color = vec3(0.9, 0.5, 0.1);
uniform float symbol = 0.0;

const vec3 SAILCLOTH = vec3(0.93, 0.87, 0.74);
const vec3 INK = vec3(0.13, 0.09, 0.08);

varying vec3 v_pos;
varying vec3 v_way;
varying float v_lit;

// 0 disc, 1 diamond, 2 triangle, 3 square, as in ground_mark.gdshader.
float symbol_distance(vec2 p, float s) {
	if (s < 0.5) {
		return length(p);
	} else if (s < 1.5) {
		return (abs(p.x) + abs(p.y)) * 0.80;
	} else if (s < 2.5) {
		return max(abs(p.x) * 0.866 + p.y * 0.5, -p.y) * 1.25;
	}
	return max(abs(p.x), abs(p.y)) * 1.12;
}

// Where the face sits in each shape and how large it is (half its width).
vec3 face_place(float s) {
	if (s < 0.5) {
		return vec3(0.0, 0.02, 0.60);
	} else if (s < 1.5) {
		return vec3(0.0, 0.0, 0.56);
	} else if (s < 2.5) {
		return vec3(0.0, -0.22, 0.46);
	}
	return vec3(0.0, 0.0, 0.58);
}

void vertex() {
	vec3 p = flag_place(UV, TIME);
	vec3 along = flag_place(UV + vec2(0.02, 0.0), TIME) - p;
	vec3 down = flag_place(UV + vec2(0.0, 0.02), TIME) - p;
	VERTEX = p;
	v_pos = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	v_way = mat3(MODEL_MATRIX) * cross(down, along);
	v_lit = yard_sunlit_quick(v_pos);
}

void fragment() {
	vec4 cloth = texture(cloth_tex, UV, -0.5);
	if (cloth.a < 0.5) {
		discard;
	}
	vec3 col = team_color;
	float soft = 0.06;
	col = mix(col, team_color * 0.62, smoothstep(0.5 - 0.2, 0.5, cloth.b));
	col = mix(col, SAILCLOTH * 0.86, smoothstep(0.75, 0.9, cloth.b));
	// The shape, upright and as wide as high.
	vec2 p = vec2((UV.x - 0.5) * cloth_size.x / cloth_size.y, UV.y - 0.5) * 2.2;
	p.y = -p.y;
	float d = symbol_distance(vec2(p.x, -p.y), symbol);
	col = mix(col, INK, smoothstep(0.90, 0.90 - soft, d));
	col = mix(col, SAILCLOTH, smoothstep(0.80, 0.80 - soft, d));
	vec3 face = face_place(symbol);
	vec2 q = vec2(p.x - face.x, face.y - p.y) / face.z * 0.5 + 0.5;
	vec2 room = step(abs(q - 0.5), vec2(0.5));
	// Each gang has a quarter of the picture for its face.
	vec2 quarter = vec2(mod(floor(symbol + 0.5), 2.0), step(1.5, symbol));
	col = mix(col, INK, texture(cloth_tex, (q + quarter) * 0.5, -0.5).g * room.x * room.y);
	col *= 0.30 + 1.40 * cloth.r;

	vec3 n = normalize(v_way);
	vec3 v = CAMERA_POSITION_WORLD - v_pos;
	n = dot(n, v) < 0.0 ? -n : n;
	col = yard_to_linear(col);
	// The sun shines through the cloth where it falls on the other side.
	float through = max(-dot(n, yard_sun_dir), 0.0) * 1.15;
	ALBEDO = yard_show(yard_matt(col, v_pos, n, v_lit) + col * yard_sun * through * v_lit);
}
