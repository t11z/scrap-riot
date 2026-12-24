shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// Flat marks on the ground: the base of every troop with its health,
// selection rings and the shadows of figures. One quad per mark through a
// MultiMesh.
//
// COLOR (per instance): rgb colour, a strength.
// INSTANCE_CUSTOM: x kind of mark, y fill from 0 to 1, z symbol, w pulse time.
//   kind 0  soft shadow blob
//   kind 1  base of a troop in the shape of its gang; its ring is the
//           health of the troop (y is the part left), which goes out from
//           the front to the back and throbs when little is left
//   kind 2  selection ring around it
//   kind 4  ring that spreads and fades (y is its age from 0 to 1)

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

float symbol_distance(vec2 p, float symbol) {
	// 0 disc, 1 diamond, 2 triangle, 3 square: one shape per gang, so the
	// sides can be told apart without colour.
	if (symbol < 0.5) {
		return length(p);
	} else if (symbol < 1.5) {
		return (abs(p.x) + abs(p.y)) * 0.80;
	} else if (symbol < 2.5) {
		return max(abs(p.x) * 0.866 + p.y * 0.5, -p.y) * 1.25;
	}
	return max(abs(p.x), abs(p.y)) * 1.12;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float kind = v_custom.x;
	float alpha = 0.0;
	// Colours come from code as they should look on screen.
	vec3 col = COLOR.rgb;
	if (kind < 0.5) {
		alpha = (1.0 - smoothstep(0.35, 1.0, r)) * 0.55;
		col = vec3(0.006, 0.004, 0.003);
	} else if (kind < 1.5) {
		float d = symbol_distance(p, v_custom.z);
		float left = v_custom.y;
		// 0 in front, where the camera sees it best, 1 behind the figures.
		float back = abs(atan(p.x, p.y)) / 3.1415927;
		float on = smoothstep(-0.012, 0.012, back - (1.0 - left) * 1.03);
		vec3 lit = mix(col, vec3(1.0), 0.18 * smoothstep(0.2, -0.9, p.y));
		float alarm = smoothstep(0.42, 0.32, left) * (0.5 + 0.5 * sin(TIME * 8.0));
		lit = mix(lit, vec3(1.0, 0.22, 0.12), alarm * 0.8);
		vec3 gone = mix(col * 0.20, vec3(0.45, 0.05, 0.03), alarm * 0.7);
		float ring = smoothstep(1.0, 0.95, d) * smoothstep(0.62, 0.67, d);
		float core = smoothstep(0.93, 0.89, d) * smoothstep(0.69, 0.73, d);
		float glow = smoothstep(0.15, 0.66, d) * 0.34;
		alpha = mix(glow, 0.96, ring) * smoothstep(1.0, 0.95, d);
		col = mix(col, mix(vec3(0.09, 0.06, 0.05), mix(gone, lit, on), core), ring);
	} else if (kind < 2.5) {
		float wobble = 0.02 * sin(TIME * 6.0);
		float d = symbol_distance(p, v_custom.z);
		float ring = smoothstep(1.0, 0.97, d) * smoothstep(0.80 + wobble, 0.83 + wobble, d);
		float core = smoothstep(0.965, 0.94, d) * smoothstep(0.84 + wobble, 0.87 + wobble, d);
		alpha = ring * 0.95;
		col = mix(vec3(0.09, 0.06, 0.05), mix(col, vec3(1.0), 0.75), core);
	} else {
		float age = v_custom.y;
		float radius = mix(0.25, 0.95, age);
		alpha = smoothstep(0.07, 0.0, abs(r - radius)) * (1.0 - age);
	}
	ALBEDO = col;
	ALPHA = alpha * COLOR.a;
}
