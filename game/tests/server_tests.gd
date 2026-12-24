extends RefCounted
## Tests for the rooms of the server: who gets in, who may do what, the
## match itself, and what happens when people go and come back.

var failures: Array[String] = []
var _current: String = ""

var hall: ServerHall
var now := 0


## Somebody who writes down everything the server says.
class Listener extends ServerGuest:
	var told: Array[Dictionary] = []
	var frames: Array[PackedByteArray] = []
	## A screen that shows what it gets: takes every frame in.
	var world: NetWorld = null
	var awake := true

	func tell(message: Dictionary) -> void:
		# As it would come out of the wire.
		told.append(JSON.parse_string(JSON.stringify(message)))

	func push(frame: PackedByteArray) -> void:
		frames.append(frame)

	func last(kind: String) -> Dictionary:
		for i in range(told.size() - 1, -1, -1):
			if told[i]["t"] == kind:
				return told[i]
		return {}

	func count(kind: String) -> int:
		return told.filter(func(m: Dictionary) -> bool: return m["t"] == kind).size()

	func news(what: String) -> int:
		return told.filter(func(m: Dictionary) -> bool: return m["t"] == "news" and m["what"] == what).size()


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


# --- Helpers -----------------------------------------------------------------

## A server with these yards, or with only a small one for two.
func open_hall(yards: Array[SimMapData] = []) -> void:
	now = 1000
	var maps := {}
	for map: SimMapData in yards if not yards.is_empty() else [TestMaps.duel()]:
		var name: String = {2: "duel_yard", 3: "tri_yard", 4: "quad_yard"}[map.gang_count]
		maps[name] = [map, TestMaps.world(map).nav]
	hall = ServerHall.new(maps)
	hall.poll(now)


func say(guest: Listener, kind: String, more: Dictionary = {}) -> void:
	var message := {"t": kind}
	message.merge(more)
	hall.hear(guest, JSON.parse_string(JSON.stringify(message)))


## Somebody new in a new room, or in the one with this code. The room is meant
## for a riot of this size, and the newcomer would like to play this animal.
func come(code: String = "", key: String = "", origin: int = 1, size: String = "big", animal: int = Animals.RACCOON) -> Listener:
	var guest := Listener.new()
	guest.origin = origin
	if code == "":
		say(guest, "open", {"name": [1, 2], "size": size, "animal": animal})
	else:
		say(guest, "join", {"code": code, "name": [3, 4], "key": key, "animal": animal})
	return guest


func code_of(guest: Listener) -> String:
	return guest.last("room").get("code", "")


## Which gang plays on each seat, by name. A star marks those of an opponent of
## the computer who plays himself.
func gangs(guest: Listener) -> String:
	return " ".join((guest.last("room")["seats"] as Array).map(func(s: Dictionary) -> String:
		return Animals.NAMES[int(s["animal"])] + ("*" if s["himself"] else "")))


## Builds the yard on the screens of these people, and lets the time pass
## until the match runs.
func into_the_match(host: Listener, others: Array[Listener] = []) -> void:
	say(host, "start")
	for guest: Listener in [host] + others:
		build_yard(guest)
	pass_time(ServerRoom.COUNTDOWN_MS / 1000.0 + 0.1)


func build_yard(guest: Listener) -> void:
	var begin := guest.last("match")
	guest.frames.clear()
	guest.world = NetWorld.new()
	RiotSize.apply(guest.world, RiotSize.parse(begin["size"]))
	guest.world.setup(guest.room.world.map, guest.room.world.nav, 0, PackedInt32Array(begin["teams"]))
	guest.world.send = func(data: PackedByteArray) -> void: hall.take(guest, data)
	say(guest, "ready")


## The same screen goes on with its match after the line broke.
func on_a_new_line(world: NetWorld, code: String, key: String) -> Listener:
	var guest := come(code, key)
	guest.world = world
	world.send = func(data: PackedByteArray) -> void: hall.take(guest, data)
	say(guest, "ready")
	return guest


