class_name GangBar
extends Control
## Who is winning when three or four gangs play, readable without a word:
## what TugBar is for two. Every gang has a card with its count in its own
## shape, its hearts and its doctrines. The own side stands left of the
## clock, everybody else right of it, and partners hang together. Below lies
## one field per sector, filled from both ends in the order of the cards, so
## the longest colour is ahead. The leader's card is golden and wears the
## crown.
##
## The parts are drawn again only when something on them changes (see
## UiKit.layer).

const CARD := Vector2(238, 68)
const GAP := 8.0
const CLOCK := Vector2(128, 46)
## Where the cards and the row of fields begin.
const TOP := 14.0
const FIELDS := 94.0
const FIELD_TALL := 22.0
const BADGE := 31.0
## Hearts are drawn at this part of the size they have in a duel.
const HEARTS := 0.72
const NEUTRAL := Color("5b4a3a")

var clock_text: String = "15:00"
## The clock pulses red: last minute or overtime.
var clock_alarm: bool = false

## The gang of the person at this screen, or -1 when only watching.
var _own: int = 0
var _cards: Array[Card] = []
## The cards by gang.
var _of: Array[Card] = []
## How many of them stand left of the clock.
var _left := 1
var _clock_at := Vector2.ZERO
var _fields: Array[Field] = []
var _time := 0.0
var _busy_until := 0.0
var _blink := false
var _blink_step := -1
var _plate: StyleBoxFlat
var _clock_plate: StyleBoxFlat
var _clock_red: StyleBoxFlat
var _strap: StyleBoxFlat
var _field_part: Node2D
var _clock_part: Node2D
var _clock_face: Node2D


## One sector of the row: whose it is, whether it is cut off, and since when.
class Field:
	var gang: int = SimDefs.NEUTRAL
	var cut: bool = false
	var since: float = -10.0


