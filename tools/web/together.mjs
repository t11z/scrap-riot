// Several people play one match together, each with a page of their own that
// shares nothing with the others, and everything goes wrong that can: a line
// breaks, a page is loaded again, somebody looks at another tab. Brings back
// pictures of every step and says what did not come out as it should.
//
//   node tools/web/build.mjs && node tools/web/together.mjs
//
//   --page URL      where the game is served. Without it this starts the
//                   server and the pages itself
//   --build DIR     the build to try (default export/web; the one from
//                   build.mjs --debug names the line of a script error)
//   --out DIR       where the pictures go, and everything that the pages have
//                   said (default build/together)
//   --only A,B      only these parts (see PARTS below)
//   --short SEC     length of a match (default 60; only without --page).
//                   0 is the usual length
//   --open          nothing hides in the fog (only without --page)
//   --rich          both hold enough land from the start for doctrines of
//                   level 3: for the part "doctrines" (only without --page)
//   --limit SEC     give up after so long (default 180). Do not stop this
//                   from outside: it has a browser and a server to clear away
//   --size SIZE     big or small: how much of the rules they play with
//                   (default big)
//   --view WxH      size of the pages (default 1600x900)
//   --lang de|en    language of the first page (the second has the other)
//   --lag MS        a line on which there and back takes so long,
//   --jitter MS     and up to so much longer at times, each way
//   --plain         from an address that is not this computer's and has no
//                   https, like that of a server in the home network
//   --software      draws without a graphics card, for computers that have
//                   none, and as coarsely as it can. Slow even so: better with
//                   a small --view, and not to see how fast it runs or looks
//   --patience N    waits N times as long for everything
//   --ports N       the first of three ports it uses (default 8161), so that
//                   several can run beside each other
//   --bots A,B      computers of these levels (easy, medium, hard) sit at the
//                   seats of the two and play. Only in a build from build.mjs
//                   --debug. With the part "watch" they play a whole match
//   --film FILE     a film of both pages side by side, with what the first
//                   one hears; from the room to the end. Needs ffmpeg. Leave
//                   out the parts "cut" and "old", they load a page again
//
// Needs Node 22 or newer, Godot (GODOT, or godot_console in the path) and a
// headless shell (browser.mjs). The engine's lines are only repeated when
// something failed.
import { spawn, spawnSync } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { connect as dial, createServer } from 'node:net';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { open_browser } from './browser.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const opt = { page: '', build: join(root, 'export', 'web'), out: join(root, 'build', 'together'), only: '', short: 60, open: false, rich: false, limit: 180, patience: 1, size: 'big', view: '1600x900', lang: 'de', lag: 0, jitter: 0, plain: false, software: false, ports: 8161, bots: '', film: '' };
const args = process.argv.slice(2);
for (let i = 0; i < args.length; i++) {
	const name = args[i].slice(2);
	if (!(name in opt)) throw new Error(`unknown option ${args[i]}`);
	opt[name] = typeof opt[name] === 'boolean' ? true : typeof opt[name] === 'number' ? Number(args[++i]) : args[++i];
}
// A server that runs already plays matches of full length.
if (opt.page) opt.short = 0;
const [WIDE, HIGH] = opt.view.split('x').map(Number);
const sleep = (ms) => new Promise((r) => { setTimeout(r, ms); });
const began = Date.now();
const since = () => ((Date.now() - began) / 1000).toFixed(1).padStart(6);
mkdirSync(opt.out, { recursive: true });

let bad = 0;
function check(what, ok) {
	console.log(`${since()} ${ok ? 'OK  ' : 'FAIL'} ${what}`);
	bad += ok ? 0 : 1;
	return ok;
}

// --- The server, the pages, and a line that can be cut -----------------------------

const children = [];
function start(command, options, ready) {
	const child = spawn(command, options, { cwd: root });
	children.push(child);
	return new Promise((done, failed) => {
		const read = (data) => {
			if (String(data).includes(ready)) done(child);
		};
		child.stdout.on('data', read);
		child.stderr.on('data', read);
		child.on('exit', (code) => failed(new Error(`${command} ended with ${code}`)));
	});
}

/** Ends a program and those it has started. */
function end(child) {
	if (process.platform === 'win32') spawnSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
	else child.kill();
}

const lines = new Set();
// Nobody picks up.
let dead = false;
let page = opt.page;
let server = null;
const SERVER_PORT = opt.ports;
const LINE_PORT = opt.ports + 1;
const PAGE_PORT = opt.ports + 2;
// Leads here, but the browser does not know that this is its own computer.
const ELSEWHERE = 'yard.test';

const godot = process.env.GODOT || 'godot_console';
const start_server = () => start(godot, ['--headless', '--path', 'game', 'res://server/server.tscn', '--', `--port=${SERVER_PORT}`, ...(opt.short ? [`--short=${opt.short}`] : []), ...(opt.open ? ['--fog=off'] : []), ...(opt.rich ? ['--hold=1,2,3,4,5,6,7,9', '--hold=8,10,11'] : [])], 'listening on');

