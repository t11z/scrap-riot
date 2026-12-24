// Builds the browser version: exports the game with Godot and puts beside
// the page what the page fetches.
//
//   node tools/web/build.mjs [--out DIR]          (default: export/web)
//
//   --check      only looks whether everything it needs is there
//   --debug      with an engine that says on the page's console which line of a
//                script went wrong. The one that is meant for players keeps
//                silent about it (default: export/web_debug)
//   --together   for a web server with a game server behind it, as in the image
//                (Dockerfile): the title offers to play with others
//
// What it leaves there:
//   index.html                 the page. The only file that keeps its name
//                              while its contents change, so browsers have to
//                              ask for it every time (Cache-Control: no-cache)
//   engine.HASH.*              Godot, its program squeezed with gzip (the page
//                              unpacks it, the server need not know. If it
//                              does and declares it, that is fine as well)
//   game.HASH.pck              the game without its large textures, cut into
//   game.FOLDER.HASH.pck       parts: see cut()
//   pictures.HASH.js           fetches all this and packs the pictures for the
//                              graphics card (tools/web/pictures.js)
//   pictures/NAME.HASH.avif    the pictures (assets/pictures)
//   voice/LINE.HASH.ogg        what the coach says (game/assets/voice), fetched
//                              line by line during the lesson
//   music/NAME.HASH.ogg        the music (game/assets/music). The page fetches
//                              it when the title is up (tools/web/music.js,
//                              which goes into the page)
//                              Without the sounds, which not everybody may have
//                              (tools/sounds.mjs), both folders stay empty
//   icon.HASH.png              the icon in the browser's tab, and a larger one
//   touch-icon.HASH.png        for home screens (game/tools/make_icon.gd)
//
// HASH comes from the contents: a file that changes gets a new name, one that
// stays the same keeps it. Browsers may therefore keep all of these for ever
// (Cache-Control: public, max-age=31536000, immutable), and after an update
// they fetch only what is new. tools/web/serve.mjs is a server that does so.
//
// Needs Godot with the web export templates on the path (or in the variable
// GODOT) and Node 22 or newer. The page itself is made by make_shell.py, the
// pictures by bake_pictures.py; both are kept in the repository.
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const PICTURES = join(ROOT, 'assets', 'pictures');
const MUSIC = join(ROOT, 'game', 'assets', 'music');
const VOICE = join(ROOT, 'game', 'assets', 'voice');
const RAW = join(ROOT, 'build', 'web_export');
const args = process.argv.slice(2);
const DEBUG = args.includes('--debug');
const CHECK = args.includes('--check');
const TOGETHER = args.includes('--together');
const OUT = resolve(args.includes('--out') ? args[args.indexOf('--out') + 1] : join(ROOT, 'export', DEBUG ? 'web_debug' : 'web'));
// The parts of a page that may be larger do not fit into the browsers' stores
// for fetched files (Chrome keeps nothing above an eighth of its store).
const LARGEST = 38e6;

function stop(message) {
	console.error(`build: ${message}`);
	process.exit(1);
}

// Godot packs the whole game into one file. That is too large for the stores of
// the browsers, and every changed line in a script would move what lies behind
// it. So the pack is laid out anew and cut: in front the list of its files with
// the scripts and all that is small, then one part for each folder with a lot
// in it. One behind the other the parts are a pack again (pictures.js joins
// them), and most updates change only the first.
const OWN_PART = 1e6;

function cut(pack) {
	const HEAD = 112;
	const number = (at) => pack.readUInt32LE(at);
	const place = (at) => Number(pack.readBigUInt64LE(at));
	if (pack.toString('latin1', 0, 4) !== 'GDPC' || number(4) !== 4 || number(20) !== 2 || place(24) !== HEAD) {
		stop('Godot lays out its packs in another way now, cut() has to learn it');
	}

	// An entry of the list: length of the name, name, place and size of the
	// file (counted from the end of the head), checksum, flags.
	const folders = new Map();
	const list = [];
	let at = place(32) + 4;
	for (let left = number(at - 4); left > 0; left--) {
		const behind = at + 4 + number(at);
		const name = pack.toString('utf8', at + 4, behind).replace(/\0+$/, '');
		const from = HEAD + place(behind);
		const file = { entry: Buffer.from(pack.subarray(at, behind + 36)), data: pack.subarray(from, from + place(behind + 8)) };
		const folder = name.split('/').slice(0, -1).slice(0, 2).join('/');
		folders.set(folder, [...(folders.get(folder) ?? []), file]);
		list.push(file);
		at = behind + 36;
	}
	const parts = [{ name: '', files: [] }];
	for (const [folder, files] of [...folders].sort(([a], [b]) => (a < b ? -1 : 1))) {
		if (files.reduce((sum, file) => sum + file.data.length, 0) < OWN_PART) {
			parts[0].files.push(...files);
		} else {
			parts.push({ name: `${folder.split('/').pop()}.`, files });
		}
	}

	// Every file begins at a multiple of 16, as Godot has it.
	const room = (bytes) => Math.ceil(bytes / 16) * 16;
	const filled = (data) => Buffer.concat([data], room(data.length));
	let end = room(HEAD + 4 + list.reduce((sum, file) => sum + file.entry.length, 0));
	for (const file of parts.flatMap((part) => part.files)) {
		file.entry.writeBigUInt64LE(BigInt(end - HEAD), file.entry.length - 36);
		end += room(file.data.length);
	}
	const head = Buffer.from(pack.subarray(0, HEAD + 4));
	head.writeBigUInt64LE(BigInt(HEAD), 32);
	head.writeUInt32LE(list.length, HEAD);
	const front = filled(Buffer.concat([head, ...list.map((file) => file.entry)]));
	return parts.map(({ name, files }) => ({ name, data: Buffer.concat([...(name ? [] : [front]), ...files.map((file) => filled(file.data))]) }));
}

