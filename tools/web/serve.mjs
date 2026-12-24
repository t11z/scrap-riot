// Serves the browser version from this computer, the way every server of it
// has to: files with a hash in their name may be kept by the browser for
// ever, the page itself has to be asked for each time.
//
//   node tools/web/serve.mjs [DIR]                (default: export/web)
//
//   --port N       (default 8060)
//   --host NAME    who may ask (default 127.0.0.1: only this computer)
//   --server PORT  hand /ws to a game server that listens there on this
//                  computer (game/server/server.gd), for shared matches
//   --together     start one as well. Needs Godot (GODOT, or godot_console or
//                  godot on the path)
//   --mbit N       send no more than this many megabits a second, all files
//                  together: what a slow line feels like
//   --declare      say of a packed file that it is packed, so that the browser
//                  unpacks it on the way. Some hosts do that, itch.io among them
//   --log          print every request, how it was answered and how much went
//                  out. A browser that takes a file from its own store does
//                  not ask, so a second visit should show the page alone
//
// Needs Node 22 or newer and nothing else.
import { spawn, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFile, stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { connect } from 'node:net';
import { dirname, extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const args = process.argv.slice(2);
const opt = { dir: '', port: 8060, host: '127.0.0.1', server: 0, together: false, mbit: 0, declare: false, log: false };
for (let i = 0; i < args.length; i++) {
	if (args[i] === '--port') opt.port = Number(args[++i]);
	else if (args[i] === '--host') opt.host = args[++i];
	else if (args[i] === '--server') opt.server = Number(args[++i]);
	else if (args[i] === '--together') opt.together = true;
	else if (args[i] === '--mbit') opt.mbit = Number(args[++i]);
	else if (args[i] === '--declare') opt.declare = true;
	else if (args[i] === '--log') opt.log = true;
	else opt.dir = args[i];
}
const HOME = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const ROOT = resolve(opt.dir || join(HOME, 'export', 'web'));

const TYPES = {
	'.html': 'text/html; charset=utf-8',
	'.js': 'text/javascript; charset=utf-8',
	'.css': 'text/css; charset=utf-8',
	'.png': 'image/png',
	'.jpg': 'image/jpeg',
	'.webp': 'image/webp',
	'.avif': 'image/avif',
	'.svg': 'image/svg+xml',
	'.ttf': 'font/ttf',
	'.wasm': 'application/wasm',
	'.ogg': 'audio/ogg',
};
// What build.mjs names after its contents: engine.0123456789.js and so on.
const HASHED = /\.[0-9a-f]{10}\./;
// What goes out at a time on a slow line: 20 thousandths of a second of it.
const PIECE = Math.ceil(opt.mbit * 2500);

// All answers share one line. Each piece books its time on it and waits
// until that is over. Timers are coarse: whoever comes a little late gets
// that time back, or a single file would never use the whole line.
let free_at = 0;
async function on_the_line(bytes) {
	const now = performance.now();
	free_at = Math.max(free_at, now - 60) + bytes * 8 / (opt.mbit * 1000);
	const left = free_at - now;
	if (left > 1) {
		await new Promise((go) => { setTimeout(go, left); });
	}
}

async function send(response, data) {
	if (!opt.mbit) {
		response.end(data);
		return;
	}
	for (let from = 0; from < data.length && !response.destroyed; from += PIECE) {
		const piece = data.subarray(from, from + PIECE);
		await on_the_line(piece.length);
		if (!response.destroyed && !response.write(piece)) {
			await new Promise((go) => {
				response.once('drain', go);
				response.once('close', go);
			});
		}
	}
	response.end();
}

async function answer(request, response) {
	const path = decodeURIComponent(new URL(request.url, 'http://here').pathname);
	const file = resolve(join(ROOT, path.endsWith('/') ? `${path}index.html` : path));
	const say = (status, bytes) => {
		if (opt.log) {
			console.log(`${(performance.now() / 1000).toFixed(2).padStart(8)} ${status} ${String(bytes).padStart(9)} ${path}`);
		}
	};
	if (path === '/imprint' && request.method === 'HEAD') {
		// The page asks who runs this server (tools/web/shell.html). Nobody
		// has said so.
		response.writeHead(204).end();
		say(204, 0);
		return;
	}
	const inside = file.startsWith(ROOT + sep);
	if (!inside || !['GET', 'HEAD'].includes(request.method) || !(await stat(file).catch(() => null))?.isFile()) {
		response.writeHead(404, { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store' }).end('not here');
		say(404, 0);
		return;
	}
	let data = await readFile(file);
	if (opt.server && file.endsWith('index.html')) {
		// So the title offers to play with others (build.mjs --together).
		data = Buffer.from(data.toString('utf8').replace('<head>', '<head><script>window.scrapRiotTogether = true;</script>'));
	}
	const tag = `"${createHash('sha256').update(data).digest('hex').slice(0, 16)}"`;
	const head = {
		'Content-Type': TYPES[extname(file)] || 'application/octet-stream',
		'Cache-Control': HASHED.test(path) ? 'public, max-age=31536000, immutable' : 'no-cache',
		'X-Content-Type-Options': 'nosniff',
		ETag: tag,
	};
	if (opt.declare && data[0] === 0x1f && data[1] === 0x8b) {
		head['Content-Encoding'] = 'gzip';
	}
	if (request.headers['if-none-match'] === tag) {
		response.writeHead(304, head).end();
		say(304, 0);
		return;
	}
	// The rest of a file, after the line broke off.
	const from = Number(/^bytes=(\d+)-$/.exec(request.headers.range || '')?.[1] || 0);
	const part = from > 0 && from < data.length;
	const body = part ? data.subarray(from) : data;
	if (part) {
		head['Content-Range'] = `bytes ${from}-${data.length - 1}/${data.length}`;
	}
	response.writeHead(part ? 206 : 200, { ...head, 'Accept-Ranges': 'bytes', 'Content-Length': body.length });
	say(part ? 206 : 200, request.method === 'HEAD' ? 0 : body.length);
	if (request.method === 'HEAD') {
		response.end();
	} else {
		await send(response, body);
	}
}

// A browser that wants to play with others: from here on the game's server
// talks to it, word for word.
function hand_on(request, browser, begun) {
	const server = connect(opt.server, '127.0.0.1');
	const over = () => {
		server.destroy();
		browser.destroy();
	};
	for (const end of [server, browser]) {
		end.on('error', over);
		end.on('close', over);
		end.setNoDelay(true);
	}
	const head = [`${request.method} ${request.url} HTTP/1.1`];
	for (let i = 0; i < request.rawHeaders.length; i += 2) {
		head.push(`${request.rawHeaders[i]}: ${request.rawHeaders[i + 1]}`);
	}
	server.write(`${head.join('\r\n')}\r\n\r\n`);
	server.write(begun);
	server.pipe(browser);
	browser.pipe(server);
}

if (opt.together) {
	opt.server ||= 8061;
	const names = process.env.GODOT ? [process.env.GODOT] : ['godot_console', 'godot'];
	const godot = names.find((name) => spawnSync(name, ['--version']).status === 0);
	if (!godot) {
		console.error('serve: Godot is not on the path');
		process.exit(1);
	}
	const server = spawn(godot, ['--headless', '--path', join(HOME, 'game'), 'res://server/server.tscn', '--', `--port=${opt.server}`], { stdio: ['ignore', 'inherit', 'inherit'] });
	server.on('exit', (code) => {
		console.error(`serve: the game's server ended (${code})`);
		process.exit(1);
	});
	process.on('exit', () => server.kill());
	for (const end of ['SIGINT', 'SIGTERM']) {
		process.on(end, () => process.exit(0));
	}
}

createServer((request, response) => {
	answer(request, response).catch((error) => {
		console.error(`${request.url}: ${error.message}`);
		response.destroy();
	});
}).on('upgrade', (request, browser, begun) => {
	if (opt.server && new URL(request.url, 'http://here').pathname === '/ws') {
		hand_on(request, browser, begun);
	} else {
		browser.destroy();
	}
}).listen(opt.port, opt.host, () => {
	console.log(`${ROOT} at http://${opt.host}:${opt.port}/${opt.mbit ? `, ${opt.mbit} megabits a second` : ''}`);
});
