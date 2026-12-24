// Plays the music of the browser version, and what the coach says in the
// lesson. tools/web/build.mjs writes this into the page.
//
// The page does it beside the game, with a sound output of its own: the
// browser unpacks a piece in its own time and lets it go round by itself. So a
// busy match cannot make the music stumble, and the music takes nothing from
// the match. The pieces are fetched when the game first asks for one, which is
// after everything else, and not at all while the music is switched off.
//
// What the game calls (client/music.gd):
//   play({ name, at, from, to, beat, rise, wait, fall, beside })
//       changes to a piece, or to silence without a name. All in seconds:
//       at        where the piece comes in
//       from, to  its loop: having reached `to` it goes on at `from`
//       beat      the length of one of its beats
//       fall      what played before goes on until its next beat and is gone
//                 so much later. Without a new piece it does not wait for the
//                 beat
//       wait      the new piece comes in so long after that beat
//       rise      and needs so long to get to its full level
//       beside    names of the pieces that may be next. They are unpacked
//                 too, all others give their memory back: two minutes of
//                 music take 44 MB
//   level(part, seconds)
//       how loud all of it is, 1 being as loud as the files are
//
// And for the coach (client/coach_voice.gd), whose lines are fetched one by
// one, each while the one before it is spoken:
//   say({ name, next })   speaks a line and fetches the next one
//   hush(seconds)         breaks off
//   voice(part)           how loud she is
window.scrapRiotMusic = (function (urls, spoken) {
	'use strict';
	const pieces = {};
	let ctx = null;
	let out = null;
	let part = 1;
	// What plays: its two levels, when it came in, and its beat.
	let now = null;
	// What is to play and has not been unpacked yet.
	let wish = null;
	// The coach: her output, her level, the lines at hand, what she says and
	// the number of the last wish.
	let mouth = null;
	let loud = 1;
	const lines = {};
	let saying = null;
	let asked = 0;

	function open() {
		ctx = new (window.AudioContext || window.webkitAudioContext)({ latencyHint: 'playback' });
		out = ctx.createGain();
		out.gain.value = part;
		out.connect(ctx.destination);
		mouth = ctx.createGain();
		mouth.gain.value = loud;
		mouth.connect(ctx.destination);
		// Browsers let a page sound only after a click or a key, and a game
		// that is out of sight stands still.
		const wake = () => {
			if (document.hidden) {
				ctx.suspend().catch(() => {});
			} else if (ctx.state !== 'running') {
				ctx.resume().catch(() => {});
			}
		};
		for (const kind of ['pointerup', 'keydown', 'touchend']) {
			window.addEventListener(kind, wake, true);
		}
		document.addEventListener('visibilitychange', wake);
		wake();
	}

	async function fetch_piece(name) {
		if (!pieces[name]) {
			pieces[name] = 'on its way';
			try {
				const answer = await fetch(urls[name]);
				if (!answer.ok) {
					throw new Error(`${answer.status}`);
				}
				pieces[name] = await ctx.decodeAudioData(await answer.arrayBuffer());
			} catch (error) {
				// The next wish for it tries again.
				pieces[name] = null;
				console.warn(`music: no ${name} (${error && error.message ? error.message : error})`);
				return;
			}
			if (wish && wish.name === name) {
				change(wish);
			}
		}
	}

	function fetch_line(name) {
		if (!lines[name]) {
			lines[name] = (async () => {
				const answer = await fetch(spoken[name]);
				if (!answer.ok) {
					throw new Error(`${answer.status}`);
				}
				return ctx.decodeAudioData(await answer.arrayBuffer());
			})();
			lines[name].catch((error) => {
				// The next wish for it tries again.
				delete lines[name];
				console.warn(`coach: no ${name} (${error && error.message ? error.message : error})`);
			});
		}
		return lines[name];
	}

	function hush(seconds) {
		asked += 1;
		if (saying) {
			saying.level.gain.setValueAtTime(1, ctx.currentTime);
			saying.level.gain.linearRampToValueAtTime(0, ctx.currentTime + seconds);
			saying.source.stop(ctx.currentTime + seconds + 0.05);
			saying = null;
		}
	}

	async function say(name, next) {
		if (!ctx) {
			open();
		}
		hush(0.1);
		const mine = asked;
		for (const old of Object.keys(lines)) {
			if (old !== name && old !== next) {
				delete lines[old];
			}
		}
		try {
			const buffer = await fetch_line(name);
			// She may have been cut short before it was here.
			if (mine === asked) {
				const source = ctx.createBufferSource();
				const level = ctx.createGain();
				source.buffer = buffer;
				source.connect(level);
				level.connect(mouth);
				source.onended = () => level.disconnect();
				source.start();
				saying = { source, level };
			}
			if (next && spoken[next]) {
				await fetch_line(next);
			}
		} catch (error) {
			// Said already.
		}
	}

	function change(to) {
		wish = null;
		// A moment ahead, for the sound runs beside this.
		let start = ctx.currentTime + 0.03;
		if (now) {
			if (to.name) {
				start = now.began + Math.ceil((start - now.began) / now.beat) * now.beat;
			}
			now.leave.gain.setValueAtTime(1, start);
			now.leave.gain.linearRampToValueAtTime(0, start + to.fall);
			now.source.stop(start + to.fall + 0.05);
			start += to.wait;
			now = null;
		}
		if (!to.name) {
			return;
		}
		const source = ctx.createBufferSource();
		source.buffer = pieces[to.name];
		source.loop = true;
		source.loopStart = to.from;
		source.loopEnd = to.to;
		const enter = ctx.createGain();
		if (to.rise > 0) {
			enter.gain.setValueAtTime(0, start);
			enter.gain.linearRampToValueAtTime(1, start + to.rise);
		}
		const leave = ctx.createGain();
		source.connect(enter);
		enter.connect(leave);
		leave.connect(out);
		source.onended = () => leave.disconnect();
		source.start(start, to.at);
		now = { source, leave, began: start, beat: to.beat };
	}

	return {
		play(to) {
			if (!ctx) {
				if (!to.name) {
					return;
				}
				open();
			}
			if (!to.name) {
				change(to);
				return;
			}
			const wanted = [to.name, ...to.beside];
			for (const name of Object.keys(pieces)) {
				if (!wanted.includes(name) && pieces[name] !== 'on its way') {
					pieces[name] = null;
				}
			}
			if (pieces[to.name] && pieces[to.name] !== 'on its way') {
				change(to);
			} else {
				wish = to;
			}
			// The others right after it, for a brawl does not wait.
			(async () => {
				for (const name of wanted) {
					await fetch_piece(name);
				}
			})();
		},
		say(to) {
			if (spoken[to.name]) {
				say(to.name, to.next);
			}
		},
		hush,
		voice(to) {
			loud = to;
			if (mouth) {
				mouth.gain.setTargetAtTime(to, ctx.currentTime, 0.04);
			}
		},
		level(to, seconds) {
			part = to;
			if (out) {
				out.gain.setTargetAtTime(to, ctx.currentTime, seconds / 3);
			}
		},
	};
}(/*@MUSIC@*/ {}, /*@VOICE@*/ {}));
