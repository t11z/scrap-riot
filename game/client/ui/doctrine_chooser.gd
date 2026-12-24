class_name DoctrineChooser
extends Control
## The doctrines a slot can take, side by side over the build panel: the
## building each one comes from, what it gives at the three levels, which
## buildings of the others it beats and which beat it. The match goes on
## meanwhile: nothing here has to be read, a look at the pictures will do.

signal chosen(slot: int, doctrine: int)

const CARD := Vector2(158.0, 232.0)
const GAP := 8.0
const PAD := 14.0
const TITLE := 44.0
const TIP := 16.0


## One doctrine to take.
class Card:
	extends BuildPanel.Knob

	signal picked(doctrine: int)

	enum { FREE, LOCKED, HAVE }

	var doctrine: int = 0
	var gang: int = 0
	## The doctrines of this match. It names no others.
	var known: Array[int] = []
	var state := FREE
	## Levels it would have now.
	var strength := 0
	## The doctrines the others play, each with the gangs that do.
	var others: Dictionary[int, PackedInt32Array] = {}
	var building: Texture2D
	var troops: Array[Texture2D] = []
	var _art: Node2D
	var _shown: Array = []
	var _was_over := false

	func _init() -> void:
		super._init(CARD, CARD * 0.5)
		_art = UiKit.layer(body, _draw_card)

	func _clicked() -> void:
		UiKit.sound(&"pick" if state == FREE else &"deny")
		if state == FREE:
			picked.emit(doctrine)

	func _process(delta: float) -> void:
		super._process(delta)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if state == FREE else Control.CURSOR_ARROW
		var now := [state, strength, others, is_over]
		if now != _shown:
			_shown = now
			_art.queue_redraw()
		if is_over and not _was_over and state == FREE:
			UiKit.sound(&"open")
		_was_over = is_over

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and _art != null:
			_art.queue_redraw()

	func _draw_card(part: CanvasItem) -> void:
		var box := Rect2(-size * 0.5, size)
		var free := state == FREE
		var played := PackedInt32Array()
		for d in others:
			for g in others[d]:
				played.append(d)
		var versus := DoctrineLook.against(doctrine, played)
		var fill := UiKit.PAPER if free else UiKit.PAPER_SHADE
		if free and is_over:
			fill = UiKit.YELLOW.lerp(Color.WHITE, 0.35)
		part.draw_style_box(UiKit.sticker(fill, 18, 4, 5 if free else 0), box)
		var ink := Color(UiKit.INK, 1.0 if free else 0.55)
		var top := box.position.y
		UiKit.text(part, Vector2(0, top + 22.0), tr(DoctrineLook.NAMES[doctrine]), 24, ink, 0)
		var tint := Color.WHITE if free else Color(0.62, 0.58, 0.54, 0.75)
		if building != null:
			part.draw_texture_rect(building, Rect2(-47, top + 32.0, 94, 94), false, tint)
		# What it gives, from left to right by level.
		for i in 3:
			var at := Vector2(-48.0 + 48.0 * float(i), top + 145.0)
			var on := strength > i
			var ground := Palette.gang(gang).lerp(Color.WHITE, 0.55) if on and free else UiKit.PAPER_SHADE.darkened(0.06)
			if i < 2:
				UiKit.disc(part, at, 20.0, ground, 3.0, 2.0)
				if troops[i] != null:
					part.draw_texture_rect(troops[i], Rect2(at - Vector2(27, 30), Vector2(54, 54)), false, tint if on else Color(0.35, 0.32, 0.29, 0.6))
			else:
				var plate := BuildPanel.AbilityButton._plate(22.5)
				var inner := BuildPanel.AbilityButton._plate(19.0)
				for k in plate.size():
					plate[k] += at
					inner[k] += at
				part.draw_colored_polygon(plate, UiKit.INK)
				part.draw_colored_polygon(inner, UiKit.YELLOW if on and free else ground)
				UiKit.icon(part, DoctrineLook.SIGNS[doctrine], at, 11.0, Color(UiKit.INK, 1.0 if on else 0.45))
		# Whom it beats and who beats it. Those the others play stand out.
		_wheel(part, Vector2(-36.0, top + 184.0), DoctrineLook.beats(doctrine, known), true)
		_wheel(part, Vector2(36.0, top + 184.0), DoctrineLook.beaten_by(doctrine, known), false)
		var foot := ""
		var tone := ink
		match state:
			HAVE:
				foot = tr("CHOOSE_HAVE")
			LOCKED:
				foot = tr("CHOOSE_NEEDS") % tr(DoctrineLook.BUILDINGS[doctrine])
			_:
				if versus > 0:
					foot = tr("CHOOSE_GOOD")
					tone = TroopCard.GOOD.darkened(0.15)
				elif versus < 0:
					foot = tr("CHOOSE_BAD")
					tone = TroopCard.BAD.darkened(0.1)
		if foot != "":
			var letters := 16
			while UiKit.text_width(foot, letters) > size.x - 14.0:
				letters -= 1
			UiKit.text(part, Vector2(0, box.end.y - 17.0), foot, letters, tone, 0)
		if state == LOCKED:
			UiKit.disc(part, Vector2(0, top + 80.0), 19.0, UiKit.INK, 0.0, 0.0)
			UiKit.icon(part, &"lock", Vector2(0, top + 79.0), 12.0, UiKit.PAPER)

	func _wheel(part: CanvasItem, at: Vector2, which: Array[int], good: bool) -> void:
		var tone := TroopCard.GOOD if good else TroopCard.BAD
		var back := StyleBoxFlat.new()
		back.bg_color = Color(tone, 0.18)
		back.set_corner_radius_all(12)
		part.draw_style_box(back, Rect2(at - Vector2(33, 14), Vector2(66, 28)))
		UiKit.icon(part, &"up" if good else &"down", at - Vector2(23, 0), 6.5, tone)
		for i in which.size():
			var spot := at + Vector2((-3.0 if which.size() > 1 else 9.0) + 23.0 * float(i), 0)
			if others.has(which[i]):
				_disc_of(part, spot, 12.5, others[which[i]])
			UiKit.building(part, which[i], spot, 9.0, Color(UiKit.INK, 1.0 if state == FREE else 0.6))


	## A disc in the colour of a gang, or a slice for each if there are more.
	func _disc_of(part: CanvasItem, at: Vector2, r: float, gangs: PackedInt32Array) -> void:
		UiKit.disc(part, at, r, Palette.gang(gangs[0]), 2.5, 0.0)
		for k in range(1, gangs.size()):
			var slice := PackedVector2Array([at])
			for step in 13:
				slice.append(at + Vector2.from_angle((float(k) + float(step) / 12.0) / float(gangs.size()) * TAU - PI * 0.5) * (r - 1.2))
			part.draw_colored_polygon(slice, Palette.gang(gangs[k]))


