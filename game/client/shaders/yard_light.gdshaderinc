// The light of the yard, worked out by the shaders themselves.
//
// Every shader that includes this is `unshaded` for the engine. With the
// engine's own lighting each of them makes the browser build two large
// programs first, with every kind of lamp, shadow and probe compiled in.
// On Windows that takes about half a second apiece on a fast computer and
// several on a slow one, and they are thrown away for a small program
// right after. It froze the start for seconds and stalled the match
// whenever a new kind of surface came into view.
//
// Three things make up the light:
//   the sun    worked out here, with its shadows read from a picture of the
//              yard taken from the sun's side (see SunShadow)
//   soft light from the sky and from lit things around, worked out before
//              for every spot of the air (see YardLight)
//   mirrored   surroundings on whatever is smooth, from one picture of the
//              yard and its sky, blurred for rougher surfaces
//
// Stage sets all of it for every shader at once. Light is linear: a value of
// one on a white surface is a little brighter than a white wall in a photo.

// Towards the sun, in the world, and its light on a surface that faces it.
global uniform vec3 yard_sun_dir;
global uniform vec3 yard_sun;
// Soft light in the air: a box of cells with its corner and size in the
// world. First colour (its square root, over AIR_RANGE) and open sky, then
// the way it comes from.
global uniform sampler3D yard_air_light : filter_linear, repeat_disable;
global uniform sampler3D yard_air_way : filter_linear, repeat_disable;
global uniform vec3 yard_air_corner;
global uniform vec3 yard_air_size;
// What shiny things mirror (its square root, over AROUND_RANGE).
global uniform samplerCube yard_around : filter_linear_mipmap;
// How high the first thing stands that a ray of the sun meets, for every
// ray: in red and green, over the span of heights in `yard_shade_span`.
global uniform sampler2D yard_shade_tex : filter_nearest, repeat_disable;
global uniform vec3 yard_shade_right;
global uniform vec3 yard_shade_up;
global uniform vec2 yard_shade_half;
// Lowest height and span; a span of nought means there are no shadows.
global uniform vec2 yard_shade_span;
// What the side at this screen sees of the yard, white where it does (see
// FogView), and one over the size of the yard, nought when all lies open.
global uniform sampler2D yard_fog_tex : filter_linear, repeat_disable;
global uniform vec2 yard_fog_scale;
// Soft noise that tiles. The ground has it as a texture of its own already.
#ifndef YARD_DUST_TEX
global uniform sampler2D yard_dust_tex : filter_linear_mipmap, repeat_enable;
#define YARD_DUST_TEX yard_dust_tex
#endif

const float AIR_RANGE = 1.5;
const float AROUND_RANGE = 3.0;
const float AROUND_STEPS = 5.0;

// Makes sky and sun stronger for one material and takes it out of the yard,
// as the pictures on the buttons do: y above nought is the strength of the
// sun, x that of an even soft light instead of the yard's.
uniform vec3 booth = vec3(0.0);

// Painted colour to linear light, as the engine converts it.
vec3 yard_to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// The way back. The engine converts the colour a shader hands over with
// yard_to_linear, so this has to be its exact inverse, which has no short
// formula: a first guess (for dark colours from the square part of the
// curve, else from the usual curve of screens) and one step of Newton's
// method. That lands within a tenth of one of the 255 steps of a colour.
vec3 yard_from_linear(vec3 l) {
	l = max(l, vec3(0.0));
	vec3 dark = min((sqrt(l * 2.728684444 + 0.000156822) - 0.012522878) * 0.732953931, vec3(0.12));
	vec3 c = max(1.055 * pow(l, vec3(0.416666667)) - 0.055, dark);
	vec3 miss = yard_to_linear(c) - l;
	vec3 slope = c * (c * 0.915918033 + 1.364342222) + 0.012522878;
	return c - miss / slope;
}

