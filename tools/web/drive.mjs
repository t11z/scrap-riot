// Opens the web build in a browser without a window (browser.mjs), lets it
// run and brings back what a check needs: the lines the game printed, a
// picture of the page and a recording of its sound.
//
//   node tools/web/drive.mjs --url "http://127.0.0.1:8060/index.html?soundtest" \
//       --until "soundtest done" --timeout 40 --wav build/web/test.wav \
//       --shot build/web/test.png --autoplay --click 800,450@3.5
//
//   --browser PATH   the headless shell to start (default: the newest that
//                    browser.mjs finds). Edge and Chrome are not started
//   --until TEXT     stop when the game prints a line that contains TEXT
//   --timeout SEC    stop after this long at the latest (default 60)
//   --autoplay       let the page play sound without a click
//   --loud           send it to the speakers as well. Otherwise it is only
//                    recorded
//   --click X,Y@SEC  click at a place of the page SEC seconds after it opened
//                    (several allowed); X and Y between 0 and 1 are parts of
//                    the page's width and height
//   --right X,Y@SEC  the same with the right button
//   --drag X,Y,X2,Y2@SEC  press there, pull to the second place within half a
//                    second and let go
//   --move X,Y@SEC   only move the pointer there, without a click (several
//                    allowed): for what shows under a resting pointer
//   --key KEY@SEC    press a key and let it go (several allowed); KEY is a
//                    letter, a digit or one of Escape, Space, Tab, Enter,
//                    F1 to F12 and the arrows (ArrowLeft ...). KEY+LEN@SEC
//                    holds it for LEN seconds
//   --wheel X,Y,BY*N@SEC  turn the wheel there: N events of BY pixels each, a
//                    hundredth of a second apart (*N may be left out). A
//                    wheel with clicks gives 120 a click, two fingers on a
//                    touchpad many small ones; up is negative
//   --pinch X,Y,BY*N@SEC  the same as two fingers that spread or close
//   --leave SEC      the pointer leaves the page (several allowed)
//   --ask JS@SEC     print what this line of JavaScript says SEC seconds
//                    after the page opened (several allowed; a promise is
//                    waited for)
//   --reload SEC     load the page anew SEC seconds after it opened, as a
//                    second visit: what the browser kept of the first (its
//                    cache, the game's settings) is still there
//   --wav FILE       save what the page played     --shot FILE  save a picture
//   --tracks         with --wav: also save each of the page's sound outputs by
//                    itself (FILE_1 is the engine, FILE_2 the music)
//   --shot-at S,S    with --shot: also save a picture at each of these
//                    seconds after the page opened (FILE_1, FILE_2 ...)
//   --film DIR       save what the browser shows as it changes, one picture
//                    for each change, named by the second it was shown at.
//                    These come from the browser itself, so they also show
//                    what moves while the page is busy
//   --size WxH       size of the page (default 1600x900)
//   --view WxH       the same for a page that is to be as large as on another
//                    screen, see --dense
//   --dense N        with --view: N pixels of the screen for each of the
//                    page's, as where Windows shows everything at 150 %
//   --net MBIT       fetch no faster than this many megabits a second
//                    (the page itself only: the game's worker fetches at full
//                    speed. For a slow line start the server with
//                    serve.mjs --mbit instead)
//   --flag FLAG      one more flag for the browser (several allowed)
//   --cpu N          slow the page's processor work down N times, to stand
//                    in for a weaker computer (the graphics card is not slowed)
//   --profile S@T    watch for S seconds from second T on where the page
//                    spends its processor time, and list the top functions
//   --calls          count the game's calls to the graphics card during a
//                    measuring run (slows the page down)
//   --quiet          do not repeat the game's lines
//   --details        say what the page did with its sound (contexts, nodes
//                    connected, sources started, worklets loaded)
//
// Needs Node 22 or newer and a headless shell. The browser runs with a
// throwaway profile that is deleted afterwards.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { open_browser } from './browser.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const opt = { clicks: [], flags: [], timeout: 60, size: '1600x900' };
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  const next = () => args[++i];
  if (a === '--url') opt.url = next();
  else if (a === '--browser') opt.browser = next();
  else if (a === '--until') opt.until = next();
  else if (a === '--timeout') opt.timeout = Number(next());
  else if (a === '--autoplay') opt.autoplay = true;
  else if (a === '--loud') opt.loud = true;
  else if (a === '--click') opt.clicks.push(next());
  else if (a === '--right') opt.clicks.push(`right:${next()}`);
  else if (a === '--move') opt.clicks.push(`move:${next()}`);
  else if (a === '--key') opt.clicks.push(`key:${next()}`);
  else if (a === '--drag') opt.clicks.push(`drag:${next()}`);
  else if (a === '--wheel') opt.clicks.push(`wheel:${next()}`);
  else if (a === '--pinch') opt.clicks.push(`pinch:${next()}`);
  else if (a === '--leave') opt.clicks.push(`leave:0,0@${next()}`);
  else if (a === '--ask') opt.clicks.push(`ask:${next()}`);
  else if (a === '--reload') opt.reload = Number(next());
  else if (a === '--wav') opt.wav = next();
  else if (a === '--tracks') opt.tracks = true;
  else if (a === '--shot') opt.shot = next();
  else if (a === '--shot-at') opt.shotAt = next().split(',').map(Number);
  else if (a === '--view') opt.view = next();
  else if (a === '--dense') opt.dense = Number(next());
  else if (a === '--film') opt.film = next();
  else if (a === '--net') opt.net = Number(next());
  else if (a === '--size') opt.size = next();
  else if (a === '--flag') opt.flags.push(next());
  else if (a === '--quiet') opt.quiet = true;
  else if (a === '--details') opt.details = true;
  else if (a === '--cpu') opt.cpu = Number(next());
  else if (a === '--profile') opt.profile = next();
  else if (a === '--calls') opt.calls = true;
  else throw new Error(`unknown option ${a}`);
}
if (!opt.url) {
  throw new Error('--url is needed');
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const [width, height] = opt.size.split('x').map(Number);
const browser = await open_browser({
  path: opt.browser,
  wide: width,
  high: height,
  flags: [
    // The second is what players' browsers do.
    `--autoplay-policy=${opt.autoplay ? 'no-user-gesture-required' : 'document-user-activation-required'}`,
    ...(opt.loud ? [] : ['--mute-audio']),
    ...opt.flags,
  ],
});

let ws = null;
let nextId = 1;
const pending = new Map();
const lines = [];
let started = 0;
let done = false;
const filmed = [];

function send(method, params = {}) {
  const id = nextId++;
  ws.send(JSON.stringify({ id, method, params }));
  return new Promise((resolve, reject) => pending.set(id, { resolve, reject }));
}

async function evaluate(expression) {
  const r = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (r.exceptionDetails) {
    throw new Error(r.exceptionDetails.text);
  }
  return r.result.value;
}

const KEYS = { Escape: 27, Space: 32, Tab: 9, Enter: 13, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40 };

// A key pressed for a moment, a pull with the mouse, a turn of the wheel, the
// pointer gone from the page, or a question to the page.
async function act(c) {
  if (c.sort === 'drag') {
    const [x, y, x2, y2] = c.what.split(',').map(Number);
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
    await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
    for (let i = 1; i <= 25; i++) {
      await sleep(20);
      await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x + (x2 - x) * i / 25, y: y + (y2 - y) * i / 25, button: 'left', buttons: 1 });
    }
    await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: x2, y: y2, button: 'left', clickCount: 1 });
    return undefined;
  }
  if (c.sort === 'wheel' || c.sort === 'pinch') {
    const [place, times] = c.what.split('*');
    const [x, y, deltaY] = place.split(',').map(Number);
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
    for (let i = 0; i < Number(times ?? 1); i++) {
      await send('Input.dispatchMouseEvent', { type: 'mouseWheel', x, y, deltaX: 0, deltaY, modifiers: c.sort === 'pinch' ? 2 : 0 });
      await sleep(10);
    }
    return undefined;
  }
  if (c.sort === 'ask') {
    return JSON.stringify(await evaluate(c.what));
  }
  if (c.sort === 'leave') {
    const view = await evaluate('[window.innerWidth, window.innerHeight]');
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: view[0] / 2, y: -20 });
    return undefined;
  }
  const letter = /^[a-z]$/i.test(c.what);
  const digit = /^[0-9]$/.test(c.what);
  const f = /^F([0-9]+)$/.exec(c.what);
  const code = letter ? `Key${c.what.toUpperCase()}` : digit ? `Digit${c.what}` : c.what;
  const number = letter || digit ? c.what.toUpperCase().charCodeAt(0) : f ? 111 + Number(f[1]) : KEYS[c.what];
  const key = letter ? c.what.toLowerCase() : c.what === 'Space' ? ' ' : c.what;
  const event = { code, key, windowsVirtualKeyCode: number, nativeVirtualKeyCode: number };
  await send('Input.dispatchKeyEvent', { type: letter || digit ? 'keyDown' : 'rawKeyDown', ...event, ...(letter || digit ? { text: key } : {}) });
  await sleep(c.hold > 0 ? c.hold * 1000 : 60);
  await send('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
  return undefined;
}

