class_name ServerRoom
extends RefCounted
## A room: the seats, one for each gang of the map, and the match that is
## played in it. The rules run here and nowhere else. People only send
## orders, and get told what their gang may know.
##
## The computer sits on every seat without a person, and steps in for people
## whose line breaks or who do not look at the game any more. Whoever comes
## back gets the gang back at once.
##
## All times are milliseconds of the server's clock.

## The computer waits so long before it steps in for somebody. A page that
## is loaded again can be back by then, and nothing has happened.
const LOST_MS := 5000
## So long after the last sign of life somebody counts as not there.
const SILENT_MS := 5000
## Somebody who is gone in the lobby keeps the seat for so long.
const SEAT_KEPT_MS := 60000
## A seat of somebody who is gone from a match is open to others after this.
const SEAT_OPEN_MS := 30000
## Everybody gone: the room closes. In the lobby this takes longer, for the
## link in the message to a friend is still on its way.
const EMPTY_MS := 300000
const EMPTY_MATCH_MS := 120000
## The match waits so long for the slowest computer to build the yard.
const BUILD_YARD_MS := 45000
const COUNTDOWN_MS := 3600
const STEP_MS := 100
## Frames that may be under way to somebody. Whoever does not take them in
## gets no more, and later the newest one.
const UNDER_WAY := 30
## Orders of one gang that one step takes in, and that may wait. A person
## clicks a few times a second.
const ORDERS_A_STEP := 3
const ORDERS_WAITING := 24
const EMOTE_MS := 900

## Seconds on the clock when a match begins, or 0 for all of them.
static var short := 0.0
## `on` or `off`: whether what a side does not see stays hidden from it, and
## the doctrines that are in play, whatever the size of the riot says.
static var fog := ""
static var doctrines: Array[int] = []
## What the gangs have from the start beside their headquarters, one text
## for each (see HeadStart).
static var head_starts := PackedStringArray()


class Seat:
	## Who sits here right now. Without anybody the seat may still belong to
	## a person who is gone for a moment.
	var guest: ServerGuest = null
	var taken := false
	## Gives the seat back to whoever knows it.
	var key := ""
	var name := PackedInt32Array([0, 0])
	## The gang this person has chosen, one of Animals. No two have the same.
	var animal := Animals.RACCOON
	## How the computer plays when nobody is here.
	var level := AiLevels.MEDIUM
	## Nobody has this seat, and the opponent of this level plays himself.
	## Otherwise it is only a gang that is as good as he is.
	var himself := false
	## The computer, while it plays, and whether it does so for a person.
	var ai: GangAi = null
	var stands_in := false
	var gone_since := 0
	## The yard is built on that screen.
	var ready := false
	var known := {}
	var orders: Array[PackedByteArray] = []
	## Orders of this match that need no answer any more. Goes on counting when
	## the line breaks, so that the page knows which ones got lost.
	var dealt_with := 0
	## The last frame sent, the last one taken in, and when that was.
	var sent := 0
	var seen := 0
	var seen_at := 0
	## When a person was last at the wheel of this gang.
	var steered_at := 0
	var emote_at := -100000

	func forget_match() -> void:
		ready = false
		known = {}
		orders.clear()
		sent = 0
		seen = 0


var code := ""
var state := NetProtocol.LOBBY
## Who plays against whom, one of Lineup, and with how much of the rules, one
## of RiotSize. The same for everybody here.
var lineup := Lineup.DUEL
var riot := RiotSize.BIG
## Which gang plays on each of the four seats there can be (see Animals). In a
## match this stays as it was, whoever comes and goes.
var animals := Animals.deal([])
var seats: Array[Seat] = []
## The seat of whoever has the room.
var host := 0
var world: SimWorld = null
## Where the server has its maps: name of the map to [SimMapData, SimNav].
var maps: Dictionary = {}

var _now := 0
## What this moment of the state waits for: the end of the time to build the
## yard, the end of the countdown, or the next step.
var _due := 0
var _counting := false
var _empty_since := 0
var _stickers := ComputerStickers.new()
## Counts the matches played here.
var _matches := 0


