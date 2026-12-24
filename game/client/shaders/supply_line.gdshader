shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// The chains that supply the sectors: arrows sprayed on the ground (see
// SupplyLines).
//
// UV: metres along the strip, and -1 to 1 across it.
// UV2: number of the link, and how long the strip is.

// Colour of the gang, and what the link shows: 0 nothing, 1 and 2 arrows
// along the strip and against it, 3 a chain that is broken here.
uniform vec4 links[32];

// Metres from one arrow to the next.
const float EVERY = 2.6;

varying flat vec4 v_link;
varying flat float v_long;

void vertex() {
	v_link = links[int(UV2.x + 0.5)];
	v_long = UV2.y;
	if (v_link.a < 0.5) {
		VERTEX = vec3(0.0);
	} else {
		// A little towards the eye, so that no bump of the ground cuts it.
		VERTEX += normalize(CAMERA_POSITION_WORLD - VERTEX) * 0.25;
	}
}

void fragment() {
	float at = v_link.a > 1.5 && v_link.a < 2.5 ? v_long - UV.x : UV.x;
	float across = abs(UV.y);
	bool broken = v_link.a > 2.5;
	float run = broken ? at : at - TIME * 1.7;
	// An arrow head: two bars that meet in front.
	float saw = fract((run + across * 0.95) / EVERY) * EVERY;
	float head = smoothstep(0.0, 0.10, saw) * smoothstep(1.02, 0.92, saw) * smoothstep(1.0, 0.92, across);
	float core = smoothstep(0.14, 0.24, saw) * smoothstep(0.88, 0.78, saw) * smoothstep(0.86, 0.76, across);
	vec3 col = v_link.rgb;
	float alpha = 0.80;
	// It comes out of the ground at both ends.
	alpha *= smoothstep(0.0, 3.0, at) * smoothstep(0.0, 3.0, v_long - at);
	if (broken) {
		float blink = step(0.5, fract(TIME * 1.6));
		col = mix(vec3(0.90, 0.13, 0.08), vec3(1.0, 0.95, 0.85), blink);
		// The piece in the middle is gone.
		alpha *= smoothstep(1.6, 2.4, abs(at - v_long * 0.5));
	} else {
		// A light that runs along with what is carried.
		col = mix(col, vec3(1.0), 0.45 * smoothstep(0.75, 1.0, sin((at - TIME * 9.0) * 0.30)));
	}
	ALBEDO = mix(vec3(0.08, 0.06, 0.05), col, core);
	ALPHA = head * mix(0.6, 1.0, core) * alpha;
}