if (!page) {
	server = await start_server();
	await start(process.execPath, [join(root, 'tools/web/serve.mjs'), '--port', String(PAGE_PORT), '--server', String(LINE_PORT), resolve(opt.build)], 'http');
	const cable = createServer((from) => {
		from.on('error', () => {});
		if (dead) {
			from.destroy();
			return;
		}
		const to = dial(SERVER_PORT, '127.0.0.1');
		const line = { from, to, still: false };
		lines.add(line);
		const over = () => { from.destroy(); to.destroy(); lines.delete(line); };
		// Everything is under way for a while, but nothing overtakes.
		const long = (far) => {
			const under_way = [];
			let last = 0;
			return (data) => {
				const now = performance.now();
				last = Math.max(last, now + opt.lag / 2 + Math.random() * opt.jitter);
				under_way.push(data);
				// Two timers may go off in the wrong order, so each one takes
				// whatever has been under way for longest.
				setTimeout(() => {
					const next = under_way.shift();
					if (!line.still && !far.destroyed) far.write(next);
				}, last - now);
			};
		};
		from.on('data', long(to));
		to.on('data', long(from));
		for (const s of [from, to]) {
			s.on('close', over);
			s.on('error', over);
		}
	});
	cable.listen(LINE_PORT, '127.0.0.1');
	page = `http://${opt.plain ? ELSEWHERE : '127.0.0.1'}:${PAGE_PORT}/`;
}

// --- The browser ----------------------------------------------------------------------

// One for all of them, from the first who comes.
let browser = null;
const the_browser = () => browser ??= open_browser({
	wide: WIDE,
	high: HIGH,
	flags: [
		'--mute-audio', '--autoplay-policy=no-user-gesture-required', `--host-resolver-rules=MAP ${ELSEWHERE} 127.0.0.1`,
		...(opt.software ? ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] : []),
	],
});

// Keeps the page's newest line within reach, see Person.cut().
const HOLD = `{
	const Line = window.WebSocket;
	window.WebSocket = class extends Line {
		constructor(...what) { super(...what); window.__line = this; }
	};
}`;

// Goes into every page before its own scripts: how loud was each of its
// sound outputs at most since the last question? The first belongs to the
// engine, the second to the music.
const LISTEN = `(() => {
	const outputs = [];
	const connect = AudioNode.prototype.connect;
	AudioNode.prototype.connect = function (to, ...more) {
		if (to === this.context.destination) {
			let ear = outputs.find((o) => o.of === this.context);
			if (!ear) {
				ear = { of: this.context, tap: this.context.createAnalyser(), most: 0 };
				outputs.push(ear);
				const wave = new Float32Array(ear.tap.fftSize);
				setInterval(() => {
					ear.tap.getFloatTimeDomainData(wave);
					for (const v of wave) ear.most = Math.max(ear.most, Math.abs(v));
				}, 30);
			}
			connect.call(this, ear.tap);
		}
		return connect.call(this, to, ...more);
	};
	window.howLoud = () => outputs.map((o) => { const most = o.most; o.most = 0; return most; });
	// For a film: takes down what each of them plays from now on.
	window.takeDown = () => {
		for (const o of outputs) {
			const to = o.of.createMediaStreamDestination();
			connect.call(o.tap, to);
			o.tape = new MediaRecorder(to.stream, { mimeType: 'audio/webm;codecs=opus', audioBitsPerSecond: 160000 });
			o.pieces = [];
			o.tape.ondataavailable = (e) => o.pieces.push(e.data);
			o.tape.start();
		}
		return Date.now() / 1000;
	};
	window.handOver = async () => {
		const all = [];
		for (const o of outputs.filter((o) => o.tape)) {
			await new Promise((done) => { o.tape.onstop = done; o.tape.stop(); });
			const bytes = new Uint8Array(await new Blob(o.pieces).arrayBuffer());
			let text = '';
			for (let i = 0; i < bytes.length; i += 32768) text += String.fromCharCode(...bytes.subarray(i, i + 32768));
			all.push(btoa(text));
		}
		return all;
	};
})()`;

// Goes into the page of somebody with a slow computer: it stands still for so
// long at the first picture of the game, which such a computer needs to draw it.
const SLOW = (seconds) => `(() => {
	const log = console.log;
	console.log = function (...words) {
		log.apply(this, words);
		if (!words.join(' ').includes('together: door')) return;
		console.log = log;
		requestAnimationFrame(() => {
			const end = performance.now() + ${seconds * 1000};
			while (performance.now() < end);
			log('stood still for ${seconds} s');
		});
	};
})()`;

/** Somebody with a page of their own. */
class Person {
	constructor(name, lang) {
		this.name = name;
		this.lang = lang;
		this.said = [];
		this.mark = 0;
		this.next = 1;
		this.pending = new Map();
		this.ws = null;
		this.bot = '';
		this.frames = [];
	}