function hash(...parts) {
	const sum = createHash('sha256');
	for (const part of parts) {
		sum.update(part);
	}
	return sum.digest('hex').slice(0, 10);
}

function godot() {
	const names = process.env.GODOT ? [process.env.GODOT] : ['godot_console', 'godot'];
	const name = names.find((n) => spawnSync(n, ['--version']).status === 0);
	return name || stop('Godot is not on the path');
}

// The textures the page fetches as pictures.
const LEFT_OUT = /[\\/]assets[\\/](models[\\/][^\\/]*_(color|normal|orm)|ground[\\/][^\\/]*|figures[\\/]colour)\.res$/;

// The page in the repository has to be the one made from tools/web/shell.html.
function check_page() {
	const plain = (text) => text.replace(/<!--[\s\S]*?-->\n/, '').replace(/base64,[A-Za-z0-9+/=]*/, 'base64,').replace('@LOGO@', '').replace(/\r\n/g, '\n');
	const source = plain(readFileSync(join(ROOT, 'tools', 'web', 'shell.html'), 'utf8'));
	const made = plain(readFileSync(join(ROOT, 'game', 'web', 'shell.html'), 'utf8'));
	if (source !== made) {
		stop('game/web/shell.html is out of date, run: python tools/web/make_shell.py');
	}
}

// Every large texture the export leaves out needs its picture, or the game
// would stand there grey.
function check_pictures(list) {
	const assets = join(ROOT, 'game', 'assets');
	const left_out = readdirSync(assets, { recursive: true })
		.filter((f) => LEFT_OUT.test(join(assets, f)))
		.map((f) => f.replaceAll('\\', '/').slice(0, -4));
	const without = left_out.filter((name) => !list[name] || !existsSync(join(PICTURES, `${name}.avif`)));
	const extra = Object.keys(list).filter((name) => !left_out.includes(name));
	if (without.length > 0 || extra.length > 0) {
		stop(`run python tools/web/bake_pictures.py; no picture for: ${without.join(', ') || '-'}; no texture for: ${extra.join(', ') || '-'}`);
	}
}

function export_game() {
	rmSync(RAW, { recursive: true, force: true });
	mkdirSync(RAW, { recursive: true });
	const target = relative(join(ROOT, 'game'), join(RAW, 'index.html')).replaceAll('\\', '/');
	const run = spawnSync(godot(), ['--headless', '--path', join(ROOT, 'game'), DEBUG ? '--export-debug' : '--export-release', 'Web', target], { encoding: 'utf8', maxBuffer: 1 << 26 });
	const said = `${run.stdout}\n${run.stderr}`;
	writeFileSync(join(ROOT, 'build', 'export.log'), said);
	// Without a sound device Godot complains about WASAPI, and in a bare Linux
	// about fontconfig, which would find it the fonts of the system. The first
	// export of a fresh copy also leaves scripts behind that know each other,
	// and says so when it ends. No harm: the pack holds the same as a second
	// one, which comes without that.
	const harmless = /WASAPI|fontconfig|resources still in use at exit|exist at exit in PagedAllocator/;
	const wrong = said.split('\n').filter((line) => /SCRIPT ERROR|Parse Error|SHADER ERROR|^ERROR/.test(line) && !harmless.test(line));
	if (run.status !== 0 || wrong.length > 0 || !existsSync(join(RAW, 'index.pck'))) {
		stop(`the export failed (${run.status}), see build/export.log\n${[...new Set(wrong)].slice(0, 10).join('\n')}`);
	}
}

