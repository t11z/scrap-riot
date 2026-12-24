class_name Music
extends Node
## The band: one piece for the title, one that tiptoes through the quiet
## stretches of a match and a wild one for the brawls (see MusicMood).
##
## tools/audio/build_music.mjs makes the pieces and notes down where they go
## round and where they may come in. In the browser the page plays them, beside
## the game (tools/web/music.js); there the recordings are not part of the
## game. Elsewhere the engine plays them.

const DIR := "res://assets/music/"
const BUS := &"Music"

const TITLE := &"title"
const CALM := &"calm"
const WILD := &"wild"
const NOTHING := &""

## The band steps back by so much while a tune of the display plays, while
## the coach speaks, and while the match stands still.
const TUNE_DB := 8.0
const COACH_DB := 13.0
const PAUSE_DB := 7.0

## How one piece gives way to another, in seconds: the old one is gone `fall`
## after its next beat, the new one comes in `wait` after that beat and is at
## its full level `rise` later. A brawl cuts in; afterwards the wild music
## trails off before somebody dares to tiptoe again.
const CUT_IN := {"fall": 0.35, "wait": 0.0, "rise": 0.0}
## The title's music comes up bit by bit: it is the first thing anybody hears.
const COME_UP := {"fall": 0.35, "wait": 0.0, "rise": 2.5}
const TRAIL_OFF := {"fall": 1.6, "wait": 1.1, "rise": 1.0}
const STOP := {"fall": 0.9, "wait": 0.0, "rise": 0.0}
const SWITCHED_OFF := {"fall": 0.2, "wait": 0.0, "rise": 0.0}

## Whose tunes the band makes room for.
var sound: SoundBank = null
## Whom it lets speak.
var coach: CoachVoice = null
## Plays this piece and no other, for check runs.
var only: StringName = NOTHING
## Print every change.
var chatty := false

var _pieces: Dictionary = {}
var _scene: MatchScene = null
var _mood := MusicMood.new()
## What should play when nothing speaks against it.
var _part := NOTHING
var _in_match := false
var _playing := NOTHING
## How often each piece has come in: every time at another of its places.
var _turns: Dictionary[StringName, int] = {}
var _db := 0.0
var _on_page := OS.has_feature("web")
## Outside the browser: two, for one still fades while the other comes in.
var _players: Array[AudioStreamPlayer] = []
var _fades: Array[Tween] = [null, null]
var _front := 0
var _db_now := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var file := DIR + "pieces.json"
	if FileAccess.file_exists(file):
		_pieces = JSON.parse_string(FileAccess.get_file_as_string(file))
	if _on_page:
		return
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = BUS
		add_child(player)
		_players.append(player)


func _exit_tree() -> void:
	if _on_page:
		_change(NOTHING, STOP)


# --- What goes on -------------------------------------------------------------------

func title() -> void:
	_in_match = false
	_part = TITLE


## Goes along with a match from now on. The one behind the title has the
## title's music.
func attach(scene: MatchScene) -> void:
	if scene.demo:
		return
	_scene = scene
	_mood = MusicMood.new()
	_in_match = true
	_part = NOTHING
	_leave()
	scene.sim_event.connect(func(e: Array) -> void: _mood.hear(e))
	scene.match_ended.connect(func(_winner: int, _reason: int) -> void:
		_in_match = false
		_part = NOTHING)


## The end of a match is on the screen: 1 won, -1 lost, 0 a draw, 2 watched.
## Its tune plays first, by itself.
func ending(result: int) -> void:
	_in_match = false
	_leave()
	_part = CALM if result < 0 else TITLE


func names() -> Array[StringName]:
	var out: Array[StringName] = []
	for piece: String in _pieces:
		out.append(StringName(piece))
	return out


## Plays a piece by itself, or stops it if it is the one that plays.
func audition(piece: StringName) -> void:
	_part = NOTHING if _part == piece else piece


