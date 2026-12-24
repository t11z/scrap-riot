class_name BannerStack
extends Control
## Short messages that drop in below the clock: a coloured dot with a sign,
## a line of text, gone after a few seconds. An alarm is red and pulses.
## Each message is drawn once and then only moved and scaled.

const LIFE := 3.6
## A long line stays this much longer for each letter over the first ones.
const PER_LETTER := 0.05
const QUICK_LETTERS := 20
const ROW := 58.0


class Item:
	extends Node2D

	var text: String = ""
	var color: Color = Color.WHITE
	## A gang whose shape stands in the dot, or -1 for the sign below.
	var gang: int = -1
	var sign: StringName = &""
	var alarm: bool = false
	## Shows the space bar: pressing it jumps to the place.
	var jump: bool = false
	var born: float = 0.0
	var life: float = LIFE
	var row: float = 0.0
	var plate: StyleBoxFlat
	var key: StyleBoxFlat

	func _draw() -> void:
		var tw := UiKit.text_width(text, 26)
		var w := tw + 84.0 + (74.0 if jump else 0.0)
		draw_style_box(plate, Rect2(-w * 0.5, -23.0, w, 46.0))
		var dot := Vector2(-w * 0.5 + 30.0, 0.0)
		UiKit.disc(self, dot, 16.0, UiKit.YELLOW if alarm else color, 3.0, 0.0)
		if gang >= 0:
			UiKit.symbol(self, gang, dot, 7.5, UiKit.INK if alarm else Color.WHITE)
		elif sign != &"":
			UiKit.icon(self, sign, dot, 9.0, UiKit.INK if alarm else Color.WHITE)
		UiKit.text(self, Vector2(-w * 0.5 + 58.0, -1.0), text, 26, Color.WHITE if alarm else UiKit.INK,
				5 if alarm else 0, HORIZONTAL_ALIGNMENT_LEFT)
		if jump:
			# The space bar.
			var cap := Rect2(w * 0.5 - 78.0, -14.0, 60.0, 26.0)
			draw_style_box(key, cap)
			var y := cap.get_center().y + 3.0
			draw_polyline(PackedVector2Array([
				Vector2(cap.position.x + 14.0, y - 5.0), Vector2(cap.position.x + 14.0, y),
				Vector2(cap.end.x - 14.0, y), Vector2(cap.end.x - 14.0, y - 5.0)]), UiKit.INK, 3.0)


var _items: Array[Item] = []
var _time := 0.0
var _plate: StyleBoxFlat
var _red: StyleBoxFlat
var _key: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = Vector2(900, 190)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiKit.sticker(UiKit.PAPER, 20, 4, 5)
	_red = UiKit.sticker(UiKit.RED, 20, 4, 5)
	_key = UiKit.sticker(UiKit.PAPER, 8, 3, 3)


## Shows a line. `gang` puts the shape of a gang in the dot, otherwise the
## named sign stands there.
func push(text: String, color: Color, gang: int = -1, sign: StringName = &"", alarm: bool = false, jump: bool = false) -> void:
	# The same line again only renews the one that is still up.
	for it in _items:
		if it.text == text and _time - it.born < it.life - 0.4:
			it.life = (_time - it.born) + LIFE * 0.8
			return
	var item := Item.new()
	item.text = text
	item.color = color
	item.gang = gang
	item.sign = sign
	item.alarm = alarm
	item.jump = jump
	item.born = _time
	item.life = LIFE + PER_LETTER * float(maxi(0, text.length() - QUICK_LETTERS)) + (1.4 if alarm else 0.0)
	item.row = float(_items.size())
	item.plate = _red if alarm else _plate
	item.key = _key
	_items.append(item)
	add_child(item)
	_put(item)
	while _items.size() > 3:
		var oldest: Item = _items.pop_front()
		oldest.queue_free()


## Takes a line away before its time: what it asks for has been done.
func drop(text: String) -> void:
	for it in _items:
		if it.text == text:
			it.life = minf(it.life, _time - it.born + 0.2)


func clear() -> void:
	for it in _items:
		it.queue_free()
	_items.clear()


func _process(delta: float) -> void:
	_time += delta
	if _items.is_empty():
		return
	var kept: Array[Item] = []
	for it in _items:
		if _time - it.born < it.life:
			kept.append(it)
		else:
			it.queue_free()
	_items = kept
	for i in _items.size():
		var it := _items[i]
		it.row = lerpf(it.row, float(i), 1.0 - exp(-12.0 * delta))
		_put(it)


## Places a message: it drops in, pops, pulses if it is an alarm, and
## shrinks away at its end.
func _put(it: Item) -> void:
	var age := _time - it.born
	var come := clampf(age / 0.25, 0.0, 1.0)
	var go := clampf((it.life - age) / 0.2, 0.0, 1.0)
	var s := (0.6 + 0.4 * come + 0.14 * sin(come * PI)) * go
	if it.alarm:
		s *= 1.0 + 0.035 * sin(_time * 9.0)
	it.position = Vector2(size.x * 0.5, 30.0 + it.row * ROW - (1.0 - come) * 34.0)
	it.scale = Vector2.ONE * maxf(s, 0.001)
