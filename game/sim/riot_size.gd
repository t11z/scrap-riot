class_name RiotSize
extends RefCounted
## How much of the rules a match is played with. The little riot is for
## whoever is new: three doctrines that beat each other in a circle, one of
## them at a time, and no dust over the yard. The buildings of the others are
## boarded up. All the rest is the same as in the big one, down to the last
## number: what somebody learns here stays true there.

const SMALL := 0
const BIG := 1
const COUNT := 2

## What the options, the saved settings and the texts call them.
const KEYS: Array[String] = ["small", "big"]
## Mass runs over the crane, the crane tears down towers, and towers stop
## mass. The three hold without the dust as well, and with them a beginner
## needs the shortest time for a match.
const SMALL_DOCTRINES: Array[int] = [SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_FESTUNG]


## Has to come before the world is set up.
static func apply(world: SimWorld, size: int) -> void:
	world.doctrines = doctrines(size)
	world.slot_count = slots(size)
	world.fog = size == BIG and SimDefs.FOG


static func doctrines(size: int) -> Array[int]:
	return SMALL_DOCTRINES if size == SMALL else SimDefs.PLAYABLE_DOCTRINES


static func slots(size: int) -> int:
	return 1 if size == SMALL else SimDefs.SLOT_COUNT


## Key of its name in the language file.
static func text(size: int) -> String:
	return "RIOT_" + KEYS[size].to_upper()


## The size a word stands for, or `otherwise`.
static func parse(word: String, otherwise: int = BIG) -> int:
	var at := KEYS.find(word)
	return at if at >= 0 else otherwise
