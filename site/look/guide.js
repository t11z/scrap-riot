// What moves in the player guide. The page says and shows everything without it.

const still = matchMedia('(prefers-reduced-motion: reduce)').matches;


// Troops fly off the page as they fly off the yard, and come back sulking.
const counter = document.querySelector('.flown');
let flown = 0;
let seen_enough;

for (const button of document.querySelectorAll('.flies')) {
	button.addEventListener('click', () => {
		if (button.dataset.away) return;
		flown += 1;
		counter.hidden = false;
		counter.lastElementChild.textContent = flown;
		clearTimeout(seen_enough);
		seen_enough = setTimeout(() => { counter.hidden = true; }, 5000);
		if (still) return;
		button.dataset.away = 'yes';
		const to_the = Math.random() < 0.5 ? -1 : 1;
		stars(button.getBoundingClientRect());
		const flight = button.animate([
			{ transform: 'none', easing: 'cubic-bezier(.2, .6, .5, 1)' },
			{ transform: `translate(${to_the * 16}vw, -46vh) rotate(${to_the * 400}deg) scale(.8)`, easing: 'cubic-bezier(.5, 0, .9, .5)', offset: 0.45 },
			{ transform: `translate(${to_the * 46}vw, 70vh) rotate(${to_the * 1000}deg) scale(.5)` },
		], { duration: 1300, fill: 'forwards' });
		button.style.zIndex = 5;
		button.style.position = 'relative';
		flight.onfinish = () => setTimeout(() => {
			flight.cancel();
			button.style.zIndex = button.style.position = '';
			delete button.dataset.away;
			button.animate([
				{ transform: 'scale(0) rotate(-14deg)' },
				{ transform: 'scale(1.12) rotate(4deg)', offset: 0.7 },
				{ transform: 'none' },
			], { duration: 380, easing: 'ease-out' });
		}, 900);
	});
}

function stars(from) {
	const [x, y] = [from.left + from.width / 2, from.top + from.height / 2];
	for (let i = 0; i < 9; i++) {
		const star = document.createElement('i');
		star.className = 'star';
		star.style.left = `${x}px`;
		star.style.top = `${y}px`;
		document.body.append(star);
		const turn = (i + Math.random()) / 9 * 2 * Math.PI;
		const far = from.width * (0.5 + Math.random() * 0.5);
		star.animate([
			{ transform: 'scale(.3)', opacity: 1 },
			{ transform: `translate(${Math.cos(turn) * far}px, ${Math.sin(turn) * far}px) rotate(${Math.random() * 500 - 250}deg)`, opacity: 1, offset: 0.7 },
			{ transform: `translate(${Math.cos(turn) * far * 1.15}px, ${Math.sin(turn) * far * 1.15 + 30}px) scale(.2)`, opacity: 0 },
		], { duration: 700 + Math.random() * 350, easing: 'ease-out' }).onfinish = () => star.remove();
	}
}


// A click on an opponent shows what he looks like when he has lost.
for (const foe of document.querySelectorAll('.foe .rays')) {
	foe.addEventListener('click', () => {
		const beaten = foe.parentElement.classList.toggle('is-beaten');
		if (beaten && !still) stars(foe.getBoundingClientRect());
	});
}


// The bar shows where on the page one is.
const links = new Map([...document.querySelectorAll('.bar li a')].map((link) => [link.hash.slice(1), link]));
if (links.size) {
	const seen = new Set();
	const watch = new IntersectionObserver((entries) => {
		for (const { target, isIntersecting } of entries) {
			if (isIntersecting) seen.add(target.id);
			else seen.delete(target.id);
		}
		const here = [...links.keys()].find((id) => seen.has(id));
		for (const [id, link] of links) {
			if (id !== here) {
				link.removeAttribute('aria-current');
			} else if (!link.hasAttribute('aria-current')) {
				link.setAttribute('aria-current', 'true');
				const list = link.closest('ul');
				list.scrollTo({ left: link.offsetLeft - list.offsetLeft - list.clientWidth / 2 + link.offsetWidth / 2, behavior: still ? 'auto' : 'smooth' });
			}
		}
	}, { rootMargin: '-30% 0px -60% 0px' });
	for (const id of links.keys()) watch.observe(document.getElementById(id));
}
