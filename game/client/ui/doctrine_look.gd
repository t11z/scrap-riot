class_name DoctrineLook
extends RefCounted
## How the display speaks of a doctrine: its name, what it builds, what it
## can do at level 3, and the signs for all that. The sign of the doctrine
## itself is that of its building (see UiKit.building).

## Texts by doctrine. With _HINT at the end there is a line about it.
const NAMES: Array[String] = ["DOC_MASSE", "DOC_MOBIL", "DOC_TECHNIK", "DOC_SICHT", "DOC_FESTUNG"]
const ABILITIES: Array[String] = ["ABILITY_WAVE", "ABILITY_TURBO", "ABILITY_SHORT", "ABILITY_MARK", "ABILITY_MEND"]
const SIGNS: Array[StringName] = [&"double", &"turbo", &"bolt", &"eye", &"patch"]
## The building of each. With _MANY at the end it is more than one.
const BUILDINGS: Array[String] = ["BUILDING_PRESS", "BUILDING_GARAGE", "BUILDING_WORKSHOP", "BUILDING_DISH", "BUILDING_FORT"]


static func _tr(key: String) -> String:
	return String(TranslationServer.translate(key))


## The two kinds a doctrine builds, the one of level 1 first.
static func kinds(doctrine: int) -> Array[int]:
	var out: Array[int] = [-1, -1]
	for d in SimDefs.units():
		if d.doctrine == doctrine and d.level >= 1 and d.level <= 2:
			out[d.level - 1] = d.kind
	return out


## The two doctrines this one beats, and the two that beat it: only those a
## match is played with.
static func beats(doctrine: int, played: Array[int] = SimDefs.PLAYABLE_DOCTRINES) -> Array[int]:
	return _next(doctrine, 1, played)


static func beaten_by(doctrine: int, played: Array[int] = SimDefs.PLAYABLE_DOCTRINES) -> Array[int]:
	return _next(doctrine, 3, played)


static func _next(doctrine: int, from: int, played: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for i in 2:
		var d := (doctrine + from + i) % SimDefs.DOCTRINE_COUNT
		if d in played:
			out.append(d)
	return out


## How a doctrine stands against those the others play: above nought it
## beats more of them than beat it.
static func against(doctrine: int, others: PackedInt32Array) -> int:
	var sum := 0
	for o in others:
		if SimDefs.beats(doctrine, o):
			sum += 1
		elif SimDefs.beats(o, doctrine):
			sum -= 1
	return sum


## The name of a kind of troop. The short one fits under a small picture.
static func unit_name(kind: int, short: bool = false) -> String:
	var key := String(SimDefs.unit(kind).name_key)
	if short:
		var name := _tr(key + "_SHORT")
		if name != key + "_SHORT":
			return name
	return _tr(key)


## What the ability of a doctrine does.
static func ability_hint(doctrine: int) -> String:
	var text := _tr(ABILITIES[doctrine] + "_HINT")
	match doctrine:
		SimDefs.DOCTRINE_MOBIL:
			return text % int(SimDefs.TURBO_SECONDS)
		SimDefs.DOCTRINE_TECHNIK:
			return text % int(SimDefs.SHORT_SECONDS)
		SimDefs.DOCTRINE_SICHT:
			return text % int(SimDefs.MARK_SECONDS)
	return text


## The name of its building inside a sentence.
static func building(doctrine: int, many: bool = false) -> String:
	var name := _tr(BUILDINGS[doctrine] + ("_MANY" if many else ""))
	# In German names like these keep their capital.
	return name if TranslationServer.get_locale().begins_with("de") else name.to_lower()


## What is missing before the gang gets what a doctrine gives at a level.
static func missing(world: SimWorld, g: SimGang, doctrine: int, level: int) -> String:
	var slot := g.slots.find(doctrine)
	if slot >= 0 and g.slot_lock[slot] > 0.0:
		return _tr("HUD_CHANGING") % ceili(g.slot_lock[slot])
	if level <= 1 or world.supplied_of_type(g, doctrine) == 0:
		return _tr("HUD_NEEDS_1") % building(doctrine)
	return _tr("HUD_NEEDS_%d" % mini(level, 3)) % building(doctrine, level >= 3)
