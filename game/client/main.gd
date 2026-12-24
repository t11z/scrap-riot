extends Node
## Entry point: reads the options, shows the title and runs matches.
##
## Options come after `--` on the command line, or in the query of the page
## address in the browser:
##   --auto            skip the title and start a match
##   --ai-both         skip the title and watch the computer play both sides
##   --map=duel_yard   --seed=7   --gang=0
##   --size=small      the little riot: three doctrines, one slot, no dust
##                     (usually big; the title starts what was played last)
##   --teams=0,0,1,1   who plays on which side, gang by gang; without it
##                     everybody is on his own
##   --lineup=four     who plays against whom: duel, three, four or teams
##                     (usually what was played last). A --map comes first
##   --animals=rat,crow  which gang sits where: raccoon, crow, rat or opossum
##                     (usually the own one was chosen before the match and
##                     every opponent has his)
##   --lives=1         every headquarters has to be overrun so many times
##                     (usually two) before its gang is out
##   --build=15        seconds of a build cycle (usually 20)
##   --level=medium    the opponent: easy, medium or hard (see AiLevels);
##                     with it he also says hello as in a match from the title
##   --tutorial        play the tutorial (see Lesson)
##   --newcomer        forget the saved settings: nobody has played here yet
##   --room=CODE       go straight into the room with this code, or to the
##                     door with an empty one
##   --server=ADDRESS  the server for matches with others, such as
##                     ws://localhost:8061/ws; usually the one the page is from
##   --tell            print what happens in rooms (check runs)
##   --lang=de         language, en or de; otherwise the saved or the system's
##   --speed=4         run the clock faster
##   --shot=FILE       save a picture and quit   --shot-at=SECONDS
##                     (several times, split by commas, give FILE_1, FILE_2 ...)
##   --screen=NAME     open a screen before the picture: pause, help, win,
##                     lose, draw or level (the choice of the opponent);
##                     without --shot it opens at --shot-at and stays
##   --bot[=LEVEL]     the computer plays the own gang too, the display stays
##   --follow          the view keeps to where things happen (recordings)
##   --film=FROM,TO    show the picture only between these seconds of the
##                     match and quit then (see FilmGate, tools/film.mjs)
##   --pick            pick all own troops before the picture
##   --hint            check runs show the tag for full screen too
##   --dump-icons=DIR  save the pictures on the buttons
##   --cam=X,Z         --zoom=N
##   --closeup=N       zoom past the limits of the game, to look at models
##   --survey          look straight down on the whole yard, without troops
##                     and display: the picture on the minimap (see
##                     tools/ground/small_map.sh)
##   --parade          put troops of every kind next to the headquarters
##   --storm=9         nine own troops are about to take the headquarters of
##                     the second gang
##   --siege=14,1      the second gang (0: the first one) is besieged, and in
##                     14 seconds it loses a life
##   --fog[=off]       with or without the dust over what nobody sees
##   --doctrines=all   play with all five doctrines, or with those named: 0,3
##   --hold=1,2/0,3    the first gang holds sectors 1 and 2 from the start and
##                     has doctrines 0 and 3 in its slots; --hold2 is the same
##                     for the second one
##   --clash=1:3,0:3   let three build cycles of carts loose on three of
##                     Rabauken where the camera looks (0 Rabauken, 1 carts,
##                     2 can throwers), a third number says from how far
##   --fps             show frames per second and what is drawn
##   --bench[=KIND]    measure the heaviest load: the troops of four full
##                     gangs brawl in the middle (masse, rabauken or mix);
##                     --bench-seconds=20; with --split also where the
##                     time of a frame goes
##   --speedtest       the same at every level of quality, with the result on
##                     the screen (see SpeedTest)
##   --view=A,B        show baked models instead of a match (see ModelViewer)
##   --soundboard      every sound on a button, to listen through them
##   --soundtest       play a fixed row of sounds and print when (check runs)
##   --sounds          print every sound that starts and every change of music
##   --effects=N       how loud everything but the music is, 1 to 5, or 0 for
##                     off
##   --music=N         the same for the music; with the name of a piece (title,
##                     calm, wild) that one plays all the time
##   --load-times      print how long each part of getting a match on screen
##                     took; --again=SECONDS starts a second match after that
##                     long, to see what a rematch costs
##   --pictures        print the name of every large texture asked for
##   --no-warmup       do not draw every kind of surface once while loading
##                     (see Warmup), to see what a match builds by itself
##   --figures=N       draw the figures with one mesh whatever their size
##                     on screen: 0 the full one, 1 and 2 the lighter ones
##   --hide=PARTS      leave parts of the picture out, to measure what each
##                     costs: hud, figures, ground, litter, scrap, buildings,
##                     effects, shadows (those of figures and flags)
##                     (several with commas)
##   --quality=NAME    how finely the yard is drawn: high, medium, low or
##                     auto (see Quality); check runs take high
##   --scale=PART      draw the yard at this part of the window's size
##                     (0.25 to 1) and stretch it; `auto` lets the game
##                     choose as it does in play (see AutoScale), which
##                     check runs otherwise leave off
##   --msaa=N          sample the edges 0, 2, 4 or 8 times
##   --lod=N           by how many pixels the lighter shapes of the scenery
##                     may be off before they are used (see YardPicture)

