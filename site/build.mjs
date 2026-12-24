// Builds the player guide, once for every language the game speaks:
//
//   node site/build.mjs [DIR]                   (default: build/site; one that
//                                               holds anything else is refused)
//   node tools/web/serve.mjs build/site --port 8095    to look at it
//
// Where things come from:
//
//   pages/*.html        the pages, with {WORDS} and {{blocks}} in them
//   guide.csv           what only the guide says, in the format of the game's
//                       own language files. May hold HTML
//   ../game/i18n/*.csv  what the game says. Its languages are the languages
//                       of the guide, and a missing text is an error
//   rules.json          numbers and counters, written by the game itself
//                       (game/tools/tell_rules.gd)
//   pictures/           en/, de/ and so on for those with words in them. A
//                       language without a picture of its own gets the English
//
// In a text, {flag_seconds} is a number from the rules, {flag_seconds:word}
// the same as a word, and {UNIT_BUGGY} what the game calls it.
//
// IMPRINT_URL in the environment adds a link to a page that says who is
// responsible, and {lang} in it becomes the language of the page. The game's
// server hands that one out (docker/imprint.html), so that the address stands in
// one place, and not in the history here.
//
// Needs Node 22 or newer and nothing else.
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, posix, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const GAME = join(HERE, '..', 'game');
const OUT = resolve(process.argv[2] ?? join(HERE, '..', 'build', 'site'));
const FALLBACK = 'en';

const site = JSON.parse(read('site.json'));
const rules = JSON.parse(read('rules.json'));
const imprint = (process.env.IMPRINT_URL ?? '').trim();

const LINKS = {
	...site,
	issues: `${site.repo}/issues/new/choose`,
	licence: `${site.repo}/blob/main/LICENSE`,
	art: `${site.repo}/blob/main/assets/README.md`,
	texts: `${site.repo}/blob/main/site/guide.csv`,
	hosting: `${site.repo}/blob/main/HOSTING.md`,
	ai: `${site.repo}/blob/main/AI-DECLARATION.md`,
	security: `${site.repo}/security/advisories/new`,
};
const NUMBERS = {
	...rules.numbers,
	kinds: rules.doctrines.length,
	small_kinds: rules.doctrines.filter((d) => d.in_little_riot).length,
	...Object.fromEntries(rules.yards.map((y) => [`sectors_${y.key}`, y.sectors])),
};

// The building of every doctrine, and where its sign is in signs.svg.
const BUILDINGS = { masse: 'press', mobil: 'garage', technik: 'workshop', sicht: 'dish', festung: 'fort' };
const ABILITIES = { masse: 'WAVE', mobil: 'TURBO', technik: 'SHORT', sicht: 'MARK', festung: 'MEND' };
const ABILITY_SECONDS = { mobil: 'turbo_seconds', technik: 'short_seconds', sicht: 'mark_seconds' };
const GANGS = ['raccoon', 'crow', 'rat', 'opossum'];
const FOES = ['easy', 'medium', 'hard'];
const STICKERS = 8;
const SECTIONS = ['what', 'start', 'supply', 'gangs', 'buildings', 'troops', 'screen', 'keys', 'riots', 'foes', 'together', 'tricks', 'stuck'];
// Where the numbers sit on the picture of the screen, in hundredths of it.
const MARKS = [[50, 3], [27.8, 12.2], [56.2, 12.2], [27.8, 80], [52.4, 80], [74.6, 80.4], [89, 74.6], [92.4, 11.6]];
const KEYS = {
	MOUSE: ['LEFT', 'DOUBLE', 'SHIFT', 'RIGHT', 'WHEEL'],
	TROOPS: ['E:ALL', 'ATTACK', 'X:STOP', 'GROUP', 'C V:SPECIAL'],
	YARD: ['CAMERA', 'SPACE', 'B Tab:BUILD', 'RALLY', 'SCRAP'],
	REST: ['POINT', 'T:STICKER', 'F:FULL', 'M:MUSIC', 'H F1:HELP', 'P Esc:PAUSE'],
};

const problems = [];
const notes = new Set();
const used = new Set();


// --- Texts ------------------------------------------------------------------

const own = table(join(HERE, 'guide.csv'));
const game = new Map([...table(join(GAME, 'i18n', 'strings.csv')), ...table(join(GAME, 'i18n', 'together.csv'))]);
const languages = Object.keys(game.values().next().value);

