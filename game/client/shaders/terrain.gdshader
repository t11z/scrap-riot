shader_type spatial;
render_mode unshaded;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
// The browser lets a shader read 16 textures at most, and this one has 15.
#define YARD_DUST_TEX detail_tex
#include "yard_light.gdshaderinc"
// Ground of the yard. Lays earth, soil full of scrap, grass, sand and
// paving slabs over each other where the pictures of the map say so, lights
// it, and paints the colour of the owning gang along the inside of each
// sector's border.
//
// The ground textures were drawn by a path tracer from the direction of the
// game's camera (tools/ground/bake_tiles.py). Their colour holds what the
// ground looks like in even light, their alpha how much of the sun each spot
// gets, so stones and crumbs cast small shadows in the sun and none in the
// shade of a wall.

uniform sampler2D control_map : filter_linear, repeat_disable;
// Red: eight times the sector id plus four, read texel by texel. Green: distance to the border.
// Blue: how much scrap litters the ground.
uniform sampler2D sector_id_tex : filter_nearest, repeat_disable;
uniform sampler2D sector_dist_tex : filter_linear, repeat_disable;
// Two texels per sector. First: rgb is the owner's paint, a says how the
// sector is held (0 nobody, 1 supplied, about 0.5 cut off). Second: rgb is
// the owner's colour as the display shows it.
uniform sampler2D owner_tex : filter_nearest, repeat_disable;

uniform sampler2D earth_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D slab_tex : filter_linear_mipmap, repeat_enable;

// Metres one repeat of the ground textures covers.
const float TILE = 24.0;
// Edge of one paving slab. The slab texture lies on the diagonal and repeats
// after six slabs' diagonals, with 72 different slabs in it.
const float SLAB = 3.6;
const float SLAB_TILE = 30.547013;
// The alpha of the ground textures is the sunlight over this.
const float SUN_RANGE = 1.5;

// How far inside a sector's border its owner's line is painted.
uniform float border_line = 3.1;

uniform vec2 map_size = vec2(304.0, 224.0);
uniform vec2 play_half = vec2(120.0, 80.0);
// Radius of a yard that is no rectangle, otherwise zero.
uniform float play_round = 0.0;
// Per sector: where its flag stands (xy) and how far the ring around it
// reaches (z); and who is taking it (rgb) and how far they are (a, 0 to 1).
uniform vec4 flag_place[32];
uniform vec4 flag_take[32];
// Circles around troops and buildings: middle (xy), radius (z) and kind (w):
// 0 how far it sees, 1 how far it reaches, 2 the noise of a jammer, 3 where
// the power is out; plus 4 times the gang it belongs to.
uniform vec4 circles[12];
uniform int circle_count = 0;
uniform vec3 gang_paint[4];
// Sectors somebody looks into: colour as shown (rgb), and the sector plus how
// bright it is, below 1 (a).
uniform vec4 lights[3];
uniform int light_count = 0;

varying vec3 wpos;
varying vec3 v_normal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = NORMAL;
}

// A number between 0 and 1 for every cell, the same on every computer.
// TerrainView.cell_noise works it out too.
float cell_noise(ivec2 cell) {
	uint h = uint(cell.x) * 374761393u + uint(cell.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 65535u) / 65536.0;
}