// Light as it shows on the screen: a curve like that of film, which keeps
// some drawing in the brightest spots and lets the darkest sink to black.
// (Hejl and Burgess-Dawson's; it comes out ready for the screen.) The tool
// that develops the picture of the ground uses the same.
vec3 yard_show(vec3 l) {
	vec3 x = max(l * 0.62 - 0.004, vec3(0.0));
	return (x * (6.2 * x + 0.5)) / (x * (6.2 * x + 1.7) + 0.06);
}

// 1 in the sun, 0 in the shade, soft at the edge: nine places around the one
// asked for, weighted by how near they are. `n` is the normal; the place is
// taken a little off the surface so that it does not shade itself.
float yard_sunlit(vec3 p, vec3 n) {
	if (yard_shade_span.y <= 0.0) {
		return 1.0;
	}
	p += n * 0.10;
	vec2 size = vec2(textureSize(yard_shade_tex, 0));
	vec2 at = (vec2(dot(p, yard_shade_right), -dot(p, yard_shade_up)) / yard_shade_half * 0.5 + 0.5) * size;
	ivec2 mid = ivec2(floor(at));
	vec2 f = at - vec2(mid) - 0.5;
	vec3 wx = vec3(0.5 * (0.5 - f.x) * (0.5 - f.x), 0.75 - f.x * f.x, 0.5 * (0.5 + f.x) * (0.5 + f.x));
	vec3 wy = vec3(0.5 * (0.5 - f.y) * (0.5 - f.y), 0.75 - f.y * f.y, 0.5 * (0.5 + f.y) * (0.5 + f.y));
	const vec2 bytes = vec2(65280.0, 255.0) / 65535.0;
	float own = (p.y + 0.04 - yard_shade_span.x) / yard_shade_span.y;
	float sum = 0.0;
	for (int y = -1; y <= 1; y++) {
		vec3 h = vec3(
				dot(texelFetch(yard_shade_tex, mid + ivec2(-1, y), 0).rg, bytes),
				dot(texelFetch(yard_shade_tex, mid + ivec2(0, y), 0).rg, bytes),
				dot(texelFetch(yard_shade_tex, mid + ivec2(1, y), 0).rg, bytes));
		sum += dot(step(h, vec3(own)), wx) * wy[y + 1];
	}
	return sum;
}

// The same with a single reading, for corners.
float yard_sunlit_quick(vec3 p) {
	if (yard_shade_span.y <= 0.0) {
		return 1.0;
	}
	vec2 size = vec2(textureSize(yard_shade_tex, 0));
	vec2 at = (vec2(dot(p, yard_shade_right), -dot(p, yard_shade_up)) / yard_shade_half * 0.5 + 0.5) * size;
	float h = dot(texelFetch(yard_shade_tex, ivec2(at), 0).rg, vec2(65280.0, 255.0) / 65535.0);
	return step(h, (p.y + 0.15 - yard_shade_span.x) / yard_shade_span.y);
}

// The soft light on a surface with the normal `n` at a place in the world,
// and in the fourth part how much of the sky is open there.
vec4 yard_soft(vec3 p, vec3 n) {
	if (booth.y > 0.0) {
		return vec4(vec3(0.62, 0.68, 0.78) * booth.x * (0.75 + 0.25 * n.y + 0.2 * n.z), 0.7);
	}
	// Read a little in front of the surface: the cells inside a wall only
	// hold what their neighbours have.
	vec3 at = ((p + n * 0.8 - yard_air_corner) / yard_air_size).xzy;
	vec4 light = textureLod(yard_air_light, at, 0.0);
	vec3 way = textureLod(yard_air_way, at, 0.0).xyz * 2.0 - 1.0;
	// A side turned away from where the light comes from still gets some: it
	// bounces off everything around.
	return vec4(light.rgb * light.rgb * (AIR_RANGE * max(1.0 + dot(way, n), 0.4)), light.a);
}