func _init(p_code: String, p_maps: Dictionary, now: int) -> void:
	code = p_code
	maps = p_maps
	_now = now
	_empty_since = now
	for which in Lineup.COUNT:
		if _line_up(which):
			break


# --- Coming and going -------------------------------------------------------------

## Gives somebody a seat, and the gang he would like to play if it is free.
## Returns why not, or nothing.
func enter(guest: ServerGuest, name: PackedInt32Array, key: String = "", animal: int = Animals.RACCOON) -> String:
	var at := -1
	if key != "":
		for i in seats.size():
			if seats[i].taken and seats[i].key == key:
				at = i
	var back := at >= 0
	if not back:
		at = _free_seat()
		if at < 0 and _grow():
			at = _free_seat()
	if at < 0:
		return NetProtocol.NO_SEAT
	var s := seats[at]
	if not back:
		s.key = Crypto.new().generate_random_bytes(12).hex_encode()
		s.name = name
		s.animal = _free_animal(animal) if state == NetProtocol.LOBBY else animals[at]
		s.taken = true
	elif s.guest != null:
		# Whoever comes from another network or after a crash is often here
		# before the old line is known to be dead.
		var old := s.guest
		s.guest = null
		old.room = null
		old.refuse(NetProtocol.NO_ELSEWHERE)
	s.guest = guest
	s.forget_match()
	s.seen_at = _now
	guest.room = self
	_empty_since = 0
	if not _is_there(host):
		host = at
	_tell_all()
	if not back:
		_news(NetProtocol.JOINED, at)
	if state != NetProtocol.LOBBY:
		_tell_match(at)
	return ""


## Somebody goes for good. The seat is free, the computer plays on.
func leave(guest: ServerGuest) -> void:
	var at := _seat_of(guest)
	if at < 0:
		return
	guest.room = null
	_free(at)
	# Before the new seats: the others read his name from the old ones.
	_news(NetProtocol.LEFT, at)
	_after_going()


## The line to somebody broke. The seat waits.
func lose(guest: ServerGuest) -> void:
	var at := _seat_of(guest)
	if at < 0:
		return
	guest.room = null
	var s := seats[at]
	s.guest = null
	s.forget_match()
	s.gone_since = _now
	_after_going()


func _after_going() -> void:
	if not _is_there(host):
		for i in seats.size():
			if _is_there(i):
				host = i
				break
	if not seats.any(func(s: Seat) -> bool: return s.guest != null):
		_empty_since = _now
	_tell_all()


func _free(at: int) -> void:
	var s := seats[at]
	s.guest = null
	s.taken = false
	s.stands_in = false
	if s.ai != null:
		s.ai.stands_in = false
	s.key = ""
	s.gone_since = 0
	s.forget_match()


## A seat for somebody new: one nobody has, or in a match one whose owner
## has been gone for long.
func _free_seat() -> int:
	for i in seats.size():
		if not seats[i].taken and (state == NetProtocol.LOBBY or world.gangs[i].alive):
			return i
	if state != NetProtocol.LOBBY:
		for i in seats.size():
			var s := seats[i]
			if s.guest == null and _now - s.gone_since > SEAT_OPEN_MS and world.gangs[i].alive:
				return i
	return -1


## This animal, or the next one that no person here has.
func _free_animal(wanted: int) -> int:
	var has := seats.filter(func(s: Seat) -> bool: return s.taken).map(func(s: Seat) -> int: return s.animal)
	for i in Animals.COUNT:
		if not has.has((wanted + i) % Animals.COUNT):
			return (wanted + i) % Animals.COUNT
	return wanted


## Says which gang plays where. People have chosen theirs. An opponent of the
## computer comes as what he is painted as, and only once; its other seats go
## to the gangs that are left.
func _deal() -> void:
	var taken := PackedInt32Array()
	for s in seats:
		s.himself = false
		if s.taken:
			taken.append(s.animal)
	var wanted := PackedInt32Array()
	var levels: Array[int] = []
	for s in seats:
		var animal := s.animal if s.taken else -1
		if not s.taken and not levels.has(s.level):
			animal = AiLevels.animal(s.level, taken)
			if animal >= 0:
				s.himself = true
				levels.append(s.level)
				taken.append(animal)
		wanted.append(animal)
	animals = Animals.deal(wanted)