	/** Goes to the game's page. */
	async come(options = [], script = '') {
		this.ws = new WebSocket(await (await the_browser()).page({ own: true }));
		await new Promise((done, failed) => { this.ws.onopen = done; this.ws.onerror = () => failed(new Error('no connection to the page')); });
		this.ws.onmessage = (m) => this.answered(JSON.parse(m.data));
		await this.do('Page.enable');
		await this.do('Runtime.enable');
		await this.do('Emulation.setFocusEmulationEnabled', { enabled: true });
		await this.do('Emulation.setDeviceMetricsOverride', { width: WIDE, height: HIGH, deviceScaleFactor: 1, mobile: false });
		await this.do('Page.addScriptToEvaluateOnNewDocument', { source: `${HOLD};\n${LISTEN};\n${script}` });
		await this.do('Page.navigate', { url: this.address(options) });
	}

	address(options = []) {
		return `${page}?${[`lang=${this.lang}`, `size=${opt.size}`, 'tell', ...(this.bot ? [`bot=${this.bot}`, 'follow'] : []), ...(opt.software ? ['quality=low', 'scale=0.25', 'figures=2', 'no-warmup'] : []), ...options].join('&')}`;
	}

	/** Breaks the newest line: in between, or in the page if the server is somewhere else. */
	async cut() {
		if (lines.size) [...lines].at(-1).from.destroy();
		else await this.do('Runtime.evaluate', { expression: 'window.__line.close()' });
	}

	do(method, params = {}) {
		const id = this.next++;
		this.ws.send(JSON.stringify({ id, method, params }));
		return new Promise((done, failed) => {
			const slow = setTimeout(() => failed(new Error(`the page of ${this.name} does not answer ${method}`)), 30000);
			this.pending.set(id, { done: (r) => { clearTimeout(slow); done(r); }, failed });
		});
	}

	answered(msg) {
		if (msg.id) {
			const p = this.pending.get(msg.id);
			this.pending.delete(msg.id);
			if (!p) return;
			if (msg.error) p.failed(new Error(msg.error.message));
			else p.done(msg.result);
		} else if (msg.method === 'Page.screencastFrame') {
			const file = join(REEL, `${this.name}_${String(this.frames.length).padStart(5, '0')}.jpg`);
			this.frames.push({ at: msg.params.metadata.timestamp, file });
			writeFileSync(file, Buffer.from(msg.params.data, 'base64'));
			this.do('Page.screencastFrameAck', { sessionId: msg.params.sessionId }).catch(() => {});
		} else if (msg.method === 'Runtime.consoleAPICalled') {
			this.heard(msg.params.type, msg.params.args.map((a) => (a.value !== undefined ? String(a.value) : a.description ?? '')).join(' '));
		} else if (msg.method === 'Runtime.exceptionThrown') {
			this.heard('error', msg.params.exceptionDetails.exception?.description ?? msg.params.exceptionDetails.text);
		}
	}

