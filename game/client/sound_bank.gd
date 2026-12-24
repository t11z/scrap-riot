class_name SoundBank
extends Node
## Everything the game lets you hear: what happens in the yard, the gibberish
## of the gangs, the short tunes of the display and the wind over the yard.
##
## Every sound has a name. Its recordings are the files NAME_1.ogg,
## NAME_2.ogg ... in res://assets/audio (cut by tools/audio/build_audio.py),
## and one line in SOUNDS says in which mix it plays, how loud it is, how much
## its pitch varies and how often it may start. What happens in the yard is
## heard from its place on the screen: left or right, softer towards the
## edges and beyond them, louder when zoomed in.
##
## The voices are there once for every animal: NAME_1.ogg is a raccoon,
## NAME_crow_1.ogg a crow (see spoken). So the ear tells the gangs apart as
## the eye does.
##
## In the browser the engine plays recordings as samples: no effects on the
## mixes, so everything here works with levels alone.
##
## The music is not made here (see Music).

const DIR := "res://assets/audio/"

## Sounds in the yard lean left or right with their place on the screen.
## Switched off, they all come from the middle.
const PANNING := true
## How far a sound at the edge of the screen leans to its side (0 to 3).
const PAN_STRENGTH := 2.0
## A placed sound in the middle reaches each speaker at half strength; this
## makes up for it.
const PAN_MAKEUP_DB := 6.0
## A placed sound starts this far into its recording. Anything above zero
## makes the player work out its panning before the first sample is heard.
const PLACED_START := 0.0002
const PLACED_VOICES := 28
const PLAIN_VOICES := 12

## What one step of the rules sets off is spread over this many seconds, so
## that ten shots do not sound like a single loud one.
const SPREAD := 0.085
## A sound in the yard that would be softer than this is not started.
const SILENT_DB := -26.0
## Softer by this much at the edge of the screen ...
const EDGE_DB := -2.5
## ... and by this much more for every half screen beyond it.
const BEYOND_DB := -16.0
const ZOOM_NEAR_DB := 2.5
const ZOOM_FAR_DB := -5.0
## The match behind the title is only a murmur.
const DEMO_DB := -9.0
## The opponents speak like their gangs, only that the small one speaks high
## and the king deep (in the order of AiLevels).
const OPPONENT_PITCH: Array[float] = [1.16, 0.96, 0.74]
## What the stickers of EmoteArt sound like: a voice and its pitch.
const EMOTE_VOICES: Array[Array] = [
	[&"vo_snicker", 1.0], [&"vo_cheer", 1.0], [&"vo_charge", 0.86], [&"vo_wail", 1.12],
	[&"vo_snicker", 1.28], [&"vo_ouch", 1.0], [&"vo_select", 1.1], [&"vo_cheer", 1.14],
]
## A tune that waited this long behind another one is dropped.
const TUNE_PATIENCE := 1.6
## When more sounds of the yard play at once than add up to this (each
## counted with its own level, 1.0 being full level), the yard as a whole
## steps back, so that a big brawl does not overload the output.
const CROWD := 4.5
## The yard and its air step back by so much while the coach speaks, the
## clicks and tunes of the display by less: they answer what somebody does.
const COACH_DUCK_DB := 10.0
const COACH_DISPLAY_DB := 5.0

const WORLD := &"World"
const VOICES := &"Voices"
const UI := &"Ui"
const TUNES := &"Tunes"
const AIR := &"Air"
## The mixes and their levels in dB.
const BUSES := {WORLD: -4.0, VOICES: -5.0, UI: -7.0, TUNES: -5.0, AIR: -8.0}

