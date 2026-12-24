extends RefCounted
## Tests for the tutorial: a pupil who does what he is told gets through, and
## whoever does something else does not get stuck.

var failures: Array[String] = []
var _current: String = ""
var _navs: Array[SimNav] = []
var _seen: Array[int] = []


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


# --- Helpers -----------------------------------------------------------------

func begin(rng_seed: int = 3) -> Lesson:
	var map: SimMapData = load("res://maps/duel_yard.res")
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	_navs.append(nav)
	var w := SimWorld.new()
	RiotSize.apply(w, RiotSize.parse(Lesson.MATCH["size"]))
	w.hq_lives = int(Lesson.MATCH["lives"])
	w.build_seconds = float(Lesson.MATCH["build"])
	w.setup(map, nav, rng_seed)
	var lesson := Lesson.new()
	lesson.setup(w, 0)
	_seen = [lesson.step]
	lesson.began.connect(func(step: int) -> void: _seen.append(step))
	return lesson


## Plays on for some seconds. Once a second the pupil may do something; what
## he returns is how many troops he has picked.
func play(lesson: Lesson, seconds: float, pupil: Callable, until: int = 99) -> void:
	var w := lesson.world
	var end := w.time + seconds
	var picked := 0
	var turn := 0.0
	while w.time < end and w.phase != SimWorld.PHASE_ENDED and lesson.step != until:
		if w.time >= turn:
			turn = w.time + 1.0
			picked = pupil.call(lesson)
		lesson.partner.tick(w)
		w.step()
		lesson.look(picked, SimDefs.TICK)


