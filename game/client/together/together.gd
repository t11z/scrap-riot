class_name Together
extends Node
## Playing together at this screen: the way into a room, the room, and what
## a shared match needs on top of a match of one's own. Main runs the
## matches and the title; this tells it when a shared one begins.

## A match begins in the room: build its yard and hand over the session.
signal match_wanted(about: Dictionary)
## Out of the match and behind the title. What comes up there is asked of
## title_shown().
signal title_wanted
signal help_wanted
## A screen of this lies over the title, or none any more.
signal title_covered(on: bool)

var session: NetSession = null
var sound: SoundBank = null

var _options: Dictionary = {}
## The display of the shared match that is on, if one is.
var _hud: Hud = null
var _scene: MatchScene = null
var _screens: CanvasLayer
var _front: CanvasLayer
var _door: DoorScreen = null
var _room: RoomScreen = null
var _show: StartShow = null
var _emotes: EmoteLayer
var _line: LinePlate
## Key of what went wrong, for the door.
var _trouble := ""
## The code this screen last tried to get in with.
var _tried := ""


func _init(options: Dictionary, p_sound: SoundBank) -> void:
	_options = options
	sound = p_sound
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Below the menus and the end of a match.
	_screens = CanvasLayer.new()
	_screens.layer = 15
	add_child(_screens)
	_front = CanvasLayer.new()
	_front.layer = 25
	add_child(_front)
	_emotes = EmoteLayer.new()
	_front.add_child(_emotes)
	_line = LinePlate.new()
	_front.add_child(_line)


## Whether there is a server to play together on. A copy of the game on a
## stick or behind a plain web server has none, and then does not offer it.
static func offered(options: Dictionary) -> bool:
	return options.has("server") or options.has("room") or PageLink.has_server()


## Whether the match on screen is one with others.
func in_match() -> bool:
	return _scene != null and is_instance_valid(_scene)


## For check runs.
func _tell(text: String) -> void:
	if _options.has("tell"):
		print("together: ", text)


# --- Ways in and out -----------------------------------------------------------------

## Opens the door, or with a code goes straight in. The page may be about to
## draw its first picture, which takes a slow computer many seconds, and in
## that time it could not answer the server: so it calls when that is over.
func open(code: String = "") -> void:
	if session == null:
		session = NetSession.new(NetLink.address_of(_options))
		if GameSettings.nickname.size() == 2:
			session.my_name = GameSettings.nickname
		add_child(session)
		session.room_changed.connect(_on_room_changed)
		session.turned_away.connect(_on_turned_away)
		session.match_begins.connect(_on_match_begins)
		session.countdown.connect(_on_countdown)
		session.news.connect(_on_news)
		session.emoted.connect(_on_emoted)
		session.line_changed.connect(func(holds: bool) -> void: _tell("line holds" if holds else "line lost"))
	_show_door()
	code = NetProtocol.tidy_code(code)
	if code.length() == NetProtocol.CODE_LENGTH:
		var door := _door
		door.wait(code)
		await _awake()
		if _door == door:
			_join(code)


## Waits until one picture follows the other.
func _awake() -> void:
	var quick := 0
	for i in 40:
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		quick = quick + 1 if Time.get_ticks_msec() - before < 400 else 0
		if quick == 4:
			return


## Goes out of the room for good. The title or a match may still be on.
func leave() -> void:
	if session != null:
		session.leave()
	PageLink.show_room("", "")
	_forget_match()
	_close_screens()


## The title is up: back into the room, or to the door if something went
## wrong.
func title_shown() -> void:
	_forget_match()
	_emotes.clear()
	if session != null and session.in_room():
		_show_room()
	elif _trouble != "":
		_show_door()
		_door.refuse(_trouble)
		_trouble = ""


func _show_door() -> void:
	_close_screens()
	_tell("door")
	_door = DoorScreen.new()
	_screens.add_child(_door)
	_door.show_name(session.my_name)
	_door.open_wanted.connect(func() -> void:
		_tried = ""
		_door.wait()
		session.my_animal = GameSettings.animal
		session.open_room(GameSettings.riot))
	_door.join_wanted.connect(_join)
	_door.name_wanted.connect(_take_new_name)
	_door.back_pressed.connect(func() -> void:
		leave()
		title_covered.emit(false))
	title_covered.emit(true)