## name: [mix, level in dB, pitch variation, starts per second, starts at once]
const SOUNDS := {
	&"shot_sling": [WORLD, -5.0, 0.07, 7.0, 2],
	&"throw_can": [WORLD, -5.0, 0.07, 5.0, 2],
	&"ram_cart": [WORLD, -4.0, 0.06, 4.0, 2],
	&"hit_thud": [WORLD, -5.0, 0.09, 7.0, 2],
	&"hit_tin": [WORLD, -6.0, 0.07, 4.0, 2],
	&"hit_can": [WORLD, -3.0, 0.07, 5.0, 2],
	&"glance": [WORLD, -5.0, 0.08, 6.0, 2],
	&"charge": [WORLD, -5.0, 0.06, 2.5, 2],
	&"fly_away": [WORLD, -2.0, 0.06, 3.0, 2],
	&"fly_twinkle": [WORLD, -7.0, 0.10, 3.0, 2],
	&"cart_break": [WORLD, -2.0, 0.05, 2.0, 1],
	&"spawn_pop": [WORLD, -5.0, 0.10, 5.0, 3],
	&"flag_start": [WORLD, -3.0, 0.03, 0.7, 1],
	&"flag_flap": [WORLD, -1.0, 0.05, 2.0, 1],
	&"press_stamp": [WORLD, -8.0, 0.05, 1.2, 1],
	&"build_done": [WORLD, -1.0, 0.02, 0.8, 1],
	&"rally_set": [WORLD, -2.0, 0.04, 3.0, 1],

	&"shot_nuts": [WORLD, -6.0, 0.08, 6.0, 2],
	&"shot_toast": [WORLD, -4.0, 0.06, 4.0, 2],
	&"shot_catapult": [WORLD, -3.0, 0.05, 3.0, 2],
	&"impact_washer": [WORLD, -3.0, 0.06, 3.0, 2],
	&"magnet_slam": [WORLD, -2.0, 0.05, 2.5, 2],
	&"hit_toast": [WORLD, -5.0, 0.08, 4.0, 2],
	&"hit_tyre": [WORLD, -4.0, 0.08, 5.0, 2],
	&"car_break": [WORLD, -1.0, 0.05, 2.0, 1],
	&"tyre_tumble": [WORLD, -2.0, 0.06, 2.0, 1],
	&"drone_fall": [WORLD, -3.0, 0.04, 1.5, 1],
	&"drone_plonk": [WORLD, -4.0, 0.06, 1.5, 1],
	&"rev_buggy": [WORLD, -4.0, 0.08, 1.4, 1],
	&"rev_heavy": [WORLD, -4.0, 0.06, 1.2, 1],
	&"roll_board": [WORLD, -7.0, 0.07, 1.4, 1],
	&"buzz_drone": [WORLD, -4.0, 0.06, 0.8, 1],
	&"jam_noise": [WORLD, -3.0, 0.06, 1.2, 1],
	&"mend": [WORLD, -3.0, 0.07, 1.0, 1],
	&"site_plan": [WORLD, -1.0, 0.05, 3.0, 1],
	&"site_built": [WORLD, -1.0, 0.03, 1.5, 1],
	&"throw_out": [WORLD, 1.0, 0.02, 0.5, 1],
	&"ability_mark": [WORLD, 0.0, 0.0, 1.0, 1],
	&"ability_turbo": [WORLD, 0.0, 0.03, 1.0, 1],
	&"ability_short": [WORLD, 1.0, 0.0, 1.0, 1],
	&"work_garage": [WORLD, -9.0, 0.05, 0.4, 1],
	&"work_shed": [WORLD, -6.0, 0.05, 0.4, 1],
	&"work_dish": [WORLD, -6.0, 0.04, 0.4, 1],
	&"work_fort": [WORLD, -8.0, 0.06, 0.4, 1],
	&"work_market": [WORLD, -9.0, 0.04, 0.4, 1],

	&"vo_ack": [VOICES, -4.0, 0.05, 0.6, 1],
	&"vo_charge": [VOICES, -3.0, 0.05, 0.6, 1],
	&"vo_select": [VOICES, -6.0, 0.05, 0.4, 1],
	&"vo_ready": [VOICES, -5.0, 0.05, 0.35, 1],
	&"vo_ouch": [VOICES, -6.0, 0.07, 2.5, 2],
	&"vo_wail": [VOICES, -3.0, 0.06, 1.6, 2],
	&"vo_cheer": [VOICES, -2.0, 0.05, 2.0, 3],
	&"vo_snicker": [VOICES, -3.0, 0.05, 1.5, 2],

	&"ui_click": [UI, 0.0, 0.03, 14.0, 3],
	&"ui_deny": [UI, 0.0, 0.03, 6.0, 2],
	&"ui_open": [UI, -2.0, 0.03, 4.0, 1],
	&"select": [UI, -3.0, 0.05, 8.0, 2],
	&"order_move": [UI, -2.0, 0.05, 8.0, 2],
	&"order_attack": [UI, -3.0, 0.04, 8.0, 2],
	&"build_pick": [UI, 0.0, 0.03, 6.0, 2],
	&"ping": [UI, 0.0, 0.02, 4.0, 3],
	&"ability_ready": [UI, 1.0, 0.0, 2.0, 1],

	&"flag_won": [TUNES, 0.0, 0.0, 20.0, 4],
	&"flag_lost": [TUNES, 0.0, 0.0, 20.0, 4],
	&"supply_cut": [TUNES, -2.0, 0.0, 20.0, 4],
	&"supply_back": [TUNES, -3.0, 0.0, 20.0, 4],
	&"level_up": [TUNES, 0.0, 0.0, 20.0, 4],
	&"slot_take": [TUNES, 0.0, 0.0, 20.0, 4],
	&"slot_rival": [TUNES, -3.0, 0.0, 20.0, 4],
	&"hq_alarm": [TUNES, -2.0, 0.0, 20.0, 4],
	&"alert_horn": [TUNES, -2.0, 0.0, 20.0, 4],
	&"match_start": [TUNES, -2.0, 0.0, 20.0, 4],
	&"last_minute": [TUNES, -2.0, 0.0, 20.0, 4],
	&"overtime": [TUNES, 0.0, 0.0, 20.0, 4],
	&"win": [TUNES, 0.0, 0.0, 20.0, 4],
	&"lose": [TUNES, 0.0, 0.0, 20.0, 4],
	&"draw": [TUNES, 0.0, 0.0, 20.0, 4],
}

## The short tunes of the display. Only one plays at a time, and of two that
## tell about the same thing the more important one is kept.
## name: [rank, what it is about, seconds before it may play again,
##        dB the yard steps back while it plays]
const TUNE_RULES := {
	&"win": [100, &"end", 0.0, 9.0],
	&"lose": [100, &"end", 0.0, 9.0],
	&"draw": [100, &"end", 0.0, 9.0],
	&"overtime": [90, &"clock", 0.0, 6.0],
	&"hq_alarm": [85, &"alarm", 6.0, 5.0],
	&"last_minute": [80, &"clock", 0.0, 4.0],
	&"match_start": [75, &"clock", 0.0, 3.0],
	# Taking a doctrine also brings its first level: one tune for both.
	&"slot_take": [64, &"land", 0.0, 4.0],
	&"level_up": [62, &"land", 0.0, 4.0],
	&"flag_lost": [60, &"land", 0.0, 4.0],
	&"flag_won": [55, &"land", 0.0, 4.0],
	&"supply_cut": [50, &"land", 2.0, 3.0],
	&"slot_rival": [48, &"rival", 3.0, 3.0],
	&"alert_horn": [45, &"alarm", 5.0, 3.0],
	&"supply_back": [40, &"land", 2.0, 2.0],
}

## What a troop sounds like when it shoots. Everybody else has a sling.
const SHOTS := {
	SimDefs.UNIT_DOSENWERFER: &"throw_can",
	SimDefs.UNIT_BUGGY: &"shot_nuts",
	SimDefs.UNIT_STOERSENDER: &"jam_noise",
	SimDefs.UNIT_TOASTERTURM: &"shot_toast",
}
## What carts, machines and buildings are made of, for the ear: [the engine,
## a small thing that hits them, their end, the pitch of all three].
const MAKES := {
	SimDefs.UNIT_BLECHKARREN: [&"", &"hit_tin", &"cart_break", 1.0],
	SimDefs.UNIT_BUGGY: [&"rev_buggy", &"hit_tin", &"car_break", 1.08],
	SimDefs.UNIT_ROLLBRETT: [&"roll_board", &"hit_thud", &"roll_board", 1.0],
	SimDefs.UNIT_STOERSENDER: [&"rev_heavy", &"hit_tin", &"car_break", 1.12],
	SimDefs.UNIT_MAGNETKRAN: [&"rev_heavy", &"hit_tin", &"car_break", 0.82],
	SimDefs.UNIT_DROHNE: [&"buzz_drone", &"hit_tin", &"drone_fall", 1.0],
	SimDefs.UNIT_KATAPULT: [&"rev_heavy", &"hit_tin", &"car_break", 0.95],
	SimDefs.UNIT_REIFENWALL: [&"", &"hit_tyre", &"tyre_tumble", 0.9],
	SimDefs.UNIT_TOASTERTURM: [&"", &"hit_tyre", &"tyre_tumble", 1.05],
}
## Those on foot. Theirs is all shouting.
const ON_FOOT := [&"", &"hit_thud", &"", 1.0]
## Who is heard while it is about: [sound, seconds from one to the next, dB,
## how high it is, only on the move].
const HUMS := {
	SimDefs.UNIT_DROHNE: [&"buzz_drone", 2.4, 0.0, 4.0, false],
	SimDefs.UNIT_STOERSENDER: [&"jam_noise", 5.0, -5.0, 2.5, false],
	SimDefs.UNIT_BUGGY: [&"rev_buggy", 3.1, -6.0, 0.8, true],
	SimDefs.UNIT_ROLLBRETT: [&"roll_board", 2.7, -2.0, 0.4, true],
	SimDefs.UNIT_MAGNETKRAN: [&"rev_heavy", 3.7, -5.0, 1.5, true],
	SimDefs.UNIT_KATAPULT: [&"rev_heavy", 4.3, -7.0, 1.0, true],
}
## What the buildings of the yard do all day. The press is heard whenever it
## comes down.
const WORK := {
	SimDefs.DOCTRINE_MOBIL: &"work_garage",
	SimDefs.DOCTRINE_TECHNIK: &"work_shed",
	SimDefs.DOCTRINE_SICHT: &"work_dish",
	SimDefs.DOCTRINE_FESTUNG: &"work_fort",
	SimDefs.SECTOR_MARKET: &"work_market",
}


