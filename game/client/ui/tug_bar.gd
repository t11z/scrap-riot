class_name TugBar
extends Control
## Who is winning, readable without a word: one field per sector, filled
## from the left in the colour of one gang and from the right in the colour
## of the other. Each gang's count sits in its own shape, the leader wears
## the crown, and the clock hangs below. When it is lives that put him
## ahead, his hearts lie on gold. In a siege the seconds until the next life
## goes stand beside the hearts. Between hearts and clock hang the signs of
## the doctrines of each side, with a dot for every level.
##
## The bar is made of parts (see UiKit.layer): the plate stands still, the
## fields are drawn again when a sector changes hands, the badge of the
## leader bobs and the clock pulses by being moved and scaled, not redrawn.

const FIELD_NEUTRAL := 0
const FIELD_LEFT := 1
const FIELD_LEFT_CUT := 2
const FIELD_RIGHT := 3
const FIELD_RIGHT_CUT := 4

const BADGE := 38.0
const MIDDLE := 46.0
const CLOCK_WIDTH := 128.0
## Room one heart takes on the plate below a badge.
const HEART := 27.0
## Seconds a lost heart takes to break.
const LIFE_BREAKS := 0.9
## Seconds the count of a siege swells for each of its last beats.
const BEAT := 0.45
## The signs of the doctrines: size, where the first one hangs, and how far
## the second one is from it. A new one swells for a moment.
const SIGN := 16.0
const SIGN_FIRST := 126.0
const SIGN_STEP := 44.0
const SIGN_SWELLS := 0.7

var left_gang: int = 0
var right_gang: int = 1
var clock_text: String = "15:00"
## The clock pulses red: last minute or overtime.
var clock_alarm: bool = false
## Tags at the two ends: "you" on the left with the boss of the own gang, the
## opponent on the right, one of AiLevels. Without an opponent there are none.
var opponent: int = -1:
	set(v):
		opponent = v
		_tags.queue_redraw()

## In a match with others the name of who plays on the right. His face is that
## of the gang's boss, unless the opponent plays there himself.
var other_name: String = "":
	set(v):
		if other_name != v:
			other_name = v
			_tags.queue_redraw()
## The computer plays for him, who may be back any moment.
var other_gone: bool = false:
	set(v):
		if other_gone != v:
			other_gone = v
			_tags.queue_redraw()

## Lives of the headquarters, shown only if there is more than one.
var _lives_total := 1
var _lives := PackedInt32Array([1, 1])
var _life_lost := PackedFloat32Array([-10.0, -10.0])
## Whole seconds until a siege costs a life, for each side; 0 without one.
var _siege := PackedInt32Array([0, 0])
var _siege_beat := PackedFloat32Array([-10.0, -10.0])
var _life_part: Node2D
## Doctrines and their levels, two for the left side and two for the right,
## and when each was put in.
var _doctrines := PackedInt32Array([-1, -1, -1, -1])
var _levels := PackedInt32Array([0, 0, 0, 0])
var _put_in := PackedFloat32Array([-10.0, -10.0, -10.0, -10.0])
## Slots a headquarters has.
var _slots := 2
var _doctrine_part: Node2D
var _fields := PackedInt32Array()
var _changed := PackedFloat32Array()
var _left := 0
var _right := 0
## 1 while the left side would win, -1 for the right one, 0 on a tie.
var _lead := 0
var _time := 0.0
var _busy_until := 0.0
var _blink := false
var _blink_step := -1
var _plate: StyleBoxFlat
var _clock_plate: StyleBoxFlat
var _clock_red: StyleBoxFlat
var _tag: StyleBoxFlat
var _tag_gold: StyleBoxFlat
var _tag_red: StyleBoxFlat
var _tags: Node2D
var _field_part: Node2D
var _badge_left: Node2D
var _badge_right: Node2D
var _clock_part: Node2D
var _clock_face: Node2D