func _seat_of(guest: ServerGuest) -> int:
	for i in seats.size():
		if seats[i].guest == guest:
			return i
	return -1


func _is_there(at: int) -> bool:
	return at >= 0 and at < seats.size() and seats[at].guest != null


## Whether the room can be thrown away.
func is_abandoned() -> bool:
	if _empty_since == 0:
		return false
	return _now - _empty_since > (EMPTY_MS if state == NetProtocol.LOBBY else EMPTY_MATCH_MS)


## The seats of the computers that speak for themselves, and not for a person
## who is gone for a moment.
func _computers() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in seats.size():
		if not seats[i].taken:
			out.append(i)
	return out


func people() -> int:
	var n := 0
	for s in seats:
		n += int(s.guest != null)
	return n


# --- What people say -----------------------------------------------------------------

func hear(guest: ServerGuest, message: Dictionary) -> void:
	var at := _seat_of(guest)
	if at < 0:
		return
	var s := seats[at]
	s.seen_at = _now
	match message.get("t"):
		"leave":
			leave(guest)
		"emote":
			var id := NetProtocol.number(message, "id", 0, NetProtocol.EMOTES - 1)
			if id >= 0 and _now - s.emote_at >= EMOTE_MS:
				s.emote_at = _now
				_say({"t": "emote", "seat": at, "id": id})
				_stickers.answer(at, id, _computers(), Lineup.sides(lineup), people(), _now)
		"ready":
			if state != NetProtocol.LOBBY and not s.ready:
				s.ready = true
				_send_frame(at)
		"name":
			if state == NetProtocol.LOBBY:
				s.name = NetProtocol.name_in(message)
				_tell_all()
		"animal":
			var animal := NetProtocol.number(message, "animal", 0, Animals.COUNT - 1)
			if state == NetProtocol.LOBBY and animal >= 0 and _free_animal(animal) == animal:
				s.animal = animal
				_tell_all()
		"seat":
			var to := NetProtocol.number(message, "seat", 0, seats.size() - 1)
			if state == NetProtocol.LOBBY and to >= 0 and not seats[to].taken:
				# The two seats change places, with everything but the level.
				var level := seats[to].level
				seats[to].level = s.level
				s.level = level
				seats[at] = seats[to]
				seats[to] = s
				s.forget_match()
				if host == at:
					host = to
				_tell_all()
		_:
			if at == host and state == NetProtocol.LOBBY:
				_hear_host(message)


func _hear_host(message: Dictionary) -> void:
	var at := NetProtocol.number(message, "seat", 0, seats.size() - 1)
	match message.get("t"):
		"fill":
			var level := NetProtocol.number(message, "level", 0, AiLevels.COUNT - 1)
			if at >= 0 and level >= 0:
				seats[at].level = level
				_tell_all()
		"lineup":
			var word: Variant = message.get("which")
			var which := Lineup.parse(word, -1) if word is String else -1
			if which >= 0 and _line_up(which):
				_tell_all()
		"size":
			riot = RiotSize.parse(str(message.get("which", "")), riot)
			_tell_all()
		"kick":
			if at >= 0 and at != host and seats[at].taken:
				var guest := seats[at].guest
				_free(at)
				if guest != null:
					guest.room = null
					guest.refuse(NetProtocol.NO_LONGER)
				# The way back in is closed: the room is called something else.
				renamed.emit(self)
				_tell_all()
		"start":
			_begin()


## The room needs a new code.
signal renamed(room: ServerRoom)


## Lays out the seats. Not without the yard for it, nor when more people are
## here than it has seats for.
func _line_up(which: int) -> bool:
	if not maps.has(Lineup.yard(which)):
		return false
	var count := Lineup.seats(which)
	var people_here := seats.filter(func(s: Seat) -> bool: return s.taken)
	if people_here.size() > count:
		return false
	var host_seat: Seat = seats[host] if host < seats.size() else null
	if seats.size() != count:
		var free := seats.filter(func(s: Seat) -> bool: return not s.taken)
		var row: Array[Seat] = []
		row.assign(people_here + free)
		row.resize(count)
		for i in count:
			if row[i] == null:
				row[i] = Seat.new()
		seats = row
		host = maxi(0, seats.find(host_seat))
	lineup = which
	return true