class Want:
	var sound: StringName = &""
	var db: float = 0.0
	var pan: float = 0.0
	var pitch: float = 1.0
	## Seconds to wait at first, then the moment to start.
	var due: float = 0.0
	var placed: bool = false
	## A fixed recording and no variation, for check runs.
	var variant: int = -1
	## Who says it, for the voices.
	var animal: int = Animals.RACCOON


## Sounds without a recording, for the build report.
var missing: Array[String] = []
## Print every sound that starts.
var chatty := false

var _scene: MatchScene = null
## Seconds this node has run, however fast the match clock ticks.
var _t := 0.0
## False in the browser until the page may play sound: only after the
## first click or key.
var _live := false
var _first_input := -1.0
var _streams: Dictionary = {}
var _last_pick: Dictionary = {}
var _tokens: Dictionary = {}
var _token_at: Dictionary = {}
var _wants: Array[Want] = []
var _waiting: Array[Want] = []
var _placed: Array[AudioStreamPlayer2D] = []
var _placed_busy := PackedFloat32Array()
var _placed_level := PackedFloat32Array()
var _plain: Array[AudioStreamPlayer] = []
var _plain_busy := PackedFloat32Array()
var _air: AudioStreamPlayer = null
var _air_stream: AudioStream = null
## The wind over the yard blows. Off for check runs that measure sounds.
var _air_wanted := true
## Tunes that wait their turn: [name, rank, not before, asked at].
var _tunes: Array = []
var _tune_free := 0.0
## The present tune is over at this time.
var _tune_until := 0.0
var _tune_last: Dictionary = {}
var _family_last: Dictionary = {}
var _duck_goal := 0.0
var _duck_until := 0.0
var _duck_now := 0.0
## How far the display has made room for the coach, 0 to 1.
var _coach_now := 0.0
## The levels the mixes were last given: the volume and the step back.
var _levels := Vector3(-1000.0, 0.0, 0.0)
var _minute_said := false
## When the machines of each kind are heard again.
var _hum_at: Dictionary[int, float] = {}
## The abilities of our gang that still have to recover.
var _recovering: Dictionary[int, bool] = {}
var _to_register: Array[AudioStream] = []
## The one everybody listens to in the lesson.
var coach: CoachVoice = null
## The animals whose voices are unpacked, or about to be.
var _speaks: Dictionary[int, bool] = {}


func _ready() -> void:
	# The display clicks and the wind blows while a match stands still.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_live = not OS.has_feature("web")
	var wanted: Array[StringName] = []
	for bus: StringName in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			wanted.append(bus)
	if not wanted.is_empty():
		# All of them in one go. Added one by one with add_bus(), the mixes
		# end up in the wrong order in the browser's copy of the mixer
		# (engine 4.7.2) and nothing is heard at all.
		var first := AudioServer.bus_count
		AudioServer.set_bus_count(first + wanted.size())
		for i in wanted.size():
			AudioServer.set_bus_name(first + i, wanted[i])
	_set_levels()

	for sound: StringName in SOUNDS:
		if SOUNDS[sound][0] == VOICES:
			for animal in Animals.COUNT:
				_load(spoken(sound, animal))
		else:
			_load(sound)
			_to_register.append_array(_streams[sound])
	if ResourceLoader.exists(DIR + "amb_yard.ogg"):
		var air: AudioStreamOggVorbis = load(DIR + "amb_yard.ogg")
		air.loop = true
		_air_stream = air
		_to_register.push_front(air)
	else:
		missing.append("amb_yard")
	if not OS.has_feature("web"):
		_to_register.clear()

	for i in PLACED_VOICES:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1.0e7
		p.attenuation = 1.0
		p.panning_strength = PAN_STRENGTH
		p.max_polyphony = 2
		add_child(p)
		_placed.append(p)
		_placed_busy.append(0.0)
		_placed_level.append(0.0)
	for i in PLAIN_VOICES:
		var p := AudioStreamPlayer.new()
		p.max_polyphony = 2
		add_child(p)
		_plain.append(p)
		_plain_busy.append(0.0)
	_air = AudioStreamPlayer.new()
	_air.bus = AIR
	_air.stream = _air_stream
	add_child(_air)


func _load(sound: StringName) -> void:
	var list: Array[AudioStream] = []
	for n in range(1, 17):
		var path := "%s%s_%d.ogg" % [DIR, sound, n]
		if not ResourceLoader.exists(path):
			break
		var stream: AudioStream = load(path)
		list.append(stream)
	if list.is_empty():
		missing.append(String(sound))
	_streams[sound] = list


## The name of the recordings of a voice when this animal speaks.
static func spoken(sound: StringName, animal: int) -> StringName:
	return sound if animal == Animals.RACCOON else StringName("%s_%s" % [sound, Animals.NAMES[animal]])


func _exit_tree() -> void:
	for p in _placed:
		p.stop()
	for p in _plain:
		p.stop()
	_air.stop()