const STATE_VIEWER := 0
const STATE_TITLE := 1
const STATE_PLAYING := 2
const STATE_PAUSED := 3
const STATE_ENDED := 4

var options: Dictionary = {}
var state: int = STATE_TITLE
var match_scene: MatchScene = null
var hud: Hud = null
var viewer: ModelViewer = null
var perf: PerfLabel = null
var sound: SoundBank = null
var music: Music = null
var coach: CoachVoice = null
## Draws the yard smaller when pictures come too slowly. Off in check runs.
var auto_scale: AutoScale = null
var screen_mode: ScreenMode = null
var together: Together = null

var _screens: CanvasLayer
var _title: TitleScreen = null
## The pause menu or the end of the match, whichever is up.
var _overlay: UiOverlay = null
var _choice: OpponentScreen = null
## The opponent chosen on that screen, one of AiLevels, or -1 before that.
var _level := -1
## The match is the tutorial.
var _lesson := false
var _help: HelpScreen = null
var _fader: ColorRect
var _fading := false
## Hides the game until its first match stands and has been drawn.
var _cover: LoadCover = null
var _warmed := false
var _matches := 0
var _demo_time := 0.0


func _ready() -> void:
	# This node keeps going while a match stands still; the match does not.
	process_mode = Node.PROCESS_MODE_ALWAYS
	options = _read_options()
	if options.has("speedtest"):
		options["bench"] = "mix"
	LoadClock.on = options.has("load-times")
	LoadClock.begin()
	LoadClock.mark("engine up at %d ms," % Time.get_ticks_msec())
	Pictures.chatty = options.has("pictures")
	GameSettings.read_only = options.has("shot") or options.has("effects") or options.has("music")
	GameSettings.newcomer = options.has("newcomer")
	GameSettings.load_all(String(options.get("lang", "")))
	if options.has("size"):
		GameSettings.riot = RiotSize.parse(str(options["size"]))
	if options.has("lineup"):
		GameSettings.lineup = Lineup.parse(str(options["lineup"]))
	get_window().theme = UiKit.theme()
	if options.has("speed"):
		Engine.time_scale = clampf(float(options["speed"]), 0.1, 20.0)
	var scale_wish := String(options.get("scale", ""))
	var check_run := OS.has_feature("movie")
	for option: String in ["shot", "bench", "view", "survey"]:
		check_run = check_run or options.has(option)
	add_child(YardPicture.new())
	if options.has("quality"):
		GameSettings.quality = Quality.parse(String(options["quality"]))
	if scale_wish == "auto" or (scale_wish == "" and not check_run):
		auto_scale = AutoScale.new()
		auto_scale.chatty = options.has("fps")
		add_child(auto_scale)
	else:
		Quality.use(Quality.look_of(maxi(GameSettings.quality, Quality.HIGH) if options.has("quality") else Quality.HIGH))
	if scale_wish.is_valid_float():
		YardPicture.part = clampf(float(scale_wish), 0.25, 1.0)
	if options.has("msaa"):
		YardPicture.smooth = {"0": Viewport.MSAA_DISABLED, "2": Viewport.MSAA_2X, "4": Viewport.MSAA_4X, "8": Viewport.MSAA_8X}.get(String(options["msaa"]), Viewport.MSAA_4X)
	if options.has("lod"):
		YardPicture.coarse = maxf(float(options["lod"]), 0.0)

	if not check_run or options.has("hint"):
		screen_mode = ScreenMode.new()
		screen_mode.left.connect(_pause)
		add_child(screen_mode)

	_screens = CanvasLayer.new()
	_screens.layer = 20
	add_child(_screens)
	# In its corner over every screen of the game.
	var corner := CanvasLayer.new()
	corner.layer = 30
	add_child(corner)
	var hint := FullscreenHint.new()
	hint.position = Vector2(14.0, 14.0)
	corner.add_child(hint)
	var top := CanvasLayer.new()
	top.layer = 60
	add_child(top)
	_fader = ColorRect.new()
	_fader.color = Color(0.09, 0.065, 0.045, 0.0)
	_fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_fader)
	_cover = LoadCover.new()
	top.add_child(_cover)
	if options.has("film"):
		# Every part of a recording has to come out the same.
		seed(int(options.get("seed", 1)))
		var gate := FilmGate.new(String(options["film"]))
		gate.clock = func() -> float: return _clock() if _cover == null else -1.0
		add_child(gate)

	# After the match in the tree: what a frame of the match sets off is
	# heard in the same frame.
	sound = SoundBank.new()
	sound.chatty = options.has("sounds")
	add_child(sound)
	UiKit.sound_hook = sound.ui
	if sound.is_silent():
		print("no sounds here, the game keeps quiet: see assets/README.md")
	elif not sound.missing.is_empty():
		print("sounds missing: ", ", ".join(sound.missing))
	together = Together.new(options, sound)
	add_child(together)
	together.match_wanted.connect(_play_shared)
	together.title_wanted.connect(func() -> void:
		while _fading:
			await get_tree().process_frame
		_to_title())
	together.help_wanted.connect(func() -> void: _open_help(Callable()))
	together.title_covered.connect(func(on: bool) -> void:
		if _title != null:
			_title.away = on)
	music = Music.new()
	music.sound = sound
	music.chatty = sound.chatty
	add_child(music)
	coach = CoachVoice.new()
	coach.sound = sound
	coach.chatty = sound.chatty
	add_child(coach)
	sound.coach = coach
	music.coach = coach
	_set_volumes(String(options.get("effects", "")), String(options.get("music", "")))
	LoadClock.mark("settings, look and sounds")

	# In the browser the large textures are still on their way (see
	# Pictures). The page shows how far they are and lies over the game, so
	# there is nothing to draw and the computer can unpack in peace.
	var up := Time.get_ticks_msec()
	RenderingServer.render_loop_enabled = false
	while not Pictures.collect(50):
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	LoadClock.mark("large textures")

	# What comes now holds the page for a while: building the yard, and
	# then its first picture, for which the browser builds the drawing
	# programs. A computer that took long to get here will take long for
	# that too (measured in the browser: about two and a half times as
	# long, on a fast computer as on one slowed down six times). Say so
	# first and let a few pictures pass: the page's loading display takes
	# a change in only at the end of a picture, and after that it gets no
	# turn any more.
	Loading.aim(1.0, 0.4 + 2.6 * float(up) / 1000.0)
	for i in 4:
		await get_tree().process_frame
	LoadClock.begin()

	if options.has("view"):
		state = STATE_VIEWER
		viewer = ModelViewer.new()
		add_child(viewer)
		viewer.start(options)
	elif options.has("soundboard"):
		state = STATE_VIEWER
		_screens.add_child(SoundBoard.new(sound, music))
	elif options.has("soundtest"):
		state = STATE_VIEWER
		sound.run_test()
	elif options.has("tutorial"):
		_lesson = true
		_level = AiLevels.EASY
		_start_match(false)
	elif options.has("auto") or options.has("ai-both") or options.has("parade") or options.has("bench") or options.has("clash"):
		_start_match(false)
	else:
		_show_title()
		if options.has("room"):
			together.open(str(options["room"]))
	if options.has("fps"):
		perf = PerfLabel.new()
		add_child(perf)
	if options.has("shot"):
		_take_shots(String(options["shot"]), String(options.get("shot-at", "2")).split(",", false))
	elif options.has("screen"):
		_open_check_screen_at(String(options["screen"]), float(options.get("shot-at", 2.0)))
	if options.has("again"):
		get_tree().create_timer(float(options["again"])).timeout.connect(func() -> void:
			LoadClock.begin()
			_start_match(state != STATE_PLAYING))
	# A few pictures later everything has been on screen once.
	for i in 4:
		await get_tree().process_frame
		LoadClock.mark("picture %d" % (i + 1))
	Loading.ready()
	_cover.lift()
	_cover = null
	if _title != null:
		# One logo goes, then the other comes.
		_title.hold_back(0.45)