// Everything together, as linear light on its way to the eye. `colour` is
// linear; `rough` and `metal` run from 0 to 1; `open` is how open the spot
// lies on its own model; `v` points to the eye; `lit` is 1 in the sun;
// `soft` is what yard_soft gives for the spot.
vec3 yard_shine_with(vec4 soft, vec3 colour, float rough, float metal, float open, vec3 n, vec3 v, float lit) {
	vec3 sun = yard_sun * (booth.y > 0.0 ? booth.y : 1.0) * lit;
	float nl = max(dot(n, yard_sun_dir), 0.0);
	float nv = max(dot(n, v), 0.05);
	vec3 h = normalize(v + yard_sun_dir);
	float nh = max(dot(n, h), 0.0);
	float lh = max(dot(yard_sun_dir, h), 0.0);
	float a = max(rough * rough, 0.01);
	float d = nh * nh * (a * a - 1.0) + 1.00001;
	float glint = min(a * a / (d * d * max(0.1, lh * lh) * (rough * 4.0 + 2.0)), 24.0);
	vec3 f0 = mix(vec3(0.04), colour, metal);
	// How much of what is around a surface mirrors, by its roughness and how
	// steeply one looks at it (Karis' short form).
	vec4 r = rough * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	float q = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
	vec2 mirror = vec2(-1.04, 1.04) * q + r.zw;
	vec3 around = textureLod(yard_around, reflect(-v, n), rough * AROUND_STEPS).rgb;
	around *= around * AROUND_RANGE;
	// A spot that sees little sky mirrors dark things.
	around *= min(open * 1.2, 1.0) * mix(0.25, 1.0, soft.a);
	vec3 dull = colour * (1.0 - metal);
	return dull * (sun * nl + soft.rgb * open) + f0 * glint * sun * nl * min(open * 1.5, 1.0) + around * (f0 * mirror.x + mirror.y);
}

vec3 yard_shine(vec3 colour, float rough, float metal, float open, vec3 p, vec3 n, vec3 v, float lit) {
	return yard_shine_with(yard_soft(p, n), colour, rough, metal, open, n, v, lit);
}

// Dust hangs over whatever nobody of one's side sees: what lies under it
// turns dull and dark, and billows drift across. `shown` is a colour as it
// goes to the screen; `keep` holds the dust off paint that has to be read.
vec3 yard_veil(vec3 shown, vec3 p, float keep) {
	if (yard_fog_scale.x <= 0.0 || booth.y > 0.0) {
		return shown;
	}
	float seen = textureLod(yard_fog_tex, p.xz * yard_fog_scale + 0.5, 0.0).r;
	if (seen > 0.90) {
		return shown;
	}
	float wide = textureLod(YARD_DUST_TEX, p.xz * 0.017 + vec2(TIME * 0.0090, TIME * 0.0035), 0.0).g;
	float small = textureLod(YARD_DUST_TEX, p.xz * 0.041 + vec2(TIME * -0.0110, TIME * 0.0080), 0.0).b;
	float billow = wide * 0.62 + small * 0.38;
	float veil = 1.0 - smoothstep(0.28, 0.62, seen + (billow - 0.5) * 0.45);
	float grey = dot(shown, vec3(0.30, 0.59, 0.11));
	vec3 dull = mix(shown, vec3(grey), 0.50) * vec3(0.50, 0.47, 0.45);
	vec3 dusty = mix(dull, vec3(0.55, 0.46, 0.35), 0.10 + 0.42 * smoothstep(0.40, 0.75, billow));
	return mix(shown, dusty, veil * (1.0 - keep));
}

// For plain matt things.
vec3 yard_matt(vec3 colour, vec3 p, vec3 n, float lit) {
	vec3 sun = yard_sun * (booth.y > 0.0 ? booth.y : 1.0) * lit;
	return colour * (sun * max(dot(n, yard_sun_dir), 0.0) + yard_soft(p, n).rgb);
}