function save(path, data) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, data);
}

function wavHeader(bytes, rate) {
  const h = Buffer.alloc(44);
  h.write('RIFF', 0);
  h.writeUInt32LE(36 + bytes, 4);
  h.write('WAVEfmt ', 8);
  h.writeUInt32LE(16, 16);
  h.writeUInt16LE(1, 20);
  h.writeUInt16LE(2, 22);
  h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate * 4, 28);
  h.writeUInt16LE(4, 32);
  h.writeUInt16LE(16, 34);
  h.write('data', 36);
  h.writeUInt32LE(bytes, 40);
  return h;
}

let code = 0;
try {
  ws = new WebSocket(await browser.page());
  await new Promise((resolve, reject) => {
    ws.onopen = resolve;
    ws.onerror = () => reject(new Error('no connection to the page'));
  });
  ws.onmessage = (m) => {
    const msg = JSON.parse(m.data);
    if (msg.id && pending.has(msg.id)) {
      const p = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) p.reject(new Error(msg.error.message));
      else p.resolve(msg.result);
      return;
    }
    if (msg.method === 'Runtime.consoleAPICalled') {
      const text = msg.params.args.map((a) => (a.value !== undefined ? String(a.value) : a.description ?? '')).join(' ');
      const at = (Date.now() - started) / 1000;
      lines.push({ at, kind: msg.params.type, text });
      if (!opt.quiet) {
        console.log(`${at.toFixed(2).padStart(7)} ${msg.params.type === 'log' ? '' : `[${msg.params.type}] `}${text}`);
      }
      if (opt.until && text.includes(opt.until)) {
        done = true;
      }
    } else if (msg.method === 'Page.screencastFrame') {
      // When the browser showed it, not when it arrived here.
      const shown = msg.params.metadata?.timestamp;
      const at = ((shown ? shown * 1000 : Date.now()) - started) / 1000;
      filmed.push(at);
      save(join(opt.film, `f_${at.toFixed(2).padStart(7, '0')}.jpg`), Buffer.from(msg.params.data, 'base64'));
      ws.send(JSON.stringify({ id: nextId++, method: 'Page.screencastFrameAck', params: { sessionId: msg.params.sessionId } }));
    } else if (msg.method === 'Runtime.exceptionThrown') {
      const d = msg.params.exceptionDetails;
      const text = `${d.text} ${d.exception?.description ?? ''}`;
      lines.push({ at: (Date.now() - started) / 1000, kind: 'exception', text });
      console.log(`[exception] ${text}`);
    }
  };
  await send('Page.enable');
  await send('Runtime.enable');
  const probe = readFileSync(join(here, 'probe.js'), 'utf8');
  await send('Page.addScriptToEvaluateOnNewDocument', { source: `window.__probeCalls = ${opt.calls ? 'true' : 'false'};\n${probe}` });
  if (opt.cpu > 1) {
    await send('Emulation.setCPUThrottlingRate', { rate: opt.cpu });
  }
  if (opt.view) {
    const [w, h] = opt.view.split('x').map(Number);
    await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: opt.dense || 1, mobile: false });
  }
  if (opt.net > 0) {
    await send('Network.enable');
    const bytes = (opt.net * 1e6) / 8;
    await send('Network.emulateNetworkConditions', { offline: false, latency: 20, downloadThroughput: bytes, uploadThroughput: bytes });
  }
  started = Date.now();
  if (opt.film) {
    await send('Page.startScreencast', { format: 'jpeg', quality: 80, everyNthFrame: 1 });
  }
  await send('Page.navigate', { url: opt.url });

  // Where the processor time goes: [seconds, from second].
  const watch = opt.profile ? opt.profile.split('@').map(Number) : null;
  let watching = 0;
  let profile = null;
  if (watch) {
    await send('Profiler.enable');
    await send('Profiler.setSamplingInterval', { interval: 250 });
  }

  const clicks = opt.clicks
    .map((c) => {
      const sort = c.slice(0, c.indexOf(':'));
      if (['key', 'ask', 'leave', 'drag', 'wheel', 'pinch'].includes(sort)) {
        const cut = c.lastIndexOf('@');
        const what = c.slice(sort.length + 1, cut);
        const [key, hold] = sort === 'key' ? what.split('+') : [what];
        return { sort, what: key, hold: Number(hold ?? 0), at: Number(c.slice(cut + 1)), done: false };
      }
      const move = c.startsWith('move:');
      const right = c.startsWith('right:');
      const [place, at] = c.slice(c.indexOf(':') + 1).split('@');
      const [x, y] = place.split(',').map(Number);
      return { x, y, at: Number(at ?? 0), done: false, move, button: right ? 'right' : 'left' };
    })
    .sort((a, b) => a.at - b.at);
  const early = (opt.shot && opt.shotAt ? opt.shotAt : []).map((at, i) => ({ at, i, done: false }));
  while (!done && (Date.now() - started) / 1000 < opt.timeout) {
    await sleep(50);
    const now = (Date.now() - started) / 1000;
    for (const e of early) {
      if (!e.done && now >= e.at) {
        e.done = true;
        // The page may be busy for seconds; the picture comes when it answers.
        const shot = await send('Page.captureScreenshot', { format: 'png' });
        const dot = opt.shot.lastIndexOf('.');
        save(`${opt.shot.slice(0, dot)}_${e.i + 1}${opt.shot.slice(dot)}`, Buffer.from(shot.data, 'base64'));
        if (!opt.quiet) {
          console.log(`${((Date.now() - started) / 1000).toFixed(2).padStart(7)} (picture ${e.i + 1}, asked for at ${e.at} s)`);
        }
      }
    }
    if (watch && watching === 0 && now >= watch[1]) {
      watching = 1;
      await send('Profiler.start');
    } else if (watch && watching === 1 && now >= watch[1] + watch[0]) {
      watching = 2;
      profile = (await send('Profiler.stop')).profile;
    }
    if (opt.reload > 0 && now >= opt.reload) {
      opt.reload = 0;
      if (!opt.quiet) {
        console.log(`${now.toFixed(2).padStart(7)} (the page is loaded anew)`);
      }
      await send('Page.reload');
    }
    for (const c of clicks) {
      if (!c.done && now >= c.at) {
        c.done = true;
        if (c.sort) {
          const answer = await act(c);
          if (!opt.quiet || c.sort === 'ask') {
            console.log(`${now.toFixed(2).padStart(7)} (${c.sort} ${c.what}${answer === undefined ? '' : `: ${answer}`})`);
          }
          continue;
        }
        const view = await evaluate('[window.innerWidth, window.innerHeight]');
        const x = c.x <= 1 ? c.x * view[0] : c.x;
        const y = c.y <= 1 ? c.y * view[1] : c.y;
        await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
        if (!c.move) {
          await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: c.button, clickCount: 1 });
          await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: c.button, clickCount: 1 });
        }
        if (!opt.quiet) {
          console.log(`${now.toFixed(2).padStart(7)} (${c.move ? 'pointer' : c.button === 'right' ? 'right click' : 'click'} at ${Math.round(x)}, ${Math.round(y)})`);
        }
      }
    }
  }
  if (opt.until && !done) {
    console.log(`timed out waiting for "${opt.until}"`);
    code = 2;
  }
  if (opt.film) {
    await send('Page.stopScreencast');
    // The longest stretch in which the browser showed nothing new.
    let gap = 0;
    let from = 0;
    for (let i = 1; i < filmed.length; i++) {
      if (filmed[i] - filmed[i - 1] > gap) {
        gap = filmed[i] - filmed[i - 1];
        from = filmed[i - 1];
      }
    }
    console.log(`film: ${filmed.length} pictures in ${opt.film}, longest stretch without a new one ${gap.toFixed(2)} s from ${from.toFixed(2)} s`);
  }
  await sleep(300);

  // Which graphics card draws the page, and how large it is.
  const gpu = await evaluate(`(() => {
    const gl = document.createElement('canvas').getContext('webgl2');
    if (!gl) return 'no WebGL 2';
    const ext = gl.getExtension('WEBGL_debug_renderer_info');
    return ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
  })()`);
  const view = await evaluate('`${window.innerWidth}x${window.innerHeight} at ${window.devicePixelRatio}x, visible: ${document.visibilityState}`');
  console.log(`browser: ${browser.name}`);
  console.log(`graphics: ${gpu}`);
  console.log(`page: ${view}`);

  if (watching === 1) {
    profile = (await send('Profiler.stop')).profile;
  }
  if (profile) {
    // Time of each function itself, without what it calls.
    const own = new Map();
    const byId = new Map(profile.nodes.map((n) => [n.id, n]));
    let total = 0;
    profile.samples.forEach((id, i) => {
      const n = byId.get(id);
      const f = n.callFrame;
      const name = `${f.functionName || '(anonymous)'}${f.url ? ` [${f.url.split('/').pop().split('?')[0]}]` : ''}`;
      const dt = profile.timeDeltas[i] / 1000;
      own.set(name, (own.get(name) ?? 0) + dt);
      total += dt;
    });
    const top = [...own.entries()].sort((a, b) => b[1] - a[1]).slice(0, 45);
    console.log(`profile: ${total.toFixed(0)} ms watched, own time of the top functions:`);
    for (const [name, ms] of top) {
      console.log(`profile: ${((ms * 100) / total).toFixed(1).padStart(5)} %  ${name}`);
    }
  }

  const loop = await evaluate('window.__probe ? ({work: __probe.loop.work, gap: __probe.loop.gap}) : null');
  if (loop && loop.work.length > 10) {
    const at = (list, part) => [...list].sort((a, b) => a - b)[Math.min(list.length - 1, Math.floor(list.length * part))];
    const row = (list) => `median ${at(list, 0.5).toFixed(1)}, 90% ${at(list, 0.9).toFixed(1)}, 99% ${at(list, 0.99).toFixed(1)}, worst ${at(list, 1).toFixed(1)}`;
    const total = loop.gap.reduce((a, b) => a + b, 0);
    console.log(`loop: ${loop.work.length} pictures, ${((loop.gap.length * 1000) / total).toFixed(1)} a second`);
    console.log(`loop: the page's work for a picture in ms: ${row(loop.work)}`);
    console.log(`loop: from picture to picture in ms: ${row(loop.gap)}`);
  }

  if (opt.calls) {
    const calls = await evaluate('window.__probe ? __probe.calls : null');
    const pictures = Math.max(1, loop ? loop.work.length : 1);
    const rows = Object.entries(calls ?? {}).sort((a, b) => b[1] - a[1]);
    const sum = rows.reduce((a, r) => a + r[1], 0);
    console.log(`calls: ${(sum / pictures).toFixed(0)} calls to the graphics card for a picture`);
    for (const [name, n] of rows.slice(0, 60)) {
      console.log(`calls: ${(n / pictures).toFixed(2).padStart(9)}  ${name}`);
    }
    const programs = (await evaluate('window.__probe ? __probe.programs : null')) ?? [];
    // Whatever is built after the game's loading display has gone stalls the game.
    const lifted = (await evaluate('window.scrapRiot && window.scrapRiot.liftedAt ? window.scrapRiot.liftedAt : 0')) ?? 0;
    const late = lifted > 0 ? programs.filter((e) => e.at > lifted) : [];
    console.log(`programs: ${programs.length} built, the page waited ${programs.reduce((a, e) => a + e.wait, 0).toFixed(0)} ms for them in all`);
    if (lifted > 0) {
      console.log(`programs: ${late.length} of them after the loading display had gone (at ${(lifted / 1000).toFixed(2)} s), waited ${late.reduce((a, e) => a + e.wait, 0).toFixed(0)} ms`);
    }
    if (opt.details) {
      // Every program in the order it was built: when, how long the page
      // waited, how long its text is, what it draws (one piece or many
      // alike, colour or depth), whether with the engine's default switches
      // or with those a picture really used, and names from the game's own
      // shader, by which to tell whose it is.
      for (const e of programs) {
        const d = new Set(e.defines.map((x) => x.split(' ')[0]));
        const kind = (d.has('MODE_RENDER_DEPTH') ? 'depth ' : 'colour') + (d.has('USE_INSTANCING') ? ' many' : ' one ');
        const spec = d.has('DISABLE_LIGHTMAP') ? 'used   ' : 'default';
        console.log(`program: ${(e.at / 1000).toFixed(2).padStart(7)} s ${e.wait.toFixed(0).padStart(5)} ms ${String(Math.round(e.chars / 1000)).padStart(4)}k ${kind} ${spec} ${e.own.slice(0, 4).join(' ') || '-'}`);
      }
    }
    for (const e of programs) {
      if (!opt.details && (e.wait >= 100 || late.includes(e))) {
        console.log(`programs: at ${(e.at / 1000).toFixed(2)} s waited ${e.wait.toFixed(0)} ms, ${e.chars} chars, own: ${e.own.join(' ') || '-'} | ${e.defines.join(', ')}`);
      }
    }
    const waits = await evaluate('window.__probe ? __probe.waits : null');
    for (const [name, ms] of Object.entries(waits ?? {}).sort((a, b) => b[1] - a[1]).slice(0, 8)) {
      console.log(`waits: ${(ms / pictures).toFixed(3).padStart(9)} ms a picture in ${name}`);
    }
  }

  if (opt.shot) {
    const shot = await send('Page.captureScreenshot', { format: 'png' });
    save(opt.shot, Buffer.from(shot.data, 'base64'));
  }
  if (await evaluate('Boolean(window.__probe)')) {
    const { frames, before } = await evaluate('({ frames: __probe.frames, before: __probe.peak })');
    if (opt.details) {
      console.log(`gains: ${await evaluate('__probe.gains.slice(0, 80).map((g) => +g.gain.value.toFixed(3)).join(" ")')}`);
      await evaluate('__probe.beep()');
      await sleep(600);
      console.log(`test tone: loudest before ${before.toFixed(4)}, after ${(await evaluate('__probe.peak')).toFixed(4)}`);
    }
    const outputs = await evaluate(`__probe.finish(${frames})`);
    const info = await evaluate('({rate: __probe.rate, t0: __probe.t0, frames: __probe.frames, over: __probe.over, peak: __probe.peak, seen: __probe.seen, state: __probe.state(), marks: __probe.marks})');
    const peak = info.peak > 0 ? `${(20 * Math.log10(info.peak)).toFixed(1)} dBFS` : 'nothing';
    console.log(`sound: ${info.state}, ${(info.frames / Math.max(info.rate, 1)).toFixed(1)} s recorded at ${info.rate} Hz, loudest ${peak}, ${info.over} samples beyond full scale`);
    if (opt.details) {
      console.log(`details: ${JSON.stringify(info.seen)}`);
    }
    if (opt.wav) {
      const name = opt.wav.replace(/\.wav$/, '');
      const save_sound = async (path) => {
        const parts = [];
        const step = 48000 * 10;
        for (let from = 0; from < info.frames; from += step) {
          parts.push(Buffer.from(await evaluate(`__probe.take(${from}, ${step})`), 'base64'));
        }
        const pcm = Buffer.concat(parts);
        save(path, Buffer.concat([wavHeader(pcm.length, info.rate), pcm]));
      };
      await save_sound(opt.wav);
      for (let i = 0; opt.tracks && i < outputs; i++) {
        await evaluate(`__probe.finish(${frames}, ${i})`);
        await save_sound(`${name}_${i + 1}.wav`);
      }
      save(`${name}.json`, JSON.stringify({ rate: info.rate, t0: info.t0, marks: info.marks, seen: info.seen }, null, 1));
    }
  }
} catch (err) {
  console.log(`failed: ${err.message}`);
  code = 1;
} finally {
  await browser.close();
}
process.exit(code);
