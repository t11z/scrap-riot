class_name AutoScale
extends Node
## Keeps the game fluid on weak graphics. The yard is the expensive part of
## the picture, and what it costs grows with the number of pixels. When
## pictures come too slowly for a while, this node goes to a lighter look
## (Quality.LOOKS): the yard is drawn with fewer pixels and stretched to the
## window (see YardPicture); the display on top of it stays as sharp as it
## was. It leaves everything alone when the person has chosen a level.
##
## It finds out by trying, because nothing tells a game in a browser what
## the graphics could do:
## - Too slow for two seconds: one level smaller. If that brings clearly
##   more pictures, the level stays. If not, the next smaller one is tried,
##   because a screen may show every picture for a whole number of its
##   refreshes: then 30 pictures a second stay 30 until a level is small
##   enough for 60. If no level helps, all of it is taken back: then the
##   processor is slow, or the screen asks for no more pictures than it
##   gets, and it is tried again only after a wait that grows.
## - Where smaller brought nothing, one level larger is tried: a level that
##   costs next to nothing is kept. So a level that was once chosen by
##   mistake does not stay for good.
## - Every few matches, after a minute of running well, one level larger is
##   tried in the same way.
## The level is kept with the settings, so the next visit starts with it.

## The one of this game; checks and tools run without.
static var one: AutoScale = null

## Seconds of pictures that are judged together.
const SPAN := 1.0
## Fewer pictures a second than this is too slow.
const SLOW := 45.0
## So many slow spans in a row lead to a try.
const PATIENCE := 2
## A step down has to bring this much, or it is taken back; each further
## level of the same try has to bring this much more.
const HELPED := 1.12
const HELPED_MORE := 0.09
## A step up is kept if this much of the pictures is left.
const KEPT := 0.92
## Seconds of running well in a match before a step up is tried.
const CALM := 60.0
## A longer wait than this between two pictures means the game was out of
## sight, not that it was slow.
const GAP := 1.0
## Seconds to let pass after a change before judging again.
const SETTLE := 0.5
## Seconds until a step down that did not help is tried again, at first.
const FIRST_HOLD := 30.0
## The longest such wait.
const LONGEST_HOLD := 600.0
## Seconds between two tries of a larger level while pictures come slowly.
const PROBE_GAP := 5.0
## After a level proved needed, so many matches pass before a larger one
## is tried again.
const REST_MATCHES := 4

const WATCH := 0
const TRY_DOWN := 1
const TRY_UP := 2

## Judge only while this is set: while the yard shows and nothing covers it.
var watching := false:
	set(v):
		if v != watching:
			watching = v
			_fresh()
## A match is being played. Behind the title the yard is too quiet to tell
## whether a larger level would do.
var playing := false
## Says so when the level changes.
var chatty := false

## The look the yard has now, one of Quality.LOOKS.
var level := 0

var _mode := WATCH
var _last_usec := 0
var _frames := 0
var _time := 0.0
var _skip := 2.0
var _slow_spans := 0
var _calm := 0.0
var _rate_before := 0.0
## No step up above this level any more during this visit.
var _ceiling := 0
## The last try of smaller levels from this level brought nothing.
var _down_no_use := false
## The level a try began at.
var _try_from := 0
## This match may try a larger level after running well.
var _may_climb := false
## No step down before this time, and the wait grows with each one that
## did not help.
var _hold_until_usec := 0
var _hold := FIRST_HOLD
## No try of a larger level while slow before this time.
var _probe_until_usec := 0


func _ready() -> void:
	one = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()
	begin()


func _exit_tree() -> void:
	if one == self:
		one = null


## Takes the level the person has chosen, or the one the last visit ended
## with.
func begin() -> void:
	if GameSettings.quality == Quality.AUTO:
		level = clampi(GameSettings.view_level, 0, Quality.LOOKS.size() - 1)
	else:
		level = Quality.look_of(GameSettings.quality)
	_mode = WATCH
	_down_no_use = false
	_hold_until_usec = 0
	_hold = FIRST_HOLD
	_skip = maxf(_skip, SETTLE)
	_fresh()
	Quality.use(level)


## A match is being set up: some seconds pass unjudged, and a try that has
## not been judged yet is taken back, since the yard is another one now.
func rest(seconds: float) -> void:
	if _mode != WATCH:
		_step(_try_from - level, "a match begins")
	_mode = WATCH
	_skip = maxf(_skip, seconds)
	_fresh()


