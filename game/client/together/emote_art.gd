class_name EmoteArt
extends RefCounted
## The stickers people and computers send instead of words: a sheet for every
## animal, with the same eight on it. They are cut from painted sheets by
## tools/cut_emotes.gd; NetProtocol says how many there are.

const COLUMNS := 4
const CELL := 320.0

static var _sheets := {}


static func path(animal: int) -> String:
	return "res://assets/ui/emotes%s.png" % ("" if animal == Animals.RACCOON else "_" + Animals.NAMES[animal])


## Loaded when somebody asks for it first: most matches are between two gangs.
static func sheet(animal: int) -> Texture2D:
	if not _sheets.has(animal):
		_sheets[animal] = load(path(animal))
	return _sheets[animal]


## Draws a sticker of this animal around `at`, `side` high.
static func draw(ci: CanvasItem, animal: int, id: int, at: Vector2, side: float, strength: float = 1.0) -> void:
	var cell := Rect2(Vector2(id % COLUMNS, id / COLUMNS) * CELL, Vector2(CELL, CELL))
	ci.draw_texture_rect_region(sheet(animal), Rect2(at - Vector2(side, side) * 0.5, Vector2(side, side)), cell, Color(1, 1, 1, strength))


static func key(id: int) -> String:
	return "EMOTE_%d" % id
