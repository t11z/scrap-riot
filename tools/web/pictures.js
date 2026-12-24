// Fetches the files of the game and packs its pictures for the graphics card.
//
// A graphics card wants its textures in packed formats (BC7, BC5, BC1): a
// quarter of the memory and quicker to read. As files those are four to eight
// times as large as ordinary pictures of the same quality. So the browser
// fetches ordinary pictures (AVIF, made by tools/web/bake_pictures.py) and
// the graphics card packs them itself, in a few thousandths of a second each.
// What it packed is kept in the browser for the next start, for decoding all
// pictures takes a weak computer several seconds.
//
// This file runs as a worker, beside the page and the starting engine. Where
// a worker may not draw, the page loads it as an ordinary script instead.
//
// In:   { files: [{ name, parts: [{ url, bytes, unpacked }], zipped }], skip, version,
//         list: [{ name, url, bytes, kind, width, height, fill }] }
//         files   fetched first, with the whole line to themselves, for the
//                 engine can start with them while the pictures arrive.
//                 Handed on in one piece, unpacked if `zipped` (gzip). How
//                 many bytes such a part has then, `unpacked` says
//         list    the pictures. Kind is
//                 colour: red, green, blue above, the fourth channel below
//                         as grey, or not there at all and `fill` everywhere
//                 slope:  a direction, its x above, its y below
//                 pair:   two plain numbers, one above the other
//                 parts:  three plain numbers, one above the other
//         skip    how many of the largest levels to leave out (0: none)
//         version of this file: what another one packed is not used
// Out:  { got }                   so many more bytes have arrived (or fewer,
//                                 when a file has to be fetched again)
//       { file, data }            one of the files
//       { name, format, width, height, data }    one texture with all its levels
//       { done }                  that was all, the worker may go
//       { unable }                nothing can be drawn here
//       { failed, missing }       it cannot go on; missing: the server does
//                                 not have a file
'use strict';