func _input(event: InputEvent) -> void:
	if _first_input >= 0.0:
		return
	var pressed := false
	if event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventKey:
		pressed = (event as InputEventKey).pressed
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	if pressed:
		_first_input = _t


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t += real
	_register_some()
	if not _live:
		_wants.clear()
		# The page's sound runs once the mixer is being asked for more; a
		# second after the first click it surely does.
		if (_t > 0.3 and AudioServer.get_time_since_last_mix() < 0.2) or (_first_input >= 0.0 and _t - _first_input > 1.0):
			_go_live()
		return
	if _air_wanted and not _air.playing:
		_start_air()
	_watch_clock()
	_watch_abilities()
	_hum()
	_flush()
	_run_waiting()
	_run_tunes()
	_run_duck(real)
	_set_levels()


## In the browser a recording is unpacked when it first plays. Doing that
## for a few of them per frame while the title shows keeps a first battle
## free of hitches. The voices follow when it is clear who plays (see attach):
## unpacked they are large, and nobody needs all four gangs in a duel.
func _register_some() -> void:
	var n := 0
	while not _to_register.is_empty() and n < 3:
		var stream: AudioStream = _to_register.pop_front()
		if not AudioServer.is_stream_registered_as_sample(stream):
			AudioServer.register_stream_as_sample(stream)
		n += 1


func _go_live() -> void:
	_live = true


func _start_air() -> void:
	if _air_stream == null:
		return
	_air.volume_db = -40.0
	_air.play()
	var t := create_tween()
	t.tween_property(_air, "volume_db", 0.0, 2.5)


# --- Who is heard --------------------------------------------------------------------

## The title is up. It has its music and nothing that blares ahead of it, and
## the match behind it is only a murmur.
func title() -> void:
	_tunes.clear()


## Listens to a match from now on.
func attach(scene: MatchScene) -> void:
	_scene = scene
	for g in scene.world.gangs:
		var animal := Animals.of(g.id)
		if OS.has_feature("web") and not _speaks.has(animal):
			_speaks[animal] = true
			for sound: StringName in SOUNDS:
				if SOUNDS[sound][0] == VOICES:
					_to_register.append_array(_streams[spoken(sound, animal)])
	_minute_said = false
	_recovering.clear()
	_tunes.clear()
	_family_last.clear()
	scene.sim_event.connect(_on_event)
	scene.match_ended.connect(_on_match_ended)
	scene.thrown_along.connect(_on_thrown_along)
	scene.siege_counts.connect(_on_siege_counts)
	scene.fx.landed.connect(_on_landed)
	scene.units.flights.lost.connect(_on_figure_lost)
	scene.units.flights.gone.connect(_on_flyer_gone)
	scene.buildings.stamped.connect(_on_stamped)
	scene.buildings.worked.connect(_on_worked)
	scene.input.order_given.connect(_on_order)
	scene.input.selection_changed.connect(_on_selection)
	if not scene.demo:
		# A match with others starts when all of them are there (see Together).
		if scene.session == null:
			tune(&"match_start", 0.5)


## The end of a match is on the screen: 1 won, -1 lost, 0 a draw, 2 watched.
func ending(result: int) -> void:
	var gang := _ear_gang()
	match result:
		1, 2:
			tune(&"win")
			for i in 3:
				plain(&"vo_cheer", -2.0, 1.0, 0.5 + 0.45 * float(i), Animals.of(gang))
		-1:
			tune(&"lose")
			for i in 2:
				_opponent_snickers(-3.0, 1.6 + 0.6 * float(i))
		_:
			tune(&"draw")


## What the controls of the display ask for (see UiKit.sound).
func ui(kind: StringName) -> void:
	match kind:
		&"click":
			plain(&"ui_click")
		&"hover":
			plain(&"ui_click", -10.0, 1.45)
		&"deny":
			plain(&"ui_deny")
		&"open":
			plain(&"ui_open")
		&"greeting":
			# He snickers when the lid has rung out.
			plain(&"ui_open")
			_opponent_snickers(-2.0, 2.0)
		&"pick":
			plain(&"build_pick")
		&"coach_speaks":
			plain(&"ui_open", -6.0)
		&"coach":
			plain(&"ui_open", -3.0)
			plain(&"vo_ready", 0.0, 0.78, 0.14)
		&"nut":
			# Together with a tune it is the tune's last note, a C over its chord.
			if is_tune_up() or not _tunes.is_empty():
				plain(&"ability_ready", -4.0, 0.667, 0.42)
			else:
				plain(&"ability_ready", -4.0, 1.15)


## A sticker from somebody who plays this gang, one of Animals (see EmoteArt).
func emote(id: int, animal: int) -> void:
	var voice: Array = EMOTE_VOICES[id]
	plain(&"build_pick", -4.0, 1.2)
	plain(voice[0], 0.0, float(voice[1]), 0.06, animal)


# --- Asking for a sound ---------------------------------------------------------------

## Something in the yard, heard from where it shows on the screen. With a
## `floor_db` it is never softer than that, wherever the view is.
func in_yard(sound: StringName, where: Vector3, db: float = 0.0, pitch: float = 1.0, delay: float = 0.0, floor_db: float = -100.0, animal: int = Animals.RACCOON) -> void:
	if not _live or _scene == null or not is_instance_valid(_scene):
		return
	var heard := _hear(where)
	var level := maxf(heard.x, floor_db) + db
	if _scene.demo:
		level += DEMO_DB
	if level < SILENT_DB:
		return
	var w := Want.new()
	w.sound = sound
	w.db = level
	w.pan = heard.y
	w.pitch = pitch
	w.due = delay
	w.placed = true
	w.animal = animal
	_wants.append(w)


## A sound that is the same wherever the view is.
func plain(sound: StringName, db: float = 0.0, pitch: float = 1.0, delay: float = 0.0, animal: int = Animals.RACCOON) -> void:
	if not _live or not _take(sound):
		return
	var w := Want.new()
	w.sound = sound
	w.db = db
	w.pitch = pitch
	w.animal = animal
	if delay <= 0.0:
		_start(w)
	else:
		w.due = _t + delay
		_waiting.append(w)


## One of the short tunes of the display.
func tune(sound: StringName, delay: float = 0.0) -> void:
	if not _live:
		return
	var rule: Array = TUNE_RULES[sound]
	var rank := int(rule[0])
	var family: StringName = rule[1]
	var gap := float(rule[2])
	if gap > 0.0 and _t - float(_tune_last.get(sound, -100.0)) < gap:
		return
	for i in range(_tunes.size() - 1, -1, -1):
		var other: Array = _tunes[i]
		var other_rule: Array = TUNE_RULES[other[0]]
		if other_rule[1] == family:
			if int(other[1]) >= rank:
				return
			_tunes.remove_at(i)
	var before: Array = _family_last.get(family, [0, -100.0])
	if _t - float(before[1]) < 0.5 and int(before[0]) >= rank:
		return
	_tunes.append([sound, rank, _t + delay, _t])


