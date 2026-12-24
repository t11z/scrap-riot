// Brings the sounds into the game, for those who may have them.
//
//   node tools/sounds.mjs
//
// The effects, the music and Granny Sprocket's voice were made with
// ElevenLabs. Its terms let them be part of the game, but not be handed out one
// by one, and that is what a public repository does (see assets/README.md). So
// they are kept in a private one that has the same folders as this one, and
// tools/sounds.json names the commit there that belongs to this state of the
// game.
//
// Whoever may read it gets them with this script, into game/assets/audio, music
// and voice, which git leaves alone here. It tells everybody else so and ends
// well: without sounds the game builds, runs and passes its tests, it only
// keeps quiet.
//
//   --from DIR   takes them from this copy of the private repository, as they
//                are there
//   --over       also over sounds that were changed here and kept nowhere else
//   --must       ends with an error when there are none to be had, for a build
//                that is meant for players
//
// Needs Node 22 or newer, and Git unless --from is given.
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const HERE = join(ROOT, 'game', 'assets');
const FOLDERS = ['audio', 'music', 'voice'];
// What this script put here last time: the commit and a checksum for each file.
const NOTE = join(HERE, 'audio', '.fetched.json');
const { repository, commit } = JSON.parse(readFileSync(join(ROOT, 'tools', 'sounds.json'), 'utf8'));

const args = process.argv.slice(2);
const from = args.includes('--from') ? resolve(args[args.indexOf('--from') + 1]) : '';

function stop(message) {
	console.error(`sounds: ${message}`);
	process.exit(1);
}

/** Every file in the three folders below `assets`, with its checksum. */
function listed(assets) {
	const files = {};
	for (const folder of FOLDERS.filter((name) => existsSync(join(assets, name)))) {
		for (const entry of readdirSync(join(assets, folder), { recursive: true, withFileTypes: true })) {
			const path = join(entry.parentPath, entry.name);
			// Godot adds to the .import files what is so on this computer.
			if (entry.isFile() && path !== NOTE && !entry.name.endsWith('.import')) {
				files[path.slice(assets.length + 1).replaceAll('\\', '/')] = createHash('sha256').update(readFileSync(path)).digest('hex').slice(0, 16);
			}
		}
	}
	return files;
}

/** The private repository at the commit wanted, or nothing if it is not for us. */
function fetched() {
	const store = join(ROOT, 'build', 'sounds');
	const git = (...what) => spawnSync('git', what, {
		encoding: 'utf8',
		// Nobody is asked for a password: who has access is signed in already.
		env: { ...process.env, GIT_TERMINAL_PROMPT: '0', GCM_INTERACTIVE: 'never', GIT_LFS_SKIP_SMUDGE: '1' },
	});
	if (!existsSync(join(store, '.git'))) {
		mkdirSync(store, { recursive: true });
		git('init', '--quiet', `--object-format=${commit.length === 64 ? 'sha256' : 'sha1'}`, store);
	}
	const got = git('-C', store, 'fetch', '--quiet', '--depth', '1', repository, commit);
	if (got.status !== 0 || git('-C', store, 'checkout', '--quiet', '--force', commit, '--', 'game/assets').status !== 0) {
		const why = `${got.stderr || got.error || ''}`.trim().split('\n').pop();
		console.log(`sounds: not to be had from ${repository}\n        ${why}`);
		return '';
	}
	return join(store, 'game', 'assets');
}

const note = existsSync(NOTE) ? JSON.parse(readFileSync(NOTE, 'utf8')) : { commit: '', files: {} };
const present = listed(HERE);
if (!from && note.commit === commit && Object.keys(note.files).every((name) => present[name])) {
	console.log(`sounds: the ${Object.keys(present).length} files are here already`);
	process.exit(0);
}

const source = from ? join(from, 'game', 'assets') : fetched();
const wanted = source ? listed(source) : {};
if (Object.keys(wanted).length === 0) {
	if (args.includes('--must')) {
		stop('there are none, and this build must have them');
	}
	console.log('sounds: the game works without them, it only keeps quiet. Why that is so: assets/README.md');
	process.exit(0);
}

const own = Object.keys(present).filter((name) => present[name] !== wanted[name] && present[name] !== note.files[name]);
if (own.length > 0 && !args.includes('--over')) {
	stop(`${own.length} files were changed here and would be lost, such as game/assets/${own[0]}. Keep them, or call this again with --over`);
}
for (const folder of FOLDERS) {
	rmSync(join(HERE, folder), { recursive: true, force: true });
	for (const entry of readdirSync(join(source, folder), { recursive: true, withFileTypes: true }).filter((e) => e.isFile())) {
		const path = join(entry.parentPath, entry.name).slice(source.length + 1);
		mkdirSync(dirname(join(HERE, path)), { recursive: true });
		copyFileSync(join(source, path), join(HERE, path));
	}
}
writeFileSync(NOTE, JSON.stringify({ commit: from ? '' : commit, files: wanted }));
console.log(`sounds: ${Object.keys(wanted).length} files, from ${from || `${repository} at ${commit.slice(0, 10)}`}`);