for (const [key, says] of own)
	for (const lang of languages)
		if (!says[lang]) problems.push(`guide.csv: ${key} is missing in "${lang}"`);
stop_at_problems();

// A language file as a map: key -> { en: '…', de: '…' }.
function table(path) {
	const [head, ...body] = rows(readFileSync(path, 'utf8'));
	return new Map(body.map((row) => [row[0], Object.fromEntries(head.slice(1).map((lang, i) => [lang, row[i + 1]]))]));
}

function rows(text) {
	const out = [];
	let row = [];
	let cell = '';
	let quoted = false;
	for (let i = 0; i < text.length; i++) {
		const c = text[i];
		if (quoted) {
			if (c !== '"') cell += c;
			else if (text[i + 1] === '"') cell += text[++i];
			else quoted = false;
		} else if (c === '"') quoted = true;
		else if (c === ',' || c === '\n') {
			row.push(cell);
			cell = '';
			if (c === '\n') {
				out.push(row);
				row = [];
			}
		} else if (c !== '\r') cell += c;
	}
	if (cell || row.length) out.push([...row, cell]);
	return out.filter((r) => r.length > 1);
}

// What the game or the guide says to a key.
function say(lang, key) {
	if (own.has(key)) {
		used.add(key);
		return fill(own.get(key)[lang], lang, key);
	}
	if (!game.has(key)) {
		problems.push(`nobody says ${key}`);
		return '';
	}
	return escaped(game.get(key)[lang].replaceAll('\\n', ' '));
}

// The same without any markup, for attributes.
function plain(lang, key) {
	return say(lang, key).replace(/<[^>]*>/g, '').replaceAll('"', '&quot;');
}

function escaped(text) {
	return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}

// Puts words, numbers and links in for the {names}.
function fill(text, lang, where, more = {}) {
	return text.replace(/\{([A-Za-z][A-Za-z0-9_]*)(?::(word|Word))?\}/g, (_, name, form) => {
		if (name in more) return more[name];
		if (name in NUMBERS) return form ? spelt(NUMBERS[name], lang, form === 'Word') : NUMBERS[name];
		if (name in LINKS) return LINKS[name];
		if (own.has(name) || game.has(name)) return say(lang, name);
		problems.push(`${where}: nobody knows {${name}}`);
		return '';
	});
}

function spelt(number, lang, capital) {
	used.add('G_NUMBERS');
	const word = own.get('G_NUMBERS')[lang].split(' ')[number] ?? String(number);
	return capital ? word[0].toUpperCase() + word.slice(1) : word;
}


// --- Pictures ---------------------------------------------------------------

// Where the picture is that a page in this language shows.
function picture_path(name, lang) {
	for (const path of [`${lang}/${name}.webp`, `${name}.webp`, `${FALLBACK}/${name}.webp`]) {
		if (!existsSync(join(HERE, 'pictures', path))) continue;
		if (path.startsWith(`${FALLBACK}/`) && lang !== FALLBACK) notes.add(`"${lang}" has no picture ${name} of its own`);
		return path;
	}
	problems.push(`there is no picture ${name}`);
	return '';
}

// Width and height of a WebP file, so that the page does not jump while it loads.
function size_of(path) {
	const b = readFileSync(path);
	const kind = b.toString('latin1', 12, 16);
	if (kind === 'VP8X') return [1 + b.readUIntLE(24, 3), 1 + b.readUIntLE(27, 3)];
	if (kind === 'VP8L') {
		const n = b.readUInt32LE(21);
		return [1 + (n & 0x3fff), 1 + ((n >> 14) & 0x3fff)];
	}
	return [b.readUInt16LE(26) & 0x3fff, b.readUInt16LE(28) & 0x3fff];
}

function img(page, name, alt, more = 'loading="lazy"') {
	const path = picture_path(name, page.lang);
	if (!path) return '';
	const [w, h] = size_of(join(HERE, 'pictures', path));
	return `<img src="${page.base}pictures/${path}" width="${w}" height="${h}" alt="${alt}" ${more}>`;
}


// --- Blocks -----------------------------------------------------------------