## Plays the next recording of a sound as it is, for listening through them.
func audition(sound: StringName, animal: int = Animals.RACCOON) -> int:
	var many := variants(sound, animal)
	if many == 0:
		return -1
	var w := Want.new()
	w.sound = sound
	w.animal = animal
	w.variant = (int(_last_pick.get(spoken(sound, animal), -1)) + 1) % many
	_start(w)
	return w.variant


func names() -> Array[StringName]:
	var out: Array[StringName] = []
	for sound: StringName in SOUNDS:
		out.append(sound)
	return out


static func is_voice(sound: StringName) -> bool:
	return SOUNDS[sound][0] == VOICES


## Whether there are no recordings at all, as in a copy of the public repository.
func is_silent() -> bool:
	return _air_stream == null and _streams.values().all(func(list: Array) -> bool: return list.is_empty())


func variants(sound: StringName, animal: int = Animals.RACCOON) -> int:
	var list: Array = _streams.get(spoken(sound, animal), [])
	return list.size()


# --- The yard as the screen shows it ---------------------------------------------------

## How loud (x, in dB) and how far to one side (y, -1 to 1) a place in the
## yard is heard.
func _hear(where: Vector3) -> Vector2:
	var rig := _scene.cam
	var size := get_viewport().get_visible_rect().size
	var p := rig.camera.unproject_position(where)
	var nx := (p.x / size.x - 0.5) * 2.0
	var ny := (p.y / size.y - 0.5) * 2.0
	var d := maxf(absf(nx), absf(ny))
	var db := EDGE_DB * minf(d, 1.0) + BEYOND_DB * maxf(d - 1.0, 0.0)
	var zoomed := clampf(inverse_lerp(CameraRig.ZOOM_MIN, CameraRig.ZOOM_MAX, rig.zoom), 0.0, 1.0)
	db += lerpf(ZOOM_NEAR_DB, ZOOM_FAR_DB, zoomed)
	return Vector2(db, clampf(nx, -1.0, 1.0))


func _ground(p: Vector2, up: float = 1.0) -> Vector3:
	return Vector3(p.x, _scene.map.height_at(p.x, p.y) + up, p.y)


## The gang whose voices sound like "ours".
func _ear_gang() -> int:
	if _scene == null or not is_instance_valid(_scene):
		return 0
	return maxi(_scene.local_gang, 0)


func _opponent_snickers(db: float, delay: float) -> void:
	if _scene != null and is_instance_valid(_scene):
		plain(&"vo_snicker", db, OPPONENT_PITCH[clampi(_scene.level, 0, OPPONENT_PITCH.size() - 1)], delay, Animals.of(_scene.rival()))


## Somebody of a gang may say something.
func _voice(sound: StringName, where: Vector3, gang: int, chance: float, delay: float = 0.0, floor_db: float = -100.0) -> void:
	if randf() <= chance:
		in_yard(sound, where, 0.0, 1.0, delay, floor_db, Animals.of(gang))


# --- What the match reports -------------------------------------------------------------