func _process(delta: float) -> void:
	if auto_scale != null:
		# Judged where the whole yard is drawn and nothing lies over it.
		auto_scale.watching = _cover == null and not _fading and match_scene != null \
				and (state == STATE_PLAYING or state == STATE_TITLE)
		auto_scale.playing = state == STATE_PLAYING
		if perf != null:
			perf.note = "yard at %d %%" % roundi(YardPicture.part * 100.0)
	# Behind the title the view wanders over the yard.
	if state == STATE_TITLE and match_scene != null and not options.has("cam"):
		_demo_time += delta
		match_scene.cam.jump_to(Vector2(sin(_demo_time * 0.05) * 52.0, -3.0 + sin(_demo_time * 0.083) * 14.0))


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_M:
		get_viewport().set_input_as_handled()
		UiKit.sound(&"click")
		GameSettings.toggle_music()
		if hud != null:
			hud.refresh()


## What a check run wants to hear, for this run only.
func _set_volumes(effects: String, band: String) -> void:
	if effects.is_valid_int():
		GameSettings.effects_on = int(effects) > 0
		GameSettings.effects = clampi(int(effects), 1, GameSettings.VOLUMES.size())
	if band.is_valid_int():
		GameSettings.music_on = int(band) > 0
		GameSettings.music = clampi(int(band), 1, GameSettings.VOLUMES.size())
	elif band != "":
		music.only = StringName(band)