const BLOCKS = {
	// A screenshot. A click shows it as large as it is.
	shot(page, name, alt) {
		return `<a class="shot" href="${page.base}pictures/${picture_path(name, page.lang)}">${img(page, name, plain(page.lang, alt))}</a>`;
	},

	art(page, name, kind = '') {
		return img(page, name, '', `class="${kind}" loading="lazy"`);
	},

	logo(page) {
		return img(page, 'logo', 'Scrap Riot', 'class="logo" fetchpriority="high"');
	},

	menu(page) {
		return SECTIONS.map((id) => `<li><a href="#${id}">${say(page.lang, `G_${id.toUpperCase()}_NAV`)}</a></li>`).join('\n');
	},

	languages(page) {
		return languages.map((lang) => `<a href="${page.base}${lang}/${page.path}" lang="${lang}" hreflang="${lang}"${lang === page.lang ? ' aria-current="true"' : ''}>${own.get('G_LANGUAGE')[lang]}</a>`).join('\n');
	},

	alternates(page) {
		used.add('G_LANGUAGE');
		return languages.map((lang) => `<link rel="alternate" hreflang="${lang}" href="${site.home}${lang}/${page.path}">`).join('\n\t');
	},

	imprint_link(page) {
		used.add('G_IMPRINT');
		return imprint ? `<a href="${escaped(imprint.replaceAll('{lang}', page.lang))}">${say(page.lang, 'G_IMPRINT')}</a>` : '';
	},

	steps(page) {
		const pictures = ['step-pick', 'steps/flag', 'step-choose', 'step-build', 'steps/market', 'steps/storm'];
		return pictures.map((name, i) => `<li class="card step">
	${img(page, name, '')}
	<h3>${say(page.lang, `G_STEP_${i + 1}_TITLE`)}</h3>
	<p>${say(page.lang, `G_STEP_${i + 1}`)}</p>
</li>`).join('\n');
	},

	gangs(page) {
		return GANGS.map((gang) => {
			const key = `GANG_${gang.toUpperCase()}`;
			return `<article class="card poster ${gang}">
	<div class="rays">${img(page, `gangs/${gang}`, '')}</div>
	<h3>${shape(gang)} ${say(page.lang, key)}</h3>
	<p>${say(page.lang, `${key}_HINT`)}</p>
</article>`;
		}).join('\n');
	},

	ring(page) {
		return ring(page);
	},

	buildings(page) {
		return rules.doctrines.map((d) => building(page, d)).join('\n');
	},

	troops(page) {
		return rules.troops.map((t) => troop(page, t)).join('\n');
	},

	// One of them on its own, for the first screen.
	rascals(page) {
		return GANGS.map((gang) => flying(page, `gangs/rascals-${gang}`, `${plain(page.lang, 'UNIT_RABAUKEN')}: ${plain(page.lang, `GANG_${gang.toUpperCase()}`)}`)).join('\n');
	},

	marks() {
		return MARKS.map(([x, y], i) => `<span class="mark" style="left:${x}%;top:${y}%">${i + 1}</span>`).join('\n');
	},

	marked(page) {
		return MARKS.map((_, i) => `<li>${say(page.lang, `G_SCREEN_${i + 1}`)}</li>`).join('\n');
	},

	keys(page) {
		return Object.entries(KEYS).map(([group, keys]) => `<section class="card keys">
	<h3>${say(page.lang, `G_KEYS_${group}`)}</h3>
	<dl>
${keys.map((entry) => {
	const [caps, name] = entry.includes(':') ? entry.split(':') : ['', entry];
	const press = caps ? caps.split(' ').map((cap) => `<kbd>${cap}</kbd>`).join(' ') : say(page.lang, `G_KEY_${name}`);
	return `		<div><dt>${press}</dt><dd>${say(page.lang, `G_KEY_${name}_DOES`)}</dd></div>`;
}).join('\n')}
	</dl>
</section>`).join('\n');
	},

	foes(page) {
		return FOES.map((foe, i) => foe_card(page, foe, i + 1)).join('\n');
	},

	stickers(page) {
		return Array.from({ length: STICKERS }, (_, i) => `<li>${img(page, `stickers/${i}`, '')}<span>${say(page.lang, `EMOTE_${i}`)}</span></li>`).join('\n');
	},

	tricks(page) {
		return numbered('G_TRICK').map((key) => `<li>${say(page.lang, key)}</li>`).join('\n');
	},

	troubles(page) {
		return numbered('G_STUCK').map((key) => `<details class="card">
	<summary>${say(page.lang, `${key}_Q`)}</summary>
	<p>${say(page.lang, key)}</p>
</details>`).join('\n');
	},

	// For the pages that belong to no language: everything in all of them.
	every(page, key) {
		return languages.map((lang) => `<p lang="${lang}">${say(lang, key)}</p>`).join('\n');
	},

	choices(page) {
		return languages.map((lang) => `<a class="button" href="${page.base}${lang}/" lang="${lang}" hreflang="${lang}">${own.get('G_LANGUAGE')[lang]}</a>`).join('\n');
	},
};