func _on_event(e: Array) -> void:
	var w := _scene.world
	var units := _scene.units
	var me := _scene.local_gang
	var playing := me >= 0 and not _scene.demo
	match int(e[0]):
		SimWorld.EV_SPAWN:
			var b := w.body(int(e[1]))
			if b != null:
				var at := _ground(b.pos)
				var ours := playing and b.gang == me and w.time > 1.0
				var make := _make(b.kind)
				if b.def.structure:
					in_yard(&"site_built", at, 0.0, float(make[3]), 0.0, -9.0 if ours else -100.0)
					return
				in_yard(&"spawn_pop", at)
				if make[0] != &"":
					in_yard(make[0], at, -2.0, float(make[3]), 0.15)
				if ours:
					_voice(&"vo_ready", at, b.gang, 0.6, 0.12, -12.0)
		SimWorld.EV_FIRE:
			var a := units.view(int(e[1]))
			if a == null:
				return
			if float(e[3]) > 0.0:
				in_yard(SHOTS.get(a.kind, &"shot_sling"), units.view_position(a.id) + Vector3(0, 1.2, 0))
			elif a.kind == SimDefs.UNIT_MAGNETKRAN and units.view(int(e[2])) != null:
				# The magnet needs a moment to come down.
				in_yard(&"magnet_slam", units.view_position(int(e[2])) + Vector3(0, 1.0, 0), 0.0, 1.0, 0.06)
		SimWorld.EV_LOB:
			in_yard(&"shot_catapult", _ground(e[2], 2.0))
		SimWorld.EV_IMPACT:
			in_yard(&"impact_washer", _ground(e[1]))
		SimWorld.EV_HIT:
			var target := units.view(int(e[1]))
			if target != null:
				_hit(target, units.view(int(e[3])), int(e[4]))
		SimWorld.EV_CHARGE:
			var cart := units.view(int(e[1]))
			if cart != null:
				var at := units.view_position(cart.id) + Vector3(0, 0.8, 0)
				in_yard(&"charge", at)
				_voice(&"vo_charge", at, cart.gang, 0.35, 0.05)
		SimWorld.EV_DEFEATED:
			var v := units.view(int(e[1]))
			if v == null:
				return
			var at := units.view_position(v.id) + Vector3(0, 1.0, 0)
			var make := _make(v.kind)
			if make[2] != &"":
				in_yard(make[2], at, 0.0, float(make[3]))
			if v.kind == SimDefs.UNIT_DROHNE:
				# It whirls down and bounces.
				in_yard(&"drone_plonk", at, 0.0, 1.0, 0.75)
		SimWorld.EV_CAPTURE_STARTED:
			var sector := int(e[1])
			var s := w.sectors[sector]
			in_yard(&"flag_start", _scene.buildings.flag_top(sector) - Vector3(0, 3.0, 0))
			if playing and s.owner == me and int(e[2]) != me and s.home_of != me:
				tune(&"alert_horn")
		SimWorld.EV_CAPTURED:
			var sector := int(e[1])
			var now_owner := int(e[2])
			var before := int(e[3])
			var at := _scene.buildings.flag_top(sector) - Vector3(0, 2.0, 0)
			in_yard(&"flag_flap", at, 0.0, 1.0, 0.25)
			if now_owner >= 0:
				var ours := now_owner == _ear_gang()
				for i in 2:
					in_yard(&"vo_cheer" if ours else &"vo_snicker", at, 0.0, 1.0, 0.2 + 0.4 * float(i), -13.0, Animals.of(now_owner))
			if not playing:
				return
			if now_owner == me:
				tune(&"flag_won")
			elif before == me and w.gangs[me].alive:
				tune(&"flag_lost")
		SimWorld.EV_SUPPLY:
			# The first step of a match reports every sector once.
			if playing and w.time > 1.0 and w.sectors[int(e[1])].owner == me:
				tune(&"supply_back" if bool(e[2]) else &"supply_cut")
		SimWorld.EV_LEVEL:
			if playing and int(e[1]) == me and int(e[3]) > int(e[4]) and int(e[3]) >= 1 and w.time > 1.0:
				tune(&"level_up")
		SimWorld.EV_BUILT:
			# A tower or a wall has its own (see EV_SPAWN).
			if playing and int(e[1]) == me and not SimDefs.unit(int(e[2])).structure:
				in_yard(&"build_done", _scene.buildings.building_position(int(e[4])) + Vector3(0, 3.0, 0), 0.0, 1.0, 0.0, -11.0)
		SimWorld.EV_SITE:
			if int(e[4]) == SimWorld.SITE_PLANNED:
				in_yard(&"site_plan", _ground(e[3]), 0.0, 1.0, 0.0, -9.0 if playing else -100.0)
			else:
				in_yard(&"tyre_tumble", _ground(e[3]), -8.0, 1.3)
		SimWorld.EV_SCRAPPED:
			var v := units.view(int(e[1]))
			if v != null:
				in_yard(&"tyre_tumble", units.view_position(v.id), -1.0, float(_make(v.kind)[3]))
		SimWorld.EV_MENDED:
			if units.view(int(e[1])) != null:
				in_yard(&"mend", units.view_position(int(e[1])) + Vector3(0, 1.0, 0))
		SimWorld.EV_ABILITY:
			_ability(int(e[1]), int(e[2]), e[3], playing and int(e[1]) == me)
		SimWorld.EV_SLOT:
			if playing and int(e[1]) == me:
				tune(&"slot_take")
			elif playing and not w.friends(me, int(e[1])):
				tune(&"slot_rival")
		SimWorld.EV_HQ_ALARM:
			if playing and int(e[1]) == me:
				tune(&"hq_alarm")
		SimWorld.EV_THROWN_OUT:
			var gang := int(e[1])
			var home := w.sectors[w.gangs[gang].home_sector]
			var at := _ground(home.flag) + Vector3(0, 1.5, 0)
			in_yard(&"throw_out", at, 0.0, 1.0, 0.0, -7.0)
			for i in 3:
				in_yard(&"vo_cheer" if gang == _ear_gang() else &"vo_snicker", at, 1.0, 1.0, 0.45 + 0.35 * float(i), -12.0, Animals.of(gang))
			if playing:
				tune(&"flag_lost" if gang == me else &"flag_won")
		SimWorld.EV_ELIMINATED:
			var ruin := w.sectors[w.gangs[int(e[1])].home_sector]
			in_yard(&"throw_out", _ground(ruin.flag) + Vector3(0, 1.5, 0), 0.0, 0.8, 0.0, -7.0)
			# At the end of the match the music has its say.
			if playing and w.phase != SimWorld.PHASE_ENDED:
				tune(&"flag_lost" if w.friends(int(e[1]), me) else &"flag_won")
		SimWorld.EV_SIEGE:
			if playing:
				if bool(e[2]):
					tune(&"hq_alarm" if int(e[1]) == me else &"alert_horn")
				else:
					tune(&"supply_back" if int(e[1]) == me else &"supply_cut")
		SimWorld.EV_OVERTIME:
			if not _scene.demo:
				tune(&"overtime")
		SimWorld.EV_PING:
			# From wherever it is: it must not be missed.
			if not _scene.demo:
				# The bell of somebody else is a little larger.
				plain(&"ping", 0.0, 1.0 if int(e[1]) == _ear_gang() else 0.88)


func _make(kind: int) -> Array:
	return MAKES.get(kind, ON_FOOT)


## A shot or a blow has arrived.
func _hit(target: UnitLayer.BodyView, by: UnitLayer.BodyView, how: int) -> void:
	var at := _scene.units.view_position(target.id) + Vector3(0, 1.0, 0)
	var make := _make(target.kind)
	match by.kind if by != null else -1:
		SimDefs.UNIT_BLECHKARREN:
			in_yard(&"ram_cart", at)
		SimDefs.UNIT_DOSENWERFER:
			in_yard(&"hit_can", at)
		SimDefs.UNIT_TOASTERTURM:
			in_yard(&"hit_toast", at)
		SimDefs.UNIT_MAGNETKRAN, SimDefs.UNIT_KATAPULT, SimDefs.UNIT_STOERSENDER:
			# The magnet, the washing machine and the noise have been heard.
			pass
		_:
			# Nuts are small and hard.
			var nuts := by != null and by.kind == SimDefs.UNIT_BUGGY
			if how == SimWorld.HIT_GLANCED:
				# That did not hurt.
				in_yard(&"glance", at, -3.0 if nuts else 0.0, 1.2 if nuts else 1.0)
				return
			in_yard(make[1], at, -3.0 if nuts else 0.0, float(make[3]) * (1.3 if nuts else 1.0))
	if not target.body.def.structure and target.kind != SimDefs.UNIT_DROHNE:
		_voice(&"vo_ouch", at, target.gang, 0.3, 0.04)


## A gang uses what the third level of a doctrine has given it.
func _ability(gang: int, doctrine: int, at: Vector2, ours: bool) -> void:
	var floor_db := -7.0 if ours else -100.0
	match doctrine:
		SimDefs.DOCTRINE_SICHT:
			in_yard(&"ability_mark", _ground(at, 3.0), 0.0, 1.0, 0.0, floor_db)
		SimDefs.DOCTRINE_TECHNIK:
			in_yard(&"ability_short", _ground(at), 0.0, 1.0, 0.0, floor_db)
		SimDefs.DOCTRINE_MOBIL:
			# From the one of its vehicles that is heard best.
			var drives := false
			for b in _scene.world.bodies:
				if b.gang == gang and b.def.vehicle and _scene.units.view(b.id) != null:
					drives = true
					in_yard(&"ability_turbo", _scene.units.view_position(b.id), 0.0, 1.0, 0.0, floor_db)
					_voice(&"vo_charge", _scene.units.view_position(b.id), gang, 0.5, 0.2)
			if ours and not drives:
				plain(&"ability_turbo", -4.0)