(function () {
	const VERTEX = `#version 300 es
void main() {
	gl_Position = vec4(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0, 0.0, 1.0);
}`;

	const HEAD = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform sampler2D from;
`;

	// Puts the channels of a picture side by side. The picture arrives as the
	// browser decoded it: first row first.
	const COMPOSE = `${HEAD}
uniform ivec2 size;
uniform int kind;
uniform float fill;
out vec4 color;
void main() {
	ivec2 at = ivec2(gl_FragCoord.xy);
	vec4 first = texelFetch(from, at, 0);
	if (kind == 0) {
		color = vec4(first.rgb, fill >= 0.0 ? fill : texelFetch(from, at + ivec2(0, size.y), 0).g);
	} else if (kind == 3) {
		color = vec4(first.g, texelFetch(from, at + ivec2(0, size.y), 0).g, texelFetch(from, at + ivec2(0, size.y * 2), 0).g, 1.0);
	} else {
		vec2 xy = vec2(first.g, texelFetch(from, at + ivec2(0, size.y), 0).g);
		float z = 0.0;
		if (kind == 1) {
			vec2 slope = xy * 2.0 - 1.0;
			z = sqrt(max(1.0 - dot(slope, slope), 0.0)) * 0.5 + 0.5;
		}
		color = vec4(xy, z, 1.0);
	}
}`;

	// The next smaller level: the plain middle of four spots, as the engine
	// does it for the other builds of the game.
	const HALVE = `${HEAD}
uniform bool slope;
out vec4 color;
void main() {
	ivec2 last = textureSize(from, 0) - 1;
	ivec2 at = ivec2(gl_FragCoord.xy) * 2;
	vec4 sum = texelFetch(from, min(at, last), 0) + texelFetch(from, min(at + ivec2(1, 0), last), 0)
		+ texelFetch(from, min(at + ivec2(0, 1), last), 0) + texelFetch(from, min(at + ivec2(1, 1), last), 0);
	color = sum * 0.25;
	if (slope) {
		color.xyz = normalize(color.xyz * 2.0 - 1.0) * 0.5 + 0.5;
	}
}`;

	// The same picture a pixel or two wider or higher.
	const STRETCH = `${HEAD}
uniform ivec2 size;
out vec4 color;
void main() {
	ivec2 whole = textureSize(from, 0);
	vec2 at = gl_FragCoord.xy / vec2(size) * vec2(whole) - 0.5;
	ivec2 a = max(ivec2(floor(at)), ivec2(0));
	ivec2 b = min(ivec2(floor(at)) + 1, whole - 1);
	vec2 part = fract(at);
	color = mix(
		mix(texelFetch(from, a, 0), texelFetch(from, ivec2(b.x, a.y), 0), part.x),
		mix(texelFetch(from, ivec2(a.x, b.y), 0), texelFetch(from, b, 0), part.x), part.y);
}`;

	// Four by four spots become one block of 128 bits.
	const BLOCK = `${HEAD}
out uvec4 block;
vec4 spots[16];
void read_spots() {
	ivec2 last = textureSize(from, 0) - 1;
	ivec2 at = ivec2(gl_FragCoord.xy) * 4;
	for (int i = 0; i < 16; i++) {
		spots[i] = floor(texelFetch(from, min(at + ivec2(i & 3, i >> 2), last), 0) * 255.0 + 0.5);
	}
}
`;

	// BC5: two numbers, each with its own lowest and highest value per block
	// and eight steps between them.
	const BC5 = `${BLOCK}
uvec2 one(int c) {
	float low = 255.0;
	float high = 0.0;
	for (int i = 0; i < 16; i++) {
		float v = spots[i][c];
		low = min(low, v);
		high = max(high, v);
	}
	uvec2 bits = uvec2(uint(high) | (uint(low) << 8), 0u);
	if (high <= low) {
		return bits;
	}
	float scale = 7.0 / (high - low);
	for (int i = 0; i < 16; i++) {
		// Steps count down from the highest value; the block numbers them
		// 0 (highest), 2 to 7, 1 (lowest).
		uint step_down = uint(floor((high - spots[i][c]) * scale + 0.5));
		uint code = step_down == 0u ? 0u : (step_down == 7u ? 1u : step_down + 1u);
		int bit = 16 + i * 3;
		if (bit < 32) {
			bits.x |= code << bit;
			if (bit > 29) {
				bits.y |= code >> (32 - bit);
			}
		} else {
			bits.y |= code << (bit - 32);
		}
	}
	return bits;
}
void main() {
	read_spots();
	block = uvec4(one(0), one(1));
}`;

	// The line through the colours of a block that leaves least beside it.
	const LINE = `
vec4 middle;
vec4 along;
void find_line(vec4 use) {
	middle = vec4(0.0);
	for (int i = 0; i < 16; i++) {
		middle += spots[i];
	}
	middle *= 1.0 / 16.0;
	mat4 spread = mat4(0.0);
	for (int i = 0; i < 16; i++) {
		vec4 d = (spots[i] - middle) * use;
		spread += outerProduct(d, d);
	}
	vec4 own = vec4(spread[0][0], spread[1][1], spread[2][2], spread[3][3]);
	float top = max(max(own.x, own.y), max(own.z, own.w));
	along = own.x == top ? spread[0] : (own.y == top ? spread[1] : (own.z == top ? spread[2] : spread[3]));
	for (int k = 0; k < 5; k++) {
		vec4 s = abs(along);
		along = spread * (along / max(max(max(s.x, s.y), max(s.z, s.w)), 1e-6));
	}
	float size = length(along);
	along = size > 1e-6 ? along / size : vec4(0.0);
}
`;

	// BC1: three numbers on one line with four steps, 64 bits.
	const BC1 = `${BLOCK}${LINE}
uint pack565(vec3 c) {
	uvec3 q = uvec3(floor(clamp(c, 0.0, 255.0) * vec3(31.0, 63.0, 31.0) / 255.0 + 0.5));
	return (q.r << 11) | (q.g << 5) | q.b;
}
vec3 unpack565(uint v) {
	uvec3 q = uvec3(v >> 11, (v >> 5) & 63u, v & 31u);
	return vec3((q.r << 3) | (q.r >> 2), (q.g << 2) | (q.g >> 4), (q.b << 3) | (q.b >> 2));
}
uint codes;
float missed;
vec3 better0;
vec3 better1;
void choose(uint c0, uint c1) {
	vec3 a = unpack565(c0);
	vec3 b = unpack565(c1);
	vec3 way = b - a;
	float scale = 3.0 / max(dot(way, way), 1e-6);
	codes = 0u;
	missed = 0.0;
	float aa = 0.0, ab = 0.0, bb = 0.0;
	vec3 to_a = vec3(0.0), to_b = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		vec3 c = spots[i].rgb;
		float s = clamp(floor(dot(c - a, way) * scale + 0.5), 0.0, 3.0);
		float w = s / 3.0;
		vec3 off = a + way * w - c;
		missed += dot(off, off);
		aa += (1.0 - w) * (1.0 - w);
		ab += w * (1.0 - w);
		bb += w * w;
		to_a += (1.0 - w) * c;
		to_b += w * c;
		uint code = s == 0.0 ? 0u : (s == 3.0 ? 1u : uint(s) + 1u);
		codes |= code << (i * 2);
	}
	float det = aa * bb - ab * ab;
	better0 = det > 1e-3 ? (to_a * bb - to_b * ab) / det : a;
	better1 = det > 1e-3 ? (to_b * aa - to_a * ab) / det : b;
}
void main() {
	read_spots();
	find_line(vec4(1.0, 1.0, 1.0, 0.0));
	float low = 1e9;
	float high = -1e9;
	for (int i = 0; i < 16; i++) {
		float t = dot(spots[i] - middle, along);
		low = min(low, t);
		high = max(high, t);
	}
	uint c0 = pack565((middle + along * high).rgb);
	uint c1 = pack565((middle + along * low).rgb);
	choose(c0, c1);
	uint best0 = c0, best1 = c1, best = codes;
	float least = missed;
	c0 = pack565(better0);
	c1 = pack565(better1);
	choose(c0, c1);
	if (missed < least) {
		best0 = c0;
		best1 = c1;
		best = codes;
	}
	// Four steps only while the first colour is the larger number.
	if (best0 < best1) {
		uint t = best0;
		best0 = best1;
		best1 = t;
		best ^= 0x55555555u;
	} else if (best0 == best1) {
		best = 0u;
	}
	block = uvec4(best0 | (best1 << 16), best, 0u, 0u);
}`;

	// BC7. Of its eight modes two are used: mode 6 puts all four channels on
	// one line with sixteen steps, mode 5 gives the fourth channel steps of
	// its own and leaves four for the colours. Whichever misses less is taken.
	const BC7 = `${BLOCK}${LINE}
float missed;
vec4 end0;
vec4 end1;
vec4 better0;
vec4 better1;

// An end of the line as mode 6 can hold it: seven bits a channel and one
// more that all four share.
vec4 hold6(vec4 e) {
	e = clamp(e, 0.0, 255.0);
	vec4 even = clamp(floor(e * 0.5 + 0.5), 0.0, 127.0) * 2.0;
	vec4 odd = clamp(floor((e - 1.0) * 0.5 + 0.5), 0.0, 127.0) * 2.0 + 1.0;
	vec4 off_even = even - e;
	vec4 off_odd = odd - e;
	// A fourth channel that is empty or full stays so.
	if (e.a > 254.5) {
		return odd;
	}
	if (e.a < 0.5) {
		return even;
	}
	return dot(off_even, off_even) <= dot(off_odd, off_odd) ? even : odd;
}
// The sixteen steps are 0, 4, 9, 13, 17, 21, 26, 30, 34, ... 64.
float step6(float s) {
	return floor(s * (64.0 / 15.0) + 0.5);
}
void try6(vec4 a, vec4 b) {
	end0 = hold6(a);
	end1 = hold6(b);
	vec4 way = end1 - end0;
	float scale = 15.0 / max(dot(way, way), 1e-6);
	missed = 0.0;
	float aa = 0.0, ab = 0.0, bb = 0.0;
	vec4 to_a = vec4(0.0), to_b = vec4(0.0);
	for (int i = 0; i < 16; i++) {
		float s = clamp(floor(dot(spots[i] - end0, way) * scale + 0.5), 0.0, 15.0);
		float w = step6(s) / 64.0;
		vec4 off = floor(end0 + way * w + 0.5) - spots[i];
		missed += dot(off, off);
		aa += (1.0 - w) * (1.0 - w);
		ab += w * (1.0 - w);
		bb += w * w;
		to_a += (1.0 - w) * spots[i];
		to_b += w * spots[i];
	}
	float det = aa * bb - ab * ab;
	better0 = det > 1e-3 ? (to_a * bb - to_b * ab) / det : a;
	better1 = det > 1e-3 ? (to_b * aa - to_a * ab) / det : b;
}
uvec4 write6(vec4 a, vec4 b) {
	vec4 way = b - a;
	float scale = 15.0 / max(dot(way, way), 1e-6);
	// The first spot has to lie in the lower half of the steps.
	if (floor(dot(spots[0] - a, way) * scale + 0.5) > 7.0) {
		vec4 t = a;
		a = b;
		b = t;
		way = -way;
	}
	uvec4 e0 = uvec4(a);
	uvec4 e1 = uvec4(b);
	uvec4 h0 = e0 >> 1;
	uvec4 h1 = e1 >> 1;
	uvec4 bits;
	bits.x = 64u | (h0.r << 7) | (h1.r << 14) | (h0.g << 21) | (h1.g << 28);
	bits.y = (h1.g >> 4) | (h0.b << 3) | (h1.b << 10) | (h0.a << 17) | (h1.a << 24) | (e0.r << 31);
	bits.z = e1.r & 1u;
	bits.w = 0u;
	for (int i = 0; i < 16; i++) {
		uint s = uint(clamp(floor(dot(spots[i] - a, way) * scale + 0.5), 0.0, i == 0 ? 7.0 : 15.0));
		if (i == 0) {
			bits.z |= s << 1;
		} else if (i < 8) {
			bits.z |= s << (i * 4);
		} else {
			bits.w |= s << (i * 4 - 32);
		}
	}
	return bits;
}

vec3 hold5(vec3 e) {
	vec3 q = floor(clamp(e, 0.0, 255.0) * (127.0 / 255.0) + 0.5);
	return q * 2.0 + floor(q / 64.0);
}
float step5(float s) {
	return s < 0.5 ? 0.0 : (s < 1.5 ? 21.0 : (s < 2.5 ? 43.0 : 64.0));
}
void try5(vec3 a, vec3 b, float low, float high) {
	end0 = vec4(hold5(a), low);
	end1 = vec4(hold5(b), high);
	vec4 way = end1 - end0;
	float scale = 3.0 / max(dot(way.rgb, way.rgb), 1e-6);
	float scale_a = 3.0 / max(way.a, 1e-6);
	missed = 0.0;
	float aa = 0.0, ab = 0.0, bb = 0.0;
	vec3 to_a = vec3(0.0), to_b = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		vec4 c = spots[i];
		float w = step5(clamp(floor(dot(c.rgb - end0.rgb, way.rgb) * scale + 0.5), 0.0, 3.0)) / 64.0;
		float v = step5(clamp(floor((c.a - low) * scale_a + 0.5), 0.0, 3.0)) / 64.0;
		vec4 off = floor(end0 + way * vec4(w, w, w, v) + 0.5) - c;
		missed += dot(off, off);
		aa += (1.0 - w) * (1.0 - w);
		ab += w * (1.0 - w);
		bb += w * w;
		to_a += (1.0 - w) * c.rgb;
		to_b += w * c.rgb;
	}
	float det = aa * bb - ab * ab;
	better0.rgb = det > 1e-3 ? (to_a * bb - to_b * ab) / det : a;
	better1.rgb = det > 1e-3 ? (to_b * aa - to_a * ab) / det : b;
}
uvec4 write5(vec4 a, vec4 b) {
	vec4 way = b - a;
	float scale = 3.0 / max(dot(way.rgb, way.rgb), 1e-6);
	float scale_a = 3.0 / max(abs(way.a), 1e-6) * sign(way.a);
	if (floor(dot(spots[0].rgb - a.rgb, way.rgb) * scale + 0.5) > 1.0) {
		vec3 t = a.rgb;
		a.rgb = b.rgb;
		b.rgb = t;
		way.rgb = -way.rgb;
	}
	if (floor((spots[0].a - a.a) * scale_a + 0.5) > 1.0) {
		float t = a.a;
		a.a = b.a;
		b.a = t;
		scale_a = -scale_a;
	}
	uvec4 e0 = uvec4(a);
	uvec4 e1 = uvec4(b);
	uvec3 h0 = e0.rgb >> 1;
	uvec3 h1 = e1.rgb >> 1;
	uvec4 bits;
	bits.x = 32u | (h0.r << 8) | (h1.r << 15) | (h0.g << 22) | (h1.g << 29);
	bits.y = (h1.g >> 3) | (h0.b << 4) | (h1.b << 11) | (e0.a << 18) | (e1.a << 26);
	bits.z = e1.a >> 6;
	bits.w = 0u;
	for (int i = 0; i < 16; i++) {
		float top = i == 0 ? 1.0 : 3.0;
		uint s = uint(clamp(floor(dot(spots[i].rgb - a.rgb, way.rgb) * scale + 0.5), 0.0, top));
		uint v = uint(clamp(floor((spots[i].a - a.a) * scale_a + 0.5), 0.0, top));
		if (i == 0) {
			bits.z |= s << 2;
			bits.w |= v << 1;
		} else {
			bits.z |= s << (i * 2 + 1);
			bits.w |= v << (i * 2);
			if (i == 15) {
				bits.w |= s >> 1;
			}
		}
	}
	return bits;
}

