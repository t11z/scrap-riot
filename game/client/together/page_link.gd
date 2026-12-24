class_name PageLink
extends RefCounted
## What the page around the game knows about a room: the address people send
## each other, and the key that gives a seat back after the page has been
## loaded again. The key lives as long as the tab does.

const STORE := "scrap-riot-seat"


static func _run(code: String) -> Variant:
	return JavaScriptBridge.eval("(() => { try { %s } catch (e) { return null; } })()" % code, true) if OS.has_feature("web") else null


## Puts the room into the address, or takes it out again with "".
static func show_room(code: String, key: String) -> void:
	_run("""
		const at = new URL(location.href);
		if (%s) at.searchParams.set('room', %s); else at.searchParams.delete('room');
		history.replaceState(null, '', at);
		if (%s) sessionStorage.setItem('%s', %s); else sessionStorage.removeItem('%s');
	""" % [JSON.stringify(code), JSON.stringify(code), JSON.stringify(code), STORE, JSON.stringify(code + " " + key), STORE])


## The key of this tab's seat in a room, or "".
static func key_of(code: String) -> String:
	var kept: Variant = _run("return sessionStorage.getItem('%s');" % STORE)
	if kept is String and (kept as String).get_slice(" ", 0) == code:
		return (kept as String).get_slice(" ", 1)
	return ""


## What to send to somebody who should come: a link, or only the code where
## there is no page.
static func invitation(code: String) -> String:
	var page: Variant = _run("return location.origin + location.pathname;")
	return "%s?room=%s" % [page, code] if page is String else code


## Whether the address of the page means this very computer, whoever opens it:
## a link with it leads everybody else to their own.
static func only_here() -> bool:
	return str(_run("return /^(localhost|.*\\.localhost|127\\..*|\\[::1\\])$/.test(location.hostname) ? 'yes' : 'no';")) == "yes"


## Works without HTTPS too, where the browser keeps its clipboard to itself.
## If it lets nobody near it, the text comes up under `title` to be copied by
## hand, and this says false.
static func copy(text: String, title: String) -> bool:
	if not OS.has_feature("web"):
		DisplayServer.clipboard_set(text)
		return true
	return str(_run("""
		const text = %s;
		const by_hand = () => {
			const box = document.createElement('textarea');
			box.value = text;
			box.style.position = 'fixed';
			box.style.opacity = '0';
			document.body.appendChild(box);
			box.select();
			const done = document.execCommand('copy');
			box.remove();
			document.getElementById('canvas').focus();
			if (!done) window.prompt(%s, text);
			return done;
		};
		if (!navigator.clipboard || !window.isSecureContext) return by_hand() ? 'yes' : 'no';
		navigator.clipboard.writeText(text).catch(by_hand);
		return 'yes';
	""" % [JSON.stringify(text), JSON.stringify(title)])) != "no"


## Whether whoever serves the page also runs a game server. He says so by
## setting `window.scrapRiotTogether` in the page.
static func has_server() -> bool:
	# As a word: true and false come out of the page as numbers.
	return str(_run("return window.scrapRiotTogether === true ? 'yes' : 'no';")) == "yes"


## The page that says who runs this server and what it keeps of its visitors,
## or "" if there is none (docker/imprint.html).
static func imprint() -> String:
	var page: Variant = _run("return window.scrapRiotImprint || '';")
	return page if page is String else ""


## Opens a page beside the game.
static func open(page: String) -> void:
	_run("window.open(%s, '_blank');" % JSON.stringify(page))


static func reload() -> void:
	_run("location.reload();")
