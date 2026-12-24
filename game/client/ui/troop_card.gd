class_name TroopCard
extends Control
## What a kind of troop is good for, at a glance: its name and, as pictures,
## the kinds it beats and those that beat it. It comes up almost at once
## over the build buttons, the picked troops and every troop in the yard,
## one's own and the others'. Doctrines get the same card with the signs of
## their buildings, and abilities one with a line about them.

## Seconds the mouse rests on something before its card comes up. In the
## yard a little longer, so that nothing flickers while the mouse crosses it.
const WAIT_PANEL := 0.06
const WAIT_YARD := 0.2
## A card that has just been up is followed by the next one at once.
const LINGER := 0.35
const WIDTH := 372.0
const PAD := 16.0
const CELL := Vector2(164.0, 158.0)
## Distance to whatever the card belongs to, and to the edges of the screen.
const GAP := 14.0
const EDGE := 12.0
## In the yard the card is smaller: there it stands in the middle of things.
const YARD_SCALE := 0.74
const GOOD := Color("2f9e44")
const BAD := Color("d9383a")


## Everything a card shows.
class Sheet:
	## A kind of troop, or a doctrine, or neither.
	var kind := -1
	var doctrine := -1
	var gang := 0
	var title := ""
	## The sign in front of the name; without one it is that of the gang.
	var sign: StringName = &""
	var hint := ""
	## What is missing before it can be used, and what a click does.
	var missing := ""
	var click := ""

	func same(o: Sheet) -> bool:
		return o != null and kind == o.kind and doctrine == o.doctrine and gang == o.gang and title == o.title and hint == o.hint and missing == o.missing and click == o.click


var _studio: IconStudio
## The kinds this match knows. A card names no others.
var _known: Array[int] = []
var _doctrines: Array[int] = []
var _ours: int = 0
var _theirs: int = 1
var _plate: StyleBoxFlat
var _sheet: Sheet = null
var _rest := 0.0
var _since_up := 10.0
var _up := false


func setup(gang: int, rival: int, studio: IconStudio, world: SimWorld) -> void:
	_ours = gang
	_theirs = rival
	_studio = studio
	# All pictures now, not in the middle of a fight.
	_known = SimDefs.kinds_in_play(world.doctrines)
	_doctrines = world.doctrines
	for kind in _known:
		_studio.unit_icon(kind, _ours)
		_studio.unit_icon(kind, _theirs)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiKit.sticker(UiKit.PAPER, 20, 4, 7)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_sheet = null
		queue_redraw()


## The mouse is on nothing that has a card. Called every frame, like `over`.
func off(delta: float) -> void:
	_rest = 0.0
	_since_up += delta
	_sheet = null
	if _up:
		_up = false
		visible = false


## The mouse is on a troop of this kind and gang. `box` is what the card
## stands beside: above it for the panels, to the right of it in the yard.
func over(delta: float, kind: int, gang: int, box: Rect2, in_yard: bool, missing: String = "", click: String = "") -> void:
	var s := Sheet.new()
	s.kind = kind
	s.gang = gang
	s.title = DoctrineLook.unit_name(kind)
	if not in_yard and gang == _ours:
		s.hint = tr(String(SimDefs.unit(kind).name_key) + "_HINT")
	s.missing = missing
	s.click = click
	show_sheet(delta, s, box, in_yard)


func show_sheet(delta: float, s: Sheet, box: Rect2, in_yard: bool = false) -> void:
	if not s.same(_sheet):
		_sheet = s
		size = Vector2(WIDTH, _height())
		queue_redraw()
	_rest += delta
	if not _up:
		_since_up += delta
		if _rest < (WAIT_YARD if in_yard else WAIT_PANEL) and _since_up > LINGER:
			return
		_up = true
		visible = true
	_since_up = 0.0
	scale = Vector2.ONE * (YARD_SCALE if in_yard else 1.0)
	var room := get_parent_area_size()
	var own := size * scale
	var at := Vector2(box.get_center().x - own.x * 0.5, box.position.y - own.y - GAP)
	if in_yard:
		at = Vector2(box.end.x + GAP, box.get_center().y - own.y * 0.5)
		if at.x + own.x > room.x - EDGE:
			at.x = box.position.x - own.x - GAP
	position = Vector2(clampf(at.x, EDGE, room.x - own.x - EDGE), clampf(at.y, EDGE, room.y - own.y - EDGE)).round()


func _lines(text: String) -> PackedStringArray:
	return wrap_text(text, 19, WIDTH - PAD * 2.0)


func _height() -> float:
	var h := 54.0
	if _sheet.hint != "":
		h += float(_lines(_sheet.hint).size()) * 24.0 + 8.0
	for line: String in [_sheet.missing, _sheet.click]:
		if line != "":
			h += float(wrap_text(line, 18, WIDTH - PAD * 2.0 - 27.0).size()) * 22.0 + 10.0
	if _sheet.doctrine >= 0 or _sheet.kind >= 0 and not (_beats(_sheet.kind).is_empty() and _beaten_by(_sheet.kind).is_empty()):
		h += CELL.y + PAD
	return h


## The kinds one is good against, or at least makes life hard for.
func _beats(kind: int) -> Array[int]:
	var d := SimDefs.unit(kind)
	return _of_this_match(d.hampers if d.strong.is_empty() else d.strong)


func _beaten_by(kind: int) -> Array[int]:
	return _of_this_match(SimDefs.beaten_by(kind))


func _of_this_match(kinds: Array[int]) -> Array[int]:
	return kinds.filter(func(k: int) -> bool: return k in _known)