func _clock() -> float:
	if viewer != null:
		return viewer.clock
	return match_scene.clock if match_scene != null else 0.0


func _read_options() -> Dictionary:
	var out := {}
	var args: Array[String] = []
	for a in OS.get_cmdline_user_args():
		args.append(a.trim_prefix("--"))
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		if query is String:
			for part: String in (query as String).trim_prefix("?").split("&", false):
				args.append(part.uri_decode())
	for a in args:
		var eq := a.find("=")
		if eq < 0:
			out[a] = true
		else:
			out[a.substr(0, eq)] = a.substr(eq + 1)
	return out


# --- Matches ---------------------------------------------------------------------

## Starts a match. A `demo` is the one behind the title: the computer plays
## both sides and nothing is shown on top. One with others runs on the
## server, which has told `about` it.
func _start_match(demo: bool, about: Dictionary = {}) -> void:
	if hud != null:
		hud.queue_free()
		hud = null
	if match_scene != null:
		match_scene.queue_free()
		match_scene = null
	var o := options.duplicate()
	if demo:
		o.erase("level")
		o.erase("size")
		o["ai-both"] = true
		o["seed"] = 4711 if options.has("shot") else int(randi() % 100000)
	elif _matches > 0 and not options.has("seed"):
		o["seed"] = int(randi() % 1000000)
	if not demo and _level >= 0:
		o["level"] = AiLevels.KEYS[_level]
		o["size"] = RiotSize.KEYS[GameSettings.riot]
	if not demo and not options.has("map") and (_level >= 0 or options.has("lineup")):
		o["map"] = Lineup.yard(GameSettings.lineup)
		o["teams"] = Lineup.sides(GameSettings.lineup)
	o.erase("tutorial")
	if _lesson and not demo and about.is_empty():
		for own: String in ["fog", "doctrines", "teams"]:
			o.erase(own)
		o.merge(Lesson.MATCH, true)
		o["tutorial"] = true
	if not demo and about.is_empty() and _level >= 0 and not options.has("animals"):
		var mine := Animals.RACCOON if _lesson else GameSettings.animal
		var seat := Lineup.first_foe(Lineup.read_sides(o.get("teams", PackedInt32Array())))
		o["animals"] = Animals.against(mine, OpponentArt.animal(_level, mine), seat)
	match_scene = MatchScene.new()
	if not about.is_empty():
		o.erase("level")
		o.merge({"map": about["map"], "gang": about["gang"], "lives": about["lives"], "build": about["build"],
				"teams": PackedInt32Array(about["teams"]), "animals": PackedInt32Array(about["animals"]), "size": about.get("size", ""), "fog": "on" if about["fog"] else "off",
				"doctrines": ",".join((about["doctrines"] as Array).map(func(d: float) -> String: return str(int(d))))}, true)
		match_scene.session = together.session
	match_scene.process_mode = Node.PROCESS_MODE_PAUSABLE
	match_scene.demo = demo
	add_child(match_scene)
	move_child(match_scene, 0)
	match_scene.start(o)
	# A check run must not depend on where the mouse was left lying.
	match_scene.cam.edge_pan = not (options.has("shot") or options.has("bench") or options.has("follow") or OS.has_feature("movie"))
	match_scene.match_ended.connect(_on_match_ended.bind(match_scene))
	if auto_scale != null:
		# Setting a match up takes a moment that says nothing.
		if demo:
			auto_scale.rest(2.0)
		else:
			auto_scale.match_started()
	sound.attach(match_scene)
	music.attach(match_scene)
	if not _warmed and not options.has("no-warmup"):
		_warmed = true
		match_scene.cam.camera.add_child(Warmup.new())
	if options.has("cam"):
		var parts := String(options["cam"]).split(",")
		if parts.size() == 2:
			match_scene.cam.jump_to(Vector2(float(parts[0]), float(parts[1])))
	if options.has("zoom"):
		match_scene.cam.set_zoom(float(options["zoom"]))
	elif demo:
		match_scene.cam.set_zoom(64.0)
	if options.has("closeup"):
		match_scene.cam.set_zoom(float(options["closeup"]), true)
	if demo:
		return
	if options.has("follow"):
		var director := Director.new()
		match_scene.add_child(director)
		director.setup(match_scene)
	if options.has("clash"):
		match_scene.clash(String(options["clash"]), match_scene.cam.focus)
	if options.has("storm"):
		match_scene.storm(maxi(1, int(options["storm"])))
	if options.has("siege"):
		var siege := String(options["siege"]).split(",")
		match_scene.besiege(int(siege[1]) if siege.size() > 1 else 0, maxf(1.0, float(siege[0])))
	if options.has("bench"):
		if not options.has("cam"):
			match_scene.cam.jump_to(MatchScene.BENCH_MEET)
		if not options.has("zoom"):
			match_scene.cam.set_zoom(CameraRig.ZOOM_MAX)
		if options.has("speedtest"):
			_screens.add_child(SpeedTest.new(match_scene))
		else:
			_measure()
	_matches += 1
	hud = Hud.new()
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(hud)
	hud.setup(match_scene)
	LoadClock.mark("display")
	hud.pause_pressed.connect(_pause)
	hud.help_pressed.connect(_help_in_match)
	hud.again_pressed.connect(_restart)
	hud.leave_pressed.connect(_leave_match)
	match_scene.input.pause_requested.connect(_pause)
	if match_scene.lesson != null:
		var tutorial := Tutorial.new()
		tutorial.process_mode = Node.PROCESS_MODE_PAUSABLE
		tutorial.voice = coach
		hud.add_child(tutorial)
		tutorial.setup(match_scene, hud)
		tutorial.skipped.connect(_skip_lesson)
	elif o.has("level"):
		hud.greet()
	if not about.is_empty():
		together.match_shown(match_scene, hud, about["running"])
	state = STATE_PLAYING
	if options.has("survey"):
		match_scene.cam.survey()
		match_scene.set_process(false)
		for s in match_scene.world.sectors:
			match_scene.terrain.set_sector_owner(s.id, SimDefs.NEUTRAL, true)
		options["hide"] = "hud,figures,effects"
	for part: String in String(options.get("hide", "")).split(",", false):
		match part:
			"hud":
				hud.visible = false
			"figures":
				match_scene.units.visible = false
			"ground":
				match_scene.terrain.visible = false
			"scrap":
				match_scene.props.visible = false
			"litter":
				match_scene.litter.visible = false
			"buildings":
				match_scene.buildings.visible = false
			"effects":
				match_scene.fx.visible = false
			"shadows":
				YardPicture.shadows = false


