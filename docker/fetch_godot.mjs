// Fetches what the image needs of Godot: the editor for the computer that
// builds it, which exports the game, and three of the forty export templates.
// Those come in one archive of 1.3 GB. This reads the archive's table of
// contents and fetches the three alone, 70 MB.
//
//   node docker/fetch_godot.mjs EDITOR_DIR TEMPLATE_DIR amd64|arm64
//
// Every file has to be exactly the one written down here. For another version
// of Godot change VERSION and the sums: those of the two editors stand beside
// their downloads on GitHub, those of the templates are what sha256sum says
// about the files in Godot's own folder of templates.
//
// Needs Node 22 or newer and nothing else.
import { createHash } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { inflateRawSync } from 'node:zlib';

const VERSION = '4.7.2-stable';
const FROM = `https://github.com/godotengine/godot/releases/download/${VERSION}`;
const EDITORS = {
	amd64: ['linux.x86_64', 'cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4'],
	arm64: ['linux.arm64', '5dd0d86405cf7e8adf79fb6377b38ba682a2846cb378ffe5364f38c01ad29b9d'],
};
const TEMPLATES = {
	'web_nothreads_release.zip': 'd3ee2f08cef0cf3cf6678a6355a92a8db48ccdd35cbd2e8bfd5f0e8a0b4032a0',
	'linux_release.x86_64': 'd9f79ab89b5ae369aeed11c6052d402e8218cd503bf85b4a235f9c30c46a7c63',
	'linux_release.arm64': 'f252aaad156ca8afd614ab463445c61b9d5b4daa85e058d77586c3284d300f00',
};

const [editors, templates, computer] = process.argv.slice(2);
if (!EDITORS[computer]) {
	console.error('fetch_godot: for which computer, amd64 or arm64?');
	process.exit(1);
}

const wait = (ms) => new Promise((go) => { setTimeout(go, ms); });

// Fetches a file, or the bytes `from` to `to` of it.
async function get(url, from, to) {
	const part = from !== undefined;
	for (let attempt = 1; ; attempt++) {
		try {
			const answer = await fetch(url, part ? { headers: { Range: `bytes=${from}-${to}` } } : {});
			if (answer.status !== (part ? 206 : 200)) {
				throw new Error(`${url}: ${answer.status}`);
			}
			return Buffer.from(await answer.arrayBuffer());
		} catch (error) {
			if (attempt === 4) {
				throw error;
			}
			await wait(1000 * 2 ** attempt);
		}
	}
}

async function size(url) {
	const answer = await fetch(url, { method: 'HEAD' });
	if (!answer.ok) {
		throw new Error(`${url}: ${answer.status}`);
	}
	return Number(answer.headers.get('content-length'));
}

// Opens a zip archive of so many bytes, of which `read` gives any part. Gives
// back a function that takes one file out of it.
async function open(bytes, read) {
	const end = await read(Math.max(0, bytes - 65557), bytes - 1);
	const at = end.lastIndexOf('PK\x05\x06', undefined, 'latin1');
	const start = end.readUInt32LE(at + 16);
	const table = await read(start, start + end.readUInt32LE(at + 12) - 1);
	const files = new Map();
	for (let i = 0; i < table.length;) {
		const [name, extra, note] = [28, 30, 32].map((k) => table.readUInt16LE(i + k));
		files.set(table.toString('utf8', i + 46, i + 46 + name), { packed: table.readUInt16LE(i + 10) !== 0, bytes: table.readUInt32LE(i + 20), at: table.readUInt32LE(i + 42) });
		i += 46 + name + extra + note;
	}
	return async (name) => {
		const file = files.get(name);
		if (!file) {
			throw new Error(`no ${name} in the archive`);
		}
		const head = await read(file.at, file.at + 29);
		const from = file.at + 30 + head.readUInt16LE(26) + head.readUInt16LE(28);
		const data = await read(from, from + file.bytes - 1);
		return file.packed ? inflateRawSync(data) : data;
	};
}

function check(name, data, sum) {
	const is = createHash('sha256').update(data).digest('hex');
	if (is !== sum) {
		throw new Error(`${name} is not the file it should be, but ${is}`);
	}
	return data;
}

function put(dir, name, data) {
	mkdirSync(dir, { recursive: true });
	writeFileSync(join(dir, name), data, { mode: 0o755 });
	console.log(`${name}: ${(data.length / 1e6).toFixed(1)} MB`);
}

const [system, sum] = EDITORS[computer];
const zip = `Godot_v${VERSION}_${system}.zip`;
const editor = check(zip, await get(`${FROM}/${zip}`), sum);
put(editors, 'godot', await (await open(editor.length, async (from, to) => editor.subarray(from, to + 1)))(`Godot_v${VERSION}_${system}`));

const archive = `${FROM}/Godot_v${VERSION}_export_templates.tpz`;
const template = await open(await size(archive), (from, to) => get(archive, from, to));
for (const [name, its_sum] of Object.entries(TEMPLATES)) {
	put(templates, name, check(name, await template(`templates/${name}`), its_sum));
}