## Breaks a line into lines that fit.
static func wrap_text(s: String, text_size: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" ", false):
		var longer := word if line == "" else line + " " + word
		if line != "" and UiKit.text_width(longer, text_size) > width:
			out.append(line)
			line = word
		else:
			line = longer
	if line != "":
		out.append(line)
	return out


func _draw() -> void:
	if _sheet == null:
		return
	var s := _sheet
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	var color := Palette.gang(s.gang)
	if s.doctrine >= 0:
		UiKit.building(self, s.doctrine, Vector2(PAD + 14.0, 30.0), 14.0, UiKit.INK)
	elif s.sign != &"":
		UiKit.icon(self, s.sign, Vector2(PAD + 14.0, 30.0), 13.0, UiKit.INK)
	else:
		# Whose troop it is: the sign of its gang in front of the name.
		UiKit.symbol(self, s.gang, Vector2(PAD + 14.0, 31.0), 12.0, color)
	var big := 29
	while UiKit.text_width(s.title, big) > WIDTH - PAD * 2.0 - 40.0:
		big -= 1
	UiKit.text(self, Vector2(PAD + 36.0, 30.0), s.title, big, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	var y := 54.0
	if s.hint != "":
		for line in _lines(s.hint):
			UiKit.text(self, Vector2(PAD + 2.0, y + 11.0), line, 19, Color("5b4a3a"), 0, HORIZONTAL_ALIGNMENT_LEFT)
			y += 24.0
		y += 8.0
	for part: Array in [[&"lock", s.missing], [&"mouse_left", s.click]]:
		if part[1] == "":
			continue
		UiKit.icon(self, part[0], Vector2(PAD + 10.0, y + 11.0), 10.0, UiKit.INK)
		for line in wrap_text(part[1], 18, WIDTH - PAD * 2.0 - 27.0):
			UiKit.text(self, Vector2(PAD + 27.0, y + 11.0), line, 18, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
			y += 22.0
		y += 10.0
	var left := Rect2(Vector2(PAD, y), CELL)
	var right := Rect2(Vector2(WIDTH - PAD - CELL.x, y), CELL)
	var other := _theirs if s.gang == _ours else _ours
	if s.kind >= 0:
		if y + CELL.y > size.y:
			return
		_cell(left, "CARD_HELPS" if SimDefs.unit(s.kind).strong.is_empty() else "CARD_STRONG", _beats(s.kind), other, true, false)
		_cell(right, "CARD_WEAK", _beaten_by(s.kind), other, false, false)
	elif s.doctrine >= 0:
		_cell(left, "CARD_STRONG", DoctrineLook.beats(s.doctrine, _doctrines), other, true, true)
		_cell(right, "CARD_WEAK", DoctrineLook.beaten_by(s.doctrine, _doctrines), other, false, true)


## One half of the card: whom it beats, or who beats it. `which` are kinds
## of troops, or doctrines.
func _cell(r: Rect2, title: String, which: Array[int], other: int, good: bool, doctrines: bool) -> void:
	var tone := GOOD if good else BAD
	var back := StyleBoxFlat.new()
	back.bg_color = Color(tone, 0.16)
	back.set_corner_radius_all(14)
	draw_style_box(back, r)
	UiKit.text(self, Vector2(r.get_center().x, r.position.y + 18.0), tr(title), 20, tone.darkened(0.25), 0)
	var n := which.size()
	if n == 0:
		return
	# One is large, two stand side by side, and three form two rows.
	var disc := 41.0 if n == 1 else (31.0 if n == 2 else 23.0)
	var letters := 19 if n == 1 else (15 if n == 2 else 13)
	for i in n:
		var c := Vector2(r.get_center().x, r.position.y + (78.0 if n == 1 else 76.0))
		var room := r.size.x - 8.0
		if n == 2 or n == 3 and i > 0:
			c.x += (float(i - (n - 2)) - 0.5) * r.size.x * 0.5
			room = r.size.x * 0.5 - 4.0
		if n == 3:
			c.y = r.position.y + (58.0 if i == 0 else 114.0)
			if i == 0:
				c.x -= 24.0
		draw_circle(c, disc + 4.0, UiKit.INK, true, -1.0, true)
		draw_circle(c, disc + 2.5, tone, true, -1.0, true)
		draw_circle(c, disc - 1.5, Palette.gang(other).lerp(Color.WHITE, 0.62), true, -1.0, true)
		if doctrines:
			UiKit.building(self, which[i], c, disc * 0.62, UiKit.INK)
		else:
			var half := disc * 1.27
			draw_texture_rect(_studio.unit_icon(which[i], other), Rect2(c - Vector2(half, half * 1.14), Vector2(half, half) * 2.0), false)
		# An arrow up or down, for eyes that do not tell green from red.
		var a := c + Vector2(disc * 0.80, disc * 0.68)
		var small := 12.0 if n == 1 else 9.0
		UiKit.disc(self, a, small, tone, 3.0, 0.0)
		UiKit.icon(self, &"up" if good else &"down", a, small * 0.62, Color.WHITE)
		var name := tr(DoctrineLook.NAMES[which[i]]) if doctrines else DoctrineLook.unit_name(which[i], n > 1)
		if n == 3 and i == 0:
			UiKit.text(self, c + Vector2(disc + 9.0, -7.0), name, letters, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
			continue
		var size_here := letters
		while UiKit.text_width(name, size_here) > room and size_here > 10:
			size_here -= 1
		UiKit.text(self, Vector2(c.x, r.end.y - 17.0 if n < 3 else r.end.y - 11.0), name, size_here, UiKit.INK, 0)
