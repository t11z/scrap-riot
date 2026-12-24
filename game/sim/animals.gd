class_name Animals
extends RefCounted
## The four gangs there are. Each is an animal, a colour (Palette.GANGS) and a
## shape (UiKit.shape), and the three always come together: orange things with
## a disc are always those of the raccoons. Which of them a seat of the match
## plays is only a matter of looks, the rules count seats.

const RACCOON := 0
const CROW := 1
const RAT := 2
const OPOSSUM := 3
const COUNT := 4
## Their folders in assets/figures, and their names on the command line.
const NAMES: Array[String] = ["raccoon", "crow", "rat", "opossum"]

static var _seats := PackedInt32Array([RACCOON, CROW, RAT, OPOSSUM])


## Who sits where from now on (see deal).
static func sit(wanted: PackedInt32Array) -> void:
	_seats = deal(wanted)


## All four seats, for wishes that may name fewer or none (-1). Every animal
## has one seat at most: whoever comes too late for his, and every seat that is
## not named, gets the next one that is left.
static func deal(wanted: PackedInt32Array) -> PackedInt32Array:
	var seats := PackedInt32Array()
	seats.resize(COUNT)
	seats.fill(-1)
	for i in mini(wanted.size(), COUNT):
		if wanted[i] >= 0 and wanted[i] < COUNT and not seats.has(wanted[i]):
			seats[i] = wanted[i]
	for i in COUNT:
		for animal in COUNT:
			if seats[i] < 0 and not seats.has(animal):
				seats[i] = animal
	return seats


## Seats for the match of a person with `mine` in the first one against the
## opponent `theirs` in another. The seats of everybody else are left open.
static func against(mine: int, theirs: int, seat: int) -> PackedInt32Array:
	var out := PackedInt32Array([-1, -1, -1, -1])
	out[0] = mine
	out[seat] = theirs
	return out


## All of them, beginning with this one.
static func from(first: int) -> PackedInt32Array:
	var out := PackedInt32Array([first])
	for animal in COUNT:
		if animal != first:
			out.append(animal)
	return out


## Key of the name of a gang in the language file, or of something else about
## it.
static func text(animal: int, what: String = "") -> String:
	return "GANG_" + NAMES[animal].to_upper() + ("_" + what if what != "" else "")


## The animal that plays for a gang of the match. What is no gang stays what it
## is.
static func of(gang: int) -> int:
	return _seats[gang] if gang >= 0 and gang < COUNT else gang


## A name as an animal, or `otherwise`.
static func parse(word: String, otherwise: int = -1) -> int:
	var at := NAMES.find(word)
	return at if at >= 0 else otherwise


## The same for a list like "rat,raccoon".
static func parse_all(words: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for word in words.split(",", false):
		out.append(parse(word.strip_edges()))
	return out