// All keys NAME_1, NAME_2 and so on, as many as there are.
function numbered(name) {
	const out = [];
	while (own.has(`${name}_${out.length + 1}`)) out.push(`${name}_${out.length + 1}`);
	return out;
}

function sign(name) {
	return `<i class="sign ${name}"></i>`;
}

function shape(gang) {
	return `<i class="shape ${gang}"></i>`;
}

// A troop to be sent flying with a click.
function flying(page, picture, name) {
	return `<button type="button" class="flies" aria-label="${name}">${img(page, picture, '')}</button>`;
}

function troop(page, t) {
	const key = `UNIT_${t.key.toUpperCase()}`;
	const from = t.doctrine
		? `${sign(BUILDINGS[t.doctrine])} ${say(page.lang, `DOC_${t.doctrine.toUpperCase()}`)}, ${say(page.lang, 'G_LEVEL').replace('%d', t.level)}`
		: `${sign('hq')} ${say(page.lang, 'G_ALWAYS')}`;
	const row = (kind, title, others) => others.length === 0 ? '' : `
	<p class="${kind}"><b>${say(page.lang, title)}</b> <span>${others.map((o) => `<a href="#${o}" title="${plain(page.lang, `UNIT_${o.toUpperCase()}`)}">${img(page, `troops/${o}`, plain(page.lang, `UNIT_${o.toUpperCase()}`))}</a>`).join('')}</span></p>`;
	return `<article class="card troop" id="${t.key}">
	${flying(page, `troops/${t.key}`, plain(page.lang, key))}
	<h3>${say(page.lang, key)}</h3>
	<p class="from">${from}</p>
	<p>${say(page.lang, `${key}_HINT`)}</p>
	<div class="versus">${row('beats', 'CARD_STRONG', t.strong)}${row('beats', 'CARD_HELPS', t.helps)}${row('loses', 'CARD_WEAK', t.weak)}
	</div>
</article>`;
}

function building(page, d) {
	const lang = page.lang;
	const name = `DOC_${d.key.toUpperCase()}`;
	const beaten_by = rules.doctrines.filter((other) => other.beats.includes(d.key)).map((other) => other.key);
	const them = (keys) => keys.map((key) => `<a href="#${BUILDINGS[key]}">${sign(BUILDINGS[key])} ${say(lang, `DOC_${key.toUpperCase()}`)}</a>`).join(' ');
	const levels = rules.troops.filter((t) => t.doctrine === d.key).sort((a, b) => a.level - b.level)
		.map((t) => `<li><a href="#${t.key}">${img(page, `troops/${t.key}`, '')} ${say(lang, `UNIT_${t.key.toUpperCase()}`)}</a></li>`);
	const seconds = NUMBERS[ABILITY_SECONDS[d.key]];
	levels.push(`<li><p><b>${say(lang, `ABILITY_${ABILITIES[d.key]}`)}:</b> ${say(lang, `ABILITY_${ABILITIES[d.key]}_HINT`).replace('%d', seconds)}</p></li>`);
	return `<article class="card building" id="${BUILDINGS[d.key]}">
	<div class="on-tiles">${img(page, `buildings/${BUILDINGS[d.key]}`, '')}</div>
	<div>
	<h3>${say(lang, `BUILDING_${BUILDINGS[d.key].toUpperCase()}`)} <span class="tag">${sign(BUILDINGS[d.key])} ${say(lang, name)}</span></h3>
	<p>${say(lang, `${name}_HINT`)}</p>
	<ol class="levels">${levels.join('')}</ol>
	<p class="chips beats"><b>${say(lang, 'G_BEATS')}</b> ${them(d.beats)}</p>
	<p class="chips loses"><b>${say(lang, 'G_LOSES')}</b> ${them(beaten_by)}</p>
	</div>
</article>`;
}