func _init() -> void:
	custom_minimum_size = Vector2(660, 124)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiKit.sticker(UiKit.INK, 14, 4, 6)
	_clock_plate = UiKit.sticker(UiKit.PAPER, 14, 4, 5)
	_clock_red = UiKit.sticker(UiKit.RED, 14, 4, 5)
	_tag = UiKit.sticker(UiKit.PAPER, 13, 4, 4)
	_tag_gold = UiKit.sticker(UiKit.YELLOW, 13, 4, 4)
	_tag_red = UiKit.sticker(UiKit.RED, 13, 4, 4)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tags = UiKit.layer(self, _draw_tags)
	_life_part = UiKit.layer(self, _draw_lives)
	_doctrine_part = UiKit.layer(self, _draw_doctrines)
	_field_part = UiKit.layer(self, _draw_fields)
	_badge_left = UiKit.layer(self, _draw_badge.bind(true))
	_badge_left.position = Vector2(BADGE + 2.0, MIDDLE)
	_badge_right = UiKit.layer(self, _draw_badge.bind(false))
	_badge_right.position = Vector2(size.x - BADGE - 2.0, MIDDLE)
	_clock_part = UiKit.layer(self, _draw_clock)
	_clock_face = UiKit.layer(self, _draw_clock_face)
	_clock_face.position = Vector2(size.x * 0.5, MIDDLE + 28.0 + 22.0 - 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _tags != null:
		_tags.queue_redraw()


## Sets what each gang holds: sectors that count, and sectors that are cut
## off from the headquarters.
func set_counts(total: int, left_held: int, left_cut: int, right_held: int, right_cut: int) -> void:
	if _fields.size() != total:
		_fields.resize(total)
		_changed.resize(total)
		_changed.fill(-10.0)
		queue_redraw()
		_field_part.queue_redraw()
	var blink := false
	for i in total:
		var state := FIELD_NEUTRAL
		if i < left_held:
			state = FIELD_LEFT
		elif i < left_held + left_cut:
			state = FIELD_LEFT_CUT
		elif i >= total - right_held:
			state = FIELD_RIGHT
		elif i >= total - right_held - right_cut:
			state = FIELD_RIGHT_CUT
		if state == FIELD_LEFT_CUT or state == FIELD_RIGHT_CUT:
			blink = true
		if _fields[i] != state:
			_fields[i] = state
			_changed[i] = _time
			_busy_until = _time + 0.6
			_field_part.queue_redraw()
	_blink = blink
	if left_held != _left or right_held != _right:
		_left = left_held
		_right = right_held
		_badge_left.queue_redraw()
		_badge_right.queue_redraw()


## Sets how often each headquarters can still be overrun.
func set_lives(total: int, left: int, right: int) -> void:
	if total == _lives_total and left == _lives[0] and right == _lives[1]:
		return
	for i in 2:
		var now := left if i == 0 else right
		if now < _lives[i] and total == _lives_total:
			_life_lost[i] = _time
		_lives[i] = now
	_lives_total = total
	_life_part.queue_redraw()


## Sets what a side plays.
func set_doctrines(left: bool, slots: PackedInt32Array, levels: PackedInt32Array) -> void:
	_slots = slots.size()
	for n in _slots:
		var i := n if left else n + 2
		var d := slots[n]
		var level := levels[d] if d >= 0 else 0
		if d == _doctrines[i] and level == _levels[i]:
			continue
		if d != _doctrines[i]:
			_put_in[i] = _time
		_doctrines[i] = d
		_levels[i] = level
		_doctrine_part.queue_redraw()


## Sets how many seconds each side has left in a siege, 0 for none.
func set_sieges(left: int, right: int) -> void:
	if left == _siege[0] and right == _siege[1]:
		return
	for i in 2:
		var now := left if i == 0 else right
		if now > 0 and now != _siege[i] and (now <= MatchScene.SIEGE_COUNT or _siege[i] == 0):
			_siege_beat[i] = _time
		_siege[i] = now
	_life_part.queue_redraw()


## Sets which side would win if the time ran out now: 1 left, -1 right, 0
## nobody.
func set_lead(lead: int) -> void:
	if lead == _lead:
		return
	_lead = lead
	_life_part.queue_redraw()
	_badge_left.queue_redraw()
	_badge_right.queue_redraw()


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
		# A field that has just changed hands flashes and swells.
		_field_part.queue_redraw()
	elif _blink:
		# Fields that are cut off blink, in twenty steps a second.
		var step := int(_time * 20.0)
		if step != _blink_step:
			_blink_step = step
			_field_part.queue_redraw()
	if _time < maxf(maxf(_life_lost[0], _life_lost[1]) + LIFE_BREAKS, maxf(_siege_beat[0], _siege_beat[1]) + BEAT) + 0.1:
		_life_part.queue_redraw()
	for at in _put_in:
		if _time < at + SIGN_SWELLS + 0.1:
			_doctrine_part.queue_redraw()
			break
	# The leader bobs.
	var bob := sin(_time * 4.5) * 2.5
	_rest(_badge_left, MIDDLE + (bob if _lead > 0 else 0.0))
	_rest(_badge_right, MIDDLE + (bob if _lead < 0 else 0.0))
	if clock_alarm:
		var pulse := 1.0 + 0.07 * (0.5 + 0.5 * sin(_time * 8.0))
		_clock_face.scale = Vector2(pulse, pulse)


func _rest(part: Node2D, y: float) -> void:
	if part.position.y != y:
		part.position.y = y


func _draw() -> void:
	if _fields.is_empty():
		return
	var xa := BADGE * 2.0 + 4.0
	var xb := size.x - xa
	draw_style_box(_plate, Rect2(xa - 22.0, MIDDLE - 21.0, xb - xa + 44.0, 42.0))


## Who sits at which end, on plates that stick out from under the badges.
func _draw_tags(part: CanvasItem) -> void:
	if opponent < 0 and other_name == "":
		return
	const TALL := 40.0
	const SIZE := 23
	const FACE := 31.0
	var you := tr("HUD_YOU")
	var w := UiKit.text_width(you, SIZE) + BADGE + 58.0
	part.draw_style_box(_tag, Rect2(BADGE - w + 2.0, MIDDLE - TALL * 0.5, w, TALL))
	UiKit.text(part, Vector2(BADGE - w + 42.0, MIDDLE - 1.0), you, SIZE, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	OpponentArt.boss_face(part, Animals.of(left_gang), Vector2(BADGE - w - 2.0, MIDDLE), FACE)
	var name := other_name if other_name != "" else tr(AiLevels.text(opponent, "NAME"))
	# A long name must not push the plate below the buttons in the corner.
	const MOST := 186.0
	var small := SIZE
	while UiKit.text_width(name, small) > MOST:
		small -= 1
	w = UiKit.text_width(name, small) + BADGE + 58.0
	var x := size.x - BADGE - 2.0
	part.draw_style_box(_tag, Rect2(x, MIDDLE - TALL * 0.5, w, TALL))
	UiKit.text(part, Vector2(x + BADGE + 12.0, MIDDLE - 1.0), name, small, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	var face := Vector2(x + w + 4.0, MIDDLE)
	if opponent >= 0:
		OpponentArt.face(part, opponent, Animals.of(right_gang), face, FACE)
	else:
		OpponentArt.boss_face(part, Animals.of(right_gang), face, FACE)
	if other_gone:
		OpponentArt.gone(part, face, FACE)


## Where a sticker from one side points to: below the name, beside the
## hearts.
func tag_spot(left: bool) -> Vector2:
	return Vector2(-26.0 if left else size.x + 26.0, MIDDLE + 26.0)


## Hearts on a plate that hangs out from under each badge. One that is lost
## swells, breaks in two and leaves its hollow.
func _draw_lives(part: CanvasItem) -> void:
	for i in 2:
		var x := BADGE + 2.0 if i == 0 else size.x - BADGE - 2.0
		var wide := float(_lives_total) * HEART + 20.0 if _lives_total > 1 else 0.0
		if _siege[i] > 0:
			# Beside the hearts, on the side where no banner drops in.
			var out := wide * 0.5 + 45.0 if wide > 0.0 else 0.0
			_draw_count(part, i, Vector2(x + (-out if i == 0 else out), MIDDLE + (52.0 if wide > 0.0 else 58.0)))
		if _lives_total < 2:
			continue
		var ahead := _lives[i] > _lives[1 - i] and _lead == (1 if i == 0 else -1)
		part.draw_style_box(_tag_gold if ahead else _tag, Rect2(x - wide * 0.5, MIDDLE + 24.0, wide, 46.0))
		var first := Vector2(x - float(_lives_total - 1) * 0.5 * HEART, MIDDLE + 53.0)
		draw_hearts(part, first, _lives_total, _lives[i], _time - _life_lost[i], _siege[i] % 2 == 1)


## A row of hearts, the first one at `first`, `left` of them still whole. The
## one that broke so many seconds ago falls apart; with `pale` the one that
## is about to go blinks along with the count of a siege.
static func draw_hearts(part: CanvasItem, first: Vector2, total: int, left: int, since: float, pale: bool) -> void:
	for n in total:
		var at := first + Vector2(float(n) * HEART, 0.0)
		if n < left:
			UiKit.icon(part, &"heart", at, 12.5, UiKit.INK)
			UiKit.icon(part, &"heart", at + Vector2(0, -0.2), 9.6, UiKit.PAPER if pale and n == left - 1 else UiKit.RED)
			part.draw_circle(at + Vector2(-4.2, -3.4), 1.9, Color(1, 1, 1, 0.75), true, -1.0, true)
			continue
		UiKit.icon(part, &"heart", at, 11.0, UiKit.PAPER_SHADE)
		var age := since / LIFE_BREAKS
		if n == left and age < 1.0:
			var swell := 1.0 + 0.9 * sin(minf(age * 4.0, 1.0) * PI * 0.5)
			var apart := maxf(0.0, age - 0.25) / 0.75
			var color := Color.WHITE.lerp(UiKit.RED, smoothstep(0.0, 0.3, age))
			color.a = 1.0 - smoothstep(0.6, 1.0, age)
			for side: int in [-1, 1]:
				part.draw_set_transform(at + Vector2(float(side) * apart * 20.0, apart * apart * 34.0), float(side) * apart * 1.1, Vector2.ONE * swell)
				part.draw_colored_polygon(UiKit.heart(Vector2.ZERO, 12.5, side), Color(UiKit.INK, color.a))
				part.draw_colored_polygon(UiKit.heart(Vector2.ZERO, 9.6, side), color)
			part.draw_set_transform(Vector2.ZERO)


## The signs of the doctrines, in the shape and colour of the side. One that
## has lost its last building, or is still moving in, is grey.
func _draw_doctrines(part: CanvasItem) -> void:
	for i in 4:
		var n := i % 2
		if n >= _slots:
			continue
		var gang := left_gang if i < 2 else right_gang
		var at := Vector2(SIGN_FIRST + SIGN_STEP * float(n), MIDDLE + 41.0)
		if i >= 2:
			at.x = size.x - at.x
		if _doctrines[i] < 0:
			part.draw_circle(at - Vector2(0, 5), 7.0, Color(UiKit.INK, 0.45), true, -1.0, true)
			continue
		var age := (_time - _put_in[i]) / SIGN_SWELLS
		var r := SIGN * (1.0 + (0.6 * sin(age * PI) if age < 1.0 else 0.0))
		var color := Palette.gang(gang)
		if _levels[i] == 0:
			color = color.lerp(UiKit.STEEL, 0.75)
		UiKit.badge(part, _doctrines[i], gang, at, r, color)
		for k in _levels[i]:
			var dot := at + Vector2((float(k) - float(_levels[i] - 1) * 0.5) * 10.0, SIGN + 8.0)
			part.draw_circle(dot, 4.6, UiKit.INK, true, -1.0, true)
			part.draw_circle(dot, 2.9, UiKit.YELLOW, true, -1.0, true)


## The seconds of a siege on a red tag.
func _draw_count(part: CanvasItem, i: int, at: Vector2) -> void:
	var age := (_time - _siege_beat[i]) / BEAT
	var swell := 1.0 + (0.22 * sin(age * PI) if age < 1.0 else 0.0)
	part.draw_set_transform(at, 0.0, Vector2(swell, swell))
	part.draw_style_box(_tag_red, Rect2(-41.0, -21.0, 82.0, 42.0))
	UiKit.icon(part, &"hourglass", Vector2(-19.0, 0.0), 11.0, Color.WHITE)
	UiKit.text(part, Vector2(13.0, -1.0), str(_siege[i]), 27, Color.WHITE, 5)
	part.draw_set_transform(Vector2.ZERO)


func _draw_fields(part: CanvasItem) -> void:
	var n := _fields.size()
	if n == 0:
		return
	var xa := BADGE * 2.0 + 4.0
	var xb := size.x - xa
	var gap := 4.0
	var w := (xb - xa - gap * float(n - 1)) / float(n)
	var lc := Palette.gang(left_gang)
	var rc := Palette.gang(right_gang)
	var blink := 0.5 + 0.5 * sin(_time * 7.0)
	for i in n:
		var col := Color("5b4a3a")
		match _fields[i]:
			FIELD_LEFT:
				col = lc
			FIELD_RIGHT:
				col = rc
			FIELD_LEFT_CUT:
				col = lc.darkened(0.45).lerp(lc, blink * 0.5)
			FIELD_RIGHT_CUT:
				col = rc.darkened(0.45).lerp(rc, blink * 0.5)
		var age := (_time - _changed[i]) / 0.5
		var r := Rect2(xa + float(i) * (w + gap), MIDDLE - 13.0, w, 26.0)
		if age < 1.0:
			col = col.lerp(Color.WHITE, 1.0 - age)
			r = r.grow(4.0 * sin(age * PI))
		part.draw_rect(r, col)
		# A light strip along the top makes the fields look like enamel.
		part.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4.0, 5.0)), Color(1, 1, 1, 0.22))