void main() {
	read_spots();
	float low_a = 255.0;
	float high_a = 0.0;
	for (int i = 0; i < 16; i++) {
		low_a = min(low_a, spots[i].a);
		high_a = max(high_a, spots[i].a);
	}
	// Mode 6: from the ends of the line, then twice from the steps found.
	find_line(vec4(1.0));
	float low = 1e9;
	float high = -1e9;
	for (int i = 0; i < 16; i++) {
		float t = dot(spots[i] - middle, along);
		low = min(low, t);
		high = max(high, t);
	}
	vec4 best0 = vec4(0.0);
	vec4 best1 = vec4(0.0);
	float least = 1e12;
	better0 = middle + along * low;
	better1 = middle + along * high;
	for (int k = 0; k < 3; k++) {
		try6(better0, better1);
		if (missed < least) {
			least = missed;
			best0 = end0;
			best1 = end1;
		}
	}
	bool five = false;
	if (high_a > low_a) {
		find_line(vec4(1.0, 1.0, 1.0, 0.0));
		low = 1e9;
		high = -1e9;
		for (int i = 0; i < 16; i++) {
			float t = dot(spots[i].rgb - middle.rgb, along.rgb);
			low = min(low, t);
			high = max(high, t);
		}
		better0 = middle + along * low;
		better1 = middle + along * high;
		for (int k = 0; k < 2; k++) {
			try5(better0.rgb, better1.rgb, low_a, high_a);
			if (missed < least) {
				least = missed;
				best0 = end0;
				best1 = end1;
				five = true;
			}
		}
	}
	block = five ? write5(best0, best1) : write6(best0, best1);
}`;

	// For the test page.
	const COPY = `${HEAD}