func troops(w: SimWorld, gang: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for b in w.bodies:
		if b.gang == gang and not b.def.structure and not b.dead:
			ids.append(b.id)
	return ids


func send(lesson: Lesson, sector: int) -> void:
	if not lesson.under_way(sector):
		lesson.world.cmd_move(0, troops(lesson.world, 0), lesson.world.sectors[sector].flag)


## Does what the coach says, and nothing else.
func good(lesson: Lesson) -> int:
	var w := lesson.world
	if lesson.resting():
		return 3
	match lesson.step:
		Lesson.GO:
			send(lesson, lesson.press)
		Lesson.SLOT:
			w.cmd_set_slot(0, lesson.free_slot(), w.sectors[lesson.press].type)
		Lesson.BUILD:
			w.cmd_set_build(0, lesson.new_kind())
		Lesson.MARKET:
			send(lesson, lesson.market)
		Lesson.GUARD:
			send(lesson, lesson.press)
		Lesson.THEIRS:
			send(lesson, lesson.their_press)
		Lesson.STORM:
			send(lesson, lesson.their_home)
	return 3


func clean_up() -> void:
	for nav in _navs:
		nav.free_rids()
	_navs.clear()


# --- The lesson --------------------------------------------------------------

func test_it_tells_the_story_it_means_to() -> void:
	var lesson := begin()
	var w := lesson.world
	check(w.sectors[lesson.press].type == SimDefs.DOCTRINE_MASSE and w.sectors[lesson.press].owner == -1, "a free press next to the headquarters")
	check(w.sectors[lesson.market].owner == 1 and w.sectors[lesson.branch].owner == 1, "he has the flea market and the fort behind it")
	check(w.sectors[lesson.branch].type == SimDefs.DOCTRINE_FESTUNG and not w.fog and w.gangs[0].slots.size() == 1, "and the rules are those of the little riot")
	w.step()
	check(w.sectors[lesson.branch].supplied, "which is supplied")
	w.sectors[lesson.market].owner = 0
	w._recompute_supply()
	check(not w.sectors[lesson.branch].supplied, "until the flea market is gone")
	clean_up()


func test_whoever_does_what_he_is_told_wins() -> void:
	for rng_seed: int in [3, 4, 5]:
		var lesson := begin(rng_seed)
		play(lesson, 300.0, good)
		var w := lesson.world
		check(w.phase == SimWorld.PHASE_ENDED and w.winner == 0, "seed %d: he takes the headquarters" % rng_seed)
		check(w.time < 240.0, "seed %d: in %d seconds" % [rng_seed, roundi(w.time)])
		check(_seen == [Lesson.PICK, Lesson.GO, Lesson.HOLD, Lesson.SLOT, Lesson.BUILD, Lesson.MARKET, Lesson.CUT, Lesson.GUARD, Lesson.THEIRS, Lesson.STORM],
				"seed %d: every step came, one after the other: %s" % [rng_seed, _seen])
	clean_up()


func test_nobody_hurries_a_beginner() -> void:
	var lesson := begin()
	play(lesson, 240.0, func(_l: Lesson) -> int: return 0)
	var w := lesson.world
	check(lesson.step == Lesson.PICK, "the first step waits")
	check(troops(w, 1).size() == SimDefs.START_TROOPS, "the other side has not grown")
	check(w.gangs[0].alive and w.sectors[lesson.press].owner == -1, "and has not come")
	# And the same later, after the first half.
	lesson = begin()
	play(lesson, 200.0, good, Lesson.MARKET)
	play(lesson, 120.0, func(_l: Lesson) -> int: return 0)
	check(lesson.step == Lesson.MARKET and lesson.holds(lesson.press), "before the raid the press is safe")
	clean_up()


func test_the_raid_is_a_real_one() -> void:
	var lesson := begin()
	play(lesson, 200.0, good, Lesson.GUARD)
	check(lesson.step == Lesson.GUARD, "the raid begins")
	var w := lesson.world
	# He goes on standing at the flea market.
	var lost := false
	for i in 60:
		play(lesson, 1.0, func(_l: Lesson) -> int: return 0)
		lost = lost or not lesson.holds(lesson.press)
		# What is built at home meanwhile stays out of it.
		w.gangs[0].build_progress = 0.0
	check(lost, "a press nobody guards gets stolen")
	check(lesson.step == Lesson.GUARD, "and the coach waits")
	check(not w.sectors[lesson.market].supplied, "now his own flea market is cut off")
	play(lesson, 200.0, good, Lesson.THEIRS)
	check(lesson.step == Lesson.THEIRS and lesson.holds(lesson.press), "he can get it back")
	clean_up()


func test_guards_at_the_press_are_enough() -> void:
	var lesson := begin()
	play(lesson, 200.0, good, Lesson.MARKET)
	var w := lesson.world
	play(lesson, 25.0, func(_l: Lesson) -> int: return 0)
	var all := troops(w, 0)
	w.cmd_move(0, all.slice(0, 3), w.sectors[lesson.market].flag)
	w.cmd_move(0, all.slice(3), w.sectors[lesson.press].flag)
	play(lesson, 120.0, func(_l: Lesson) -> int: return 0, Lesson.THEIRS)
	check(lesson.step == Lesson.THEIRS, "the thieves are gone without a word from him")
	clean_up()


func test_whoever_storms_ahead_is_not_held_back() -> void:
	var lesson := begin()
	play(lesson, 280.0, func(l: Lesson) -> int:
		send(l, l.their_home)
		return 3)
	var w := lesson.world
	check(w.phase == SimWorld.PHASE_ENDED and w.winner == 0 or w.gangs[0].alive, "he wins or can go on")
	# The coach follows him, wherever he is.
	lesson = begin()
	w = lesson.world
	for id: int in [lesson.press, lesson.market, lesson.their_press]:
		w.sectors[id].owner = 0
	w._recompute_supply()
	play(lesson, 60.0, good, Lesson.CUT)
	check(lesson.step == Lesson.CUT, "what is done already needs no word")
	play(lesson, 120.0, good, Lesson.STORM)
	check(lesson.step == Lesson.STORM and not _seen.has(Lesson.THEIRS), "neither does the press he has")
	clean_up()


func test_whoever_stops_short_of_the_flag_is_told_again() -> void:
	var lesson := begin()
	play(lesson, 60.0, good, Lesson.GO)
	var w := lesson.world
	var flag := w.sectors[lesson.press].flag
	w.cmd_move(0, troops(w, 0).slice(0, 1), flag + Vector2(-SimDefs.CAPTURE_RADIUS - 2.5, 0.0))
	play(lesson, 2.0, func(_l: Lesson) -> int: return 3, Lesson.HOLD)
	check(lesson.under_way(lesson.press), "on his way he is left alone")
	play(lesson, 40.0, func(_l: Lesson) -> int: return 3)
	check(lesson.step == Lesson.HOLD and not lesson.under_way(lesson.press), "beside the circle he has to be sent once more")
	play(lesson, 60.0, func(l: Lesson) -> int:
		send(l, l.press)
		return 3, Lesson.SLOT)
	check(lesson.step == Lesson.SLOT, "and then it goes on")
	clean_up()


func test_lost_troops_are_no_dead_end() -> void:
	var lesson := begin()
	play(lesson, 200.0, good, Lesson.MARKET)
	for id in troops(lesson.world, 0):
		lesson.world.body(id).dead = true
	play(lesson, 280.0, good)
	check(lesson.world.phase == SimWorld.PHASE_ENDED and lesson.world.winner == 0, "new ones come, and he wins")
	clean_up()


func test_every_step_has_its_texts() -> void:
	var rows := {}
	var file := FileAccess.open("res://i18n/strings.csv", FileAccess.READ)
	while file != null and not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() > 1:
			rows[row[0]] = row
	var keys: Array[String] = ["COACH_NAME", "LESSON_TITLE", "LESSON_HINT", "TUTOR_SKIP", "TUTOR_EDGE", "TUTOR_END", "END_WIN_LESSON"]
	for name in Lesson.NAMES:
		keys.append("TUTOR_" + name)
	for key in keys:
		var row: PackedStringArray = rows.get(key, PackedStringArray())
		check(row.size() == 3 and not row[1].is_empty() and not row[2].is_empty(), "%s in both languages" % key)


# --- What the coach says --------------------------------------------------------------

## A line that says something else than the text beside it would confuse
## everybody. A changed text needs a new recording.
func test_she_says_what_is_written() -> void:
	var notes := CoachVoice.DIR + "lines.json"
	# The public repository has no sounds (assets/README.md).
	if not FileAccess.file_exists(notes):
		return
	var lines: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(notes))
	var keys: Array[String] = ["TUTOR_END", "TUTOR_EDGE"]
	for step in Lesson.NAMES:
		keys.append("TUTOR_" + step)
	var file := FileAccess.open("res://i18n/strings.csv", FileAccess.READ)
	var heads := file.get_csv_line()
	var written: Dictionary = {}
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row[0] in keys:
			written[row[0]] = row
	for i in range(1, heads.size()):
		var lang := heads[i]
		check(lines.has(lang), "she speaks %s" % lang)
		for key in keys:
			var line: Dictionary = (lines.get(lang, {}) as Dictionary).get(key, {})
			check(line.get("text", "") == written[key][i], "%s %s is spoken as it is written" % [lang, key])
			check(FileAccess.file_exists("%s%s/%s.ogg" % [CoachVoice.DIR, lang, key]), "%s %s has a recording" % [lang, key])
			var seconds := float(line.get("seconds", 0.0))
			check(seconds > 0.6 and seconds < 13.0, "%s %s takes %.1f s" % [lang, key, seconds])
			if key == "TUTOR_CUT":
				check(seconds < Lesson.READ + 1.0, "%s: she has explained the fort before the thieves come" % lang)


func test_she_breaks_off_and_starts_again_after_a_pause() -> void:
	var voice := CoachVoice.new()
	voice._lines = {CoachVoice.language(): {"A": {"text": "a", "seconds": 2.0}, "B": {"text": "b", "seconds": 2.0}}}
	voice.say("C")
	check(not voice.is_busy(), "what has no recording stays a text")
	voice.say("A", 0.2)
	check(voice.is_busy() and not voice.is_speaking(), "she takes a breath first")
	voice.step(0.3, false)
	check(voice.is_speaking(), "then she speaks")
	voice.step(0.1, true)
	check(not voice.is_speaking() and voice.is_busy(), "silent while the match stands still")
	voice.step(5.0, true)
	voice.step(0.4, false)
	check(voice.is_speaking() and voice._key == "A", "and says it again afterwards")
	voice.step(2.1, false)
	check(not voice.is_busy(), "until she is done")
	voice.say("A")
	voice.step(0.1, false)
	voice.say("B")
	voice.step(0.1, false)
	check(voice._key == "B" and voice.is_speaking(), "the next line cuts the last one short")
	voice.hush()
	check(not voice.is_busy(), "and she can be told to be quiet")
	voice.free()