func _join(code: String) -> void:
	_tried = code
	_door.wait(code)
	session.my_animal = GameSettings.animal
	session.join(code, PageLink.key_of(code))


func _show_room() -> void:
	_close_screens()
	_tell("room on screen")
	_room = RoomScreen.new()
	_screens.add_child(_room)
	_room.start_pressed.connect(session.start_match)
	_room.leave_pressed.connect(func() -> void:
		leave()
		title_covered.emit(false))
	_room.help_pressed.connect(func() -> void: help_wanted.emit())
	_room.name_wanted.connect(_take_new_name)
	_room.animal_wanted.connect(func(animal: int) -> void:
		session.set_animal(animal)
		GameSettings.choose_animal(animal))
	_room.seat_wanted.connect(session.take_seat)
	_room.level_wanted.connect(session.set_level)
	_room.kick_wanted.connect(session.send_away)
	_room.lineup_wanted.connect(session.set_lineup)
	_room.size_wanted.connect(func(size: int) -> void:
		session.set_size(size)
		GameSettings.choose_riot(size))
	_room.emote_chosen.connect(session.emote)
	_room.show_room(session.room)
	title_covered.emit(true)


func _close_screens() -> void:
	for screen: Node in [_door, _room]:
		if screen != null:
			screen.queue_free()
	_door = null
	_room = null


func _take_new_name() -> void:
	var name := NetProtocol.random_name()
	session.rename(name)
	GameSettings.nickname = name
	GameSettings.save()
	if _door != null:
		_door.show_name(name)


# --- What the session tells ----------------------------------------------------------------

func _on_room_changed() -> void:
	var seats: Array = session.room["seats"]
	_tell("room %s, seat %d, %s, people %d, %s, %s, %s" % [session.room["code"], session.my_seat(), session.room["state"],
			seats.filter(func(s: Dictionary) -> bool: return s["here"]).size(), session.room["lineup"], session.room["size"],
			"+".join(seats.map(func(s: Dictionary) -> String: return Animals.NAMES[int(s["animal"])]))])
	PageLink.show_room(session.room["code"], session.room["key"])
	if session.room["state"] != NetProtocol.LOBBY:
		_people = seats
	if in_match():
		_hud.show_people(_people)
	elif _room != null:
		_room.show_room(session.room)
	elif session.room["state"] == NetProtocol.LOBBY and _door != null:
		UiKit.sound(&"open")
		_show_room()


func _on_turned_away(why: String) -> void:
	_tell("turned away: " + why)
	var key := "NO_" + why.to_upper()
	if why == NetSession.OFFLINE and _tried == "" and (_room != null or in_match()):
		key = "NO_LINE"
	# Nothing is wrong with the code in these two cases. It stays in the
	# address, so that loading the page again leads into the room as well.
	var good := _tried if _door != null and why in [NetSession.OFFLINE, NetProtocol.NO_VERSION] else ""
	PageLink.show_room(good, PageLink.key_of(good))
	if _door != null:
		_door.refuse(key, good != "")
		if why == NetProtocol.NO_VERSION:
			_door.offer("DOOR_RELOAD", PageLink.reload)
		elif good != "":
			_door.offer("DOOR_AGAIN", _join.bind(good))
		return
	_trouble = key
	if in_match():
		title_wanted.emit()
	else:
		_show_door()
		_door.refuse(_trouble)
		_trouble = ""


func _on_match_begins(about: Dictionary) -> void:
	if in_match() and _scene.world.phase != SimWorld.PHASE_ENDED and int(about["match"]) == _match:
		# The line broke and holds again: on with the yard that stands.
		_tell("same match goes on")
		session.ready_to_play(_scene.world as NetWorld)
		return
	_match = int(about["match"])
	match_wanted.emit(about)


## The number of the match on this screen, and who sits where in it. After its
## end that stays as it was: the result is about those who have played.
var _match := -1
var _people: Array = []
## How much of the match a check run has heard about.
const TELL_TICKS := 50
var _told := 0


