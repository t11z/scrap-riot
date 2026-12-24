class_name NetSession
extends Node
## Playing together, as seen from one screen: the room this person is in,
## the match that runs there, and the line to the server. Mends the line by
## itself when it breaks. The screens show what they find in here and call
## what the person wants.

## Something about the room is new (see `room`).
signal room_changed
## Out of the room, or not in: why, one of NetProtocol.NO_..., OFFLINE or
## ENDED.
signal turned_away(why: String)
## A match begins, or one that runs goes on: build the yard, then say
## ready().
signal match_begins(about: Dictionary)
signal countdown(seconds: float)
signal news(what: String, seat: int)
signal emoted(seat: int, id: int)
## The line broke (false) or holds again (true).
signal line_changed(holds: bool)

## There is no server, or it does not answer any more.
const OFFLINE := "offline"
## The server answers again, but the room this person was in has ended.
const ENDED := "ended"
## Pauses between the tries to get back to the server, in seconds.
const TRIES: Array[float] = [0.3, 1.0, 2.0, 3.0, 4.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0]
## So many of them on the way into a room, where somebody waits for an answer.
const TRIES_AT_THE_DOOR := 2
## So long without a word from the server in a match means the line is dead,
## even if nobody said so.
const DEAD_SECONDS := 7.0
## Every so many frames the server is told that they arrive.
const SEEN_EVERY := 4

## What the server last said about the room: code, state, seats, you, host,
## lineup, size. Empty without a room.
var room: Dictionary = {}
## This person's name, as numbers of words (see NetProtocol).
var my_name := NetProtocol.random_name()
## The gang this person plays, or would like to in the next room, one of
## Animals.
var my_animal := Animals.RACCOON
## The match on this screen.
var world: NetWorld = null
var feed: NetFeed = null

var _link := NetLink.new()
var _address := ""
## What to say once the line is open.
var _wish: Dictionary = {}
var _try := 0
var _wait := -1.0
var _mending := false
var _silent := 0.0
var _seen := 0


func _init(address: String) -> void:
	name = "NetSession"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_address = address
	add_child(_link)
	_link.opened.connect(func() -> void: _link.say(_wish))
	_link.heard.connect(_on_heard)
	_link.frame_arrived.connect(_on_frame)
	_link.broken.connect(_on_broken)


# --- What a person can do ------------------------------------------------------------

## `size` is the riot it is meant for at first, one of RiotSize.
func open_room(size: int) -> void:
	_knock({"t": "open", "name": Array(my_name), "animal": my_animal, "size": RiotSize.KEYS[size]})


## `key` gives back a seat that was this screen's before.
func join(code: String, key: String = "") -> void:
	_knock({"t": "join", "code": code, "name": Array(my_name), "animal": my_animal, "key": key})


func leave() -> void:
	_forget()
	_link.shut_after({"t": "leave"})


func rename(new_name: PackedInt32Array) -> void:
	my_name = new_name
	_link.say({"t": "name", "name": Array(my_name)})


func set_animal(animal: int) -> void:
	_link.say({"t": "animal", "animal": animal})


func take_seat(seat: int) -> void:
	_link.say({"t": "seat", "seat": seat})


func set_level(seat: int, level: int) -> void:
	_link.say({"t": "fill", "seat": seat, "level": level})


func set_lineup(which: int) -> void:
	_link.say({"t": "lineup", "which": Lineup.KEYS[which]})


func set_size(size: int) -> void:
	_link.say({"t": "size", "which": RiotSize.KEYS[size]})


func send_away(seat: int) -> void:
	_link.say({"t": "kick", "seat": seat})


func start_match() -> void:
	_link.say({"t": "start"})


func emote(id: int) -> void:
	_link.say({"t": "emote", "id": id})


## The yard is built and shows whatever comes.
func ready_to_play(p_world: NetWorld) -> void:
	world = p_world
	# Frames from before the line broke are of no use any more.
	world.waiting.clear()
	world.send = _link.send
	feed = NetFeed.new(world)
	_seen = 0
	_silent = 0.0
	_link.say({"t": "ready"})


## The match is not on this screen any more; the room still is.
func match_closed() -> void:
	world = null
	feed = null


# --- What there is to know --------------------------------------------------------------

func in_room() -> bool:
	return not room.is_empty()


func my_seat() -> int:
	return int(room.get("you", 0))


func have_the_room() -> bool:
	return in_room() and int(room["host"]) == my_seat()


## How much of the rules is played with in this room, one of RiotSize.
func size() -> int:
	return RiotSize.parse(str(room.get("size", "")))


func seat(at: int) -> Dictionary:
	var seats: Array = room.get("seats", [])
	return seats[at] if at >= 0 and at < seats.size() else {}


## Whether the line is broken and being mended.
func is_mending() -> bool:
	return _mending


# --- The line -------------------------------------------------------------------------------

func _knock(wish: Dictionary) -> void:
	_wish = wish
	_try = 0
	_wait = -1.0
	_mending = false
	_link.open(_address)


func _process(delta: float) -> void:
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_link.open(_address)
	if feed != null and _link.is_open() and room.get("state") == NetProtocol.PLAYING and world.phase != SimWorld.PHASE_ENDED:
		# A page that stood still has not listened either: only count time
		# that has really been waited for.
		_silent += minf(delta, 0.25)
		if _silent > DEAD_SECONDS:
			_silent = 0.0
			_link.shut()
			_on_broken("")


func _on_broken(why: String) -> void:
	if why != "":
		_refused(why)
		return
	if not in_room():
		if _try < TRIES_AT_THE_DOOR and not _link.unanswered:
			_wait = TRIES[_try]
			_try += 1
		else:
			turned_away.emit(OFFLINE)
		return
	if not _mending:
		_mending = true
		if world != null:
			world.send = Callable()
		line_changed.emit(false)
		_wish = {"t": "join", "code": room["code"], "name": Array(my_name), "animal": my_animal, "key": room["key"]}
		_try = 0
	if _try >= TRIES.size():
		_forget()
		turned_away.emit(OFFLINE)
		return
	_wait = TRIES[_try]
	_try += 1


func _refused(why: String) -> void:
	# Whoever was in a room has not got its code wrong.
	if _mending and why == NetProtocol.NO_ROOM:
		why = ENDED
	_forget()
	_link.shut()
	turned_away.emit(why)


func _on_heard(message: Dictionary) -> void:
	match message.get("t"):
		"room":
			room = message
			my_name = PackedInt32Array(seat(my_seat())["name"])
			my_animal = int(seat(my_seat())["animal"])
			if _mending:
				_mending = false
				_try = 0
				line_changed.emit(true)
			room_changed.emit()
		"match":
			match_begins.emit(message)
		"go":
			countdown.emit(float(message["in"]) / 1000.0)
		"news":
			news.emit(message["what"], int(message["seat"]))
		"emote":
			emoted.emit(int(message["seat"]), int(message["id"]))
		"no":
			_refused(message["why"])


func _on_frame(frame: PackedByteArray) -> void:
	if feed == null:
		return
	_silent = 0.0
	feed.arrived(frame)
	_seen += 1
	if _seen % SEEN_EVERY == 1:
		_link.send(NetCodec.pack_seen(feed.newest))


func _forget() -> void:
	room = {}
	_mending = false
	_wait = -1.0
	match_closed()
