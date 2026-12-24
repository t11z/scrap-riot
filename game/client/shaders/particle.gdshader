shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// Effects as quads that face the camera, all of them in one MultiMesh.
//
// COLOR (per instance): colour and strength.
// INSTANCE_CUSTOM: x kind, y turn in radians, z phase of a tumble, or the
// number that makes each puff another shape.
//   kind 0  star          3  spark
//        1  puff          4  stone
//        2  confetti      5  can
//        6  wave of noise 7  bubble

global uniform vec3 yard_sun_dir;

varying vec4 v_custom;
// Towards the sun, as the turned quad sees it: right, down, to the viewer.
varying vec3 v_sun;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = INSTANCE_CUSTOM.y;
	vec2 corner = vec2(VERTEX.x * cos(a) - VERTEX.y * sin(a), VERTEX.x * sin(a) + VERTEX.y * cos(a)) * s;
	vec3 sun = mat3(VIEW_MATRIX) * yard_sun_dir;
	v_sun = vec3(sun.x * cos(a) + sun.y * sin(a), sun.x * sin(a) - sun.y * cos(a), sun.z);
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	POSITION = PROJECTION_MATRIX * (centre + vec4(corner, 0.0, 0.0));
}

// Distance to the edge of a five-pointed star along the ray to p, as a
// radius: 1 at the tips, `inner` in the notches.
float star_radius(vec2 p, float inner) {
	float sector = 1.2566371;  // 72 degrees
	float ang = atan(p.x, p.y);
	float t = abs(fract(ang / sector + 0.5) - 0.5) * sector;
	float half_sector = 0.6283185;
	return inner * sin(half_sector) / (sin(t) + inner * sin(half_sector - t));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float kind = v_custom.x;
	// Colours come from code as they should look on screen.
	vec3 col = COLOR.rgb;
	float alpha = 0.0;
	if (kind < 0.5) {
		float edge = star_radius(p, 0.46) * 0.96;
		alpha = smoothstep(edge, edge - 0.10, r);
		// A paler heart makes it read as a twinkle.
		col = mix(col, vec3(1.0), smoothstep(0.55, 0.0, r / max(edge, 0.001)) * 0.7);
	} else if (kind < 1.5) {
		// Smoke or dust: a heap of lumps, one in the middle and five around,
		// that bulge towards the viewer, run into each other and are lit by
		// the sun.
		float seed = v_custom.z;
		float bulge = 0.0;
		vec3 n = vec3(0.0, 0.0, 0.001);
		for (int i = 0; i < 6; i++) {
			float k = float(i);
			float turn = k * 1.2566371 + seed;
			vec2 off = p - vec2(cos(turn), sin(turn)) * (i == 0 ? 0.0 : 0.47 + 0.09 * sin(k * 7.3 + seed * 3.0));
			float wide = i == 0 ? 0.58 : 0.36 + 0.09 * sin(k * 4.7 + seed * 5.0);
			float up = wide * wide - dot(off, off);
			if (up > 0.0) {
				float high = sqrt(up);
				bulge = max(bulge, up);
				n += vec3(off, high) * (exp(high * 11.0) / wide);
			}
		}
		n = normalize(n);
		// It does not pale as a whole: its rim is eaten away.
		float left = clamp(COLOR.a / 0.7, 0.0, 1.0);
		alpha = smoothstep(0.0, 0.09, bulge - (1.0 - left) * 0.24) * mix(1.25, 1.0, left);
		float light = smoothstep(-0.55, 0.85, dot(n, v_sun));
		col *= mix(vec3(0.58, 0.57, 0.66), vec3(1.14, 1.12, 1.07), light);
	} else if (kind < 2.5) {
		float squash = max(0.18, abs(cos(v_custom.z + TIME * 9.0)));
		vec2 q = vec2(p.x, p.y / squash);
		alpha = step(abs(q.x), 0.85) * step(abs(q.y), 0.55);
		col *= 0.75 + 0.25 * squash;
	} else if (kind < 3.5) {
		float d = min(abs(p.x) * 5.0 + abs(p.y), abs(p.y) * 5.0 + abs(p.x));
		alpha = 1.0 - smoothstep(0.35, 1.0, d);
		col = mix(col, vec3(1.0), 0.5);
	} else if (kind < 4.5) {
		// A stone: a ball with seven flat cuts, each lit as a whole.
		float around = atan(p.y, p.x);
		float cut = floor(around * 1.1140846 + 0.5) / 1.1140846;
		float edge = 0.80 / max(cos(around - cut), 0.5);
		alpha = smoothstep(edge, edge - 0.10, r);
		vec3 n = r < 0.42 ? vec3(0.12, -0.16, 0.98) : normalize(vec3(cos(cut), sin(cut), 0.62));
		col *= mix(vec3(0.42, 0.41, 0.48), vec3(1.30, 1.26, 1.16), smoothstep(-0.35, 0.95, dot(n, v_sun)));
	} else if (kind > 6.5) {
		// A soap bubble: a thin rim that shimmers, and the sun in it.
		float rim = smoothstep(0.66, 0.90, r) * smoothstep(1.0, 0.94, r);
		float glint = smoothstep(0.24, 0.10, distance(p, v_sun.xy * 0.55));
		vec3 shimmer = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + r * 9.0 + atan(p.y, p.x) * 2.0);
		col = mix(col, shimmer, 0.35);
		col = mix(col, vec3(1.0), glint);
		alpha = max(max(rim * 0.9, glint), step(r, 0.95) * 0.14);
	} else if (kind > 5.5) {
		// A wave of noise: two rings.
		float soft = fwidth(r) * 1.5;
		float outer = smoothstep(0.80 - soft, 0.80, r) * smoothstep(0.95, 0.95 - soft, r);
		float inner = smoothstep(0.48 - soft, 0.48, r) * smoothstep(0.57, 0.57 - soft, r);
		alpha = max(outer, inner * 0.6);
	} else {
		// A tin can seen a little from above its lid.
		const float WIDE = 0.56;
		const float LID = 0.19;
		float x = p.x / WIDE;
		float bow = sqrt(max(1.0 - x * x, 0.0));
		float soft = fwidth(p.x) * 1.2;
		float top = -0.68;
		alpha = smoothstep(WIDE, WIDE - soft, abs(p.x)) * smoothstep(top - LID * bow - soft, top - LID * bow, p.y)
				* smoothstep(0.68 + LID * bow, 0.68 + LID * bow - soft, p.y);
		// How far down its side, without the bow of the drawing.
		float down = p.y - LID * bow;
		const vec3 TIN = vec3(0.68, 0.71, 0.74);
		vec3 n = vec3(x, 0.0, bow);
		float label = smoothstep(-0.42 - soft, -0.42, down) * smoothstep(0.42 + soft, 0.42, down);
		float stripe = smoothstep(0.10 + soft, 0.10, abs(down)) * label;
		vec3 side = mix(TIN * (0.88 + 0.12 * sin(down * 70.0)), col, label);
		side = mix(side, vec3(0.98, 0.93, 0.80), stripe);
		if (p.y < top + LID * bow) {
			float ring = length(vec2(x, (p.y - top) / LID));
			side = TIN * (ring > 0.80 ? 1.12 : 0.90);
			n = vec3(0.0, -0.90, 0.44);
		}
		col = side * mix(vec3(0.50, 0.50, 0.58), vec3(1.18, 1.15, 1.08), smoothstep(-0.45, 0.95, dot(n, v_sun)));
	}
	ALBEDO = col;
	ALPHA = alpha * COLOR.a;
}