## Times the pictures of the brawl and prints the result.
func _measure() -> void:
	var meter := BenchMeter.new()
	meter.scene = match_scene
	meter.label = MatchScene.bench_kind(options)
	meter.seconds = float(options.get("bench-seconds", 20.0))
	meter.split = options.has("split")
	add_child(meter)
	if not OS.has_feature("web") and not options.has("shot"):
		meter.finished.connect(func() -> void: get_tree().quit())


func _on_match_ended(winner: int, reason: int, scene: MatchScene) -> void:
	if scene.demo:
		# The backdrop starts over after a while.
		await get_tree().create_timer(6.0).timeout
		if state == STATE_TITLE and scene == match_scene:
			_start_match(true)
		return
	state = STATE_ENDED
	await get_tree().create_timer(1.8).timeout
	if state == STATE_ENDED and scene == match_scene:
		# A menu can lie over a match that did not wait for it.
		_close_screens()
		_show_end(winner, reason)


# --- Screens ---------------------------------------------------------------------

func _show_title() -> void:
	_close_screens()
	get_tree().paused = false
	_start_match(true)
	state = STATE_TITLE
	sound.title()
	music.title()
	_title = TitleScreen.new(Together.offered(options))
	_screens.add_child(_title)
	_title.play_pressed.connect(func() -> void:
		_title.away = true
		_choose_opponent(func() -> void: _title.away = false))
	_title.together_pressed.connect(together.open)
	_title.help_pressed.connect(func() -> void: _open_help(Callable()))
	together.title_shown()


