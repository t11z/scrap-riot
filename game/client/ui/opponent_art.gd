class_name OpponentArt
extends RefCounted
## The painted portraits: of the computer's opponents (see AiLevels), of the
## bosses of the four gangs (see Animals) and of the coach. Also the colour
## that says how hard an opponent is, and where in a portrait the head is.
##
## Every opponent belongs to a gang. When the person at this screen plays that
## very gang, he comes as a raccoon instead.

const COLORS: Array[Color] = [UiKit.GREEN, UiKit.YELLOW, UiKit.RED]
const COACH_COLOR := Color("2f8f8b")
## The portraits there are, by the end of their file names, each with the
## middle of the head and its size: in parts of the portrait's height, counted
## from the upper left corner.
const HEADS := {
	"easy": Vector3(0.445, 0.29, 0.29),
	"easy_beaten": Vector3(0.45, 0.27, 0.29),
	"easy_rat": Vector3(0.42, 0.29, 0.285),
	"easy_rat_beaten": Vector3(0.42, 0.27, 0.285),
	"medium": Vector3(0.43, 0.245, 0.235),
	"medium_beaten": Vector3(0.27, 0.28, 0.235),
	"medium_opossum": Vector3(0.385, 0.225, 0.22),
	"medium_opossum_beaten": Vector3(0.24, 0.29, 0.22),
	"hard": Vector3(0.50, 0.27, 0.235),
	"hard_beaten": Vector3(0.49, 0.29, 0.235),
	"hard_crow": Vector3(0.50, 0.25, 0.235),
	"hard_crow_beaten": Vector3(0.50, 0.28, 0.235),
	"boss_raccoon": Vector3(0.475, 0.25, 0.245),
	"boss_crow": Vector3(0.385, 0.265, 0.22),
	"boss_rat": Vector3(0.46, 0.25, 0.25),
	"boss_opossum": Vector3(0.42, 0.25, 0.235),
	"coach": Vector3(0.44, 0.33, 0.30),
	# When something has worked.
	"coach_proud": Vector3(0.44, 0.33, 0.30),
}

static var _kept := {}


static func picture(name: String) -> Texture2D:
	if not _kept.has(name):
		_kept[name] = load("res://assets/ui/portrait_%s.png" % name)
	return _kept[name]


## Reads what the choice of the opponent shows, while there is time for it.
static func keep_ready() -> void:
	for level in AiLevels.COUNT:
		picture(of(level, animal(level, GameSettings.animal)))
	for which in Animals.COUNT:
		picture(boss_of(which))
	picture("coach")


## What an opponent comes as when the person plays `mine`.
static func animal(level: int, mine: int) -> int:
	return AiLevels.animal(level, [mine])


## The portrait of an opponent, also after he has lost. He is painted as what
## he is and as a raccoon.
static func of(level: int, as_animal: int, beaten: bool = false) -> String:
	var name := AiLevels.KEYS[level]
	if as_animal != Animals.RACCOON:
		name += "_" + Animals.NAMES[AiLevels.ANIMALS[level]]
	return name + ("_beaten" if beaten else "")


static func boss_of(which: int) -> String:
	return "boss_" + Animals.NAMES[which]


## Draws a portrait `height` tall, standing on `foot`: the middle of its lower
## edge.
static func stand(ci: CanvasItem, name: String, foot: Vector2, height: float) -> void:
	var tex := picture(name)
	var w := height * float(tex.get_width()) / float(tex.get_height())
	ci.draw_texture_rect(tex, Rect2(foot - Vector2(w * 0.5, height), Vector2(w, height)), false)


## Draws the coach the same way. She calls to the left.
static func coach(ci: CanvasItem, foot: Vector2, height: float, proud: bool) -> void:
	ci.draw_set_transform(foot, 0.0, Vector2(-1.0, 1.0))
	stand(ci, "coach_proud" if proud else "coach", Vector2.ZERO, height)
	ci.draw_set_transform(Vector2.ZERO)


## Where the head of a portrait is when it stands on the origin.
static func head(name: String, height: float) -> Vector2:
	var tex := picture(name)
	var w := height * float(tex.get_width()) / float(tex.get_height())
	var at: Vector3 = HEADS[name]
	return Vector2(at.x * height - w * 0.5, (at.y - 1.0) * height)


## An opponent's name on a plate, a little askew. It goes in front of his
## feet, where the portrait is cut off.
static func name_plate(ci: CanvasItem, level: int, at: Vector2, font_size: int, turn: float) -> void:
	var name := ci.tr(AiLevels.text(level, "NAME"))
	var s := Vector2(UiKit.text_width(name, font_size) + float(font_size) * 1.5, float(font_size) * 1.7)
	ci.draw_set_transform(at, turn)
	ci.draw_style_box(UiKit.sticker(COLORS[level], 12, 4, 5), Rect2(s * -0.5, s))
	UiKit.text(ci, Vector2(0, -1), name, font_size, UiKit.INK, 0)
	ci.draw_set_transform(Vector2.ZERO)


## Draws the head of an opponent in a round frame.
static func face(ci: CanvasItem, level: int, as_animal: int, at: Vector2, r: float) -> void:
	_head(ci, of(level, as_animal), COLORS[level], at, r)


static func boss_face(ci: CanvasItem, which: int, at: Vector2, r: float) -> void:
	_head(ci, boss_of(which), Palette.GANGS[which], at, r)


## Lies over the face of somebody who is gone for a moment, while the computer
## plays for him.
static func gone(ci: CanvasItem, at: Vector2, r: float) -> void:
	ci.draw_circle(at, r, Color(UiKit.INK, 0.6), true, -1.0, true)
	UiKit.icon(ci, &"hourglass", at, r * 0.58, UiKit.PAPER)


static func coach_face(ci: CanvasItem, at: Vector2, r: float) -> void:
	_head(ci, "coach", COACH_COLOR, at, r)


static func _head(ci: CanvasItem, name: String, color: Color, at: Vector2, r: float) -> void:
	var tex := picture(name)
	var middle: Vector3 = HEADS[name]
	UiKit.disc(ci, at, r, color, 4.0, 4.0)
	var wide := float(tex.get_width()) / float(tex.get_height())
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var dir := Vector2.from_angle(TAU * float(i) / 40.0)
		points.append(at + dir * (r - 2.0))
		var p := Vector2(middle.x, middle.y) + dir * middle.z
		uvs.append(Vector2(p.x / wide, p.y))
	ci.draw_colored_polygon(points, Color.WHITE, uvs, tex)
	ci.draw_arc(at, r, 0.0, TAU, 48, UiKit.INK, 4.0, true)


## Three nuts, as many of them filled as the opponent is hard.
static func nuts(ci: CanvasItem, level: int, at: Vector2, r: float, color: Color) -> void:
	for i in AiLevels.COUNT:
		var c := at + Vector2((float(i) - 0.5 * float(AiLevels.COUNT - 1)) * r * 2.35, 0.0)
		UiKit.icon(ci, &"nut" if i <= level else &"nut_empty", c, r, color)