## One gang.
class Card:
	extends Node2D

	var gang: int = 0
	var title: String = ""
	## The face on it: that of an opponent, one of AiLevels, or that of the
	## gang's boss. Usually there is none.
	var level: int = -1
	var boss: bool = false
	## The computer plays for somebody who may be back any moment.
	var gone: bool = false
	var count: int = -1
	var leads: bool = false
	var alive: bool = true
	var lives: int = 1
	var lives_total: int = 1
	var life_lost: float = -10.0
	var siege: int = 0
	var slots := PackedInt32Array([-1, -1])
	var levels := PackedInt32Array([0, 0])
	var put_in := PackedFloat32Array([-10.0, -10.0])
	var time: float = 0.0
	var back: Node2D
	var badge: Node2D
	var hearts: Node2D
	var signs: Node2D
	var paper: StyleBoxFlat
	var gold: StyleBoxFlat
	var red: StyleBoxFlat

	func _init(p_gang: int) -> void:
		gang = p_gang
		paper = UiKit.sticker(UiKit.PAPER, 14, 4, 4)
		gold = UiKit.sticker(UiKit.YELLOW, 14, 4, 4)
		red = UiKit.sticker(UiKit.RED, 11, 3, 0)
		back = UiKit.layer(self, _draw_back)
		signs = UiKit.layer(self, _draw_signs)
		hearts = UiKit.layer(self, _draw_hearts)
		hearts.scale = Vector2(HEARTS, HEARTS)
		badge = UiKit.layer(self, _draw_badge)
		badge.position = Vector2(BADGE + 2.0, CARD.y * 0.5)

	func again() -> void:
		for part: Node2D in [back, badge, hearts, signs]:
			part.queue_redraw()

	func _draw_back(part: CanvasItem) -> void:
		part.draw_style_box(gold if leads else paper, Rect2(BADGE - 6.0, 0.0, CARD.x - BADGE + 6.0, CARD.y))
		var room := CARD.x - 2.0 * BADGE - 18.0 - (34.0 if level >= 0 or boss else 0.0)
		var tall := 21
		while UiKit.text_width(title, tall) > room and tall > 11:
			tall -= 1
		UiKit.text(part, Vector2(BADGE * 2.0 + 10.0, 19.0), title, tall, Color(UiKit.INK, 1.0 if alive else 0.5), 0, HORIZONTAL_ALIGNMENT_LEFT)
		var face := Vector2(CARD.x - 20.0, 19.0)
		if level >= 0:
			OpponentArt.face(part, level, Animals.of(gang), face, 15.0)
		elif boss:
			OpponentArt.boss_face(part, Animals.of(gang), face, 15.0)
		if gone:
			OpponentArt.gone(part, face, 15.0)

	func _draw_badge(part: CanvasItem) -> void:
		UiKit.symbol(part, gang, Vector2(0, 4), BADGE, UiKit.SHADOW)
		UiKit.symbol(part, gang, Vector2.ZERO, BADGE, UiKit.INK)
		UiKit.symbol(part, gang, Vector2.ZERO, BADGE - 4.5, Palette.gang(gang) if alive else UiKit.STEEL)
		if not alive:
			UiKit.star(part, Vector2(0, -1), 14.0, 0.2, UiKit.PAPER)
			return
		var narrow := gang == 2
		UiKit.text(part, Vector2(0, 3 if narrow else -2), str(count), 25 if narrow else 30, Color.WHITE, 6)
		if leads:
			var crown := Vector2(0, -BADGE - 1.0)
			UiKit.icon(part, &"crown", crown, 14.5, UiKit.INK)
			UiKit.icon(part, &"crown", crown + Vector2(0, 0.5), 10.5, UiKit.YELLOW)

	func _draw_hearts(part: CanvasItem) -> void:
		if lives_total > 1:
			var first := Vector2(BADGE * 2.0 + 20.0, 49.0) / HEARTS
			TugBar.draw_hearts(part, first, lives_total, lives if alive else 0, time - life_lost, siege % 2 == 1)

	## The doctrines, and in a siege the seconds until a life goes instead.
	func _draw_signs(part: CanvasItem) -> void:
		if not alive:
			return
		if siege > 0:
			part.draw_style_box(red, Rect2(CARD.x - 82.0, 34.0, 74.0, 28.0))
			UiKit.icon(part, &"hourglass", Vector2(CARD.x - 64.0, 48.0), 8.5, Color.WHITE)
			UiKit.text(part, Vector2(CARD.x - 35.0, 47.0), str(siege), 21, Color.WHITE, 4)
			return
		for n in slots.size():
			var at := Vector2(CARD.x - 22.0 - 36.0 * float(slots.size() - 1 - n), 46.0)
			if slots[n] < 0:
				part.draw_circle(at, 5.0, Color(UiKit.INK, 0.25), true, -1.0, true)
				continue
			var age := (time - put_in[n]) / TugBar.SIGN_SWELLS
			var r := 12.5 * (1.0 + (0.6 * sin(age * PI) if age < 1.0 else 0.0))
			var color := Palette.gang(gang)
			if levels[n] == 0:
				color = color.lerp(UiKit.STEEL, 0.75)
			UiKit.badge(part, slots[n], gang, at, r, color)
			for k in levels[n]:
				var dot := at + Vector2((float(k) - float(levels[n] - 1) * 0.5) * 8.0, 17.0)
				part.draw_circle(dot, 3.8, UiKit.INK, true, -1.0, true)
				part.draw_circle(dot, 2.3, UiKit.YELLOW, true, -1.0, true)


func _init(world: SimWorld, own: int, watching: bool = false) -> void:
	_own = -1 if watching else own
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.INK, 14, 4, 6)
	_clock_plate = UiKit.sticker(UiKit.PAPER, 14, 4, 5)
	_clock_red = UiKit.sticker(UiKit.RED, 14, 4, 5)
	_strap = UiKit.sticker(UiKit.STEEL, 8, 4, 0)
	var count := world.gangs.size()
	# The own side first, then the others in the order they sit.
	var order: Array[int] = [own]
	for friendly: bool in [true, false]:
		for step in range(1, count):
			var g := (own + step) % count
			if world.friends(g, own) == friendly:
				order.append(g)
		if friendly:
			_left = order.size()
	_of.resize(count)
	_field_part = UiKit.layer(self, _draw_fields)
	UiKit.layer(self, _draw_links.bind(world))
	var x := 0.0
	for i in count:
		if i == _left:
			_clock_at = Vector2(x - GAP + 10.0 + CLOCK.x * 0.5, TOP + CARD.y * 0.5)
			x += CLOCK.x + 20.0 - GAP
		var card := Card.new(order[i])
		card.position = Vector2(x, TOP)
		add_child(card)
		_cards.append(card)
		_of[order[i]] = card
		x += CARD.x + GAP
	_clock_part = UiKit.layer(self, _draw_clock)
	_clock_face = UiKit.layer(self, _draw_clock_face)
	_clock_face.position = _clock_at
	custom_minimum_size = Vector2(x - GAP, FIELDS + FIELD_TALL + 8.0)
	size = custom_minimum_size
	for i in world.sectors.size():
		_fields.append(Field.new())
	if not watching:
		_of[own].title = tr("HUD_YOU")


