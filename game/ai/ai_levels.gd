class_name AiLevels
extends RefCounted
## The opponents to choose from, the easiest first. Each is a gang of the
## computer with a name and a way to play of its own (see GangAi).

const EASY := 0
const MEDIUM := 1
const HARD := 2
const COUNT := 3

## What the options, the saved settings and the texts call them.
const KEYS: Array[String] = ["easy", "medium", "hard"]
## What each of them is.
const ANIMALS: Array[int] = [Animals.RAT, Animals.OPOSSUM, Animals.CROW]
## The texts there are for each of them: what he is called, what he is up to,
## and what he says before a match, when he is beaten and when he wins. The
## plain word for the level has no ending.
const TEXTS: Array[String] = ["", "NAME", "HINT", "HELLO", "BEATEN", "WINS"]


static func make(level: int) -> GangAi:
	match level:
		EASY:
			return AiEasy.new()
		HARD:
			return AiHard.new()
	return AiMedium.new()


## What an opponent comes as when others play these gangs already: as what he
## is, or else as a raccoon. -1 when there is no place for him.
static func animal(level: int, taken: PackedInt32Array) -> int:
	for which: int in [ANIMALS[level], Animals.RACCOON]:
		if not taken.has(which):
			return which
	return -1


## Key of the text of this kind (see TEXTS) in the language file.
static func text(level: int, kind: String = "") -> String:
	return "LEVEL_" + KEYS[level].to_upper() + ("_" + kind if kind != "" else "")


## The level a word stands for, or `otherwise`.
static func parse(word: String, otherwise: int = MEDIUM) -> int:
	var at := KEYS.find(word)
	return at if at >= 0 else otherwise