## Asks for the opponent and starts the match against him. `back` runs when
## the person changes his mind.
func _choose_opponent(back: Callable) -> void:
	if _choice != null or _fading:
		return
	UiKit.sound(&"open")
	_open_choice(back)


func _open_choice(back: Callable) -> void:
	_choice = OpponentScreen.new()
	_screens.add_child(_choice)
	_choice.chosen.connect(_play_against)
	_choice.lesson_chosen.connect(_play_lesson)
	_choice.back_pressed.connect(func() -> void:
		_choice.queue_free()
		_choice = null
		back.call())


func _play_against(level: int) -> void:
	_level = level
	_lesson = false
	_fade(func() -> void:
		get_tree().paused = false
		_close_screens()
		_start_match(false)
		# The rules, once. Whoever has only known the little riot so far gets
		# to hear what the big one has more.
		var big := GameSettings.riot == RiotSize.BIG
		if not GameSettings.help_seen or big and not GameSettings.big_seen:
			_help_in_match(GameSettings.help_seen)
			GameSettings.help_seen = true
			GameSettings.big_seen = GameSettings.big_seen or big
			GameSettings.save())


func _play_lesson() -> void:
	_level = AiLevels.EASY
	_lesson = true
	_restart()


## Whoever knows it all already chooses an opponent.
func _skip_lesson() -> void:
	if state != STATE_PLAYING:
		return
	GameSettings.finish_lesson()
	_fade(func() -> void:
		_show_title()
		_title.away = true
		_open_choice(func() -> void: _title.away = false))


## A match with others begins in the room.
func _play_shared(about: Dictionary) -> void:
	while _fading:
		await get_tree().process_frame
	_fade(func() -> void:
		get_tree().paused = false
		_close_screens()
		if together.session.in_room():
			_start_match(false, about)
		else:
			_show_title())


## Something lies over the match. One's own stands still meanwhile; one with
## others goes on, only without orders from here.
func _hold(on: bool) -> void:
	if together.in_match():
		match_scene.input.enabled = not on
		match_scene.cam.enabled = not on
		hud.awake = not on
	else:
		get_tree().paused = on


func _pause() -> void:
	if state != STATE_PLAYING or _fading:
		return
	state = STATE_PAUSED
	_hold(true)
	UiKit.sound(&"open")
	var menu := PauseScreen.new(together.in_match())
	_overlay = menu
	_screens.add_child(menu)
	menu.resume_pressed.connect(_resume)
	menu.restart_pressed.connect(_restart)
	menu.menu_pressed.connect(_leave_match)
	menu.help_pressed.connect(func() -> void:
		menu.visible = false
		_open_help(func() -> void: menu.visible = true))