## Engines, propellers and horns of the machines that are about: of each kind
## the one that is heard best.
func _hum() -> void:
	if _scene == null or not is_instance_valid(_scene) or get_tree().paused:
		return
	if _scene.world.phase != SimWorld.PHASE_RUNNING:
		return
	var due: Array[int] = []
	for kind: int in HUMS:
		if _t >= _hum_at.get(kind, 0.0):
			due.append(kind)
	if due.is_empty():
		return
	for b in _scene.world.bodies:
		if not due.has(b.kind) or _scene.world.tick < b.stunned_until or _scene.units.view(b.id) == null:
			continue
		var how: Array = HUMS[b.kind]
		if bool(how[4]) and not b.moving:
			continue
		_hum_at[b.kind] = _t + float(how[1]) * randf_range(0.85, 1.2)
		in_yard(how[0], _scene.units.view_position(b.id) + Vector3(0, float(how[3]), 0), float(how[2]), float(_make(b.kind)[3]))


func _on_match_ended(_winner: int, _reason: int) -> void:
	# The lid that rings the match in also rings it out.
	if _scene != null and not _scene.demo:
		_tunes.clear()
		tune(&"match_start")


## The last seconds of a siege, knocked out one by one.
func _on_siege_counts(_gang: int, seconds: int) -> void:
	if not _scene.demo:
		plain(&"rally_set", -3.0, 0.8 if seconds > 3 else 1.05)


## The others of a troop throw along, a little softer than the first.
func _on_thrown_along(from: Vector3) -> void:
	in_yard(&"shot_sling", from, -3.0)


func _on_landed(at: Vector3, target: int, from: Vector3) -> void:
	if _scene.glances_off(target, from):
		in_yard(&"glance", at, -5.0)
		return
	var v := _scene.units.view(target)
	var make := _make(v.kind if v != null else -1)
	in_yard(make[1], at, -5.0, float(make[3]))


func _on_figure_lost(at: Vector3, gang: int) -> void:
	in_yard(&"fly_away", at)
	_voice(&"vo_wail", at, gang, 0.75, 0.03)


func _on_flyer_gone(at: Vector3) -> void:
	in_yard(&"fly_twinkle", at)


func _on_stamped(at: Vector3) -> void:
	in_yard(&"press_stamp", at + Vector3(0, 3.0, 0))


func _on_worked(type: int, at: Vector3) -> void:
	if WORK.has(type):
		in_yard(WORK[type], at)


func _on_order(kind: StringName, at: Vector2) -> void:
	var gang := _ear_gang()
	match kind:
		&"move":
			plain(&"order_move")
			plain(&"vo_ack", 0.0, 1.0, 0.06, Animals.of(gang))
			_rev()
		&"attack", &"attack_move":
			plain(&"order_attack")
			plain(&"vo_charge", 0.0, 1.0, 0.06, Animals.of(gang))
			_rev()
		&"stop":
			plain(&"order_move", -2.0, 0.78)
		&"rally":
			in_yard(&"rally_set", _ground(at, 0.5), 0.0, 1.0, 0.0, -8.0)
		&"rally_off", &"site_off":
			plain(&"ui_click", -2.0, 0.8)
		&"scrap":
			plain(&"ui_click", -1.0, 0.65)
		&"site", &"ability":
			# What comes of it is heard when the rules have agreed.
			plain(&"build_pick", -2.0, 0.9)


## Whoever drives something steps on it when it gets an order: the engine
## that most of the picked troops have.
func _rev() -> void:
	var count := {}
	var most := -1
	for id in _scene.input.selected:
		var v := _scene.units.view(id)
		if v == null or _make(v.kind)[0] == &"":
			continue
		count[v.kind] = int(count.get(v.kind, 0)) + 1
		if most < 0 or int(count[v.kind]) > int(count[most]):
			most = v.kind
	if most >= 0:
		plain(_make(most)[0], -3.0, float(_make(most)[3]), 0.05)


func _on_selection(ids: PackedInt32Array) -> void:
	if ids.is_empty():
		return
	plain(&"select")
	var first := _scene.units.view(ids[0])
	if first != null and first.body.def.structure:
		# Tyres have nothing to say.
		plain(&"hit_tyre", -8.0, 1.15, 0.03)
		return
	if randf() < 0.5:
		plain(&"vo_select", 0.0, 1.0, 0.05, Animals.of(_ear_gang()))


func _watch_clock() -> void:
	if _minute_said or _scene == null or not is_instance_valid(_scene) or _scene.demo:
		return
	var w := _scene.world
	if w.phase == SimWorld.PHASE_RUNNING and SimDefs.MATCH_SECONDS - w.time <= 60.0:
		_minute_said = true
		tune(&"last_minute")


## Says when an ability of our gang can be used again.
func _watch_abilities() -> void:
	if _scene == null or not is_instance_valid(_scene) or _scene.demo or _scene.local_gang < 0:
		return
	var g := _scene.world.gangs[_scene.local_gang]
	for d in SimDefs.DOCTRINE_COUNT:
		if g.ability_wait[d] > 0.0:
			_recovering[d] = true
		elif _recovering.get(d, false):
			_recovering[d] = false
			if SimAbilities.ready(g, d):
				plain(&"ability_ready")


# --- Starting sounds --------------------------------------------------------------------

## What the yard asked for in this frame: the loudest first, as many of
## each kind as may start, each a moment after the other.
func _flush() -> void:
	if _wants.is_empty():
		return
	_wants.sort_custom(func(a: Want, b: Want) -> bool: return a.db > b.db)
	for w in _wants:
		if _take(w.sound):
			w.due = _t + w.due + randf() * SPREAD
			_waiting.append(w)
	_wants.clear()


func _run_waiting() -> void:
	var i := 0
	while i < _waiting.size():
		var w := _waiting[i]
		if w.due <= _t:
			_waiting.remove_at(i)
			_start(w)
		else:
			i += 1


## A sound may start only so often: every start takes a token, and the
## tokens come back at the sound's own rate.
func _take(sound: StringName) -> bool:
	var def: Array = SOUNDS[sound]
	var burst := float(def[4])
	var have := minf(burst, float(_tokens.get(sound, burst)) + (_t - float(_token_at.get(sound, _t))) * float(def[3]))
	_token_at[sound] = _t
	if have < 1.0:
		_tokens[sound] = have
		return false
	_tokens[sound] = have - 1.0
	return true


