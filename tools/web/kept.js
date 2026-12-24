// The first lines of the page that pack.mjs makes. A page opened with a
// double click may neither fetch files nor start workers, so everything the
// game would fetch lies in the page itself, as text. This hands it out in
// the places where the game asks for a file.
(function () {
	'use strict';

	const TYPES = { avif: 'image/avif', ogg: 'audio/ogg', js: 'text/javascript' };

	// The files lie at the end of the page, behind the loading display.
	const parsed = new Promise((go) => {
		if (document.readyState === 'loading') {
			document.addEventListener('DOMContentLoaded', go);
		} else {
			go();
		}
	});

	function bytes(text) {
		if (Uint8Array.fromBase64) {
			return Uint8Array.fromBase64(text);
		}
		const STEP = 1 << 20;
		const data = new Uint8Array(text.length / 4 * 3 - (/=*$/.exec(text.slice(-2))[0].length));
		let at = 0;
		for (let from = 0; from < text.length; from += STEP) {
			const part = atob(text.slice(from, from + STEP));
			for (let i = 0; i < part.length; i++) {
				data[at++] = part.charCodeAt(i);
			}
		}
		return data;
	}

	// Each is wanted once, and gone from the page after that.
	async function take(name) {
		await parsed;
		const holder = document.getElementById(`kept ${name}`);
		if (!holder) {
			return null;
		}
		const data = bytes(holder.textContent);
		holder.remove();
		return new Blob([data], { type: TYPES[name.split('.').pop()] || 'application/octet-stream' });
	}

	const fetch = window.fetch;
	window.fetch = async (what, ...more) => {
		const kept = await take(String(what));
		return kept ? new Response(kept) : fetch.call(window, what, ...more);
	};

	// Sound modules load from no address such a page can make up, except one
	// that holds the module itself.
	if (window.AudioWorklet) {
		const add = AudioWorklet.prototype.addModule;
		AudioWorklet.prototype.addModule = async function (what, ...more) {
			await parsed;
			const holder = document.getElementById(`kept ${what}`);
			return add.call(this, holder ? `data:text/javascript;base64,${holder.textContent}` : what, ...more);
		};
	}

	// A worker would not find the files. Without one the page packs the
	// pictures itself (see shell.html).
	window.Worker = function () {
		throw new Error('no workers in a page opened from a folder');
	};

	// Nor may such a page put anything on the shelf for packed textures, or
	// ask for a worker that would renew it, as the engine does.
	Object.defineProperty(window, 'caches', { value: undefined });
	if (navigator.serviceWorker) {
		navigator.serviceWorker.getRegistration = async () => undefined;
	}
}());