## One more is at the door than there are seats: on to a larger yard. So
## whoever has the room can call as many friends as he likes and has nothing
## to set for it.
func _grow() -> bool:
	if state != NetProtocol.LOBBY:
		return false
	for which in Lineup.COUNT:
		if Lineup.seats(which) > seats.size() and _line_up(which):
			return true
	return false


## An order for the troops, or a sign that a frame has been taken in.
func take(guest: ServerGuest, data: PackedByteArray) -> void:
	var at := _seat_of(guest)
	if at < 0 or world == null:
		return
	var s := seats[at]
	s.seen_at = _now
	if NetCodec.is_kind(data, NetCodec.ORDER):
		if s.ready and s.orders.size() < ORDERS_WAITING:
			s.orders.append(data)
		else:
			s.dealt_with += 1
		return
	var tick := NetCodec.unpack_seen(data)
	if tick > s.seen and tick <= s.sent:
		var stopped := s.sent - s.seen >= UNDER_WAY
		s.seen = tick
		if stopped and s.ready and s.sent < world.tick:
			_send_frame(at)


# --- The match ----------------------------------------------------------------------------

func _begin() -> void:
	_matches += 1
	_stickers.forget()
	world = SimWorld.new()
	RiotSize.apply(world, riot)
	if fog != "":
		world.fog = fog != "off"
	if not doctrines.is_empty():
		world.doctrines = doctrines
	var map: Array = maps[Lineup.yard(lineup)]
	world.setup(map[0], map[1], randi() % 1000000, Lineup.sides(lineup))
	for i in mini(head_starts.size(), world.gangs.size()):
		HeadStart.give(world, i, head_starts[i])
	if short > 0.0:
		world.time = SimDefs.MATCH_SECONDS - short
	# The first step works out who holds and supplies what. Then the clock
	# waits for the countdown.
	world.step()
	state = NetProtocol.LOADING
	_counting = false
	_due = _now + BUILD_YARD_MS
	for i in seats.size():
		var s := seats[i]
		s.forget_match()
		s.dealt_with = 0
		s.ai = null
		s.stands_in = false
		if not s.taken:
			_let_computer_play(i)
	_tell_all()
	for i in seats.size():
		if seats[i].guest != null:
			_tell_match(i)


## With `stands_in` for a person who may be back any moment, and wants to find
## the slots, plans and buildings as they were.
func _let_computer_play(at: int, stands_in: bool = false) -> void:
	var s := seats[at]
	s.ai = AiLevels.make(s.level)
	s.ai.setup(at, world.match_seed)
	s.ai.stands_in = stands_in
	s.ai.spoke.connect(_on_spoke.bind(at))
	s.stands_in = stands_in
	s.orders.clear()


func _on_spoke(kind: String, at: int) -> void:
	if not seats[at].taken:
		_stickers.speak(at, kind, seats[at].level, _now)


func poll(now: int) -> void:
	_now = now
	for sticker in _stickers.due(now):
		# Somebody may have taken the seat meanwhile.
		if _computers().has(sticker[0]):
			_say({"t": "emote", "seat": sticker[0], "id": sticker[1]})
	match state:
		NetProtocol.LOBBY:
			for i in seats.size():
				var s := seats[i]
				if s.taken and s.guest == null and now - s.gone_since > SEAT_KEPT_MS:
					_free(i)
					_tell_all()
		NetProtocol.LOADING:
			_poll_loading()
		NetProtocol.PLAYING:
			# Who falls behind for a moment catches up; who falls behind for
			# good runs slower.
			if now - _due > STEP_MS * 5:
				_due = now
			while now >= _due and state == NetProtocol.PLAYING:
				_due += STEP_MS
				_step()