## Who sits where, as the server says it (see NetSession.room). `me` is the
## seat of the person at this screen, or -1.
func set_seats(seats: Array, me: int) -> void:
	for g in mini(seats.size(), _of.size()):
		var seat: Dictionary = seats[g]
		_of[g].title = tr("HUD_YOU") if g == me else Nickname.of_seat(seat)
		_of[g].level = int(seat["level"]) if seat["himself"] else -1
		_of[g].boss = true
		_of[g].gone = seat["person"] and seat["computer"]
		_of[g].back.queue_redraw()


## In a match alone everybody else is the computer: one gang is that of the
## opponent, and the others are only as good as he is.
func set_opponents(level: int, his: int) -> void:
	for card in _cards:
		if card.gang == his:
			card.title = tr(AiLevels.text(level, "NAME"))
			card.level = level
		else:
			card.boss = true
			if card.gang != _own:
				card.title = tr(Animals.text(Animals.of(card.gang)))
		card.back.queue_redraw()


func title_of(gang: int) -> String:
	return _of[gang].title


## Every gang with its name, lives and sectors, the best first: the side of
## the `winner`, whoever is still in the match, then by what his side has.
func places(world: SimWorld, winner: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for card in _cards:
		var g := world.gangs[card.gang]
		var won := winner >= 0 and world.friends(g.id, winner)
		var worth := world.lives_by_side(g.id) * 1000 + world.supplied_by_side(g.id)
		out.append({
			"gang": g.id, "title": card.title, "alive": g.alive, "won": won, "sectors": g.supplied_count,
			"lives": maxi(0, world.hq_lives - g.falls) if g.alive else 0, "of": world.hq_lives,
			"worth": (worth * 100 + g.supplied_count if g.alive else -1) + (100000000 if won else 0),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["gang"] < b["gang"] if a["worth"] == b["worth"] else a["worth"] > b["worth"])
	return out


## Below the name of a gang: a sticker from it points there.
func tag_spot(gang: int) -> Vector2:
	return _of[gang].position + Vector2(CARD.x * 0.5, CARD.y - 6.0)


## Looks at the match; called with every picture.
func watch(world: SimWorld) -> void:
	var ahead := world.leader()
	for card in _cards:
		var g := world.gangs[card.gang]
		var leads := ahead != SimDefs.NEUTRAL and world.friends(ahead, g.id)
		if card.alive != g.alive or card.leads != leads:
			card.alive = g.alive
			card.leads = leads
			card.again()
		if card.count != g.supplied_count:
			card.count = g.supplied_count
			card.badge.queue_redraw()
		var lives := maxi(0, world.hq_lives - g.falls)
		if card.lives != lives or card.lives_total != world.hq_lives:
			if lives < card.lives and card.lives_total == world.hq_lives:
				card.life_lost = _time
			card.lives = lives
			card.lives_total = world.hq_lives
			card.hearts.queue_redraw()
		var siege := ceili(g.siege_left)
		if card.siege != siege:
			card.siege = siege
			card.signs.queue_redraw()
			card.hearts.queue_redraw()
		card.slots.resize(g.slots.size())
		for n in g.slots.size():
			var d := g.slots[n]
			var level := g.levels[d] if d >= 0 else 0
			if card.slots[n] != d or card.levels[n] != level:
				if card.slots[n] != d:
					card.put_in[n] = _time
				card.slots[n] = d
				card.levels[n] = level
				card.signs.queue_redraw()
	_fill(world)


## The cards left of the clock fill the row from the left, the others from
## the right; what nobody holds is left in between.
func _fill(world: SimWorld) -> void:
	var now: Array[Vector2i] = []
	now.resize(_fields.size())
	now.fill(Vector2i(SimDefs.NEUTRAL, 0))
	var from := 0
	for i in _left:
		from = _hold(now, world.gangs[_cards[i].gang], from, 1)
	from = _fields.size() - 1
	for i in range(_cards.size() - 1, _left - 1, -1):
		from = _hold(now, world.gangs[_cards[i].gang], from, -1)
	_blink = false
	for i in _fields.size():
		var f := _fields[i]
		var cut := now[i].y == 1
		_blink = _blink or cut
		if f.gang != now[i].x or f.cut != cut:
			f.gang = now[i].x
			f.cut = cut
			f.since = _time
			_busy_until = _time + 0.6
			_field_part.queue_redraw()


func _hold(now: Array[Vector2i], g: SimGang, from: int, way: int) -> int:
	for k in g.owned_count:
		if from < 0 or from >= now.size():
			break
		# Those that are cut off lie towards the middle.
		now[from] = Vector2i(g.id, int(k >= g.supplied_count))
		from += way
	return from


func set_clock(text: String, alarm: bool) -> void:
	if alarm != clock_alarm:
		clock_alarm = alarm
		_clock_part.queue_redraw()
		_clock_face.queue_redraw()
		_clock_face.scale = Vector2.ONE
	if text != clock_text:
		clock_text = text
		_clock_face.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _time < _busy_until:
		_field_part.queue_redraw()
	elif _blink:
		var step := int(_time * 20.0)
		if step != _blink_step:
			_blink_step = step
			_field_part.queue_redraw()
	var bob := sin(_time * 4.5) * 2.0
	for card in _cards:
		card.time = _time
		if _time < card.life_lost + TugBar.LIFE_BREAKS + 0.1:
			card.hearts.queue_redraw()
		if _time < maxf(card.put_in[0], card.put_in[1]) + TugBar.SIGN_SWELLS + 0.1:
			card.signs.queue_redraw()
		var y := CARD.y * 0.5 + (bob if card.leads else 0.0)
		if card.badge.position.y != y:
			card.badge.position.y = y
	if clock_alarm:
		var pulse := 1.0 + 0.07 * (0.5 + 0.5 * sin(_time * 8.0))
		_clock_face.scale = Vector2(pulse, pulse)


func _draw_fields(part: CanvasItem) -> void:
	var n := _fields.size()
	part.draw_style_box(_plate, Rect2(0.0, FIELDS - 8.0, size.x, FIELD_TALL + 16.0))
	var gap := 4.0
	var w := (size.x - 24.0 - gap * float(n - 1)) / float(n)
	var blink := 0.5 + 0.5 * sin(_time * 7.0)
	for i in n:
		var f := _fields[i]
		var col := NEUTRAL
		if f.gang >= 0:
			col = Palette.gang(f.gang)
			if f.cut:
				col = col.darkened(0.45).lerp(col, blink * 0.5)
		var age := (_time - f.since) / 0.5
		var r := Rect2(12.0 + float(i) * (w + gap), FIELDS, w, FIELD_TALL)
		if age < 1.0:
			col = col.lerp(Color.WHITE, 1.0 - age)
			r = r.grow(4.0 * sin(age * PI))
		part.draw_rect(r, col)
		part.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4.0, 4.0)), Color(1, 1, 1, 0.22))


## Partners hang together: a strap goes from one card to the next.
func _draw_links(part: CanvasItem, world: SimWorld) -> void:
	for i in _cards.size() - 1:
		if world.friends(_cards[i].gang, _cards[i + 1].gang):
			var a := _cards[i].position + Vector2(CARD.x - 30.0, CARD.y * 0.5 - 15.0)
			part.draw_style_box(_strap, Rect2(a, Vector2(GAP + 60.0, 30.0)))


func _draw_clock(part: CanvasItem) -> void:
	part.draw_style_box(_clock_red if clock_alarm else _clock_plate, Rect2(_clock_at - CLOCK * 0.5, CLOCK))


func _draw_clock_face(part: CanvasItem) -> void:
	UiKit.text(part, Vector2(0, -1), clock_text, 30, Color.WHITE if clock_alarm else UiKit.INK, 5 if clock_alarm else 0)