var gang: int = 0
## The slot it is open for, or -1.
var slot: int = -1
var _cards: Array[Card] = []
var _plate: StyleBoxFlat
var _sheet: Node2D
var _title := ""
var _hourglass := false
var _tail := 0.0
var _age := 0.0


func setup(p_gang: int, world: SimWorld, studio: IconStudio) -> void:
	gang = p_gang
	var wide := float(world.doctrines.size()) * (CARD.x + GAP) - GAP
	size = Vector2(maxf(BuildPanel.width(world.slot_count), wide + PAD * 2.0), TITLE + CARD.y + PAD + TIP)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_plate = UiKit.sticker(UiKit.PAPER.lerp(UiKit.YELLOW, 0.22), 24, 4, 6)
	_sheet = UiKit.layer(self, _draw_sheet)
	for i in world.doctrines.size():
		var d := world.doctrines[i]
		var c := Card.new()
		c.doctrine = d
		c.known = world.doctrines
		c.gang = gang
		c.building = studio.building_icon(BuildingView.MODELS[d], gang)
		for kind in DoctrineLook.kinds(d):
			c.troops.append(studio.unit_icon(kind, gang))
		c.position = Vector2((size.x - wide) * 0.5 + float(i) * (CARD.x + GAP), TITLE)
		c.picked.connect(func(doctrine: int) -> void: chosen.emit(slot, doctrine))
		add_child(c)
		_cards.append(c)
	visible = false


## Opens for a slot. `tail` is where the middle of its tile is.
func open(p_slot: int, tail: float) -> void:
	slot = p_slot
	_tail = tail
	_age = 0.0
	visible = true
	_sheet.queue_redraw()


func close() -> void:
	slot = -1
	visible = false


## Reads the state of the match. Called every frame.
func show_choice(world: SimWorld, g: SimGang) -> void:
	if slot < 0:
		return
	var others: Dictionary[int, PackedInt32Array] = {}
	for o in world.gangs:
		if o.alive and not world.friends(o.id, g.id):
			for d in o.slots:
				if d >= 0:
					var who: PackedInt32Array = others.get(d, PackedInt32Array())
					who.append(o.id)
					others[d] = who
	for c in _cards:
		c.state = Card.HAVE if g.slots.has(c.doctrine) else (Card.FREE if world.doctrine_available(g, c.doctrine) else Card.LOCKED)
		c.strength = world.strength(g, c.doctrine)
		c.others = others
	_hourglass = g.slots[slot] >= 0
	var title := "CHOOSE_CHANGE" if _hourglass else ("CHOOSE_FIRST" if g.slots.count(SimDefs.DOCTRINE_NONE) == g.slots.size() else "CHOOSE_SECOND")
	if title != _title:
		_title = title
		_sheet.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _sheet != null:
		_sheet.queue_redraw()


func _process(delta: float) -> void:
	if not visible or _age >= 0.3:
		return
	_age += delta
	var t := clampf(_age / 0.22, 0.0, 1.0)
	pivot_offset = Vector2(_tail, size.y)
	scale = Vector2.ONE * (0.7 + 0.3 * t + 0.08 * sin(t * PI))


func _draw_sheet(part: CanvasItem) -> void:
	var r := Rect2(Vector2.ZERO, size - Vector2(0, TIP))
	part.draw_colored_polygon(PackedVector2Array([Vector2(_tail - 22.0, r.end.y - 4.0), Vector2(_tail + 22.0, r.end.y - 4.0), Vector2(_tail, size.y + 2.0)]), UiKit.INK)
	part.draw_style_box(_plate, r)
	part.draw_colored_polygon(PackedVector2Array([Vector2(_tail - 15.0, r.end.y - 5.0), Vector2(_tail + 15.0, r.end.y - 5.0), Vector2(_tail, size.y - 6.0)]), _plate.bg_color)
	if _title == "":
		return
	var text := tr(_title)
	if _hourglass:
		text = text % int(SimDefs.SLOT_SWITCH_LOCK)
	var middle := size.x * 0.5 + (16.0 if _hourglass else 0.0)
	var tall := 26
	while UiKit.text_width(text, tall) > size.x - 84.0 and tall > 14:
		tall -= 1
	UiKit.text(part, Vector2(middle, 22.0), text, tall, UiKit.INK, 0)
	if _hourglass:
		UiKit.icon(part, &"hourglass", Vector2(middle - UiKit.text_width(text, tall) * 0.5 - 22.0, 22.0), 12.0, UiKit.INK)
