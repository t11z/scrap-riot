// The shadow something throws in the sun: the thing itself once more, laid
// flat on the ground along the rays. It takes the light of the sun off the
// ground and leaves that of the sky, so it is as dark as the shadows of the
// buildings. Needs yard_light.gdshaderinc before it.
//
// A shader that uses this draws with
//   render_mode unshaded, blend_mul, cull_disabled, depth_draw_never;
//   stencil_mode read, write, compare_not_equal, 1;
// so that every spot is darkened once, however much lies over it.

// How far the shadow is moved towards the eye, in metres: it covers the
// small scrap that lies about on the ground, and nothing taller.
const float FLAT_OVER = 0.35;
// A ground neither light nor dark, to work out how much darker shade is.
const vec3 FLAT_GROUND = vec3(0.24, 0.20, 0.15);

// Where the ray of the sun through `p` meets the ground: a plane through
// `foot` that rises by `rise` per metre along x and z.
vec3 flat_spot(vec3 p, vec3 foot, vec2 rise) {
	float above = max(p.y - foot.y - dot(rise, p.xz - foot.xz), 0.0);
	return p - yard_sun_dir * (above / max(yard_sun_dir.y - dot(rise, yard_sun_dir.xz), 0.2));
}

// What the light of the ground at `p` is multiplied by in the shadow.
vec3 flat_shade(vec3 p, vec2 rise, float strength) {
	vec3 n = normalize(vec3(-rise.x, 1.0, -rise.y));
	vec3 soft = yard_soft(p, n).rgb;
	vec3 sunny = soft + yard_sun * max(dot(n, yard_sun_dir), 0.0);
	return mix(vec3(1.0), yard_show(FLAT_GROUND * soft) / max(yard_show(FLAT_GROUND * sunny), vec3(0.01)), strength);
}

// The place on the screen, a little in front of where it really is.
vec4 flat_position(vec3 p, vec3 eye, mat4 view, mat4 projection) {
	vec4 spot = projection * (view * vec4(p, 1.0));
	vec4 near = projection * (view * vec4(p + normalize(eye - p) * FLAT_OVER, 1.0));
	spot.z = near.z / near.w * spot.w;
	return spot;
}

// The factor for a pixel: none where the shadow of a building lies already.
vec3 flat_factor(vec3 p, vec3 shade) {
	return mix(vec3(1.0), shade, yard_sunlit(p, vec3(0.0, 1.0, 0.0)));
}
