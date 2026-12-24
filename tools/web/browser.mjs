// The one place that starts a browser for a check. No other script may start
// one by itself.
//
// It takes chrome-headless-shell: what Chrome draws with, without Chrome
// around it, so there is never a window. Edge and Chrome are refused on
// Windows, with a window or without. For every new profile they try whether
// the password of the Windows account is empty. Windows counts each try as a
// failed logon, and after some of them it locks the account for a while
// (https://github.com/MicrosoftEdge/WebView2Feedback/issues/5794).
// chrome-headless-shell has no such code in it.
//
// It comes with Playwright or Puppeteer and is looked for where they keep it.
// This brings it to a computer that has neither:
//
//   npx playwright install chromium --only-shell
//
// In the environment:
//   BROWSER        another one to take. On Windows only a headless shell
//   BROWSER_PORT   use the one that is already running there, for many short
//                  runs in a row. Its flags stay those it was started with
//
// To have one running for that, until Ctrl+C:
//
//   node tools/web/browser.mjs [flags for the browser]
import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { basename, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const windows = process.platform === 'win32';
const sleep = (ms) => new Promise((r) => { setTimeout(r, ms); });
const is_shell = (path) => /headless[-_]shell/i.test(basename(path));

const ALWAYS = [
	'--no-first-run', '--no-default-browser-check', '--disable-sync', '--disable-extensions',
	// Draw at full speed whatever covers the page or takes its focus.
	'--disable-features=CalculateNativeWinOcclusion', '--disable-backgrounding-occluded-windows',
	'--disable-renderer-backgrounding', '--disable-background-timer-throttling',
];

/** The headless shells on this computer, for each source the newest first. */
function shells() {
	const inside = (dir) => (existsSync(dir) ? readdirSync(dir, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name) : []);
	const cache = windows ? process.env.LOCALAPPDATA ?? '' : join(homedir(), '.cache');
	const homes = [
		[process.env.PLAYWRIGHT_BROWSERS_PATH || join(cache, 'ms-playwright'), 'chromium_headless_shell-'],
		[join(homedir(), '.cache', 'puppeteer', 'chrome-headless-shell'), ''],
	];
	const found = [];
	for (const [home, start] of homes) {
		const versions = inside(home).filter((name) => name.startsWith(start));
		for (const version of versions.sort((a, b) => b.localeCompare(a, 'en', { numeric: true }))) {
			for (const folder of inside(join(home, version))) {
				for (const name of ['chrome-headless-shell', 'headless_shell']) found.push(join(home, version, folder, windows ? `${name}.exe` : name));
			}
		}
	}
	return found.filter((path) => existsSync(path));
}

/** Which browser a check gets. Says why when it is none. */
export function find_browser(wish = process.env.BROWSER) {
	if (wish && windows && !is_shell(wish)) {
		throw new Error(`${wish} is not started: on Windows it would count as a failed logon and lock the account in the end. Only a headless shell is, see the head of tools/web/browser.mjs`);
	}
	if (wish && !existsSync(wish)) throw new Error(`there is no browser at ${wish}`);
	const found = wish || shells()[0] || (windows ? '' : ['/usr/bin/google-chrome', '/usr/bin/chromium'].find((path) => existsSync(path)));
	if (!found) throw new Error('no chrome-headless-shell on this computer. This gets it: npx playwright install chromium --only-shell');
	return found;
}

/** A line to the browser itself, not to one of its pages. */
async function dial(address) {
	const socket = new WebSocket(address);
	await new Promise((done, failed) => {
		socket.onopen = done;
		socket.onerror = () => failed(new Error(`no browser answers at ${address}`));
	});
	const waiting = new Map();
	let next = 1;
	socket.onmessage = (m) => {
		const msg = JSON.parse(m.data);
		const who = waiting.get(msg.id);
		waiting.delete(msg.id);
		if (msg.error) who?.failed(new Error(msg.error.message));
		else who?.done(msg.result);
	};
	const ask = (method, params = {}) => new Promise((done, failed) => {
		waiting.set(next, { done, failed });
		socket.send(JSON.stringify({ id: next++, method, params }));
	});
	return { ask, hang_up: () => socket.close() };
}

/**
 * Starts the browser with a profile of its own, or takes the one that
 * BROWSER_PORT names. Whoever opens it closes it as well.
 */
export async function open_browser({ path = '', flags = [], wide = 1600, high = 900 } = {}) {
	let child = null;
	let profile = '';
	let address = '';
	if (process.env.BROWSER_PORT) {
		address = (await (await fetch(`http://127.0.0.1:${process.env.BROWSER_PORT}/json/version`)).json()).webSocketDebuggerUrl;
		console.log(`browser: the one on port ${process.env.BROWSER_PORT}, without ${flags.join(' ') || 'any flags'}`);
	} else {
		const found = find_browser(path || undefined);
		profile = mkdtempSync(join(tmpdir(), 'scrap-riot-web-'));
		// Without these the shell draws on the processor. A flag that names
		// what to draw with comes from somebody who knows better.
		const card = flags.some((f) => /^--use-(angle|gl)=/.test(f)) ? [] : ['--enable-gpu', ...(windows ? ['--use-angle=d3d11'] : [])];
		child = spawn(found, [
			// It picks a free port and says which.
			'--remote-debugging-port=0', `--user-data-dir=${profile}`, ...ALWAYS,
			...(is_shell(found) ? card : ['--headless=new']), `--window-size=${wide},${high}`,
			...flags.filter((f) => !f.startsWith('--headless')), 'about:blank',
		], {
			stdio: ['ignore', 'ignore', 'pipe'],
			windowsHide: true,
			// Otherwise it writes beside its own program, which is not ours.
			env: { ...process.env, CHROME_LOG_FILE: join(profile, 'debug.log') },
		});
		process.on('exit', () => child.kill());
		address = await new Promise((done, failed) => {
			let said = '';
			child.stderr.on('data', (data) => {
				said = (said + data).slice(-4000);
				const at = /DevTools listening on (ws:\S+)/.exec(said);
				if (at) done(at[1]);
			});
			child.on('error', failed);
			child.on('exit', (code) => failed(new Error(`the browser ended with ${code}: ${said}`)));
			setTimeout(() => failed(new Error(`the browser did not answer: ${said}`)), 20000).unref();
		});
	}
	const host = new URL(address).host;
	const line = await dial(address);
	const gone = new Promise((done) => { child?.on('exit', done); });
	return {
		name: (await line.ask('Browser.getVersion')).product,
		pid: child?.pid ?? 0,
		port: Number(host.split(':')[1]),
		gone,

		/**
		 * Where to reach a page of this browser: the one it came with, or a
		 * new one for somebody of their own, who shares neither storage nor
		 * cache with the others.
		 */
		async page({ own = false } = {}) {
			if (child && !own) {
				const tabs = await (await fetch(`http://${host}/json/list`)).json();
				return tabs.find((t) => t.type === 'page').webSocketDebuggerUrl;
			}
			const { browserContextId } = await line.ask('Target.createBrowserContext', { disposeOnDetach: true });
			const { targetId } = await line.ask('Target.createTarget', { url: 'about:blank', browserContextId, width: wide, height: high });
			return `ws://${host}/devtools/page/${targetId}`;
		},

		async close() {
			if (!child) {
				// Its pages go with the line, the browser stays.
				line.hang_up();
				return;
			}
			line.ask('Browser.close').catch(() => {});
			await Promise.race([gone, sleep(3000)]);
			if (child.exitCode === null && child.signalCode === null) {
				if (windows) spawnSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
				else child.kill('SIGKILL');
			}
			try {
				rmSync(profile, { recursive: true, force: true, maxRetries: 8, retryDelay: 300 });
			} catch {
				// A file still held by the closing browser; the system's temp folder cleans up.
			}
		},
	};
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
	const browser = await open_browser({ flags: process.argv.slice(2) });
	console.log(`${browser.name}, process ${browser.pid}. The checks use it with BROWSER_PORT=${browser.port}`);
	process.on('SIGINT', () => browser.close());
	await browser.gone;
	await browser.close();
	process.exit(0);
}