## The count of a gang in its shape, drawn around the middle of the part.
func _draw_badge(part: CanvasItem, left: bool) -> void:
	var gang := left_gang if left else right_gang
	var count := _left if left else _right
	var leads := _lead == (1 if left else -1)
	var r := BADGE
	UiKit.symbol(part, gang, Vector2(0, 5), r * 0.94, UiKit.SHADOW)
	UiKit.symbol(part, gang, Vector2.ZERO, r * 0.94, UiKit.INK)
	UiKit.symbol(part, gang, Vector2.ZERO, r * 0.94 - 5.0, Palette.gang(gang))
	var lift := Vector2(0, 5) if gang == 2 else Vector2.ZERO
	UiKit.text(part, lift + Vector2(0, -2), str(count), 36 if gang != 2 else 30, Color.WHITE, 7)
	if leads:
		var crown := Vector2(0, -r - 4.0)
		UiKit.icon(part, &"crown", crown, 17.0, UiKit.INK)
		UiKit.icon(part, &"crown", crown + Vector2(0, 0.5), 12.5, UiKit.YELLOW)


func _draw_clock(part: CanvasItem) -> void:
	var plate := Rect2(size.x * 0.5 - CLOCK_WIDTH * 0.5, MIDDLE + 28.0, CLOCK_WIDTH, 44.0)
	part.draw_style_box(_clock_red if clock_alarm else _clock_plate, plate)


## The time, drawn around the middle of the part so that it can pulse.
func _draw_clock_face(part: CanvasItem) -> void:
	UiKit.text(part, Vector2.ZERO, clock_text, 30, Color.WHITE if clock_alarm else UiKit.INK, 5 if clock_alarm else 0)