func _on_countdown(seconds: float) -> void:
	if _show != null and is_instance_valid(_show):
		_show.count_down(seconds)


func _on_news(what: String, seat: int) -> void:
	_tell("news: %s %d" % [what, seat])
	if in_match():
		_hud.tell_news(what, seat, session.seat(seat))
	elif what == NetProtocol.JOINED:
		sound.emote(6, int(session.seat(seat)["animal"]))


func _on_emoted(seat: int, id: int) -> void:
	_tell("emote %d from %d" % [id, seat])
	var who := session.seat(seat)
	if in_match():
		# Others may be back in the room already, on other seats than before.
		var played: Dictionary = _people[seat] if seat < _people.size() else {}
		if who.is_empty() or played.is_empty() or played["person"] != who["person"] or played["name"] != who["name"]:
			return
		who = played
	if who.is_empty():
		return
	var animal := int(who["animal"])
	if in_match():
		_emotes.show_emote(seat, animal, id, _hud.emote_spot(seat), -50.0 if seat == _hud.gang else 50.0)
	elif _room != null:
		_emotes.show_emote(seat, animal, id, _room.emote_spot(seat))
	else:
		return
	sound.emote(id, animal)


# --- Around a shared match ---------------------------------------------------------------------

## The yard of a shared match stands and its display is up.
func match_shown(scene: MatchScene, hud: Hud, running: bool) -> void:
	_close_screens()
	_emotes.clear()
	_tell("match on screen, gang %d" % scene.local_gang)
	_told = scene.world.tick / TELL_TICKS
	scene.sim_event.connect(_tell_event)
	scene.match_ended.connect(func(winner: int, _reason: int) -> void:
		_tell("the picture stood still for %.2f s" % session.feed.stood_still)
		_tell("match over, won by %d" % winner))
	_scene = scene
	_hud = hud
	_hud.show_people(_people)
	for who: Dictionary in _people:
		# The first sticker must not hold up the match.
		EmoteArt.sheet(int(who["animal"]))
	_hud.emote_chosen.connect(session.emote)
	if not running:
		_show = StartShow.new()
		_show.counted.connect(_on_counted)
		_screens.add_child(_show)


func _tell_event(e: Array) -> void:
	match int(e[0]):
		SimWorld.EV_SLOT:
			_tell("gang %d has doctrine %d in slot %d" % [e[1], e[3], e[2]])
		SimWorld.EV_CAPTURED:
			_tell("gang %d has taken sector %d" % [e[2], e[1]])
		SimWorld.EV_BUILT:
			_tell("gang %d has built kind %d" % [e[1], e[2]])
		SimWorld.EV_ABILITY:
			_tell("gang %d uses doctrine %d" % [e[1], e[2]])


func _on_counted(number: int) -> void:
	_tell("count %d" % number)
	if number > 0:
		sound.plain(&"ping", 0.0, 0.8 if number > 1 else 0.9)
	else:
		sound.tune(&"match_start")


func _forget_match() -> void:
	if session != null:
		session.match_closed()
	_scene = null
	_hud = null
	if _show != null and is_instance_valid(_show):
		_show.queue_free()
	_show = null


func _process(_delta: float) -> void:
	if in_match() and _scene.world.tick / TELL_TICKS > _told:
		_told = _scene.world.tick / TELL_TICKS
		_tell("%d s of the match, %d MB, %d objects, %d of them nodes" % [_told * TELL_TICKS / SimDefs.TICKS_PER_SECOND, OS.get_static_memory_usage() / 1000000,
				Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var key := ""
	if session != null and session.in_room():
		if session.is_mending():
			key = "LINE_LOST"
		elif in_match() and session.feed != null and session.feed.starved > NetFeed.PAUSE and _scene.world.phase != SimWorld.PHASE_ENDED \
				and session.room["state"] == NetProtocol.PLAYING:
			key = "LINE_SLOW"
	_line.key = key
	_line.position = Vector2(_front.get_viewport().get_visible_rect().size.x * 0.5, 210.0 if in_match() else 60.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and in_match():
		_hud.show_people(_people)