func _poll_loading() -> void:
	if _counting:
		if _now >= _due:
			state = NetProtocol.PLAYING
			_due = _now
			for s in seats:
				s.seen_at = _now
				s.steered_at = _now
			_tell_all()
			_stickers.greet(_computers(), _now)
		return
	var waiting := seats.any(func(s: Seat) -> bool: return s.guest != null and not s.ready)
	var anybody := seats.any(func(s: Seat) -> bool: return s.ready)
	if (anybody and not waiting) or _now >= _due:
		_counting = true
		_due = _now + COUNTDOWN_MS
		_say({"t": "go", "in": COUNTDOWN_MS})


func _step() -> void:
	for i in seats.size():
		var s := seats[i]
		_check_presence(i)
		if s.ai != null:
			s.ai.tick(world)
		for k in mini(ORDERS_A_STEP, s.orders.size()):
			var cmd := NetCodec.unpack_order(s.orders.pop_front())
			s.dealt_with += 1
			if not cmd.is_empty():
				cmd["g"] = i
				world.command(cmd)
	world.step()
	_stickers.watch(world, _computers(), _now)
	for i in seats.size():
		if seats[i].ready and seats[i].sent - seats[i].seen < UNDER_WAY:
			_send_frame(i)
	if world.phase == SimWorld.PHASE_ENDED:
		_finish()


## The computer steps in for people who are not there, and out again.
func _check_presence(at: int) -> void:
	var s := seats[at]
	if not s.taken:
		if s.ai == null:
			_let_computer_play(at)
		return
	var there := s.guest != null and s.ready and _now - s.seen_at < SILENT_MS
	if there:
		s.steered_at = _now
		if s.ai != null:
			s.ai = null
			_tell_all()
			if s.stands_in:
				_news(NetProtocol.BACK, at)
			s.stands_in = false
	elif s.ai == null and world.gangs[at].alive and _now - s.steered_at > LOST_MS:
		_let_computer_play(at, true)
		_tell_all()
		_news(NetProtocol.REPLACED, at)


func _send_frame(at: int) -> void:
	var s := seats[at]
	# Out of the match, and the whole side with it: from now on a spectator.
	# So is everybody at its end.
	var plays := world.phase != SimWorld.PHASE_ENDED \
			and world.gangs.any(func(g: SimGang) -> bool: return g.alive and world.friends(g.id, at))
	s.guest.push(NetCodec.pack_frame(world, at if plays else -1, s.known, s.dealt_with))
	s.sent = world.tick


## Back to the seats. The world stays for those who still have to see the end.
func _finish() -> void:
	state = NetProtocol.LOBBY
	for i in seats.size():
		var s := seats[i]
		s.ai = null
		if s.taken and s.guest == null:
			_free(i)
	_tell_all()


# --- What people are told ---------------------------------------------------------------------

func _say(message: Dictionary) -> void:
	for s in seats:
		if s.guest != null:
			s.guest.tell(message)


func _news(what: String, at: int) -> void:
	for i in seats.size():
		if i != at and seats[i].guest != null:
			seats[i].guest.tell({"t": "news", "what": what, "seat": at})


func _tell_all() -> void:
	if state == NetProtocol.LOBBY:
		_deal()
	var row: Array = []
	for i in seats.size():
		var s := seats[i]
		row.append({
			"person": s.taken, "here": s.guest != null, "name": Array(s.name), "animal": animals[i],
			"level": s.level, "computer": s.ai != null or not s.taken, "himself": s.himself and not s.taken,
		})
	for i in seats.size():
		var guest := seats[i].guest
		if guest != null:
			guest.tell({
				"t": "room", "code": code, "state": state, "seats": row, "you": i, "host": host,
				"lineup": Lineup.KEYS[lineup], "size": RiotSize.KEYS[riot], "key": seats[i].key,
			})


func _tell_match(at: int) -> void:
	seats[at].guest.tell({
		"t": "match", "match": _matches, "map": Lineup.yard(lineup), "gang": at, "teams": Array(Lineup.sides(lineup)), "animals": Array(animals),
		"size": RiotSize.KEYS[riot], "lives": world.hq_lives, "build": world.build_seconds, "fog": world.fog, "doctrines": world.doctrines,
		"running": state == NetProtocol.PLAYING,
	})