func _pick(sound: StringName, variant: int) -> AudioStream:
	var list: Array = _streams.get(sound, [])
	if list.is_empty():
		return null
	var i := variant
	if i < 0:
		i = randi() % list.size()
		# Never the same recording twice in a row.
		if list.size() > 1 and i == int(_last_pick.get(sound, -1)):
			i = (i + 1 + randi() % (list.size() - 1)) % list.size()
	i = i % list.size()
	_last_pick[sound] = i
	return list[i]


func _start(w: Want) -> float:
	var def: Array = SOUNDS[w.sound]
	var said := spoken(w.sound, w.animal)
	var stream := _pick(said, w.variant)
	if stream == null:
		return 0.0
	var pitch := w.pitch
	if w.variant < 0:
		pitch *= 1.0 + randf_range(-1.0, 1.0) * float(def[2])
	var db := float(def[1]) + w.db
	var seconds := stream.get_length() / pitch
	if chatty:
		print("sound %.3f %s %d db %.1f pan %.2f pitch %.2f %s" % [_t, said, int(_last_pick[said]) + 1, db, w.pan, pitch, "placed" if w.placed else "plain"])
	if w.placed and PANNING:
		var slot := _free(_placed_busy)
		if slot < 0:
			return 0.0
		_placed_busy[slot] = _t + seconds + 0.1
		_placed_level[slot] = db_to_linear(db)
		var p := _placed[slot]
		var size := get_viewport().get_visible_rect().size
		p.position = Vector2(size.x * (0.5 + 0.5 * w.pan), size.y * 0.5)
		p.stream = stream
		p.bus = def[0]
		p.volume_db = db + PAN_MAKEUP_DB
		p.pitch_scale = pitch
		p.play(PLACED_START)
		# The player would work out its panning only at the next physics
		# step and be silent until then (in the browser, where the sound
		# starts right away), or start late (elsewhere). Have it do so now.
		p.notification(Node.NOTIFICATION_INTERNAL_PHYSICS_PROCESS)
	else:
		var slot := _free(_plain_busy)
		if slot < 0:
			return 0.0
		_plain_busy[slot] = _t + seconds + 0.1
		var p := _plain[slot]
		p.stream = stream
		p.bus = def[0]
		p.volume_db = db
		p.pitch_scale = pitch
		p.play()
	return seconds


func _free(busy: PackedFloat32Array) -> int:
	for i in busy.size():
		if busy[i] <= _t:
			return i
	return -1


func _run_tunes() -> void:
	if _tunes.is_empty():
		return
	var best := -1
	for i in _tunes.size():
		var e: Array = _tunes[i]
		if float(e[2]) > _t:
			continue
		if best < 0 or int(e[1]) > int(_tunes[best][1]):
			best = i
	if best < 0:
		return
	var entry: Array = _tunes[best]
	var sound: StringName = entry[0]
	var rank := int(entry[1])
	if _t < _tune_free and rank < 100:
		if _t - float(entry[2]) > TUNE_PATIENCE:
			_tunes.remove_at(best)
		return
	_tunes.remove_at(best)
	var w := Want.new()
	w.sound = sound
	var seconds := _start(w)
	if seconds <= 0.0:
		return
	var rule: Array = TUNE_RULES[sound]
	_tune_free = _t + clampf(seconds * 0.75, 0.4, 2.0)
	_tune_last[sound] = _t
	_family_last[rule[1]] = [rank, _t]
	_tune_until = _t + seconds
	_duck_goal = float(rule[3])
	_duck_until = _t + seconds * 0.85


## While a tune plays, and while a great many things sound at once, the
## yard and its voices step back a little.
func _run_duck(real: float) -> void:
	var goal := _duck_goal if _t < _duck_until else 0.0
	var speaks := coach != null and coach.is_speaking()
	if speaks:
		goal = maxf(goal, COACH_DUCK_DB)
	_coach_now = move_toward(_coach_now, 1.0 if speaks else 0.0, real * (6.0 if speaks else 1.5))
	var crowd := 0.0
	for i in _placed_busy.size():
		if _placed_busy[i] > _t:
			crowd += _placed_level[i]
	if crowd > CROWD:
		goal += linear_to_db(crowd / CROWD)
	# Down quickly, back up at leisure.
	_duck_now = move_toward(_duck_now, goal, real * (50.0 if goal > _duck_now else 12.0))


## Gives the mixes their levels: their own, the volume somebody has chosen,
## and the step back.
func _set_levels() -> void:
	var wanted := Vector3(GameSettings.effects_db(), _duck_now, _coach_now)
	if wanted.is_equal_approx(_levels):
		return
	_levels = wanted
	for bus: StringName in BUSES:
		var db := float(BUSES[bus]) + wanted.x
		if bus == WORLD or bus == VOICES:
			db -= wanted.y
		elif bus == AIR:
			db -= COACH_DUCK_DB * wanted.z
		else:
			db -= COACH_DISPLAY_DB * wanted.z
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), db)


# --- What the music has to know --------------------------------------------------------

## A tune of the display can be heard.
func is_tune_up() -> bool:
	return _t < _tune_until


## The page may sound, and no tune plays or waits for its turn.
func is_quiet() -> bool:
	return _live and _tunes.is_empty() and not is_tune_up()


# --- Check runs ---------------------------------------------------------------------------

## Plays a fixed row of sounds, one per second, and prints when each one
## starts: for measuring a recording of the game's sound.
func run_test() -> void:
	_air_wanted = false
	_air.stop()
	var row: Array = [
		[&"hit_thud", 2, false, 0.0],
		[&"hit_thud", 2, true, 0.0],
		[&"hit_thud", 2, true, -1.0],
		[&"hit_thud", 2, true, 1.0],
		[&"ui_click", 0, false, 0.0],
		[&"fly_away", 0, true, 0.0],
		[&"vo_charge", 0, false, 0.0],
		[&"win", 0, false, 0.0],
	]
	var at := 1.0
	for step: Array in row:
		while _t < at:
			await get_tree().process_frame
		var w := Want.new()
		w.sound = step[0]
		w.variant = int(step[1])
		w.placed = bool(step[2])
		w.pan = float(step[3])
		_start(w)
		print("soundtest %.3f %s_%d %s pan %.0f" % [_t, w.sound, w.variant + 1, "placed" if w.placed else "plain", w.pan])
		at += 1.0
	while _t < at + 3.0:
		await get_tree().process_frame
	print("soundtest done")