out vec4 color;
void main() {
	color = texelFetch(from, ivec2(gl_FragCoord.xy), 0);
}`;

	const KINDS = {
		colour: { number: 0, tall: 2, format: 'BC7', bytes: 16, shader: BC7 },
		slope: { number: 1, tall: 2, format: 'BC5', bytes: 16, shader: BC5 },
		pair: { number: 2, tall: 2, format: 'BC5', bytes: 16, shader: BC5 },
		parts: { number: 3, tall: 3, format: 'BC1', bytes: 8, shader: BC1 },
	};

	// The sizes of all levels of a texture, down to a single spot.
	function levels_of(width, height) {
		const levels = [];
		let w = width;
		let h = height;
		for (;;) {
			levels.push({ w, h, bw: Math.ceil(w / 4), bh: Math.ceil(h / 4) });
			if (w === 1 && h === 1) {
				return levels;
			}
			w = Math.max(w >> 1, 1);
			h = Math.max(h >> 1, 1);
		}
	}

	// The levels the game gets of a picture: all of them, or all without the
	// `skip` largest. The largest level of a packed texture has to be a
	// multiple of four wide and high, so what is left of a picture is
	// stretched to that.
	function levels_given(entry, skip) {
		if (skip === 0) {
			return levels_of(entry.width, entry.height);
		}
		const whole = (n) => Math.max(Math.round((n >> skip) / 4), 1) * 4;
		return levels_of(whole(entry.width), whole(entry.height));
	}

	class Packer {
		constructor(canvas) {
			const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false, desynchronized: true });
			if (!gl) {
				throw new Error('no WebGL 2');
			}
			this.gl = gl;
			this.programs = new Map();
			this.target = gl.createFramebuffer();
			this.bytes = gl.createBuffer();
			gl.bindVertexArray(gl.createVertexArray());
			gl.disable(gl.DITHER);
			gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
			gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
			gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
			// Cards without these formats get everything unpacked by the
			// engine, at four times the memory.
			this.native = !!(gl.getExtension('EXT_texture_compression_bptc') && gl.getExtension('EXT_texture_compression_rgtc')
				&& gl.getExtension('WEBGL_compressed_texture_s3tc'));
			this.patient = gl.getExtension('KHR_parallel_shader_compile');
		}

		// Has the driver build the programs, which takes a moment the first
		// time. Asking for one before it is there holds up everybody who
		// draws, the starting game too.
		async prepare(skip) {
			for (const source of [COMPOSE, HALVE, BC7, BC5, BC1, COPY]) {
				this.start(source);
			}
			if (skip > 0) {
				this.start(STRETCH);
			}
			if (!this.patient) {
				return;
			}
			const open = new Set([...this.programs.values()].map((p) => p.program));
			while (open.size > 0) {
				for (const program of open) {
					if (this.gl.getProgramParameter(program, this.patient.COMPLETION_STATUS_KHR)) {
						open.delete(program);
					}
				}
				if (open.size > 0) {
					await wait(8);
				}
			}
		}

		// Hands a program to the driver without waiting for it.
		start(source) {
			const gl = this.gl;
			const program = gl.createProgram();
			for (const [type, text] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, source]]) {
				const shader = gl.createShader(type);
				gl.shaderSource(shader, text);
				gl.compileShader(shader);
				gl.attachShader(program, shader);
			}
			gl.linkProgram(program);
			this.programs.set(source, { program, places: null });
		}

		use(source, values) {
			const gl = this.gl;
			const entry = this.programs.get(source);
			gl.useProgram(entry.program);
			if (!entry.places) {
				if (!gl.getProgramParameter(entry.program, gl.LINK_STATUS)) {
					const logs = gl.getAttachedShaders(entry.program).map((s) => gl.getShaderInfoLog(s)).join('\n');
					throw new Error(`cannot build a program: ${gl.getProgramInfoLog(entry.program)} ${logs}`);
				}
				entry.places = {};
				for (const name of ['from', 'size', 'kind', 'fill', 'slope']) {
					entry.places[name] = gl.getUniformLocation(entry.program, name);
				}
				gl.uniform1i(entry.places.from, 0);
			}
			for (const [name, v] of Object.entries(values || {})) {
				const place = entry.places[name];
				if (name === 'size') {
					gl.uniform2i(place, v[0], v[1]);
				} else if (name === 'fill') {
					gl.uniform1f(place, v);
				} else {
					gl.uniform1i(place, v);
				}
			}
		}

		texture(format, w, h) {
			const gl = this.gl;
			const t = gl.createTexture();
			gl.bindTexture(gl.TEXTURE_2D, t);
			gl.texStorage2D(gl.TEXTURE_2D, 1, format, w, h);
			gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
			gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
			return t;
		}

		draw(from, to, w, h) {
			const gl = this.gl;
			gl.bindTexture(gl.TEXTURE_2D, from);
			gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, to, 0);
			gl.viewport(0, 0, w, h);
			gl.drawArrays(gl.TRIANGLES, 0, 3);
		}

		// Packs one decoded picture and hands back all its levels in a row,
		// the way the engine keeps them.
		pack(entry, bitmap, skip) {
			const gl = this.gl;
			const kind = KINDS[entry.kind];
			const slope = entry.kind === 'slope';
			const levels = levels_given(entry, skip);
			gl.activeTexture(gl.TEXTURE0);
			gl.bindFramebuffer(gl.FRAMEBUFFER, this.target);

			const picture = this.texture(gl.RGBA8, bitmap.width, bitmap.height);
			gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, bitmap);
			let w = entry.width;
			let h = entry.height;
			let last = picture;
			// Draws the last one once more and lets go of it.
			const next = (width, height) => {
				const to = this.texture(gl.RGBA8, width, height);
				this.draw(last, to, width, height);
				gl.deleteTexture(last);
				last = to;
				w = width;
				h = height;
			};
			this.use(COMPOSE, { size: [w, h], kind: kind.number, fill: entry.fill === undefined ? -1 : entry.fill / 255 });
			next(w, h);
			this.use(HALVE, { slope });
			for (let i = 0; i < skip; i++) {
				next(w >> 1, h >> 1);
			}
			if (w !== levels[0].w || h !== levels[0].h) {
				this.use(STRETCH, { size: [levels[0].w, levels[0].h] });
				next(levels[0].w, levels[0].h);
				this.use(HALVE, { slope });
			}
			const steps = levels.map((l, i) => (i === 0 ? last : this.texture(gl.RGBA8, l.w, l.h)));
			for (let i = 1; i < levels.length; i++) {
				this.draw(steps[i - 1], steps[i], levels[i].w, levels[i].h);
			}

			const total = levels.reduce((sum, l) => sum + l.bw * l.bh, 0);
			gl.bindBuffer(gl.PIXEL_PACK_BUFFER, this.bytes);
			gl.bufferData(gl.PIXEL_PACK_BUFFER, total * 16, gl.STREAM_READ);
			this.use(kind.shader);
			const blocks = this.texture(gl.RGBA32UI, levels[0].bw, levels[0].bh);
			let at = 0;
			levels.forEach((l, i) => {
				this.draw(steps[i], blocks, l.bw, l.bh);
				gl.readPixels(0, 0, l.bw, l.bh, gl.RGBA_INTEGER, gl.UNSIGNED_INT, at);
				at += l.bw * l.bh * 16;
			});
			const out = new Uint32Array(total * 4);
			gl.getBufferSubData(gl.PIXEL_PACK_BUFFER, 0, out);
			gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null);
			gl.deleteTexture(blocks);
			steps.forEach((t) => gl.deleteTexture(t));
			const wrong = gl.getError();
			if (wrong) {
				throw new Error(`the graphics card says ${wrong} for ${entry.name}`);
			}
			let data = out;
			if (kind.bytes === 8) {
				// Only the first half of each block is in use.
				data = new Uint32Array(total * 2);
				for (let i = 0, k = 0; i < out.length; i += 4, k += 2) {
					data[k] = out[i];
					data[k + 1] = out[i + 1];
				}
			}
			return { name: entry.name, format: kind.format, width: levels[0].w, height: levels[0].h, data: data.buffer };
		}
	}

	// A picture comes out of the browser as it is stored: its fourth channel
	// not mixed into the colours, nothing adapted to the screen.
	const AS_STORED = { premultiplyAlpha: 'none', colorSpaceConversion: 'none' };
	// The browser decodes each picture on a core of its own. One core is left
	// to the starting engine, and decoded pictures are large (up to 34 MB).
	const DECODED_AT_ONCE = Math.min(Math.max((navigator.hardwareConcurrency || 4) - 1, 2), 6);
	// How many pictures are fetched at a time. Browsers open six lines to a
	// simple server; the starting engine wants one now and then.
	const LINES = 5;
	// How often in a row nothing at all may come: with the waits between
	// them that is a quarter of a minute without a line.
	const ATTEMPTS = 5;
	// Give up on a connection that brings nothing for this long.
	const SILENCE = 20000;

	function wait(ms) {
		return new Promise((go) => { setTimeout(go, ms); });
	}

	// Runs what it is given, never more than `places` at the same time.
	function queue(places) {
		const waiting = [];
		let busy = 0;
		function pump() {
			while (busy < places && waiting.length > 0) {
				busy += 1;
				waiting.shift()();
			}
		}
		return {
			async run(task) {
				await new Promise((go) => {
					waiting.push(go);
					pump();
				});
				try {
					return await task();
				} finally {
					busy -= 1;
					pump();
				}
			},
		};
	}

	// How a file packed with gzip begins.
	const GZIP = 0x1f;

	// Fetches a file whole and says how it gets on. When the line breaks off
	// it goes on from there, if the server can do that. A file the server
	// does not have is not asked for again.
	//
	// Some hosts notice that a file is packed and declare it, as itch.io does.
	// Then the browser unpacks it on the way, and more bytes come out here than
	// went over the line. What `arrived` hears are always those of the line.
	async function fetch_whole({ url, bytes, unpacked }, arrived) {
		let parts = [];
		let got = 0;
		let size = bytes;
		const take = (more) => {
			const before = Math.round(got / size * bytes);
			got += more;
			arrived(Math.round(got / size * bytes) - before);
		};
		for (let attempt = 1; ; attempt++) {
			const before = got;
			const stop = new AbortController();
			let alarm = setTimeout(() => stop.abort(), SILENCE);
			try {
				// Where the browser unpacks, there is no going on in the middle.
				const rest = got > 0 && size === bytes;
				const response = await fetch(url, { signal: stop.signal, headers: rest ? { Range: `bytes=${got}-` } : {} });
				if (!response.ok) {
					const error = new Error(`${url}: ${response.status}`);
					error.missing = response.status === 404 || response.status === 410;
					throw error;
				}
				if (got > 0 && response.status !== 206) {
					take(-got);
					parts = [];
				}
				const reader = response.body.getReader();
				for (;;) {
					const { done, value } = await reader.read();
					clearTimeout(alarm);
					if (done) {
						break;
					}
					alarm = setTimeout(() => stop.abort(), SILENCE);
					if (got === 0 && unpacked) {
						size = value[0] === GZIP ? bytes : unpacked;
					}
					parts.push(value);
					take(value.length);
				}
				if (got !== size) {
					throw new Error(`${url}: ${got} of ${size} bytes`);
				}
				return new Blob(parts);
			} catch (error) {
				clearTimeout(alarm);
				if (got > before) {
					attempt = 1;
				}
				if (error.missing || attempt >= ATTEMPTS || got > size) {
					throw error;
				}
				await wait(500 * 2 ** attempt);
			}
		}
	}

	// The textures packed on an earlier visit. Without permission or room
	// for them there is no shelf, and everything is packed anew each time.
	const SHELF = 'scrap-riot-textures';
	const ROOM = 1e9;

	async function open_shelf() {
		try {
			const { quota, usage } = await navigator.storage.estimate();
			return quota - usage > ROOM ? await caches.open(SHELF) : null;
		} catch (error) {
			return null;
		}
	}

	// Does the whole job. `give` gets what the head of this file lists under
	// Out.
	async function work(job, give) {
		const packer = await fetch_all(job, give);
		if (packer) {
			// Gives back what the graphics card holds for this.
			packer.gl.getExtension('WEBGL_lose_context')?.loseContext();
			give({ done: true });
		}
	}

	// Hands back the packer once everything is there, or nothing if there
	// is something wrong.
	async function fetch_all(job, give) {
		let packer;
		try {
			packer = new Packer(typeof OffscreenCanvas === 'undefined' ? document.createElement('canvas') : new OffscreenCanvas(4, 4));
		} catch (error) {
			give({ unable: String(error.message || error) });
			return null;
		}
		const skip = packer.native ? job.skip : Math.max(job.skip, 1);
		const arrived = (got) => give({ got });
		let over = false;
		function fail(name, error) {
			if (!over) {
				over = true;
				give({ failed: `${name}: ${error.message || error}`, missing: !!error.missing });
			}
		}

		const files = Promise.all(job.files.map(async (file) => {
			let whole = new Blob(await Promise.all(file.parts.map((part) => fetch_whole(part, arrived))));
			if (file.zipped && new Uint8Array(await whole.slice(0, 1).arrayBuffer())[0] === GZIP) {
				whole = new Response(whole.stream().pipeThrough(new DecompressionStream('gzip')));
			}
			const data = await whole.arrayBuffer();
			give({ file: file.name, data }, [data]);
		})).catch((error) => fail('game', error));

		// What lies on the shelf goes to the game as it is.
		const shelf = await open_shelf();
		const place = (entry) => new URL(`${entry.url}?packed=${job.version}&skip=${skip}`, self.location.href).href;
		async function from_shelf(entry) {
			const kind = KINDS[entry.kind];
			const levels = levels_given(entry, skip);
			try {
				const found = await shelf.match(place(entry));
				const data = found && await found.arrayBuffer();
				if (!data || data.byteLength !== levels.reduce((sum, l) => sum + l.bw * l.bh * kind.bytes, 0)) {
					return false;
				}
				give({ name: entry.name, format: kind.format, width: levels[0].w, height: levels[0].h, data }, [data]);
				arrived(entry.bytes);
				return true;
			} catch (error) {
				return false;
			}
		}
		const there = shelf ? await Promise.all(job.list.map(from_shelf)) : [];
		const rest = job.list.filter((entry, i) => !there[i]);
		if (rest.length === 0) {
			await files;
			return over ? null : packer;
		}

		// The others are fetched, decoded and packed.
		const ready = packer.prepare(skip);
		const lines = queue(LINES);
		const decoders = queue(DECODED_AT_ONCE);
		const kept = [];
		await Promise.all(rest.map(async (entry) => {
			try {
				await files;
				const file = await lines.run(() => (over ? null : fetch_whole(entry, arrived)));
				await ready;
				await decoders.run(async () => {
					if (over) {
						return;
					}
					const picture = await createImageBitmap(file, AS_STORED);
					const packed = packer.pack(entry, picture, skip);
					picture.close();
					if (shelf) {
						kept.push(shelf.put(place(entry), new Response(packed.data)));
					}
					give(packed, [packed.data]);
				});
			} catch (error) {
				fail(entry.name, error);
			}
		}));

		// Whatever an update left behind goes. If something does not fit,
		// the next visit packs it again.
		if (shelf) {
			await Promise.allSettled(kept);
			const wanted = new Set(job.list.map(place));
			for (const request of await shelf.keys().catch(() => [])) {
				if (!wanted.has(request.url)) {
					await shelf.delete(request).catch(() => {});
				}
			}
		}
		return over ? null : packer;
	}

	self.ScrapRiotPacker = { Packer, KINDS, levels_of, work, sources: { COMPOSE, HALVE, COPY } };

	if (typeof document === 'undefined') {
		self.onmessage = (event) => work(event.data, (message, hand_over) => self.postMessage(message, hand_over || []));
	}
}());