# --- Playing ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _in_match and is_instance_valid(_scene) and not get_tree().paused:
		_mood.step(delta, MusicMood.is_tense(_scene.world))
		_part = WILD if _mood.wild else CALM
	var piece := only if only != NOTHING and _part != NOTHING else _part
	if not GameSettings.music_on or not _pieces.has(piece):
		piece = NOTHING
	if piece != _playing:
		if piece == NOTHING:
			_change(NOTHING, STOP if GameSettings.music_on else SWITCHED_OFF)
		elif _playing != NOTHING:
			_change(piece, TRAIL_OFF if _playing == WILD else CUT_IN)
		elif sound == null or sound.is_quiet():
			# Out of silence only when no tune is in the way.
			_change(piece, COME_UP if piece == TITLE else CUT_IN)
	_set_level(delta / maxf(Engine.time_scale, 0.01))


## Whatever plays ends here: what follows starts out of silence.
func _leave() -> void:
	if _playing != NOTHING:
		_change(NOTHING, STOP)


func _change(piece: StringName, how: Dictionary) -> void:
	_playing = piece
	var wish := {"name": String(piece)}
	wish.merge(how)
	if piece != NOTHING:
		var about: Dictionary = _pieces[piece]
		var entries: Array = about["entries"]
		var turn: int = _turns.get(piece, 0)
		_turns[piece] = turn + 1
		wish["at"] = float(entries[turn % entries.size()])
		wish["from"] = float(about["from"])
		wish["to"] = float(about["to"])
		wish["beat"] = float(about["beat"])
		wish["beside"] = [String(WILD if piece == CALM else CALM)] if _in_match else []
	if chatty:
		print("sound music %s%s" % [piece if piece != NOTHING else &"off", " at %.1f" % wish["at"] if wish.has("at") else ""])
	if _on_page:
		JavaScriptBridge.eval("window.scrapRiotMusic && window.scrapRiotMusic.play(%s)" % JSON.stringify(wish), true)
	else:
		_play_here(wish)


func _play_here(wish: Dictionary) -> void:
	var old := _players[_front]
	var leaves := old.playing
	if leaves:
		var out := _fade(_front)
		out.tween_property(old, "volume_linear", 0.0, wish["fall"])
		out.tween_callback(old.stop)
	elif _fades[_front] != null:
		# It was about to come in.
		_fades[_front].kill()
	if String(wish["name"]) == "":
		return
	_front = 1 - _front
	var player := _players[_front]
	player.stop()
	var stream: AudioStreamOggVorbis = load("%s%s.ogg" % [DIR, wish["name"]])
	stream.loop = true
	stream.loop_offset = wish["from"]
	player.stream = stream
	player.volume_linear = 0.0
	var enter := _fade(_front)
	if leaves:
		enter.tween_interval(maxf(wish["wait"], 0.001))
	enter.tween_callback(player.play.bind(float(wish["at"])))
	enter.tween_property(player, "volume_linear", 1.0, maxf(wish["rise"], 0.001))


func _fade(player: int) -> Tween:
	if _fades[player] != null:
		_fades[player].kill()
	_fades[player] = create_tween().set_ignore_time_scale()
	return _fades[player]


func _set_level(real: float) -> void:
	var db := GameSettings.music_db()
	if get_tree().paused:
		db -= PAUSE_DB
	elif coach != null and coach.is_speaking():
		db -= COACH_DB
	elif sound != null and sound.is_tune_up():
		db -= TUNE_DB
	# Out of the way at once, back at leisure.
	if _on_page:
		if not is_equal_approx(db, _db):
			JavaScriptBridge.eval("window.scrapRiotMusic && window.scrapRiotMusic.level(%.4f, %.2f)" % [db_to_linear(db), 0.12 if db < _db else 1.0], true)
	else:
		_db_now = move_toward(_db_now, db, real * (80.0 if db < _db_now else 10.0))
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), _db_now)
	_db = db
