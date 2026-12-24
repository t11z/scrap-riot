class_name ServerHall
extends RefCounted
## All rooms of the server, and the door: who may come in, who has knocked
## too often.

## Wrong codes from one place within a minute before it has to wait. A whole
## class may sit behind one address, so not too few.
const WRONG_CODES := 15
const NEW_ROOMS := 20
const MINUTE := 60000
## Of all lines the server may hold, one place gets no more than this part.
const ONE_PLACE := 0.5

var rooms: Dictionary = {}
var most_rooms := 40
## How many people may be connected, and how many are.
var most_people := 200
var people := 0
var maps: Dictionary = {}

var _now := 0
## Open lines by where they come from.
var _lines: Dictionary = {}
## Tries by where they came from: [number, when counting began].
var _wrong: Dictionary = {}
var _opened: Dictionary = {}


func _init(p_maps: Dictionary) -> void:
	maps = p_maps


## Reads the maps the game ships with, and works out the ways through each.
static func load_maps() -> Dictionary:
	var out := {}
	for name in NetProtocol.yards():
		var map := load("res://maps/%s.res" % name) as SimMapData
		if map != null:
			var nav := SimNav.new()
			nav.setup(map.navmesh)
			out[name] = [map, nav]
	return out


## Somebody's line is open. Returns whether there is space for one more from
## this place; then go() has to follow some day.
func come(guest: ServerGuest) -> bool:
	var here: int = _lines.get(guest.origin, 0)
	if people >= most_people or here >= most_people * ONE_PLACE:
		return false
	_lines[guest.origin] = here + 1
	people += 1
	return true


func go(guest: ServerGuest) -> void:
	people -= 1
	_lines[guest.origin] -= 1
	if _lines[guest.origin] == 0:
		_lines.erase(guest.origin)
	lose(guest)


func hear(guest: ServerGuest, message: Dictionary) -> void:
	if guest.room != null:
		guest.room.hear(guest, message)
		return
	match message.get("t"):
		"open":
			if rooms.size() >= most_rooms:
				guest.refuse(NetProtocol.NO_SPACE)
			elif _too_often(_opened, guest.origin, NEW_ROOMS):
				guest.refuse(NetProtocol.NO_HURRY)
			else:
				_count(_opened, guest.origin)
				var room := ServerRoom.new(_new_code(), maps, _now)
				room.riot = RiotSize.parse(str(message.get("size", "")))
				room.renamed.connect(_rename)
				rooms[room.code] = room
				room.enter(guest, NetProtocol.name_in(message), "", _animal_in(message))
		"join":
			if _too_often(_wrong, guest.origin, WRONG_CODES):
				guest.refuse(NetProtocol.NO_HURRY)
				return
			var code := NetProtocol.tidy_code(str(message.get("code", "")))
			var room: ServerRoom = rooms.get(code)
			if room == null:
				_count(_wrong, guest.origin)
				guest.refuse(NetProtocol.NO_ROOM)
				return
			var why := room.enter(guest, NetProtocol.name_in(message), str(message.get("key", "")), _animal_in(message))
			if why != "":
				guest.refuse(why)


static func _animal_in(message: Dictionary) -> int:
	return NetProtocol.number(message, "animal", 0, Animals.COUNT - 1, Animals.RACCOON)


func take(guest: ServerGuest, data: PackedByteArray) -> void:
	if guest.room != null:
		guest.room.take(guest, data)


func lose(guest: ServerGuest) -> void:
	if guest.room != null:
		guest.room.lose(guest)


func poll(now: int) -> void:
	_now = now
	for code: String in rooms.keys():
		var room: ServerRoom = rooms[code]
		room.poll(now)
		if room.is_abandoned():
			rooms.erase(code)
	for tries: Dictionary in [_wrong, _opened]:
		for origin: int in tries.keys():
			if now - int(tries[origin][1]) > MINUTE:
				tries.erase(origin)


func playing() -> int:
	return rooms.values().filter(func(r: ServerRoom) -> bool: return r.state != NetProtocol.LOBBY).size()


func _new_code() -> String:
	var code := ""
	while code == "" or rooms.has(code):
		var letters := Array(NetProtocol.CODE_LETTERS.split(""))
		letters.shuffle()
		code = "".join(letters.slice(0, NetProtocol.CODE_LENGTH))
	return code


func _rename(room: ServerRoom) -> void:
	rooms.erase(room.code)
	room.code = _new_code()
	rooms[room.code] = room


func _too_often(tries: Dictionary, origin: int, most: int) -> bool:
	return tries.has(origin) and int(tries[origin][0]) >= most


func _count(tries: Dictionary, origin: int) -> void:
	if not tries.has(origin):
		tries[origin] = [0, _now]
	tries[origin][0] += 1
