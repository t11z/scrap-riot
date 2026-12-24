// Cuts the game's music out of the generated pieces.
//
//   node tools/audio/build_music.mjs
//
// Reads assets/elevenlabs/music.json and writes game/assets/music: one Ogg
// Vorbis file for every part the music plays in the game (title, calm, wild)
// and pieces.json, which says where each of them goes round.
//
// A piece mostly keeps exact time from its first note on, so its loop is a
// number of whole bars of four beats:
//   take     the recording, below assets/elevenlabs
//   start    seconds into the recording at which its first bar begins
//   bpm      beats a minute
//   bars     after so many bars it starts over. Best where a phrase ends
//   entries  bars at which a phrase starts: there the band may come in
//   late     where the band has taken a breath: so many seconds a bar comes
//            later than the count says. Only for the bars named above
//   lufs     how loud the file is made
//
// Behind its last bar a file goes on with its own beginning for a moment, and
// the loop leads from inside that moment back to the same spot at the
// beginning. So the jump is between two equal places, and a decoder that
// starts a few samples early or late does no harm.
//
// For every piece it prints how well the music goes on over the jump: how
// alike the beginning is to what the recording itself plays there, and by how
// much the two beats are apart. Below 0.3 the recording plays something else
// there, which is fine at the end of a phrase; more than 15 ms apart is not.
//
// Needs ffmpeg on the path and Node 22 or newer.
import { spawnSync } from 'node:child_process';
import { mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SOURCES = join(ROOT, 'assets', 'elevenlabs');
const OUT = join(ROOT, 'game', 'assets', 'music');
const RATE = 48000;
// Seconds of its own beginning that a file has behind its last bar.
const OVERLAP = 0.1;
// What sounded before the jump is gone this many seconds around it.
const BLEND = 0.012;
// Vorbis quality 3 comes to about 112 kbit/s. The terms of the music service
// allow no more than 128.
const QUALITY = '3';

function stop(message) {
	console.error(`build_music: ${message}`);
	process.exit(1);
}

function ffmpeg(args, input) {
	const run = spawnSync('ffmpeg', ['-hide_banner', ...args], { input: input ?? '', maxBuffer: 1 << 28 });
	if (run.status !== 0) {
		stop(`ffmpeg ${args.join(' ')}\n${run.stderr}`);
	}
	return run;
}

const RAW = ['-f', 'f32le', '-ar', String(RATE), '-ac', '2'];

function decode(path) {
	const raw = ffmpeg(['-v', 'error', '-i', path, ...RAW, '-']).stdout;
	return new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.length));
}

function loudness(samples) {
	const said = String(ffmpeg(['-nostats', ...RAW, '-i', '-', '-af', 'ebur128', '-f', 'null', '-'], Buffer.from(samples.buffer)).stderr);
	return Number(/I:\s+(-?[\d.]+) LUFS\s+Threshold/.exec(said.slice(said.lastIndexOf('Summary')))[1]);
}

// How suddenly it gets louder, a thousand times a second.
function attacks(samples, from, seconds) {
	const step = RATE / 1000;
	const out = new Float32Array(Math.round(seconds * 1000));
	let before = 0;
	for (let i = 0; i < out.length; i++) {
		let sum = 0;
		for (let k = 0; k < step * 4; k++) {
			const at = 2 * (from + i * step + k);
			// The difference of neighbours leaves out the deep notes.
			const d = (samples[at] ?? 0) - (samples[at + 2] ?? 0);
			sum += d * d;
		}
		const level = Math.log(1e-7 + sum);
		out[i] = i === 0 ? 0 : Math.max(0, level - before);
		before = level;
	}
	return out;
}

// How alike two rows are, 1 being the same.
function alike(a, b, shift) {
	let ab = 0, aa = 0, bb = 0;
	const from = Math.max(0, -shift);
	const n = Math.min(a.length, b.length - Math.abs(shift));
	let ma = 0, mb = 0;
	for (let i = from; i < n; i++) {
		ma += a[i];
		mb += b[i + shift];
	}
	ma /= n - from;
	mb /= n - from;
	for (let i = from; i < n; i++) {
		const x = a[i] - ma;
		const y = b[i + shift] - mb;
		ab += x * y;
		aa += x * x;
		bb += y * y;
	}
	return ab / Math.sqrt(aa * bb || 1);
}

const pieces = {};
mkdirSync(OUT, { recursive: true });
for (const [name, about] of Object.entries(JSON.parse(readFileSync(join(SOURCES, 'music.json'), 'utf8')))) {
	const bar = 4 * 60 / about.bpm;
	const source = decode(join(SOURCES, about.take)).subarray(2 * Math.round((about.start ?? 0) * RATE));
	const at = (bars) => bars * bar + (about.late?.[bars] ?? 0);
	const turn = Math.round(at(about.bars) * RATE);
	const over = Math.round(OVERLAP * RATE);
	const blend = Math.round(BLEND * RATE);
	if (source.length / 2 < turn + blend) {
		stop(`${name}: the take is shorter than ${about.bars} bars`);
	}
	const cut = new Float32Array(2 * (turn + over));
	for (let i = 0; i < turn + over; i++) {
		const away = i - turn;
		const old = away <= -blend ? 1 : (away >= blend ? 0 : 0.5 - 0.5 * Math.sin(Math.PI * away / (2 * blend)));
		for (let c = 0; c < 2; c++) {
			cut[2 * i + c] = (old > 0 ? source[2 * i + c] * old : 0) + (away >= 0 ? source[2 * away + c] : 0);
		}
	}
	const was = loudness(cut);
	const gain = 10 ** ((about.lufs - was) / 20);
	let peak = 0;
	for (let i = 0; i < cut.length; i++) {
		cut[i] *= gain;
		peak = Math.max(peak, Math.abs(cut[i]));
	}
	if (peak > 0.95) {
		stop(`${name}: too loud at ${about.lufs} LUFS, its peaks would be cut off`);
	}
	const file = join(OUT, `${name}.ogg`);
	ffmpeg(['-y', '-v', 'error', ...RAW, '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', QUALITY, file], Buffer.from(cut.buffer));
	const seconds = (turn + over) / RATE;
	const kbit = statSync(file).size * 8 / seconds / 1000;
	if (kbit > 128) {
		stop(`${name}: ${kbit.toFixed(0)} kbit/s are more than the terms of the service allow`);
	}
	pieces[name] = {
		from: OVERLAP,
		to: Number(seconds.toFixed(6)),
		beat: Number((bar / 4).toFixed(6)),
		entries: about.entries.map((b) => Number(at(b).toFixed(6))),
	};
	const start = attacks(source, 0, 3);
	const there = attacks(source, turn - 0.05 * RATE, 3.1);
	let best = [-1, 0];
	for (let ms = -50; ms <= 50; ms++) {
		const fit = alike(start, there, 50 + ms);
		if (fit > best[0]) {
			best = [fit, ms];
		}
	}
	console.log(`${name}: ${about.bars} bars, ${(turn / RATE).toFixed(3)} s, ${was.toFixed(1)} -> ${about.lufs} LUFS, peak ${(20 * Math.log10(peak)).toFixed(1)} dB, ${kbit.toFixed(0)} kbit/s, ${(statSync(file).size / 1000).toFixed(0)} KB; over the jump ${best[0].toFixed(2)} alike, ${best[1]} ms apart`);
}
writeFileSync(join(OUT, 'pieces.json'), `${JSON.stringify(pieces, null, '\t')}\n`);
