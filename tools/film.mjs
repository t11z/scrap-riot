// Films a match: the game computes every picture in its own time, so the film
// runs at a full 60 pictures a second whatever the computer.
//
//   node tools/film.mjs OUT.mp4 SECONDS [options] -- GAME OPTIONS
//
//   --parts N          how many copies of the game work on it at the same time
//                      (default 6). Each plays the match from the beginning
//                      and shows its own stretch, see client/film_gate.gd
//   --size WxH         default 1920x1080
//   --crf N            how much H.264 may leave out, less is finer (default 20)
//   --keep             leave the parts lying in build/film
//
// For example five minutes of the computer against itself, seen from the side
// of the player, the view following what happens:
//
//   node tools/film.mjs build/match.mp4 330 -- --auto --bot --level=medium
//        --seed=276 --lang=de --follow
//
// Needs a graphics card, Godot (godot_console on the path, or its path in
// GODOT) and ffmpeg, and opens a window for each part, off the screen. The
// parts are there because the engine's AVI files end at 4 GB. In OGV, its other format, the
// ground gets coloured blocks in places.

import { spawn } from 'node:child_process';
import { createWriteStream, existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const FPS = 60;
const WORK = join(ROOT, 'build', 'film');

const args = process.argv.slice(2);
const split = args.indexOf('--');
const own = split < 0 ? args : args.slice(0, split);
const game = split < 0 ? [] : args.slice(split + 1);
const option = (name, otherwise) => {
	const at = own.indexOf(`--${name}`);
	return at < 0 ? otherwise : own[at + 1];
};
const [out, length] = own;
const seconds = Number(length);
if (!out || !(seconds > 0)) {
	console.error('node tools/film.mjs OUT.mp4 SECONDS [--parts N] [--size WxH] [--crf N] [--keep] -- GAME OPTIONS');
	process.exit(2);
}
const parts = Math.max(1, Number(option('parts', 6)));
const [width, height] = option('size', '1920x1080').split('x').map(Number);

function run(program, list, log) {
	return new Promise((done, failed) => {
		const child = spawn(program, list, { cwd: ROOT, stdio: ['ignore', 'pipe', 'pipe'] });
		const to = createWriteStream(log);
		child.stdout.pipe(to, { end: false });
		child.stderr.pipe(to, { end: false });
		child.on('error', failed);
		child.on('close', (code) => to.end(() => (code === 0 ? done() : failed(new Error(`${program} ended with ${code}, see ${log}`)))));
	});
}

// A copy that has shown its stretch is done; the last one plays to the end
// and brings the sound. A picture under the plain colour takes about half as
// long as one that is seen (15 against 32 ms at 1920x1080), so the stretches
// get shorter towards the end, for all copies to be done at the same time.
const HIDDEN = 0.45;
// Seconds that fit into one file for sure.
const MOST = 80;

function stretches(work) {
	const list = [0];
	while (list.length <= parts) list.push(list.at(-1) + Math.min(MOST, Math.max(0, work - HIDDEN * list.at(-1))));
	return list;
}

let least = 0;
let most = seconds;
if (stretches(most).at(-1) < seconds) throw new Error(`more parts are needed for ${seconds} s`);
for (let i = 0; i < 40; i++) {
	const middle = (least + most) / 2;
	if (stretches(middle).at(-1) < seconds) least = middle;
	else most = middle;
}
const borders = stretches(most).map((s, i) => (i === parts ? seconds : Math.round(s)));

mkdirSync(WORK, { recursive: true });
mkdirSync(dirname(resolve(out)), { recursive: true });
const begun = Date.now();
const jobs = [];
for (let i = 0; i < parts; i++) {
	const film = join(WORK, `part_${i}.avi`);
	const log = join(WORK, `part_${i}.log`);
	jobs.push({ film, log, from: borders[i], to: borders[i + 1] });
}
// The engine takes the size and the quality of a film from the settings of the
// project, and reads this file over them when it starts.
const settings = join(ROOT, 'game', 'override.cfg');
if (existsSync(settings)) throw new Error(`${settings} is there already`);
writeFileSync(settings, `[display]
window/size/viewport_width=${width}
window/size/viewport_height=${height}
[editor]
movie_writer/video_quality=0.9
`);
process.on('exit', () => rmSync(settings, { force: true }));
console.log(`${parts} parts: ${jobs.map((j) => `${j.from}-${j.to} s`).join(', ')}`);
await Promise.all(jobs.map((j) => run(process.env.GODOT || 'godot_console', [
	'--path', 'game', '--position', '-6000,0', '--write-movie', j.film, '--fixed-fps', String(FPS),
	'--', ...game, `--film=${j.from},${j.to}`,
], j.log)));

for (const j of jobs) {
	const said = readFileSync(j.log, 'utf8');
	if (/SCRIPT ERROR|SHADER ERROR/.test(said)) console.log(`errors in ${j.log}`);
	for (const what of ['match', 'from', 'to']) {
		const m = said.match(new RegExp(`FILM ${what} (\\d+)`));
		if (!m) throw new Error(`${j.log} does not say where the film goes ${what}`);
		j[`${what}_picture`] = Number(m[1]);
	}
	console.log(`  ${j.from}-${j.to} s: ${j.to_picture - j.from_picture} pictures, ${(statSync(j.film).size / 1e9).toFixed(2)} GB`);
}
console.log(`filmed in ${Math.round((Date.now() - begun) / 1000)} s`);

const last = jobs.at(-1);
const cut = jobs.map((j, i) => `[${i}:v]trim=start_frame=${j.from_picture}:end_frame=${j.to_picture},setpts=PTS-STARTPTS[v${i}]`);
cut.push(`${jobs.map((_, i) => `[v${i}]`).join('')}concat=n=${parts}:v=1:a=0,scale=in_color_matrix=bt601:in_range=full:out_color_matrix=bt709:out_range=limited,format=yuv420p[v]`);
cut.push(`[${parts - 1}:a]atrim=start=${last.match_picture / FPS}:end=${last.to_picture / FPS},asetpts=PTS-STARTPTS[a]`);
await run('ffmpeg', [
	'-y', '-v', 'warning', ...jobs.flatMap((j) => ['-i', j.film]),
	'-filter_complex', cut.join(';'), '-map', '[v]', '-map', '[a]',
	'-c:v', 'libx264', '-preset', 'medium', '-crf', String(option('crf', 20)), '-r', String(FPS),
	'-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709',
	'-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', resolve(out),
], join(WORK, 'join.log'));
console.log(`${out}: ${(statSync(resolve(out)).size / 1e6).toFixed(0)} MB, all in ${Math.round((Date.now() - begun) / 1000)} s`);
if (!own.includes('--keep')) for (const j of jobs) if (existsSync(j.film)) rmSync(j.film);