function foe_card(page, foe, level) {
	const { lang } = page;
	const key = `LEVEL_${foe.toUpperCase()}`;
	const nuts = [1, 2, 3].map((n) => `<i class="nut${n <= level ? ' full' : ''}"></i>`).join('');
	return `<article class="card poster foe ${foe}">
	<div class="rays">${img(page, `foes/${foe}`, '', 'class="fresh" loading="lazy"')}${img(page, `foes/${foe}-beaten`, '', 'class="beaten" loading="lazy"')}</div>
	<h3>${say(lang, `${key}_NAME`)}</h3>
	<p class="level">${nuts} ${say(lang, key)}</p>
	<p>${say(lang, `${key}_HINT`)}</p>
	<p class="says fresh">${say(lang, `${key}_HELLO`)}</p>
	<p class="says beaten">${say(lang, `${key}_BEATEN`)}</p>
	<details><summary>${say(lang, 'G_FOES_HOW')}</summary><p>${say(lang, `G_FOE_${foe.toUpperCase()}`)}</p></details>
</article>`;
}

// Five buildings in a circle, with an arrow from each to those it beats.
function ring(page) {
	const FAR = 205;
	const NODE = 62;
	const count = rules.doctrines.length;
	const at = Object.fromEntries(rules.doctrines.map((d, i) => {
		const turn = (i / count - 0.25) * 2 * Math.PI;
		return [d.key, [Math.cos(turn) * FAR, Math.sin(turn) * FAR]];
	}));
	const round = (n) => Math.round(n * 10) / 10;
	const arrows = rules.doctrines.flatMap((d) => d.beats.map((other) => {
		const [x1, y1] = at[d.key];
		const [x2, y2] = at[other];
		const long = Math.hypot(x2 - x1, y2 - y1);
		const [ux, uy] = [(x2 - x1) / long, (y2 - y1) / long];
		const [sx, sy] = [x1 + ux * (NODE + 4), y1 + uy * (NODE + 4)];
		const [ex, ey] = [x2 - ux * (NODE + 12), y2 - uy * (NODE + 12)];
		const [bx, by] = [ex - ux * 22, ey - uy * 22];
		const head = `M${round(ex)} ${round(ey)}L${round(bx - uy * 15)} ${round(by + ux * 15)}L${round(bx + uy * 15)} ${round(by - ux * 15)}Z`;
		const line = `M${round(sx)} ${round(sy)}L${round(bx)} ${round(by)}`;
		return `<g class="arrow from-${d.key} to-${other}"><path class="edge" d="${line}"/><path class="edge" d="${head}"/><path class="line" d="${line}"/><path class="head" d="${head}"/></g>`;
	}));
	const nodes = rules.doctrines.map((d) => {
		const [x, y] = at[d.key].map(round);
		const path = picture_path(`buildings/${BUILDINGS[d.key]}`, page.lang);
		return `<a class="node" href="#${BUILDINGS[d.key]}" data-kind="${d.key}"><circle cx="${x}" cy="${y}" r="${NODE}"/><image href="${page.base}pictures/${path}" x="${x - 51}" y="${y - 56}" width="102" height="94"/><text x="${x}" y="${y + 53}">${say(page.lang, `DOC_${d.key.toUpperCase()}`)}</text></a>`;
	});
	// Whoever points at a building sees only its own arrows.
	const style = rules.doctrines.map(({ key }) => `.ring:has([data-kind=${key}]:is(:hover,:focus-visible)) .arrow:not(.from-${key},.to-${key}){opacity:.12}.ring:has([data-kind=${key}]:is(:hover,:focus-visible)) .to-${key}{--arrow:var(--red)}`).join('');
	return `<svg class="ring" viewBox="-285 -280 570 545" role="img" aria-label="${plain(page.lang, 'G_RING_ALT')}"><style>${style}</style>${arrows.join('')}${nodes.join('')}</svg>`;
}


// --- Pages ------------------------------------------------------------------

function read(path) {
	return readFileSync(join(HERE, path), 'utf8');
}

function render(template, page) {
	const more = { lang: page.lang, base: page.base, path: page.path, title: page.title, description: page.description, kind: page.kind };
	const blocks = template.replace(/\{\{(\w+)((?: [\w/-]+)*)\}\}/g, (_, name, args) => {
		if (!BLOCKS[name]) {
			problems.push(`there is no block {{${name}}}`);
			return '';
		}
		return BLOCKS[name](page, ...args.trim().split(' ').filter(Boolean));
	});
	return fill(blocks, page.lang, page.kind, more);
}

const written = new Map();

function write(path, text) {
	mkdirSync(dirname(join(OUT, path)), { recursive: true });
	writeFileSync(join(OUT, path), text);
	written.set(path, text);
}

function write_page(page) {
	const content = render(read(`pages/${page.kind}.html`), page);
	write(`${page.lang}/${page.path}index.html`, render(read('pages/frame.html'), page).replace('<!-- content -->', () => content));
}