function main() {
	check_page();
	const list = JSON.parse(readFileSync(join(PICTURES, 'pictures.json'), 'utf8'));
	check_pictures(list);
	if (CHECK) {
		console.log('build: everything is there');
		return;
	}
	export_game();

	// Only what this script made earlier goes.
	mkdirSync(OUT, { recursive: true });
	for (const name of readdirSync(OUT)) {
		if (/^(index|engine|game|pictures|music|voice|icon|touch-icon)(\.|$)/.test(name)) {
			rmSync(join(OUT, name), { recursive: true });
		}
	}
	mkdirSync(join(OUT, 'pictures'));
	mkdirSync(join(OUT, 'music'));
	const put = (name, data) => {
		writeFileSync(join(OUT, name), data);
		if (data.length > LARGEST) {
			console.warn(`build: ${name} has ${(data.length / 1e6).toFixed(1)} MB, browsers may not keep a file that large`);
		}
		return { url: name, bytes: data.length };
	};
	const raw = (name) => readFileSync(join(RAW, name));

	const parts = ['js', 'wasm', 'audio.worklet.js', 'audio.position.worklet.js'];
	const engine = `engine.${hash(...parts.map((part) => raw(`index.${part}`)))}`;
	for (const part of parts.filter((p) => p !== 'wasm')) {
		put(`${engine}.${part}`, raw(`index.${part}`));
	}
	const program = raw('index.wasm');
	const files = [
		{ name: 'engine', parts: [{ ...put(`${engine}.bin`, gzipSync(program, { level: 9 })), unpacked: program.length }], zipped: true },
		{ name: 'game', parts: cut(raw('index.pck')).map(({ name, data }) => put(`game.${name}${hash(data)}.pck`, data)) },
	];
	const packer = readFileSync(join(ROOT, 'tools', 'web', 'pictures.js'));
	const worker = put(`pictures.${hash(packer)}.js`, packer).url;
	const pictures = Object.entries(list).map(([name, about]) => {
		const data = readFileSync(join(PICTURES, `${name}.avif`));
		return { name, ...put(`pictures/${name.replace('/', '_')}.${hash(data)}.avif`, data), ...about };
	});
	// The largest first: then no long one is left for the end.
	pictures.sort((a, b) => b.bytes - a.bytes);
	const bytes = [...files.flatMap((file) => file.parts), ...pictures].reduce((sum, f) => sum + f.bytes, 0);
	const noted = (path) => (existsSync(path) ? JSON.parse(readFileSync(path, 'utf8')) : {});
	const music = Object.keys(noted(join(MUSIC, 'pieces.json'))).map((name) => {
		const data = readFileSync(join(MUSIC, `${name}.ogg`));
		return { name, ...put(`music/${name}.${hash(data)}.ogg`, data) };
	});
	// What the coach says, loaded by those alone who take the lesson.
	mkdirSync(join(OUT, 'voice'));
	const voice = Object.entries(noted(join(VOICE, 'lines.json'))).flatMap(([language, keys]) => Object.keys(keys).map((key) => {
		const data = readFileSync(join(VOICE, language, `${key}.ogg`));
		return { name: `${language}/${key}`, ...put(`voice/${language}_${key.toLowerCase()}.${hash(data)}.ogg`, data) };
	}));
	const player = readFileSync(join(ROOT, 'tools', 'web', 'music.js'), 'utf8');

	let page = raw('index.html').toString('utf8');
	const replace = (what, by) => {
		if (page.split(what).length !== 2) {
			stop(`the page does not name ${what} exactly once`);
		}
		page = page.replace(what, () => by);
	};
	replace('<script src="index.js">', `<script src="${engine}.js">`);
	replace('/*@FILES@*/ null', JSON.stringify({ engine, worker, bytes, files, pictures }));
	replace('/*@PLAYER@*/', player);
	if (TOGETHER) {
		// Read by game/client/together/page_link.gd.
		replace('<head>', '<head>\n\t\t<script>window.scrapRiotTogether = true;</script>');
	}
	replace('/*@MUSIC@*/ {}', JSON.stringify(Object.fromEntries(music.map((piece) => [piece.name, piece.url]))));
	replace('/*@VOICE@*/ {}', JSON.stringify(Object.fromEntries(voice.map((line) => [line.name, line.url]))));
	for (const [name, as] of [['index.icon.png', 'icon'], ['index.apple-touch-icon.png', 'touch-icon']]) {
		replace(`href="${name}"`, `href="${put(`${as}.${hash(raw(name))}.png`, raw(name)).url}"`);
	}
	put('index.html', Buffer.from(page));

	const size = (list_of) => `${(list_of.reduce((sum, f) => sum + f.bytes, 0) / 1e6).toFixed(1)} MB`;
	console.log(`engine ${size(files[0].parts)}, game ${size(files[1].parts)} in ${files[1].parts.length} parts, ${pictures.length} pictures ${size(pictures)}, together ${size([{ bytes }])}; ${music.length} pieces of music ${size(music)}, ${voice.length} spoken lines ${size(voice)}`);
	if (!existsSync(join(ROOT, 'game', 'assets', 'audio'))) {
		console.log('no sounds here, so this version keeps quiet. Who may have them: node tools/sounds.mjs');
	}
	const count = (dir) => readdirSync(dir, { recursive: true, withFileTypes: true }).filter((entry) => entry.isFile()).length;
	console.log(`${relative(ROOT, OUT) || OUT}: ${count(OUT)} files, page ${(statSync(join(OUT, 'index.html')).size / 1e3).toFixed(0)} KB`);
}

main();
