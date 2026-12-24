class_name MusicMood
extends RefCounted
## Tells from what happens in a match whether the band should tiptoe along or
## play its wild music. It makes no sound itself.
##
## Everything rowdy warms the match up, and what has gathered fades by half
## every few seconds. The numbers were tried on 96 matches between computer
## players: the wild music gets between a quarter (two beginners) and two
## thirds (long matches of good players) of the time, and it comes in about
## once every ninety seconds.

## Half of the heat is gone after so many seconds.
const COOLING := 4.0
const HIT := 1.0
const FLOWN := 5.0
const FLAG := 3.0
const HQ_ALARM := 30.0
const THROWN_OUT := 40.0
const SIEGE_TENSE := 20.0
## From this heat on the music is wild, and below the other it is quiet again.
const WILD_FROM := 30.0
const QUIET_BELOW := 7.0
## Whichever it is, it stays for so many seconds at least.
const WILD_STAYS := 12.0
const QUIET_STAYS := 6.0

var heat: float = 0.0
var wild: bool = false

var _since := QUIET_STAYS


## One of the reports of SimWorld.
func hear(e: Array) -> void:
	match int(e[0]):
		SimWorld.EV_HIT:
			heat += HIT
		SimWorld.EV_DEFEATED:
			heat += FLOWN
		SimWorld.EV_CAPTURED:
			heat += FLAG
		SimWorld.EV_HQ_ALARM:
			heat += HQ_ALARM
		SimWorld.EV_THROWN_OUT:
			heat += THROWN_OUT
		SimWorld.EV_SIEGE:
			if bool(e[2]):
				heat += HQ_ALARM


## So many seconds go by. While it is `tense` the music does not calm down,
## whether anybody throws anything or not.
func step(seconds: float, tense: bool = false) -> void:
	heat *= pow(0.5, seconds / COOLING)
	if tense:
		heat = maxf(heat, WILD_FROM)
	_since += seconds
	if not wild and heat >= WILD_FROM and _since >= QUIET_STAYS:
		wild = true
		_since = 0.0
	elif wild and heat < QUIET_BELOW and _since >= WILD_STAYS:
		wild = false
		_since = 0.0


## What makes a match tense by itself: somebody is taking a headquarters, a
## siege is about to cost a life, or the time is nearly up.
static func is_tense(world: SimWorld) -> bool:
	if world.phase == SimWorld.PHASE_OVERTIME or world.time >= SimDefs.MATCH_SECONDS - 60.0:
		return true
	for g in world.gangs:
		if g.alive and g.home_sector >= 0:
			var home := world.sectors[g.home_sector]
			if home.cap_progress > 0.0 and home.cap_gang != g.id:
				return true
			if g.siege_left > 0.0 and g.siege_left < SIEGE_TENSE:
				return true
	return false
