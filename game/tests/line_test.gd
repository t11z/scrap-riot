extends SceneTree
## A real server and real lines to it, all in one process: two people play a
## match against each other for a while, one of them loses the line, the
## other one leaves.
##
##   godot --headless --path game --script res://tests/line_test.gd
##   ... -- --server=ws://127.0.0.1:8080/ws     with a server that runs elsewhere
##
## Prints RESULT: OK or what went wrong.

const PORT := 8077

var _failed := 0
var _server: GameServer = null


## One person: plays by itself the way the computer does, but over the line.
class Person extends Node:
	var session: NetSession
	var ai: GangAi = null
	var gang := 0
	var steps := 0
	var starved := 0.0
	var turned_away := ""
	var heard: Array[String] = []

	func _init(address: String) -> void:
		session = NetSession.new(address)
		add_child(session)
		session.match_begins.connect(_on_match)
		session.turned_away.connect(func(why: String) -> void: turned_away = why)
		session.news.connect(func(what: String, _seat: int) -> void: heard.append(what))

	func _on_match(about: Dictionary) -> void:
		var map: SimMapData = load("res://maps/%s.res" % about["map"])
		var nav := SimNav.new()
		nav.setup(map.navmesh)
		var world := NetWorld.new()
		RiotSize.apply(world, RiotSize.parse(about["size"]))
		world.fog = about["fog"]
		world.setup(map, nav, 0, PackedInt32Array(about["teams"]))
		nav.free_rids()
		gang = int(about["gang"])
		ai = AiHard.new()
		ai.setup(gang, 3)
		session.ready_to_play(world)

	func _process(delta: float) -> void:
		if session.feed == null:
			return
		for i in session.feed.advance(delta):
			session.world.step()
			ai.tick(session.world)
			steps += 1
		# Before the match has begun there is nothing to wait for.
		if steps > 5:
			starved += minf(delta, session.feed.starved)

	## Its own troops, for the others may be hidden.
	func troops() -> int:
		return session.world.bodies.filter(func(b: SimBody) -> bool: return b.gang == gang).size()


func _initialize() -> void:
	_run()


func _run() -> void:
	var address := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			address = a.substr(9)
	if address == "":
		address = "ws://127.0.0.1:%d/ws" % PORT
		_server = GameServer.new()
		_server.port = PORT
		_server.by_itself = false
		root.add_child(_server)
		_check(_server.start("127.0.0.1", 40), "the server is up")
		if _failed > 0:
			# Somebody else has the port. Nothing else would tell anything.
			print("RESULT: FAILED")
			quit(1)
			return
	await process_frame
	# A page that stands still as soon as it has called, as on a slow computer
	# that draws its first picture. It is awake again near the end.
	var slow := WebSocketPeer.new()
	slow.connect_to_url(address + "?v=" + NetCodec.fingerprint())
	await _until(func() -> bool:
		slow.poll()
		return slow.get_ready_state() == WebSocketPeer.STATE_OPEN, "a slow page calls")
	var asleep := Time.get_ticks_msec()
	var anna := Person.new(address)
	var ben := Person.new(address)
	root.add_child(anna)
	root.add_child(ben)
	anna.session.my_animal = Animals.CROW
	anna.session.open_room(RiotSize.BIG)
	await _until(func() -> bool: return anna.session.in_room(), "anna opens a room")
	var code: String = anna.session.room.get("code", "")
	ben.session.join(code)
	# The line breaks before he is in.
	_cut(ben)
	await _until(func() -> bool: return ben.session.in_room() and ben.heard.is_empty() and anna.heard == ["joined"], "ben joins")
	ben.session.set_animal(Animals.RAT)
	await _until(func() -> bool: return anna.session.seat(1)["animal"] == Animals.RAT and ben.session.my_animal == Animals.RAT, "ben plays the rats")
	_check(ben.session.seat(0)["animal"] == Animals.CROW, "and anna the crows")
	var began := Time.get_ticks_msec()
	anna.session.start_match()
	await _until(func() -> bool: return anna.steps > 60 and ben.steps > 60, "the match runs", 20.0)
	print("  six seconds of the match after %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	_check(anna.starved + ben.starved < 0.5, "nobody waited for frames (%.2f s, %.2f s)" % [anna.starved, ben.starved])
	var w := anna.session.world
	_check(anna.troops() >= 3 and ben.troops() >= 3 and absi(w.tick - ben.session.world.tick) <= 3, "both see the same match")
	_check(w.gangs[0].used_slots >= 3.0 and w.gangs[1].alive, "with everything in it")
	# The line breaks without a goodbye.
	var key: String = ben.session.room["key"]
	_cut(ben)
	_check(ben.session.is_mending(), "ben notices that the line is gone")
	await _until(func() -> bool: return not ben.session.is_mending(), "ben's line is mended")
	var steps := ben.steps
	await _until(func() -> bool: return ben.steps > steps + 20, "the match goes on for ben", 15.0)
	await _until(func() -> bool: return ben.session.world._ahead.is_empty(), "none of his orders is left over")
	_check(ben.session.room["key"] == key and ben.gang == 1, "on the seat he had")
	ben.session.leave()
	await _until(func() -> bool: return anna.heard.has("left"), "ben leaves")
	# The news comes first, while his name is still on the seat.
	await _until(func() -> bool: return anna.session.seat(1)["computer"], "the computer plays on for him")
	# A page from before an update, which does not know the new rules.
	var old := WebSocketPeer.new()
	old.connect_to_url(address + "?v=old")
	await _until(func() -> bool:
		old.poll()
		return old.get_ready_state() == WebSocketPeer.STATE_CLOSED, "an old page is not let in")
	_check(old.get_close_code() == NetLink.REFUSED and old.get_close_reason() == NetProtocol.NO_VERSION, "and hears why")
	var cara := Person.new(address)
	root.add_child(cara)
	cara.session.join("ZZZZ")
	await _until(func() -> bool: return cara.turned_away == NetProtocol.NO_ROOM, "no room for a wrong code")
	# A server that was started again knows none of its rooms any more.
	anna.session.room["code"] = "ZZZZ"
	_cut(anna)
	await _until(func() -> bool: return anna.turned_away == NetSession.ENDED, "anna hears that her room has ended")
	var dora := Person.new(address.replace(str(PORT), "1") if _server != null else "ws://127.0.0.1:1/ws")
	root.add_child(dora)
	dora.session.open_room(RiotSize.SMALL)
	await _until(func() -> bool: return dora.turned_away == NetSession.OFFLINE, "no server at all", 12.0)
	while Time.get_ticks_msec() - asleep < 12000:
		await process_frame
	slow.poll()
	slow.send_text(JSON.stringify({"t": "open", "name": [0, 0]}))
	await _until(func() -> bool:
		slow.poll()
		return slow.get_available_packet_count() > 0, "the slow page gets in after %.0f s" % ((Time.get_ticks_msec() - asleep) / 1000.0))
	print("RESULT: %s" % ("OK" if _failed == 0 else "FAILED"))
	quit(0 if _failed == 0 else 1)


## Breaks somebody's line without a goodbye.
func _cut(who: Person) -> void:
	who.session._link._peer = null
	who.session._link._open = false
	who.session._on_broken("")


func _check(good: bool, what: String) -> void:
	print("  %s  %s" % ["ok   " if good else "FAIL ", what])
	_failed += int(not good)


func _until(done: Callable, what: String, seconds: float = 6.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < end:
		await process_frame
	_check(done.call(), what)
