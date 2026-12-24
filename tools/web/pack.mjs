// Puts the whole browser version into one page that needs no server and no
// installation: copy the folder to a computer, double-click, play.
//
//   node tools/web/pack.mjs [--from DIR] [--out DIR]
//                      (default: from export/web, which build.mjs makes, to
//                      "export/Scrap Riot")
//
// What it leaves there:
//   Scrap Riot.html      the game. Everything the page would fetch lies in
//                        it as text; tools/web/kept.js hands it out
//   Leistungstest.html   opens the game's speed test
//   LIES MICH.txt        what to do with them
//
// For players, a server is better (serve.mjs): there the browser keeps what
// it has fetched and packed, while this page unpacks everything each time.
import { existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '..', '..');
const args = process.argv.slice(2);
const option = (name, usual) => resolve(args.includes(name) ? args[args.indexOf(name) + 1] : usual);
const FROM = option('--from', join(ROOT, 'export', 'web'));
const OUT = option('--out', join(ROOT, 'export', 'Scrap Riot'));

const READ_ME = `SCRAP RIOT AUF EINEM ANDEREN PC

1. Kopiere diesen Ordner auf den PC, zum Beispiel mit einem USB-Stick.

2. Doppelklick auf "Scrap Riot": Das Spiel öffnet sich im Browser. Wie man
   spielt, zeigt dort der Knopf "So geht's".

3. Doppelklick auf "Leistungstest": Gut eine Minute lang raufen 76 Trupps.
   Danach steht auf dem Bildschirm, wie viele Bilder je Sekunde der PC in den
   drei Grafikstufen schafft. Mehr als der Bildschirm zeigen kann, meist 60,
   kommt dabei nie heraus. Schließ vorher andere Programme und steck bei einem
   Laptop das Netzteil an.

Es wird nichts installiert, und das Spiel braucht kein Internet. Zum Entfernen
löschst du den Ordner.
`;

function stop(message) {
	console.error(`pack: ${message}`);
	process.exit(1);
}

if (!existsSync(join(FROM, 'index.html'))) {
	stop(`no browser version in ${FROM}. Run tools/web/build.mjs first.`);
}
let page = readFileSync(join(FROM, 'index.html'), 'utf8');

// Every wish must fit exactly once: a page that has changed so much that one
// does not has to be looked at.
function replace(what, by) {
	const found = page.match(new RegExp(what, 'g')) || [];
	if (found.length !== 1) {
		stop(`"${what}" is ${found.length} times in the page`);
	}
	page = page.replace(new RegExp(what), (...all) => by(...all));
}

const text = (name) => readFileSync(join(FROM, name), 'utf8');
const base64 = (name) => readFileSync(join(FROM, name)).toString('base64');
// Code that lies in the page must not end the element it lies in.
const inside = (code) => code.replace(/<\/(script)/gi, '<\\/$1').replace(/<!--/g, '<\\!--');

const used = new Set(['index.html']);
const using = (name) => {
	used.add(name);
	return name;
};
replace('<script src="(engine\\.[0-9a-f]+\\.js)"></script>', (all, name) => `<script>${inside(text(using(name)))}</script>`);
replace('"worker":"(pictures\\.[0-9a-f]+\\.js)"', (all, name) => `"worker":URL.createObjectURL(new Blob([${inside(JSON.stringify(text(using(name))))}],{type:"text/javascript"}))`);
for (const icon of ['icon', 'touch-icon']) {
	replace(`href="(${icon}\\.[0-9a-f]+\\.png)"`, (all, name) => `href="data:image/png;base64,${base64(using(name))}"`);
}
replace('<head>', (all) => `${all}\n<script>${inside(readFileSync(join(HERE, 'kept.js'), 'utf8'))}</script>`);

const files = readdirSync(FROM, { recursive: true, withFileTypes: true })
	.filter((entry) => entry.isFile())
	.map((entry) => join(entry.parentPath, entry.name).slice(FROM.length + 1).replaceAll('\\', '/'))
	.filter((name) => !used.has(name));
replace('</body>', (all) => `${files.map((name) => `<script type="text/plain" id="kept ${name}">${base64(name)}</script>`).join('\n')}\n${all}`);

mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'Scrap Riot.html'), page);
writeFileSync(join(OUT, 'Leistungstest.html'), `<!DOCTYPE html>
<html lang="de">
<head><meta charset="utf-8"><title>Scrap Riot</title><meta http-equiv="refresh" content="0; url=Scrap%20Riot.html?speedtest"></head>
<body style="background: #17110c"></body>
</html>
`);
// For Windows: its line ends, and a mark that the text is UTF-8.
writeFileSync(join(OUT, 'LIES MICH.txt'), `\ufeff${READ_ME.replaceAll('\n', '\r\n')}`);
console.log(`${OUT}: ${files.length + used.size} files in one page of ${(statSync(join(OUT, 'Scrap Riot.html')).size / 1e6).toFixed(0)} MB`);