func _resume() -> void:
	if state != STATE_PAUSED:
		return
	_close_screens()
	_hold(false)
	state = STATE_PLAYING
	if hud != null:
		hud.refresh()


## The how-to on top of a running match, or only the `news` of the big riot:
## one's own match waits meanwhile.
func _help_in_match(news: bool = false) -> void:
	if state != STATE_PLAYING:
		return
	state = STATE_PAUSED
	_hold(true)
	_open_help(_resume, news)


func _open_help(after: Callable, news: bool = false) -> void:
	if _help != null:
		return
	UiKit.sound(&"open")
	var riot := GameSettings.riot
	if hud != null:
		riot = match_scene.riot
	elif together.session != null and together.session.in_room():
		riot = together.session.size()
	_help = HelpScreen.new(hud.gang if hud != null else 0, match_scene.world.hq_lives if match_scene != null else SimDefs.HQ_LIVES, riot, news)
	_screens.add_child(_help)
	_help.closed.connect(func() -> void:
		_help.queue_free()
		_help = null
		if after.is_valid():
			after.call())


## The words for the end of a match that are others for two partners.
const TOLD_OF_TEAMS: Array[String] = ["END_WIN_LIVES_TEAM", "END_WIN_TIME_TEAM", "END_WIN_SUDDEN_TEAM", "END_LOSE_HQ_TEAM", "END_LOSE_LIVES_TEAM"]


func _show_end(winner: int, reason: int) -> void:
	var w := match_scene.world
	var result := 0
	var title := tr("END_DRAW")
	var reason_key := "END_DRAW_TEXT"
	var color := UiKit.YELLOW
	var ending := "HQ"
	if reason == SimWorld.END_TIME:
		# With as many lives as somebody else it was the sectors.
		var by_lives := w.gangs.all(func(g: SimGang) -> bool:
			return not g.alive or w.friends(g.id, winner) or w.lives_by_side(g.id) < w.lives_by_side(winner))
		ending = "LIVES" if by_lives else "TIME"
	elif reason == SimWorld.END_SUDDEN_DEATH:
		ending = "SUDDEN"
	elif reason == SimWorld.END_SIEGE:
		ending = "SIEGE"
	if hud.watching:
		if winner >= 0:
			result = 2
			title = tr("END_WATCH") % (winner + 1)
			reason_key = ""
			color = Palette.gang(winner)
	elif w.friends(winner, hud.gang):
		result = 1
		title = tr("END_WIN")
		if w.gangs.size() > 2 and ending in ["HQ", "SIEGE"]:
			# Somebody else may have done it.
			ending = "LAST"
		reason_key = "END_WIN_" + ending
		color = Palette.gang(hud.gang)
	elif winner >= 0:
		result = -1
		title = tr("END_LOSE")
		reason_key = "END_LOSE_" + ending
	if w.gangs.any(func(g: SimGang) -> bool: return g.id != hud.gang and w.friends(g.id, hud.gang)):
		# With a partner it is told of both. How the last headquarters of the
		# two went does not matter.
		reason_key = {"END_LOSE_SIEGE": "END_LOSE_HQ"}.get(reason_key, reason_key)
		if reason_key + "_TEAM" in TOLD_OF_TEAMS:
			reason_key += "_TEAM"
	var seconds := int(w.time)
	var stats: Array = [
		["STAT_TIME", "%d:%02d" % [seconds / 60, seconds % 60]],
	]
	var places := hud.places(winner)
	if w.hq_lives > 1 and places.is_empty():
		stats.append(["STAT_LIVES", "%d : %d" % [w.hq_lives - w.gangs[hud.gang].falls, w.hq_lives - w.gangs[hud.rival].falls]])
	if places.is_empty():
		stats.append(["STAT_SECTORS", "%d : %d" % [w.gangs[hud.gang].supplied_count, w.gangs[hud.rival].supplied_count]])
	if not hud.watching:
		stats.append(["STAT_BUILT", str(hud.built)])
		stats.append(["STAT_FLYING", str(hud.sent_flying)])
	sound.ending(result)
	music.ending(result)
	var shared := together.in_match()
	if result == 1 and _lesson:
		GameSettings.finish_lesson()
		reason_key = "END_WIN_LESSON"
		# The word after it, once the tune is over.
		coach.say("TUTOR_END", 1.2, "", 9.0)
	elif result == 1 and not shared:
		GameSettings.remember_beaten(match_scene.level)
	var end := EndScreen.new(result, title, reason_key, color, stats, -1 if shared else match_scene.level, _lesson and not shared, places,
			Animals.of(hud.gang), Animals.of(hud.rival))
	_overlay = end
	_screens.add_child(end)
	if shared:
		# The title comes up with the room on top of it.
		end.again_pressed.connect(_to_title)
		end.emote_chosen.connect(together.session.emote)
	else:
		end.again_pressed.connect(_restart)
	end.menu_pressed.connect(_leave_match)
	end.next_pressed.connect(func() -> void: _play_against(AiLevels.EASY if _lesson else match_scene.level + 1))
	end.other_pressed.connect(func() -> void:
		end.visible = false
		hud.visible = false
		_choose_opponent(func() -> void:
			end.visible = true
			hud.visible = true))