	async ask(expression) {
		return (await this.do('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result.value;
	}

	heard(kind, text) {
		this.said.push({ at: since(), kind, text });
	}

	/** Waits until the game has said something with this text. */
	async until(text, seconds = 30) {
		const end = Date.now() + seconds * 1000 * opt.patience;
		while (Date.now() < end) {
			const at = this.said.findIndex((l, i) => i >= this.mark && l.text.includes(text));
			if (at >= 0) {
				this.mark = at + 1;
				return this.said[at].text;
			}
			await sleep(40);
		}
		// Whatever comes next builds on this.
		throw new Error(`${this.name} waited ${seconds} s for "${text}"`);
	}

	/** Whether the game has said something with this text at any time. */
	has_said(text) {
		return this.said.some((l) => l.text.includes(text));
	}

	/** Waits until the loading display has gone and the title takes clicks. */
	async loaded(seconds = 60) {
		const end = Date.now() + seconds * 1000 * opt.patience;
		while (Date.now() < end) {
			if (await this.ask('Boolean(window.scrapRiot && window.scrapRiot.liftedAt)')) {
				await sleep(900);
				return true;
			}
			await sleep(100);
		}
		throw new Error(`${this.name} was still loading after ${seconds} s`);
	}

	/** Places are those of a page of 1600 by 900. */
	async point(x, y) {
		await this.do('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x * WIDE / 1600, y: y * HIGH / 900 });
	}

	async click(x, y, button = 'left') {
		await this.point(x, y);
		await sleep(60);
		for (const type of ['mousePressed', 'mouseReleased']) {
			await this.do('Input.dispatchMouseEvent', { type, x: x * WIDE / 1600, y: y * HIGH / 900, button, clickCount: 1 });
			await sleep(60);
		}
	}

	async key(key) {
		const letter = key.length === 1;
		const event = letter
			? { code: `Key${key.toUpperCase()}`, key, windowsVirtualKeyCode: key.toUpperCase().charCodeAt(0) }
			: { code: key, key, windowsVirtualKeyCode: { Escape: 27, Backspace: 8 }[key] };
		await this.do('Input.dispatchKeyEvent', { type: letter ? 'keyDown' : 'rawKeyDown', ...event, ...(letter ? { text: key } : {}) });
		await sleep(50);
		await this.do('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
		await sleep(50);
	}

	/** What is in the clipboard, whether the page itself may look or not. */
	async pasted() {
		await this.ask(`document.body.append(Object.assign(document.createElement('textarea'), { id: 'pasted' })); document.getElementById('pasted').focus(); 0`);
		const event = { code: 'KeyV', key: 'v', modifiers: 2, windowsVirtualKeyCode: 86 };
		await this.do('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...event, commands: ['paste'] });
		await this.do('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
		return this.ask(`(() => { const box = document.getElementById('pasted'); box.remove(); document.getElementById('canvas').focus(); return box.value; })()`);
	}

	async shot(name) {
		const { data } = await this.do('Page.captureScreenshot', { format: 'png' });
		writeFileSync(join(opt.out, `${name}_${this.name}.png`), Buffer.from(data, 'base64'));
	}
}

// --- A film of both ------------------------------------------------------------------------------

const REEL = join(opt.out, 'reel');
let tape_from = 0;

async function roll() {
	rmSync(REEL, { recursive: true, force: true });
	mkdirSync(REEL, { recursive: true });
	tape_from = await anna.ask('takeDown()');
	for (const who of [anna, ben]) await who.do('Page.startScreencast', { format: 'jpeg', quality: 88, maxWidth: 960, maxHeight: 540, everyNthFrame: 3 });
}

/** Puts the pictures of both and the sound together. */
async function cut_film() {
	for (const who of [anna, ben]) await who.do('Page.stopScreencast');
	const tapes = await anna.ask('handOver()');
	tapes.forEach((tape, i) => writeFileSync(join(REEL, `tape_${i}.webm`), Buffer.from(tape, 'base64')));
	const from = Math.max(tape_from, ...[anna, ben].map((who) => who.frames[0].at));
	const to = Math.min(...[anna, ben].map((who) => who.frames.at(-1).at));
	const inputs = [];
	for (const who of [anna, ben]) {
		const list = ['ffconcat version 1.0'];
		who.frames.forEach((f, i) => {
			const next = Math.min(who.frames[i + 1]?.at ?? to, to);
			const shown = next - Math.max(f.at, from);
			if (shown > 0) list.push(`file '${basename(f.file)}'`, `duration ${shown.toFixed(4)}`);
		});
		writeFileSync(join(REEL, `${who.name}.txt`), list.join('\n'));
		inputs.push('-f', 'concat', '-i', join(REEL, `${who.name}.txt`));
	}
	tapes.forEach((_, i) => inputs.push('-ss', (from - tape_from).toFixed(3), '-i', join(REEL, `tape_${i}.webm`)));
	const heard = tapes.map((_, i) => `[${i + 2}:a]`).join('');
	const made = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', ...inputs, '-filter_complex',
		`[0:v]fps=30,scale=960:540,setsar=1[a];[1:v]fps=30,scale=960:540,setsar=1[b];[a][b]hstack,format=yuv420p[v];${heard}amix=inputs=${tapes.length}:normalize=0[s]`,
		'-map', '[v]', '-map', '[s]', '-t', (to - from).toFixed(2), '-c:v', 'libx264', '-crf', '27', '-preset', 'medium', '-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart', resolve(opt.film)], { encoding: 'utf8' });
	const rate = (who) => (who.frames.length / (who.frames.at(-1).at - who.frames[0].at)).toFixed(0);
	check(`the film: ${(to - from).toFixed(0)} s, ${rate(anna)} and ${rate(ben)} pictures a second ${made.stderr ?? made.error}`, made.status === 0);
	rmSync(REEL, { recursive: true, force: true });
}

// --- What is played through ------------------------------------------------------------------

const other = opt.lang === 'de' ? 'en' : 'de';
const anna = new Person('a', opt.lang);
const ben = new Person('b', other);
// These only come by a link.
const cleo = new Person('c', opt.lang);
const dora = new Person('d', other);
const three = [anna, ben, cleo];
const everybody = [...three, dora];
[anna.bot = '', ben.bot = ''] = opt.bots.split(',');
let code = '';
const START = [800, 698];
// On the small map of the yard for three: the scrap press next to the first
// headquarters, and the market in the middle.
const PRESS_OF_THREE = [1427, 663];
const MARKET_OF_THREE = [1427, 717];
// "Two against two" in the switch beside it, and the other size of the riot.
const TEAMS = [579, 698];
const OTHER_SIZE = [opt.size === 'big' ? 1078 : 1348, 698];
// The faces of the four gangs on the two cards of a duel.
const FACE = (seat, animal) => [[473, 901][seat] + 56 * animal, 467];
const LEAVE = [149, 844];
// The last but one of the stickers in the room.
const HELLO = [998, 842];
const AGAIN = [860, 844];
const BACK_TO_ROOM = [682, 611];
// The two slots of the build panel, and the cards of the five doctrines that
// come up above them.
const SLOTS = [[168, 797], [543, 797]];
const CARD = (doctrine) => [114 + 166 * doctrine, 545];
// What the doctrines in the two slots give at levels 1, 2 and 3.
const GIVES = [[[258, 792], [345, 792], [437, 792]], [[637, 792], [720, 792], [811, 792]]];

/** Takes the first doctrine to be had, as soon as this sector is taken. */
async function take_doctrine(who, sector) {
	while (!who.has_said(`gang 0 has taken sector ${sector}`)) await sleep(100);
	await sleep(400);
	await who.click(...SLOTS[0]);
}

const PARTS = {
	async room() {
		await Promise.all([anna.come(), ben.come()]);
		await anna.loaded();
		await anna.shot('01_title');
		await anna.click(960, 700);
		await anna.until('door', 5);
		await sleep(700);
		await anna.shot('02_door');
		await anna.click(530, 470);
		const said = await anna.until('together: room ', 10);
		code = /room ([A-Z]{4})/.exec(said)[1];
		await anna.until('room on screen', 5);
		await sleep(1200);
		await anna.shot('03_room');
		check('the code is in the address', (await anna.ask('location.search')).includes(`room=${code}`));
		await anna.click(1061, 74);
		await sleep(300);
		await anna.shot('03_copied');
		check('the link is in the clipboard', (await anna.pasted()) === `${page}?room=${code}`);
		// A wave to the computer on the other card, and it waves back.
		await anna.click(...HELLO);
		await anna.until('emote 6 from 1', 5);
		await sleep(500);
		await anna.shot('03_waves_back');

		await ben.loaded();
		await ben.click(960, 700);
		await ben.until('door', 5);
		await sleep(400);
		for (const letter of 'xxxx') await ben.key(letter);
		await ben.until('turned away: gone', 5);
		await sleep(250);
		await ben.shot('04_wrong_code');
		await sleep(600);
		for (const letter of code.toLowerCase()) await ben.key(letter);
		const came = await ben.until('people 2', 8);
		check('two who like the same gang get two', came.includes('raccoon+crow'));
		await anna.until('people 2', 3);
		await sleep(1200);
		await anna.shot('05_two_in_room');
		await ben.shot('05_two_in_room');
		// The raccoons are not to be had, but the rats are.
		await ben.click(...FACE(1, 0));
		await ben.point(...FACE(1, 0).map((v) => v + 1));
		await sleep(900);
		await ben.shot('05_taken');
		await ben.click(...FACE(1, 2));
		await anna.until('raccoon+rat', 3);
		await sleep(500);
		await ben.shot('05_rat');
		if (opt.film) await roll();
		// A wave from the row of stickers at the bottom.
		await ben.click(1035, 842);
		await anna.until('emote', 3);
		await sleep(500);
		await anna.shot('06_emote');
	},

	async start() {
		await anna.click(...START);
		await ben.until('match on screen', 30);
		await sleep(300);
		await ben.shot('07_waiting');
		await ben.until('count 2', 30);
		await sleep(350);
		await ben.shot('08_count');
		await anna.until('count 0', 10);
		await sleep(300);
		await anna.shot('09_go');
	},

	async four() {
		// Instead of the usual match: a third one comes by the link, and the
		// yard grows by itself. They play two against two, and the computer
		// takes the seat that is left.
		await cleo.come([`room=${code}`]);
		await anna.until('people 3, three', 40);
		await cleo.until('room on screen', 10);
		await sleep(1200);
		for (const who of three) await who.shot('50_three_in_room');
		await anna.click(...TEAMS);
		await cleo.until('people 3, teams', 5);
		await anna.click(...OTHER_SIZE);
		await cleo.until(`people 3, teams, ${opt.size === 'big' ? 'small' : 'big'}`, 5);
		await sleep(600);
		for (const who of three) await who.shot('51_teams');
		await anna.click(...START);
		for (const who of three) await who.until('count 0', 60);
		// The computer says hello to everybody.
		for (const who of three) await who.until('emote 6 from', 12);
		await sleep(500);
		for (const who of three) await who.shot('52_hello');
		await sleep(5000);
		for (const who of three) await who.shot('52_match');
		if (!opt.short) return;
		const ends = await Promise.all(three.map((who) => who.until('match over', opt.short + 60)));
		check(`all three saw the same end (${ends[0].replace('together: ', '')})`, ends.every((end) => end === ends[0]));
		await sleep(3200);
		for (const who of three) await who.shot('53_end');
	},

	async trio() {
		// Instead of the usual match: a third one comes by the link, and the
		// three play everybody for himself.
		await cleo.come([`room=${code}`]);
		await anna.until('people 3, three', 40);
		await cleo.until('room on screen', 10);
		await sleep(1200);
		for (const who of three) await who.shot('70_three_in_room');
		await anna.click(...START);
		for (const who of three) await who.until('count 0', 60);
		check('each of the three has a gang of its own', three.every((who, seat) => who.has_said(`match on screen, gang ${seat}`)));
		// By the small map: Anna takes the press at her door, and the other two
		// quarrel over the market in the middle.
		for (const who of three) await who.key('e');
		await anna.click(...PRESS_OF_THREE, 'right');
		for (const who of [ben, cleo]) await who.click(...MARKET_OF_THREE, 'right');
		await sleep(20000);
		for (const who of three) await who.shot('71_match');
		if (!opt.short) return;
		// Nobody ahead at the end of the time means two more minutes.
		const ends = await Promise.all(three.map((who) => who.until('match over', opt.short + 140)));
		check(`all three saw the same end (${ends[0].replace('together: ', '')})`, ends.every((end) => end === ends[0]));
		await sleep(3200);
		for (const who of three) await who.shot('72_end');
	},

	async full() {
		// Instead of the usual match: two more come by the link, and four
		// people play without any computer, until one of them goes.
		for (const who of [cleo, dora]) {
			await who.come([`room=${code}`]);
			await who.until('room on screen', 40);
		}
		await anna.until('people 4, four', 10);
		await sleep(1200);
		await dora.click(...HELLO);
		for (const who of everybody) await who.until('emote 6 from 3', 5);
		await sleep(700);
		for (const who of everybody) await who.shot('60_four_in_room');
		await anna.click(...START);
		for (const who of everybody) await who.until('count 0', 60);
		check('each of the four has a gang of its own', everybody.every((who, seat) => who.has_said(`match on screen, gang ${seat}`)));
		for (const who of everybody) {
			await who.key('e');
			await who.click(800, 380, 'right');
		}
		await sleep(6000);
		for (const who of everybody) await who.shot('61_match');
		await dora.do('Page.navigate', { url: 'about:blank' });
		for (const who of three) await who.until('news: replaced 3', 12);
		await sleep(400);
		for (const who of three) await who.shot('62_computer_steps_in');
		if (!opt.short) return;
		const ends = await Promise.all(three.map((who) => who.until('match over', opt.short + 60)));
		check(`all saw the same end (${ends[0].replace('together: ', '')})`, ends.every((end) => end === ends[0]));
	},

	async play() {
		await ben.key('e');
		await ben.click(800, 380, 'right');
		// To the scrap press next door: one more sector decides the match.
		await anna.key('e');
		await anna.click(1440, 340, 'right');
		take_doctrine(anna, 1).catch(() => {});
		await anna.ask('howLoud()');
		await sleep(5000);
		const loud = await anna.ask('howLoud()');
		check(`the yard and the music are to be heard (${loud.map((l) => l.toFixed(3)).join(', ')})`, loud.length === 2 && loud.every((l) => l > 0.01));
		await anna.shot('10_match');
		await ben.shot('10_match');
		await ben.key('t');
		await sleep(400);
		await ben.shot('11_tray');
		await ben.click(1283, 583);
		await anna.until('emote 4 from 1', 3);
		await sleep(500);
		await anna.shot('11_tease');
		await ben.shot('11_tease');
		await ben.key('Escape');
		await sleep(600);
		await ben.shot('12_menu');
		await ben.key('Escape');
	},

	async doctrines() {
		// Needs --rich. One picture right after each click: on a slow line
		// (--lag) it shows what the page does before the server has answered.
		await anna.click(...SLOTS[0]);
		await sleep(500);
		await anna.shot('30_choose');
		await anna.click(...CARD(2));
		await sleep(60);
		await anna.shot('31_first');
		check('the slot does not wait for the server', !opt.lag || !anna.has_said('gang 0 has doctrine 2'));
		await anna.click(...SLOTS[1]);
		await sleep(400);
		await anna.click(...CARD(4));
		await sleep(60);
		await anna.shot('32_second');
		await anna.until('gang 0 has doctrine 4 in slot 1', 5);
		await sleep(700);
		await anna.shot('33_both');
		await ben.shot('33_both');
		for (const [slot, doctrine] of [[0, 1], [1, 3]]) {
			await ben.click(...SLOTS[slot]);
			await sleep(400);
			if (slot === 0) {
				// The line breaks right before he clicks. That must not be lost.
				await ben.cut();
				await ben.until('line lost', 3);
			}
			await ben.click(...CARD(doctrine));
			if (slot === 0) {
				await sleep(60);
				await ben.shot('34_on_a_broken_line');
				check('he clicked while the line was broken', !ben.has_said('line holds'));
			}
			await ben.until(`gang 1 has doctrine ${doctrine} in slot ${slot}`, 5);
		}
		await sleep(700);
		await ben.click(...GIVES[0][0]);
		// A tower beside the headquarters, a wall between two stacks of tyres.
		const TOWER = [800, 620];
		await anna.click(...GIVES[1][0]);
		await anna.point(...TOWER);
		await sleep(400);
		await anna.shot('34_where');
		await anna.click(...TOWER);
		await sleep(60);
		await anna.shot('35_tower_planned');
		await anna.click(...GIVES[1][1]);
		await anna.point(1000, 430);
		await sleep(400);
		await anna.click(1000, 430);
		await sleep(60);
		await anna.shot('36_wall_planned');
		await anna.until('gang 0 has built kind 10', 45);
		await sleep(700);
		await anna.shot('37_tower');
		// A short circuit, wherever it may strike.
		await anna.key('c');
		await anna.point(1100, 520);
		await sleep(300);
		await anna.shot('38_aim');
		await anna.click(1100, 520);
		await sleep(60);
		await anna.shot('39_used');
		await anna.until('gang 0 uses doctrine 2', 5);
		await sleep(150);
		await anna.shot('40_short_circuit');
		await ben.until('gang 1 has built kind 3', 30);
		await ben.shot('41_buggy');
		await anna.until('gang 0 has built kind 9', 30);
		await sleep(700);
		await anna.shot('42_wall');
		await anna.click(...TOWER);
		await sleep(300);
		await anna.shot('43_picked');
		await anna.key('Backspace');
		await sleep(400 + opt.lag);
		await anna.shot('44_taken_down');
	},

	async cut() {
		// The line of the second one breaks; it mends itself.
		await ben.cut();
		await ben.until('line lost', 3);
		await sleep(250);
		await ben.shot('13_line_lost');
		await ben.until('line holds', 10);
		await ben.until('same match goes on', 3);
		// The page is loaded again: the same seat, the same match, and so
		// quickly that nobody has to step in.
		const heard = anna.said.length;
		await ben.do('Page.reload');
		await ben.until('match on screen, gang 1', 40);
		check('nobody stepped in for a short moment', !anna.said.slice(heard).some((l) => l.text.includes('news: replaced')));
		// Gone for longer: the computer takes over until the page is back.
		await ben.do('Page.navigate', { url: 'about:blank' });
		await anna.until('news: replaced 1', 12);
		await sleep(400);
		await anna.shot('14_computer_steps_in');
		await ben.do('Page.navigate', { url: ben.address([`room=${code}`]) });
		await ben.until('match on screen, gang 1', 40);
		await anna.until('news: back 1', 10);
		await sleep(600);
		await anna.shot('15_back');
		await ben.shot('15_back');
	},

	async watch() {
		// The computers play for the two. Now and then one of them teases, and
		// both look at another part of the yard, in the small map.
		const stickers = [[1295, 593], [1440, 509], [1368, 593], [1513, 509]];
		const places = [[1427, 773], [1376, 773], [1478, 773], [1452, 720], [1402, 830]];
		const over = () => anna.said.some((l) => l.text.includes('match over'));
		for (let i = 0; !over(); i++) {
			for (let t = 0; t < 14 && !over(); t++) await sleep(1000);
			if (over()) break;
			const who = [ben, anna][i % 2];
			await who.key('t');
			await sleep(700);
			await who.click(...stickers[i % stickers.length]);
			for (const one of [anna, ben]) await one.click(...places[i % places.length]);
			await sleep(900);
			for (const one of [anna, ben]) await one.shot(`20_watch_${String(i).padStart(2, '0')}`);
		}
		const first = [anna, ben].map((who) => who.said.filter((l) => / s of the match, /.test(l.text)).map((l) => Number(/, (\d+) MB/.exec(l.text)[1])));
		console.log(`       memory in MB, one a minute: ${first.map((m) => m.filter((_, i) => i % 12 === 0).join(' ')).join(' | ')}`);
	},

	async end() {
		const still = await anna.until('the picture stood still', (opt.short || 1500) + 60);
		check(still.replace('together: ', ''), Number(/([\d.]+) s/.exec(still)[1]) < 1.5);
		const won = await anna.until('match over', 5);
		check('both saw the same end', (await ben.until('match over', 5)) === won);
		// Anna has taken a scrap press and clicked on the slot.
		if (only.includes('play')) check('who holds a scrap press can take a doctrine', anna.has_said('gang 0 has doctrine 0'));
		await sleep(3200);
		await anna.shot('16_end');
		await ben.shot('16_end');
		if (opt.film) {
			await sleep(2500);
			await cut_film();
		}
	},

	async again() {
		// Back into the room, and off to a second match at once. The other one
		// is still looking at the end of the first.
		await anna.click(...BACK_TO_ROOM);
		await anna.until('room on screen', 10);
		await sleep(900);
		await anna.shot('17_room_again');
		await anna.click(...START);
		await ben.until('match on screen', 30);
		await ben.until('count 0', 30);
		await sleep(1500);
		// The second one has had enough and goes for good.
		await ben.key('Escape');
		await sleep(500);
		await ben.click(800, 794);
		await anna.until('news: left 1', 5);
		await sleep(700);
		await anna.shot('18_left');
		await sleep(1500);
		await ben.shot('18_left');
	},

	async alone() {
		// The shortest way into a match on a server: the computer takes the
		// other seat.
		await anna.come();
		await anna.loaded();
		await anna.shot('01_title');
		await anna.click(960, 700);
		await anna.until('door', 5);
		await sleep(700 * opt.patience);
		await anna.click(530, 470);
		await anna.until('room on screen', 10);
		await sleep(1200 * opt.patience);
		await anna.shot('03_room');
		await anna.click(...START);
		// A slow computer still counts down while the match has begun.
		await anna.until(' s of the match', 60);
		await sleep(3000);
		await anna.shot('10_match');
		check('the match runs', true);
	},

	async renew() {
		// The server is replaced in the middle of a match. Its rooms are gone
		// with it, and both hear so.
		end(server);
		await anna.until('line lost', 5);
		await sleep(1200);
		await anna.shot('20_server_gone');
		server = await start_server();
		await Promise.all([anna, ben].map((who) => who.until('turned away: ended', 15)));
		await sleep(900);
		await anna.shot('21_room_gone');
		await ben.shot('21_room_gone');
	},

	async old() {
		// A page from before an update of the server does not know the rules
		// any more. It hears so, and offers to load itself again.
		if (!ben.ws) {
			await ben.come();
			await ben.loaded();
		}
		await ben.ask(`window.WebSocket = class extends WebSocket {
			constructor(url, ...more) { super(url.replace(/([?&]v=)[^&]*/, '$1old'), ...more); }
		}; 0`);
		await ben.click(960, 700);
		await ben.until('door', 5);
		await sleep(700);
		await ben.click(530, 470);
		await ben.until('turned away: version', 5);
		await sleep(500);
		await ben.shot('19_old_page');
	},
	async link() {
		// Somebody opens the link a friend has sent, and nothing else: all the
		// other pages here have something more in their address.
		await anna.key('Escape');
		await sleep(500);
		await anna.click(800, 794);
		await sleep(2500);
		await anna.click(960, 700);
		await anna.until('door', 5);
		await sleep(700);
		await anna.click(530, 470);
		code = /room ([A-Z]{4})/.exec(await anna.until('together: room ', 10))[1];
		if (!ben.ws) await ben.come();
		await ben.ask('sessionStorage.clear(); localStorage.clear(); 0');
		await ben.do('Page.navigate', { url: `${page}?room=${code}` });
		await anna.until('people 2', 40);
		await sleep(1500);
		await ben.shot('22_by_link');
		check('the link leads into the room', true);
		await ben.click(...LEAVE);
		await anna.until('people 1', 5);
		// Somebody who has never been here, with a slow computer. The server
		// must not take it for gone, nor the page the server.
		await cleo.come([`room=${code}`], SLOW(12));
		await cleo.until('together: door', 40);
		await sleep(500);
		await cleo.until('stood still', 20);
		await cleo.until(`together: room ${code}`, 20);
		await sleep(1500);
		await cleo.shot('23_slow_computer');
		check('and so it does on a slow computer', true);
		if (opt.page) return;
		// Nobody picks up. The code is still good, and one click tries again.
		await cleo.click(...LEAVE);
		await anna.until('people 1', 5);
		dead = true;
		await ben.do('Page.navigate', { url: ben.address([`room=${code}`]) });
		await ben.until('turned away: offline', 40);
		await sleep(700);
		await ben.shot('24_nobody_answers');
		check('the code stays when nobody answers', (await ben.ask('location.search')).includes(`room=${code}`));
		dead = false;
		await ben.click(...AGAIN);
		await ben.until(`together: room ${code}`, 10);
		await sleep(1200);
		await ben.shot('25_tried_again');
		check('and trying again leads into the room', true);
	},
};

const only = opt.only ? opt.only.split(',') : Object.keys(PARTS).filter((name) => !['alone', 'watch', 'renew', 'doctrines', 'four', 'trio', 'full'].includes(name));
try {
	const over = sleep(opt.limit * 1000).then(() => { throw new Error(`it took longer than ${opt.limit} s`); });
	for (const name of only) {
		console.log(`${since()} --- ${name}`);
		await Promise.race([PARTS[name](), over]);
	}
	for (const who of everybody.filter((p) => p.ws)) {
		const wrong = who.said.filter((l) => l.kind === 'error' || /SCRIPT ERROR|ERROR:/.test(l.text));
		check(`${who.name}: no errors on the page`, wrong.length === 0);
		for (const l of wrong.slice(0, 8)) console.log(`       ${l.at} ${l.text.slice(0, 400)}`);
	}
} catch (err) {
	check(`the run came to its end: ${err.message}`, false);
	for (const who of everybody) {
		if (who.ws) await who.shot('99_stuck').catch(() => {});
	}
} finally {
	for (const who of everybody) {
		if (who.said.length > 0) writeFileSync(join(opt.out, `said_${who.name}.txt`), who.said.map((l) => `${l.at} ${l.text}\n`).join(''));
	}
	if (bad > 0) {
		for (const who of everybody) {
			console.log(`--- what ${who.name} said`);
			// An error that comes with every picture would bury all the others.
			const once = new Map();
			for (const l of who.said) {
				if (once.has(l.text)) once.get(l.text).times++;
				else once.set(l.text, { ...l, times: 1 });
			}
			for (const l of [...once.values()].slice(-60)) console.log(`${l.at} ${l.text.slice(0, 300)}${l.times > 1 ? ` (${l.times} times)` : ''}`);
		}
	}
	await (await browser?.catch(() => null))?.close();
	for (const child of children) end(child);
}
console.log(bad ? `${bad} things went wrong` : 'all fine');
process.exit(bad ? 1 : 0);