void fragment() {
	vec2 uv = wpos.xz / map_size + 0.5;
	vec4 ctrl = texture(control_map, uv);
	vec3 sect = texture(sector_dist_tex, uv).rgb;
	vec3 fine = texture(detail_tex, wpos.xz * 0.11).rgb;
	vec3 coarse = texture(detail_tex, wpos.xz * 0.019 + vec2(0.31, 0.57)).rgb;
	float wobble = (fine.g - 0.5) * 0.5 + (coarse.r - 0.5) * 0.3;

	// Earth. Two different stretches of it take turns in ragged patches, so
	// that the repeat has no rhythm.
	vec2 at = wpos.xz / TILE;
	vec2 at_dx = dFdx(at);
	vec2 at_dy = dFdy(at);
	vec4 col = texture(earth_tex, at);
	vec4 other = texture(earth_tex, at + vec2(0.413, 0.271));
	col = mix(col, other, smoothstep(0.46, 0.54, coarse.b + (fine.b - 0.5) * 0.25));
	col.rgb *= 0.88 + 0.24 * coarse.g;
	float grain = col.a - 0.5;

	// Soil full of small scrap along everything that stands, and all over
	// the bank outside.
	float litter = smoothstep(0.34, 0.58, sect.b + wobble * 0.55 + grain * 0.35);
	if (litter > 0.0) {
		vec4 soil = textureGrad(soil_tex, at, at_dx, at_dy);
		soil.rgb *= 0.86 + 0.28 * coarse.b;
		col = mix(col, soil, litter);
	}

	// Grass comes up tuft by tuft: where little grows only the greenest
	// parts of the texture show.
	float grow = clamp(ctrl.b * 1.3 + wobble * 0.3, 0.0, 1.0);
	if (grow > 0.02) {
		vec4 grass = textureGrad(grass_tex, at, at_dx, at_dy);
		float leaf = (grass.g - grass.r) * 4.0;
		float bar = mix(0.80, -0.65, grow);
		grass.rgb *= 0.90 + 0.22 * coarse.b;
		col = mix(col, grass, smoothstep(bar - 0.22, bar + 0.22, leaf) * smoothstep(0.02, 0.14, grow));
	}

	// Sand on the roads, thinning out in crumbs at the edge.
	float road = smoothstep(0.40, 0.62, ctrl.r + wobble * 0.55 + grain * 0.40);
	if (road > 0.0) {
		vec4 sand = textureGrad(sand_tex, at, at_dx, at_dy);
		sand.rgb *= 0.90 + 0.16 * coarse.b;
		col = mix(col, sand, road);
	}

	// Paving: every slab is there whole or not at all, so the paved places
	// end in a ragged row of slabs. The grid lies on the diagonal, like
	// the buildings. Which of the 72 slabs lies where is drawn by lot.
	vec2 q = vec2(wpos.x + wpos.z, wpos.z - wpos.x) * (0.70710678 / SLAB);
	vec2 cell = floor(q);
	vec2 mid = (cell + 0.5) * SLAB * 0.70710678;
	vec2 mid_world = vec2(mid.x - mid.y, mid.x + mid.y);
	float paved = texture(control_map, mid_world / map_size + 0.5).g;
	ivec2 which = ivec2(cell);
	float chance = cell_noise(which);
	if (paved + (chance - 0.5) * 0.5 > 0.5) {
		vec2 jump = floor(vec2(cell_noise(which + 31), cell_noise(which + 57)) * 12.0) * SLAB * 0.70710678;
		vec2 slab_at = (wpos.xz + vec2(jump.x - jump.y, jump.x + jump.y)) / SLAB_TILE;
		float k = TILE / SLAB_TILE;
		vec4 slab = textureGrad(slab_tex, slab_at, at_dx * k, at_dy * k);
		slab.rgb *= 0.92 + 0.12 * coarse.g;
		// The joint around the paving fades into the ground.
		vec2 f = fract(q);
		float rim = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		col = mix(col, slab, smoothstep(0.0, 0.012, rim));
	}

	vec3 ground = yard_to_linear(col.rgb);
	// The yard is the stage: what lies beyond the bank sinks into dusk.
	float outside = play_round > 0.0 ? length(wpos.xz) - play_round : max(abs(wpos.x) - play_half.x, abs(wpos.z) - play_half.y);
	ground *= mix(1.0, 0.25, smoothstep(14.0, 80.0, outside));

	// Territory: the owner's colour, painted along the inside of the border.
	vec2 id_size = vec2(textureSize(sector_id_tex, 0));
	float id_raw = texelFetch(sector_id_tex, ivec2(uv * id_size), 0).r;
	float bright = dot(ground, vec3(0.3, 0.55, 0.15));
	vec3 glow = vec3(0.0);
	// How much of the paint has to show through the dust.
	float keep = 0.0;
	if (id_raw < 0.99 && uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
		int id = int(id_raw * 255.0) / 8;
		vec4 owner = texelFetch(owner_tex, ivec2(id, 0), 0);
		vec3 paint = yard_to_linear(owner.rgb);
		// A thin coat over the earth looks right in the gang's own colour.
		vec3 thin = yard_to_linear(texelFetch(owner_tex, ivec2(id, 1), 0).rgb);
		// Sprayed on the ground: its bumps and stones show through, and the
		// paint has worn off here and there.
		float worn = 0.55 + 0.9 * clamp(bright * 3.0, 0.0, 1.0);
		float dist = sect.g * 255.0 / 16.0 + (fine.r - 0.5) * 0.10;
		float line = smoothstep(border_line - 0.15, border_line + 0.05, dist) * (1.0 - smoothstep(border_line + 0.5, border_line + 0.7, dist));
		line *= smoothstep(0.10, 0.30, fine.b + grain * 0.5);
		float haze = (1.0 - smoothstep(border_line, border_line + 10.0, dist + wobble * 1.5)) * step(border_line, dist);
		float held = step(0.05, owner.a);
		// A sector that is cut off from its headquarters flickers.
		float cut = step(owner.a, 0.75) * held;
		float pulse = mix(1.0, 0.35 + 0.65 * abs(sin(TIME * 4.0)), cut);
		float part = held * pulse * 0.88 * line;
		float veil = held * pulse * (0.05 + 0.38 * haze * haze) * (1.0 - line);
		ground = mix(mix(ground, thin * worn, veil), paint * worn, part);
		glow = (paint * part + thin * veil) * 0.12;
		keep = part * 0.7;

		// The ring to stand in to take the flag, and the arc that fills
		// while someone does.
		vec4 place = flag_place[id];
		vec4 take = flag_take[id];
		vec2 off = wpos.xz - place.xy;
		float fr = length(off) / max(place.z, 0.001);
		if (fr < 1.1) {
			float dash = smoothstep(0.46, 0.50, abs(fract(atan(off.y, off.x) * 6.366 + TIME * 0.12) - 0.5) * 2.0);
			float ring = smoothstep(0.035, 0.025, abs(fr - 0.97)) * dash * 0.60;
			vec3 ring_col = yard_to_linear(mix(vec3(1.0, 0.97, 0.9), owner.rgb, held * 0.6));
			ground = mix(ground, ring_col * worn, ring);
			if (take.a > 0.001) {
				vec3 take_col = yard_to_linear(take.rgb);
				float turn = atan(off.x, -off.y) / 6.2831853 + 0.5;
				float sweep = smoothstep(0.095, 0.080, abs(fr - 0.86)) * step(turn, take.a);
				float flood = step(fr, 0.80) * (0.10 + 0.08 * sin(TIME * 7.0));
				float arc = max(sweep, flood);
				ground = mix(ground, take_col * mix(1.0, worn, 0.6), arc);
				glow += take_col * arc * 0.25;
			}
		}
	}

	vec3 n = normalize(v_normal);
	float slope = max(dot(n, yard_sun_dir), 0.0) / yard_sun_dir.y;
	float lit = yard_sunlit(wpos, n);
	vec3 soft = yard_soft(wpos, n).rgb * mix(0.62, 1.0, ctrl.a);
	vec3 shown = yard_veil(yard_show(ground * (yard_sun * (col.a * SUN_RANGE * slope * lit) + soft) + glow), wpos, keep);
	if (light_count > 0 && id_raw < 0.99) {
		int here = int(id_raw * 255.0) / 8;
		float dist = sect.g * 255.0 / 16.0;
		for (int i = 0; i < light_count; i++) {
			if (int(lights[i].a) == here) {
				// Broad bands that sweep across, and a bright border.
				float band = smoothstep(0.30, 0.60, abs(fract((wpos.x + wpos.z) * 0.055 - TIME * 0.45) - 0.5) * 2.0);
				float edge = smoothstep(1.1, 0.8, dist) * smoothstep(0.1, 0.3, dist);
				shown = mix(shown, lights[i].rgb, fract(lights[i].a) * max(0.10 + 0.20 * band, edge * 0.9));
			}
		}
	}
	if (circle_count > 0) {
		// Circles of the same kind flow together: only the outline of all of
		// them shows. So the closest edge is what counts.
		vec4 near = vec4(1e6);
		vec4 of[4];
		of[0] = vec4(0.0);
		of[1] = vec4(0.0);
		of[2] = vec4(0.0);
		of[3] = vec4(0.0);
		for (int i = 0; i < circle_count; i++) {
			float off = distance(wpos.xz, circles[i].xy) - circles[i].z;
			int kind = int(circles[i].w + 0.5) % 4;
			if (kind == 0) {
				if (off < near.x) { near.x = off; of[0] = circles[i]; }
			} else if (kind == 1) {
				if (off < near.y) { near.y = off; of[1] = circles[i]; }
			} else if (kind == 2) {
				if (off < near.z) { near.z = off; of[2] = circles[i]; }
			} else {
				if (off < near.w) { near.w = off; of[3] = circles[i]; }
			}
		}
		if (near.z < 0.6) {
			// Rings of noise that roll outward, and a jagged edge.
			vec3 gang = gang_paint[int(of[2].w + 0.5) / 4];
			vec2 away = wpos.xz - of[2].xy;
			float turn = atan(away.y, away.x) / 6.2831853;
			float off = near.z + 0.5 * abs(fract(turn * 48.0) * 4.0 - 2.0) - 0.5;
			float edge = smoothstep(0.42, 0.24, abs(off));
			float roll = smoothstep(0.80, 1.0, fract((near.z + of[2].z) / 5.0 - TIME * 0.9)) * step(off, 0.0);
			shown = mix(shown, gang, max(edge * 0.85, roll * 0.22));
		}
		if (near.w < 1.0) {
			// Lightning runs around the edge and flickers over the ground.
			vec2 away = wpos.xz - of[3].xy;
			float turn = atan(away.y, away.x) / 6.2831853;
			float beat = floor(TIME * 15.0);
			float jag = abs(fract(turn * 32.0 + beat * 0.37) * 4.0 - 2.0) * 0.45 + abs(fract(turn * 87.0 - beat * 0.61) * 4.0 - 2.0) * 0.18 - 0.6;
			float flash = 0.6 + 0.4 * fract(sin(beat * 12.9898) * 43758.5453);
			float edge = smoothstep(0.30, 0.12, abs(near.w + jag));
			float halo = smoothstep(1.3, 0.0, abs(near.w + jag));
			shown = mix(shown, vec3(0.35, 0.80, 1.0), max(halo * 0.45 * flash, 0.10 * step(near.w, 0.0)));
			shown = mix(shown, vec3(1.0, 1.0, 0.90), edge * flash);
		}
		if (near.x < 0.4) {
			// Dashes of about the same length on every circle.
			vec2 away = wpos.xz - of[0].xy;
			float turn = atan(away.y, away.x) / 6.2831853;
			float dashes = max(floor(of[0].z * 2.4), 8.0);
			float dash = smoothstep(0.02, 0.06, abs(fract(turn * dashes + TIME * 0.15) - 0.5) - 0.17);
			shown = mix(shown, vec3(0.10, 0.08, 0.07), smoothstep(0.38, 0.24, abs(near.x)) * dash * 0.45);
			shown = mix(shown, vec3(1.0, 0.98, 0.92), smoothstep(0.24, 0.12, abs(near.x)) * dash * 0.85);
		}
		if (near.y < 0.4) {
			vec3 gang = gang_paint[int(of[1].w + 0.5) / 4];
			shown = mix(shown, vec3(0.10, 0.08, 0.07), smoothstep(0.38, 0.24, abs(near.y)) * 0.5);
			shown = mix(shown, gang, smoothstep(0.24, 0.12, abs(near.y)) * 0.95);
		}
	}
	ALBEDO = shown;
}