## A match somebody plays begins. Every few matches one may try a larger
## level.
func match_started() -> void:
	rest(2.0)
	_calm = 0.0
	_may_climb = GameSettings.view_rest <= 0
	if GameSettings.view_rest > 0:
		GameSettings.view_rest -= 1
		GameSettings.save()


func _process(_delta: float) -> void:
	# Real time, whatever the speed of the game clock.
	var now := Time.get_ticks_usec()
	var real := float(now - _last_usec) / 1000000.0
	_last_usec = now
	if not watching or real > GAP or GameSettings.quality != Quality.AUTO:
		_fresh()
		return
	if _skip > 0.0:
		_skip -= real
		return
	_frames += 1
	_time += real
	if _time < SPAN:
		return
	var rate := float(_frames) / _time
	_frames = 0
	_time = 0.0
	judge(rate, now)


## Takes in the pictures a second of one span. `now` is the time in
## microseconds. (Called by the tests as well, with made-up computers.)
func judge(rate: float, now: int) -> void:
	var last := Quality.LOOKS.size() - 1
	match _mode:
		WATCH:
			if rate >= SLOW:
				_slow_spans = 0
				_calm += SPAN
				if _calm >= CALM and _may_climb and playing and level > _ceiling:
					_try(TRY_UP, -1, rate, "it ran well for a while")
				return
			_calm = 0.0
			_slow_spans += 1
			if _slow_spans < PATIENCE:
				return
			# Slow. Where smaller brought nothing, or cannot be had, larger
			# may cost nothing.
			var no_way_down := _down_no_use or (level == last and _may_climb and playing)
			if no_way_down and level > _ceiling:
				if now >= _probe_until_usec:
					_try(TRY_UP, -1, rate, "smaller did not help at %.0f pictures a second" % rate)
			elif level < last and now >= _hold_until_usec:
				_try(TRY_DOWN, 1, rate, "pictures came at %.0f a second" % rate)
		TRY_DOWN:
			var steps := level - _try_from
			if rate >= _rate_before * (HELPED + HELPED_MORE * float(steps - 1)):
				# It helped. If it is still too slow, the next try follows
				# after one more slow span.
				_mode = WATCH
				_ceiling = level
				_down_no_use = false
				_hold = FIRST_HOLD
				_slow_spans = PATIENCE - 1 if rate < SLOW else 0
				_needed()
			elif level < last:
				_step(1, "not enough yet: %.0f after %.0f a second" % [rate, _rate_before])
			else:
				_mode = WATCH
				_slow_spans = 0
				_down_no_use = true
				_hold_until_usec = now + int(_hold * 1000000.0)
				_hold = minf(_hold * 3.0, LONGEST_HOLD)
				_step(_try_from - level, "smaller did not help: %.0f after %.0f a second" % [rate, _rate_before])
		TRY_UP:
			_mode = WATCH
			_slow_spans = 0
			_calm = 0.0
			if rate >= _rate_before * KEPT:
				# It costs next to nothing.
				_down_no_use = _rate_before < SLOW
				_probe_until_usec = now + int(PROBE_GAP * 1000000.0)
				_keep()
			else:
				_ceiling = level + 1
				_step(1, "that cost too much: %.0f after %.0f a second" % [rate, _rate_before])
				_needed()


func _try(mode: int, by: int, rate: float, why: String) -> void:
	_mode = mode
	_rate_before = rate
	_try_from = level
	_step(by, why)


func _step(by: int, why: String) -> void:
	level = clampi(level + by, 0, Quality.LOOKS.size() - 1)
	Quality.use(level)
	_skip = SETTLE
	_frames = 0
	_time = 0.0
	if chatty:
		print("view: the yard is drawn at %d %% of the window's size now (%s)" % [roundi(YardPicture.part * 100.0), why])


## The level is right as far as one can tell.
func _keep() -> void:
	if GameSettings.view_level != level:
		GameSettings.view_level = level
		GameSettings.save()


## The level proved needed: a larger one is left alone for some matches.
func _needed() -> void:
	_may_climb = false
	GameSettings.view_level = level
	GameSettings.view_rest = REST_MATCHES
	GameSettings.save()


func _fresh() -> void:
	_frames = 0
	_time = 0.0
	if _mode == WATCH:
		_slow_spans = 0
