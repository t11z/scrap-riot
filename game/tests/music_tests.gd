extends RefCounted
## Checks on when the band plays its wild music (MusicMood), and on the notes
## about its pieces.

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


## Lets so many seconds of a match go by, with so many hits in each. Returns
## how often the music changed.
func _go_on(mood: MusicMood, seconds: float, hits: int) -> int:
	var changes := 0
	for i in roundi(seconds * 10.0):
		var was := mood.wild
		if i % 10 < hits:
			mood.hear([SimWorld.EV_HIT, 1, 5.0, 2, SimWorld.HIT_PLAIN])
		mood.step(0.1)
		if mood.wild != was:
			changes += 1
	return changes


func test_music_a_scuffle_does_not_wake_the_band() -> void:
	var mood := MusicMood.new()
	_go_on(mood, 60.0, 0)
	check(not mood.wild, "quiet while nothing happens")
	_go_on(mood, 30.0, 2)
	check(not mood.wild, "two hits a second are no brawl")


func test_music_a_brawl_makes_it_wild_until_it_is_over() -> void:
	var mood := MusicMood.new()
	_go_on(mood, 10.0, 0)
	_go_on(mood, 8.0, 9)
	check(mood.wild, "nine hits a second are a brawl")
	check(_go_on(mood, 30.0, 6) == 0, "it does not calm down in the middle")
	_go_on(mood, 14.0, 0)
	check(not mood.wild, "quiet again soon after the last hit")


func test_music_does_not_flap() -> void:
	var mood := MusicMood.new()
	var changes := 0
	# Short bursts and pauses just long enough to calm down, for two minutes.
	for i in 9:
		for k in 4:
			mood.hear([SimWorld.EV_DEFEATED, k, Vector2.ZERO, 0])
		changes += _go_on(mood, 2.0, 10)
		changes += _go_on(mood, 11.5, 0)
	check(changes >= 6, "it follows the bursts, there were only %d changes" % changes)
	check(changes <= 13, "at most one change in nine seconds, there were %d in two minutes" % changes)


func test_music_is_wild_while_a_headquarters_is_taken() -> void:
	var w := TestMaps.world(TestMaps.line())
	check(not MusicMood.is_tense(w), "nothing is tense at first")
	var attacker: SimBody = null
	for b: SimBody in w.bodies:
		if b.gang == 0:
			attacker = b
		else:
			# Nobody is at home.
			b.pos = Vector2(-40.0, 20.0)
			b.prev_pos = b.pos
			b.anchor = b.pos
	attacker.pos = w.sectors[w.gangs[1].home_sector].flag + Vector2(2.0, 0.0)
	attacker.prev_pos = attacker.pos
	attacker.anchor = attacker.pos
	var mood := MusicMood.new()
	for i in 30:
		w.step()
		for e: Array in w.events:
			mood.hear(e)
		mood.step(SimDefs.TICK, MusicMood.is_tense(w))
	check(MusicMood.is_tense(w), "somebody stands at a headquarters")
	check(mood.wild, "the band has noticed within three seconds")


func test_music_is_wild_in_the_last_minute() -> void:
	var w := TestMaps.world(TestMaps.line())
	w.time = SimDefs.MATCH_SECONDS - 61.0
	check(not MusicMood.is_tense(w), "not before")
	w.time = SimDefs.MATCH_SECONDS - 59.0
	check(MusicMood.is_tense(w), "the time is nearly up")


func test_music_pieces_go_round_in_whole_beats() -> void:
	# The public repository has no sounds (assets/README.md).
	if not FileAccess.file_exists(Music.DIR + "pieces.json"):
		return
	var pieces: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Music.DIR + "pieces.json"))
	for piece: StringName in [Music.TITLE, Music.CALM, Music.WILD]:
		if not pieces.has(piece):
			check(false, "there is no music for %s" % piece)
			continue
		check(FileAccess.file_exists("%s%s.ogg" % [Music.DIR, piece]), "%s has no recording" % piece)
		var about: Dictionary = pieces[piece]
		var beat := float(about["beat"])
		# A brawl cuts in on a beat of what played before. The wild piece only
		# trails off, and its band takes a breath here and there.
		var counts := piece != Music.WILD
		check(not counts or _whole((float(about["to"]) - float(about["from"])) / beat), "the loop of %s is no number of beats" % piece)
		for entry: float in about["entries"]:
			check(entry < float(about["to"]), "%s comes in behind its end" % piece)
			check(not counts or _whole(entry / beat), "%s comes in beside the beat" % piece)


func _whole(beats: float) -> bool:
	return absf(beats - roundf(beats)) < 0.01