func pass_time(seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		now += 50
		hall.poll(now)
		for room: ServerRoom in hall.rooms.values():
			for s in room.seats:
				var guest := s.guest as Listener
				if guest != null and guest.awake and guest.world != null and not guest.frames.is_empty():
					guest.world.waiting.append_array(guest.frames)
					guest.frames.clear()
					while not guest.world.waiting.is_empty():
						guest.world.step()
					hall.take(guest, NetCodec.pack_seen(guest.world.tick))


# --- The door ----------------------------------------------------------------------

func test_server_a_room_is_found_by_its_code() -> void:
	open_hall()
	var anna := come()
	var code := code_of(anna)
	check(NetProtocol.tidy_code(code) == code and code.length() == 4, "a code of four letters: %s" % code)
	var ben := come(code.to_lower())
	check(code_of(ben) == code, "small letters are fine as well")
	check(anna.news("joined") == 1, "anna hears that somebody came")
	var seats: Array = anna.last("room")["seats"]
	check(seats.size() == 2 and seats[0]["person"] and seats[1]["person"], "both sit")
	check(anna.last("room")["you"] == 0 and ben.last("room")["you"] == 1, "each knows his own seat")
	check(seats[1]["name"] == [3.0, 4.0], "and what the other is called")
	check(not JSON.stringify(ben.last("room")).contains(anna.last("room")["key"]), "but not the key of the other")
	var cara := come(code)
	check(cara.last("no").get("why") == NetProtocol.NO_SEAT, "there is no third seat")
	var dora := come("BDGH" if code != "BDGH" else "HGDB")
	check(dora.last("no").get("why") == NetProtocol.NO_ROOM, "and no room of another name")


func test_server_nobody_can_try_all_codes() -> void:
	open_hall()
	var code := code_of(come())
	for i in ServerHall.WRONG_CODES:
		come("ZZZZ", "", 7)
	check(come(code, "", 7).last("no").get("why") == NetProtocol.NO_HURRY, "after many wrong ones the right one does not help")
	check(code_of(come(code, "", 8)) == code, "others may still come in")
	pass_time(61.0)
	check(come(code, "", 7).last("no").get("why") == NetProtocol.NO_SEAT, "a minute later it may try again")


func test_server_has_room_for_so_many() -> void:
	open_hall()
	hall.most_rooms = 3
	for i in 3:
		check(come().count("room") == 1, "room %d" % i)
	check(come().last("no").get("why") == NetProtocol.NO_SPACE, "the fourth has to wait")


func test_server_one_place_does_not_take_all_lines() -> void:
	open_hall()
	hall.most_people = 10
	var crowd: Array[Listener] = []
	for i in 6:
		var guest := Listener.new()
		guest.origin = 7
		crowd.append(guest)
	check(range(5).all(func(i: int) -> bool: return hall.come(crowd[i])), "half of the lines for one place")
	check(not hall.come(crowd[5]), "and not one more")
	var other := Listener.new()
	other.origin = 8
	check(hall.come(other) and hall.people == 6, "somebody else still gets in")
	hall.go(crowd[0])
	check(hall.come(crowd[5]), "one gone, one more may come")
	hall.most_people = 6
	check(not hall.come(Listener.new()), "full is full")


func test_server_understands_no_nonsense() -> void:
	open_hall()
	var anna := come()
	for nonsense: Variant in [{}, {"t": 5}, {"t": null}, {"t": "seat"}, {"t": "seat", "seat": "x"}, {"t": "seat", "seat": 99}, {"t": "seat", "seat": [1]},
			{"t": "fill", "seat": 1.5e300, "level": 1}, {"t": "fill", "seat": 1, "level": -1}, {"t": "lineup"}, {"t": "lineup", "which": {"a": 1}}, {"t": "lineup", "which": "nowhere"},
			{"t": "lineup", "which": "teams"}, {"t": "kick", "seat": 0}, {"t": "name", "name": "Hitler"}, {"t": "name", "name": [1, "Hitler"]},
			{"t": "emote", "id": 77}, {"t": "animal"}, {"t": "animal", "animal": 4}, {"t": "animal", "animal": "rat"}, {"t": "animal", "animal": [2]},
			{"t": "open"}, {"t": "join", "code": []}]:
		hall.hear(anna, nonsense)
		hall.hear(Listener.new(), nonsense)
	check(anna.last("room")["seats"].size() == 2 and anna.last("room")["you"] == 0, "all is as before")
	check(anna.count("emote") == 0, "and there is no such emote")
	check(gangs(anna) == "raccoon opossum*", "nor such a gang")
	hall.take(anna, PackedByteArray())
	hall.take(anna, PackedByteArray([NetCodec.ORDER]))


# --- The lobby -------------------------------------------------------------------------

func test_server_the_one_with_the_room_decides() -> void:
	open_hall([TestMaps.four()])
	var anna := come()
	var ben := come(code_of(anna))
	say(ben, "fill", {"seat": 3, "level": AiLevels.HARD})
	check(anna.last("room")["seats"][3]["level"] == AiLevels.MEDIUM, "ben may not")
	say(anna, "fill", {"seat": 3, "level": AiLevels.HARD})
	check(ben.last("room")["seats"][3]["level"] == AiLevels.HARD, "anna may")
	say(ben, "lineup", {"which": "teams"})
	check(anna.last("room")["lineup"] == "four", "nor this")
	say(anna, "lineup", {"which": "teams"})
	check(ben.last("room")["lineup"] == "teams", "teams are on")
	say(ben, "seat", {"seat": 3})
	check(ben.last("room")["you"] == 3 and not ben.last("room")["seats"][1]["person"], "ben sits down somewhere else")
	check(ben.last("room")["seats"][1]["level"] == AiLevels.MEDIUM, "the levels stay where they were")
	say(ben, "seat", {"seat": 0})
	check(ben.last("room")["you"] == 3, "but not on somebody's lap")
	say(anna, "seat", {"seat": 1})
	check(anna.last("room")["host"] == 1, "the crown moves along")
	say(ben, "start")
	check(ben.count("match") == 0, "ben cannot start")
	say(anna, "leave")
	check(ben.last("room")["host"] == 3 and ben.news("left") == 1, "now it is ben's room")
	check(ben.told[-2]["t"] == "news" and ben.told[-1]["t"] == "room", "he hears it while her name is still on the seat")
	check(anna.room == null, "and anna is out")


func test_server_the_yard_grows_with_the_people() -> void:
	open_hall([TestMaps.duel(), TestMaps.three(), TestMaps.four()])
	var anna := come()
	var code := code_of(anna)
	check(anna.last("room")["lineup"] == "duel" and anna.last("room")["seats"].size() == 2, "a room begins with a duel")
	say(anna, "fill", {"seat": 1, "level": AiLevels.HARD})
	var ben := come(code)
	check(anna.last("room")["lineup"] == "duel", "for two it stays")
	var cleo := come(code)
	check(cleo.last("room").get("you") == 2 and ben.last("room")["lineup"] == "three", "the third makes it the yard for three")
	check(ben.last("room")["seats"].size() == 3 and ben.last("room")["you"] == 1 and anna.last("room")["host"] == 0, "everybody sits where he sat")
	say(anna, "lineup", {"which": "duel"})
	check(ben.last("room")["lineup"] == "three", "there is no duel for three")
	say(anna, "lineup", {"which": "teams"})
	check(ben.last("room")["lineup"] == "teams" and not ben.last("room")["seats"][3]["person"], "but two against two, with a computer")
	say(anna, "lineup", {"which": "three"})
	check(ben.last("room")["seats"].size() == 3 and cleo.last("room")["you"] == 2, "and back, without it")
	var dina := come(code)
	check(dina.last("room").get("you") == 3 and ben.last("room")["lineup"] == "four", "the fourth makes it the yard for four")
	check(come(code).last("no").get("why") == NetProtocol.NO_SEAT, "and for a fifth there is no yard")
	say(ben, "leave")
	say(dina, "leave")
	say(anna, "lineup", {"which": "duel"})
	check(cleo.last("room")["lineup"] == "duel" and cleo.last("room")["you"] == 1, "back to a duel, both have a seat")
	say(anna, "lineup", {"which": "teams"})
	say(anna, "start")
	check(cleo.last("match")["map"] == "quad_yard" and cleo.last("match")["teams"] == [0.0, 0.0, 1.0, 1.0], "two against two is played on the yard for four")
	check(come(code).last("room").get("you") == 2, "whoever comes now takes a gang over from the computer")
	check(anna.last("room")["lineup"] == "teams", "and nothing changes in the running match")


func test_server_three_play_on_the_yard_for_three() -> void:
	open_hall([TestMaps.duel(), TestMaps.three()])
	var anna := come()
	var ben := come(code_of(anna))
	say(anna, "lineup", {"which": "three"})
	say(anna, "start")
	var begin := ben.last("match")
	check(begin["map"] == "tri_yard" and begin["teams"] == [0.0, 1.0, 2.0], "everybody for himself on the yard for three")
	check(anna.room.world.gangs.size() == 3 and not anna.room.seats[2].taken, "the computer has the third gang")


func test_server_without_the_yard_for_three_they_go_on_to_the_next() -> void:
	open_hall([TestMaps.duel(), TestMaps.four()])
	var anna := come()
	say(anna, "lineup", {"which": "three"})
	check(anna.last("room")["lineup"] == "duel", "there is no yard for it here")
	say(anna, "fill", {"seat": 1, "level": AiLevels.HARD})
	var ben := come(code_of(anna))
	var cleo := come(code_of(anna))
	check(ben.last("room")["lineup"] == "four" and cleo.last("room")["you"] == 2, "so the third one brings the yard for four")
	check(ben.last("room")["seats"][1]["level"] == AiLevels.HARD and not ben.last("room")["seats"][3]["person"], "and the computer takes the fourth seat")


func test_server_everybody_has_a_gang_of_his_own() -> void:
	open_hall([TestMaps.duel(), TestMaps.four()])
	var anna := come("", "", 1, "big", Animals.CROW)
	check(gangs(anna) == "crow opossum*", "anna plays what she likes, and the opponent what he is")
	say(anna, "fill", {"seat": 1, "level": AiLevels.HARD})
	check(gangs(anna) == "crow raccoon*", "the king of the crows makes room for her")
	var code := code_of(anna)
	var ben := come(code, "", 1, "big", Animals.CROW)
	check(gangs(ben) == "crow rat", "ben is too late for them and gets the next ones")
	say(ben, "animal", {"animal": Animals.CROW})
	check(gangs(anna) == "crow rat", "he cannot take them from her")
	say(ben, "animal", {"animal": Animals.OPOSSUM})
	check(gangs(anna) == "crow opossum", "but whatever nobody has")
	say(anna, "lineup", {"which": "four"})
	check(gangs(anna) == "crow opossum raccoon* rat", "there is only one of each opponent, the other gang is just as good as he is")
	say(anna, "fill", {"seat": 3, "level": AiLevels.EASY})
	check(gangs(anna) == "crow opossum raccoon* rat*", "a different one plays himself again")
	say(anna, "animal", {"animal": Animals.RAT})
	check(gangs(ben) == "rat opossum raccoon* crow", "people go first")
	say(ben, "seat", {"seat": 3})
	check(gangs(ben) == "rat crow* raccoon* opossum", "ben takes his gang along to another seat")
	say(anna, "start")
	check(ben.last("match")["animals"] == [2.0, 1.0, 0.0, 3.0] and anna.last("match")["animals"] == ben.last("match")["animals"], "both screens show the same")
	say(ben, "animal", {"animal": Animals.CROW})
	var cleo := come(code, "", 1, "big", Animals.RACCOON)
	check(cleo.last("room")["you"] == 1 and gangs(cleo) == "rat crow raccoon* opossum", "in a match nobody changes, and whoever comes takes what is there")
	check(cleo.last("match")["animals"] == ben.last("match")["animals"], "cleo sees it like the others")
	say(cleo, "leave")
	check(gangs(anna) == "rat crow* raccoon* opossum", "then the opponent is back")
	hall.lose(ben)
	pass_time(ServerRoom.SEAT_OPEN_MS / 1000.0 + 1.0)
	var late: Array[Listener] = [come(code), come(code), come(code)]
	check(late[2].last("room").get("you") == 3 and gangs(late[2]) == "rat crow raccoon opossum", "ben's gang stays with his seat as well when somebody else gets it")


func test_server_the_size_of_the_riot_goes_for_the_whole_room() -> void:
	open_hall()
	var anna := come("", "", 1, "small")
	var ben := come(code_of(anna))
	check(anna.last("room")["size"] == "small" and ben.last("room")["size"] == "small", "the room is meant for what anna played last")
	say(ben, "size", {"which": "big"})
	check(anna.last("room")["size"] == "small", "ben cannot change it")
	say(anna, "size", {"which": "big"})
	check(ben.last("room")["size"] == "big", "anna can")
	for strange: Variant in ["huge", 7, null, {"a": 1}]:
		say(anna, "size", {"which": strange})
	say(anna, "size")
	check(ben.last("room")["size"] == "big", "but only to what there is")
	say(anna, "size", {"which": "small"})
	into_the_match(anna, [ben])
	say(anna, "size", {"which": "big"})
	check(ben.last("room")["size"] == "small", "and not in the middle of a match")
	for guest: Listener in [anna, ben]:
		var begin := guest.last("match")
		check(begin["size"] == "small" and begin["fog"] == false and (begin["doctrines"] as Array).size() == 3, "both build the yard of the little riot")
	var room: ServerRoom = anna.room
	# An order for the slot that is not there, and for the one that is.
	for w: SimWorld in [room.world, anna.world]:
		check(w.slot_count == 1 and w.gangs[1].slots.size() == 1, "with one slot")
	room.world.sectors[1].owner = 0
	room.world._recompute_supply()
	var have := room.world.sectors[1].type
	pass_time(0.5)
	anna.world.cmd_set_slot(0, 1, have)
	pass_time(0.5)
	check(Array(room.world.gangs[0].slots) == [SimDefs.DOCTRINE_NONE], "nothing goes into a second one")
	check(ben.world.bodies.any(func(b: SimBody) -> bool: return b.gang == 0), "ben sees the others from the start: there is no dust")
	# Ben's line breaks: the computer plays on by the same rules.
	hall.lose(ben)
	var known := SimDefs.kinds_in_play(room.world.doctrines)
	var strange := 0
	var chose := 0
	for i in 1200:
		pass_time(0.1)
		for e: Array in room.world.events:
			if e[0] == SimWorld.EV_BUILT:
				strange += 0 if int(e[2]) in known else 1
			elif e[0] == SimWorld.EV_SLOT and int(e[1]) == 1:
				chose += 1
				strange += 0 if int(e[2]) == 0 and int(e[3]) in room.world.doctrines else 1
	check(room.seats[1].stands_in and room.world.gangs[1].owned_count > 1, "it takes sectors")
	check(chose > 0 and strange == 0, "chooses one of the three doctrines, and builds only what there is (%d, %d)" % [chose, strange])
	check(anna.world.gangs[1].slots == room.world.gangs[1].slots, "and anna sees which one")


func test_server_somebody_can_be_sent_away() -> void:
	open_hall()
	var anna := come()
	var old := code_of(anna)
	var ben := come(old)
	say(ben, "kick", {"seat": 0})
	check(ben.count("no") == 0 and anna.count("no") == 0, "not by everybody")
	say(anna, "kick", {"seat": 1})
	check(ben.last("no").get("why") == NetProtocol.NO_LONGER and ben.room == null, "ben is out")
	check(code_of(anna) != old, "the room has a new code")
	check(come(old).last("no").get("why") == NetProtocol.NO_ROOM, "the old one leads nowhere")


func test_server_a_reload_in_the_lobby_keeps_the_seat() -> void:
	open_hall()
	var anna := come()
	var code := code_of(anna)
	var key: String = anna.last("room")["key"]
	var ben := come(code)
	hall.lose(anna)
	check(not ben.last("room")["seats"][0]["here"] and ben.last("room")["seats"][0]["person"], "the seat waits")
	check(ben.last("room")["host"] == 1, "ben has the room meanwhile")
	pass_time(5.0)
	var again := come(code, key)
	check(again.last("room")["you"] == 0, "back on the same seat")
	check(again.last("room")["key"] == key, "with the same key")
	hall.lose(again)
	pass_time(ServerRoom.SEAT_KEPT_MS / 1000.0 + 1.0)
	check(not ben.last("room")["seats"][0]["person"], "but not for ever")


func test_server_a_new_line_takes_the_seat_from_the_old_one() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	var key: String = ben.last("room")["key"]
	# Another network: the server does not know yet that the old line is dead.
	var again := come(code_of(anna), key)
	check(again.last("room")["you"] == 1 and again.last("room")["key"] == key, "ben is on his seat again")
	check(ben.last("no").get("why") == NetProtocol.NO_ELSEWHERE and ben.room == null, "the old line is told")
	hall.lose(ben)
	check(anna.last("room")["seats"][1]["here"], "and when it breaks at last nobody is gone")


func test_server_an_empty_room_closes() -> void:
	open_hall()
	var anna := come()
	hall.lose(anna)
	pass_time(ServerRoom.EMPTY_MS / 1000.0 - 5.0)
	check(hall.rooms.size() == 1, "not at once: somebody may be on the way")
	pass_time(10.0)
	check(hall.rooms.is_empty(), "but not much later")


# --- The match -------------------------------------------------------------------------------

func test_server_plays_a_match_between_two_people() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	say(anna, "start")
	check(ben.last("match").get("gang") == 1 and ben.last("match")["map"] == "duel_yard", "both build the yard")
	build_yard(anna)
	pass_time(3.0)
	check(anna.count("go") == 0, "anna waits for ben")
	build_yard(ben)
	pass_time(0.2)
	check(anna.last("go").get("in") == ServerRoom.COUNTDOWN_MS, "three, two, one")
	var room: ServerRoom = anna.room
	check(room.world.tick == 1, "nothing moves yet")
	pass_time(4.0)
	check(room.state == NetProtocol.PLAYING and room.world.tick >= 5, "off it goes")
	check(room.seats[0].ai == null and room.seats[1].ai == null, "without the computer")
	var mine := PackedInt32Array()
	for b in ben.world.bodies:
		if b.gang == 1:
			mine.append(b.id)
	ben.world.cmd_move(1, mine, Vector2.ZERO)
	# An order for the troops of somebody else, or in his name, does nothing.
	anna.world.command({"t": SimWorld.CMD_STOP, "g": 1, "ids": mine})
	pass_time(1.0)
	check(room.world.body(mine[0]).order == SimWorld.ORDER_MOVE, "ben's troops march")
	check(anna.world.tick == room.world.tick and ben.world.tick == room.world.tick, "both are up to date")


func test_server_the_computer_fills_the_seats() -> void:
	open_hall([TestMaps.four()])
	var anna := come()
	say(anna, "fill", {"seat": 1, "level": AiLevels.HARD})
	into_the_match(anna)
	var room: ServerRoom = anna.room
	check(room.seats[1].ai is AiHard and room.seats[2].ai is AiMedium, "as well as it was told to")
	check(not room.seats[1].ai.stands_in, "and takes the doctrines it likes")
	check(room.seats[0].ai == null, "but not for anna")
	pass_time(60.0)
	check(room.world.gangs[1].owned_count + room.world.gangs[2].owned_count + room.world.gangs[3].owned_count > 3, "they play")
	check(anna.count("room") < 8, "and nobody is told over and over again")


## Which stickers of this seat somebody has got.
func stickers(guest: Listener, seat: int) -> Array:
	return guest.told.filter(func(m: Dictionary) -> bool: return m["t"] == "emote" and int(m["seat"]) == seat) \
			.map(func(m: Dictionary) -> int: return int(m["id"]))


func test_server_the_computer_sends_stickers() -> void:
	open_hall()
	var anna := come()
	say(anna, "emote", {"id": ComputerStickers.HELLO})
	check(stickers(anna, 1).is_empty(), "an answer takes a moment")
	pass_time(1.5)
	check(stickers(anna, 1) == [ComputerStickers.HELLO], "hello comes back, already in the room")
	say(anna, "emote", {"id": ComputerStickers.HAHA})
	pass_time(2.0)
	check(stickers(anna, 1).size() == 1, "but not after every sticker")
	pass_time(4.0)
	for i in 2:
		say(anna, "emote", {"id": ComputerStickers.HAHA})
		pass_time(6.5)
	check(stickers(anna, 1).slice(1) == [ComputerStickers.NYAH, ComputerStickers.GRRR], "nor always the same")

	ServerRoom.short = 8.0
	into_the_match(anna)
	ServerRoom.short = 0.0
	anna.told.clear()
	pass_time(6.5)
	check(stickers(anna, 1) == [ComputerStickers.HELLO], "it says hello when the match begins")
	var room: ServerRoom = anna.room
	room.seats[1].ai.spoke.emit("SWITCH")
	pass_time(0.1)
	check(stickers(anna, 1).back() == ComputerStickers.NYAH, "and what it says to those who play alone")
	# In extra time the first sector it takes ends the match.
	for i in 120:
		if room.state == NetProtocol.PLAYING:
			pass_time(1.0)
	pass_time(5.0)
	check(room.state == NetProtocol.LOBBY and stickers(anna, 1).back() == ComputerStickers.GOOD_GAME, "and good game at the end")

	# A server runs for weeks: a room that is closed must not stay in memory.
	say(anna, "start")
	check(room.seats[1].ai != null, "the next match begins")
	var left: WeakRef = weakref(room)
	hall.rooms.clear()
	anna.room = null
	room = null
	check(left.get_ref() == null, "nothing holds on to a room that is gone")

	# A step in which two headquarters of computers were overrun.
	var world := SimWorld.new()
	var some := ComputerStickers.new()
	world.events = [[SimWorld.EV_THROWN_OUT, 1, 2, 1], [SimWorld.EV_ELIMINATED, 2, 0]]
	some.watch(world, PackedInt32Array([1, 2]), 0)
	check(some.due(9000) == [[1, ComputerStickers.OH_NO], [2, ComputerStickers.HAHA], [2, ComputerStickers.BOOHOO]], "each takes it in its own way, and people speak for themselves")
	check(some.due(9000).is_empty(), "each of them once")
	some.answer(0, ComputerStickers.BOOHOO, PackedInt32Array([1, 2]), PackedInt32Array([0, 0, 1, 1]), 1, 10000)
	some.answer(0, ComputerStickers.BOOHOO, PackedInt32Array([1, 2]), PackedInt32Array([0, 0, 1, 1]), 1, 20000)
	check(some.due(30000) == [[1, ComputerStickers.GREAT], [2, ComputerStickers.HAHA]], "a partner cheers you up, an opponent does not")


func test_server_the_computer_never_sends_stickers_for_a_person() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	into_the_match(anna, [ben])
	hall.lose(ben)
	pass_time(6.0)
	var room: ServerRoom = anna.room
	check(room.seats[1].stands_in, "it plays for ben")
	say(anna, "emote", {"id": ComputerStickers.HELLO})
	room.seats[1].ai.spoke.emit("SWITCH")
	pass_time(3.0)
	check(stickers(anna, 1).is_empty(), "without a word")


func test_server_the_computer_steps_in_and_out_again() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	var key: String = ben.last("room")["key"]
	into_the_match(anna, [ben])
	var room: ServerRoom = anna.room
	hall.lose(ben)
	pass_time(2.0)
	check(room.seats[1].ai == null and anna.news("replaced") == 0, "a hiccup is none of the computer's business")
	pass_time(4.0)
	check(room.seats[1].ai != null and anna.news("replaced") == 1, "now it plays")
	check(room.seats[1].ai.stands_in, "but the doctrines stay as ben has left them")
	check(anna.last("room")["seats"][1]["computer"], "and everybody can see so")
	var back := come(code_of(anna), key)
	check(back.last("match").get("running") == true, "ben comes back into the running match")
	build_yard(back)
	pass_time(0.2)
	check(room.seats[1].ai == null and anna.news("back") == 1, "and has his gang again")
	var in_sight := room.world.bodies.filter(func(b: SimBody) -> bool: return room.world.sees_body(1, b))
	check(back.world.tick == room.world.tick and back.world.bodies.size() == in_sight.size(), "all of it that he can see")
	var mine := PackedInt32Array()
	for b in back.world.bodies:
		if b.gang == 1:
			mine.append(b.id)
	back.world.cmd_stop(1, mine)
	pass_time(0.2)
	check(room.world.body(mine[0]).order == SimWorld.ORDER_IDLE, "it obeys him")


func test_server_orders_outlive_a_broken_line() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	var key: String = ben.last("room")["key"]
	into_the_match(anna, [ben])
	var g := (anna.room as ServerRoom).world.gangs[1]
	var world := ben.world
	for i in 5:
		world.cmd_set_rally(1, Vector2(20 + i, 0))
	pass_time(0.5)
	check(g.rally == Vector2(24, 0) and world._ahead.is_empty(), "the server has dealt with five orders")
	# He clicks while nobody hears him.
	hall.lose(ben)
	world.send = Callable()
	world.cmd_set_rally(1, Vector2(30, 0))
	check(world.gangs[1].rally == Vector2(30, 0) and g.rally == Vector2(24, 0), "his screen shows it at once")
	ben = on_a_new_line(world, code_of(anna), key)
	pass_time(0.3)
	check(g.rally == Vector2(30, 0), "the server hears of it on the new line")
	check(world._ahead.is_empty(), "and both count the same (%s)" % [world._ahead])
	# An order gets lost with the line that was to carry it.
	world.send = func(_data: PackedByteArray) -> void: pass
	world._heard = true
	world.cmd_set_rally(1, Vector2(31, 0))
	hall.lose(ben)
	ben = on_a_new_line(world, code_of(anna), key)
	pass_time(0.3)
	check(g.rally == Vector2(31, 0) and world._ahead.is_empty(), "it is said again")
	# This time it takes too long.
	hall.lose(ben)
	world.send = Callable()
	world.cmd_set_rally(1, Vector2(35, 0))
	world._ahead[0][2] -= NetWorld.KEEP_MS
	ben = on_a_new_line(world, code_of(anna), key)
	pass_time(0.3)
	check(g.rally == Vector2(31, 0) and world.gangs[1].rally == g.rally, "a click from long ago counts no more")
	# A page that was loaded again knows nothing of all this.
	hall.lose(ben)
	ben = come(code_of(anna), key)
	build_yard(ben)
	ben.world.cmd_set_rally(1, Vector2(33, 0))
	pass_time(0.3)
	check(g.rally == Vector2(33, 0) and ben.world._ahead.is_empty(), "a new page counts right from the start")


func test_server_notices_when_nobody_looks() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	into_the_match(anna, [ben])
	var room: ServerRoom = anna.room
	ben.awake = false
	pass_time(8.0)
	check(ben.frames.size() <= ServerRoom.UNDER_WAY + 1, "nobody pours frames into a tab that sleeps (%d)" % ben.frames.size())
	check(room.seats[1].ai == null, "eight seconds are fine")
	pass_time(4.0)
	check(room.seats[1].ai != null, "twelve are not")
	ben.awake = true
	pass_time(0.5)
	check(room.seats[1].ai == null and ben.world.tick == room.world.tick, "he looks again, and plays again")


func test_server_a_late_friend_gets_a_gang_of_the_computer() -> void:
	open_hall([TestMaps.four()])
	var anna := come()
	into_the_match(anna)
	pass_time(20.0)
	var ben := come(code_of(anna))
	check(ben.last("room")["you"] == 1 and ben.last("match")["running"], "straight into the match")
	build_yard(ben)
	pass_time(0.2)
	check((anna.room as ServerRoom).seats[1].ai == null, "with a gang that has already begun")
	check(anna.news("joined") == 1 and anna.news("back") == 0, "anna hears of it once")


func test_server_goes_back_to_the_seats_after_a_match() -> void:
	open_hall()
	var anna := come()
	var ben := come(code_of(anna))
	into_the_match(anna, [ben])
	var room: ServerRoom = anna.room
	ben.awake = false
	pass_time(5.0)
	room.world._eliminate(room.world.gangs[1], 0)
	pass_time(0.2)
	check(room.state == NetProtocol.LOBBY and anna.last("room")["state"] == "lobby", "the room is open again")
	check(anna.world.won_by(0), "anna sees that she has won")
	ben.awake = true
	pass_time(0.5)
	check(ben.world.phase == SimWorld.PHASE_ENDED and not ben.world.won_by(1), "ben sees the end as well, once he looks")
	say(anna, "start")
	check(ben.count("match") == 2 and ben.last("match")["running"] == false, "and the next one begins")


func test_server_fog_hides_until_the_end() -> void:
	ServerRoom.fog = "on"
	open_hall()
	var anna := come()
	into_the_match(anna)
	ServerRoom.fog = ""
	var room: ServerRoom = anna.room
	check(anna.last("match")["fog"] == true, "the page hears of the fog")
	pass_time(0.5)
	var theirs := func(b: SimBody) -> bool: return b.gang == 1
	check(room.world.bodies.any(theirs) and not anna.world.bodies.any(theirs), "the others are out of sight")
	room.world.gangs[1].falls = 1
	room.world.time = SimDefs.MATCH_SECONDS - 0.1
	pass_time(0.5)
	check(anna.world.won_by(0), "the match is over")
	check(anna.world.bodies.any(theirs), "now anna may see them")


func test_server_whoever_is_out_watches_everything() -> void:
	open_hall([TestMaps.four()])
	var anna := come()
	into_the_match(anna)
	var room: ServerRoom = anna.room
	room.world.cmd_set_rally(2, Vector2(7, 7))
	pass_time(0.2)
	check(not anna.world.gangs[2].has_rally, "while playing not everything")
	room.world._eliminate(room.world.gangs[0], 2)
	pass_time(0.3)
	check(room.state == NetProtocol.PLAYING, "the others go on")
	check(anna.world.gangs[2].has_rally, "now anna may see it all")