func _restart() -> void:
	_fade(func() -> void:
		_close_screens()
		get_tree().paused = false
		_start_match(false))


func _to_title() -> void:
	_fade(_show_title)


## Out of the match for good, and out of the room if it was played there.
func _leave_match() -> void:
	if _fading:
		return
	if together.in_match():
		together.leave()
	_to_title()


func _close_screens() -> void:
	for screen: Node in [_title, _overlay, _help, _choice]:
		if screen != null:
			screen.queue_free()
	_title = null
	_overlay = null
	_help = null
	_choice = null


## Darkens the screen, does `mid` in the dark and lights it up again.
func _fade(mid: Callable) -> void:
	if _fading:
		return
	_fading = true
	_fader.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(_fader, "color:a", 1.0, 0.2)
	t.tween_callback(mid)
	t.tween_interval(0.15)
	t.tween_property(_fader, "color:a", 0.0, 0.4)
	t.tween_callback(func() -> void:
		_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fading = false)


# --- Check runs --------------------------------------------------------------------

func _take_shots(path: String, times: PackedStringArray) -> void:
	# A check run must end by itself, whatever happens: give up after a
	# while of real time.
	var give_up := Time.get_ticks_msec() + int(float(options.get("timeout", 180.0)) * 1000.0)
	for i in times.size():
		var at := float(times[i])
		while _clock() < at:
			await get_tree().process_frame
			if Time.get_ticks_msec() > give_up:
				print("shot failed: timed out at clock ", _clock())
				get_tree().quit(1)
				return
		var last := i == times.size() - 1
		if options.has("pick") and match_scene != null and hud != null:
			match_scene.input.select_all()
			for k in 4:
				await get_tree().process_frame
		if last and options.has("dump-icons") and hud != null:
			hud.dump_icons(String(options["dump-icons"]))
		if last and options.has("screen"):
			_open_check_screen(String(options["screen"]))
			# Let the screen settle; the clock of the match may stand still now.
			var settled := Time.get_ticks_msec() + 900
			while Time.get_ticks_msec() < settled:
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var file := path if times.size() == 1 else "%s_%d.%s" % [path.get_basename(), i + 1, path.get_extension()]
		DirAccess.make_dir_recursive_absolute(file.get_base_dir())
		img.save_png(file)
		print("shot saved: ", file, " clock ", snappedf(_clock(), 0.1), " fps ", Engine.get_frames_per_second())
	get_tree().quit()


func _open_check_screen_at(which: String, at: float) -> void:
	while _clock() < at:
		await get_tree().process_frame
	_open_check_screen(which)


func _open_check_screen(which: String) -> void:
	match which:
		"pause":
			_pause()
		"help":
			if state == STATE_TITLE:
				_open_help(Callable())
			else:
				_help_in_match()
		"news":
			_help_in_match(true)
		"level":
			if _title != null:
				_title.away = true
			_choose_opponent(Callable())
		"win", "lose", "draw":
			if hud == null:
				return
			state = STATE_ENDED
			var winner := hud.gang
			if which == "lose":
				winner = hud.rival
			elif which == "draw":
				winner = -1
			_show_end(winner, SimWorld.END_DRAW if which == "draw" else SimWorld.END_TIME)