// Only an earlier guide is cleared away.
const made = ['look', 'pictures', 'index.html', '404.html', ...languages];
const others = existsSync(OUT) ? readdirSync(OUT).filter((name) => !made.includes(name)) : [];
if (others.length > 0) problems.push(`${OUT} holds more than a guide (${others.slice(0, 3).join(', ')}), so it is left as it is`);
if (process.argv[2]?.startsWith('-')) problems.push(`"${process.argv[2]}" is no folder. How it goes: node site/build.mjs [DIR]`);
stop_at_problems();
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
cpSync(join(HERE, 'look'), join(OUT, 'look'), { recursive: true });
cpSync(join(HERE, 'pictures'), join(OUT, 'pictures'), { recursive: true });
cpSync(join(GAME, 'assets', 'fonts', 'display.ttf'), join(OUT, 'look', 'fredoka.ttf'));
cpSync(join(GAME, 'assets', 'fonts', 'OFL.txt'), join(OUT, 'look', 'fredoka-licence.txt'));
cpSync(join(GAME, 'assets', 'ui', 'buildings.svg'), join(OUT, 'look', 'signs.svg'));
cpSync(join(GAME, 'assets', 'ui', 'icon.png'), join(OUT, 'look', 'icon.png'));

for (const lang of languages) {
	write_page({ kind: 'guide', lang, path: '', base: '../', title: plain(lang, 'G_TITLE'), description: plain(lang, 'G_DESCRIPTION') });
	write_page({ kind: 'grown-ups', lang, path: 'grown-ups/', base: '../../', title: `${plain(lang, 'G_ADULTS_TITLE')} · Scrap Riot`, description: plain(lang, 'G_ADULTS_DESCRIPTION') });
}
// The front door asks the browser for its language. The page for a lost
// visitor is shown at any address, so its links have to be complete ones.
const door = { kind: 'door', lang: FALLBACK, path: '', title: 'Scrap Riot', description: plain(FALLBACK, 'G_DESCRIPTION') };
write('index.html', render(read('pages/door.html'), { ...door, base: '' }).replace('[/*languages*/]', JSON.stringify(languages)));
write('404.html', render(read('pages/lost.html'), { ...door, kind: 'lost', base: site.home }));


// --- Does it all fit together? ------------------------------------------------

const there = (path) => existsSync(join(OUT, /(^|\/)\.?$/.test(path) ? join(path, 'index.html') : path));

for (const key of own.keys())
	if (!used.has(key)) problems.push(`guide.csv: no page says ${key}`);
for (const [path, html] of written) {
	const ids = new Set([...html.matchAll(/ id="([^"]+)"/g)].map((m) => m[1]));
	for (const [, to] of html.matchAll(/ (?:href|src)="([^"]*)"/g)) {
		if (/^(https?|mailto):/.test(to) && !to.startsWith(site.home)) continue;
		const [file, anchor] = to.replace(site.home, path === '404.html' ? '' : '/').split('#');
		if (!file && !anchor) continue;
		if (file === '' || file === undefined) {
			if (!ids.has(anchor)) problems.push(`${path}: nothing is called #${anchor}`);
			continue;
		}
		const target = file.startsWith('/') ? file.slice(1) : posix.join(posix.dirname(path), file);
		if (!there(target)) problems.push(`${path}: ${to} leads nowhere`);
	}
	const left = html.match(/\{\{?\w+[^}\n]*\}/);
	if (left && !left[0].includes(':')) problems.push(`${path}: ${left[0]} was not filled in`);
}
// The game shows a picture of the guide when somebody shares its link, on every
// server there is. What others name has to stay where it is.
for (const name of ['tools/web/shell.html', 'docker/imprint.html', 'README.md']) {
	for (const rest of readFileSync(join(HERE, '..', name), 'utf8').split(site.home).slice(1)) {
		const [to] = rest.match(/^[\w./-]*/);
		if (!there(to)) problems.push(`${name}: the guide has no ${to}`);
	}
}
stop_at_problems();
for (const note of notes) console.log('note:', note);
const files = readdirSync(OUT, { recursive: true }).length;
console.log(`${OUT}: ${written.size} pages in ${languages.join(', ')}, ${files} files${imprint ? '' : ', no link to an imprint'}`);

function stop_at_problems() {
	if (problems.length === 0) return;
	for (const problem of problems) console.error('error:', problem);
	process.exit(1);
}
