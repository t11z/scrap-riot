class_name Pointer
extends Control
## Shows without words where to click in the tutorial: a bobbing arrow at a
## place in the yard or on a part of the display, with a mouse next to it
## whose right button to press lights up, or a hand that pulls a box around
## troops. For a place that is out of the picture the arrow waits at the edge
## of the screen where the mouse has to go.

enum { NONE, SPOT, EDGE, BAND }

const LEFT := &"mouse_left"
const RIGHT := &"mouse_right"
## One round of pulling the box.
const ROUND := 2.3
## The yard one can see freely: what is farther out lies below the panels or
## the score.
const FREE_TOP := 176.0
const FREE_SIDE := 74.0
const FREE_BOTTOM := 262.0

var color := Color.WHITE
var what: int = NONE
## The tip of the arrow and where it points.
var at := Vector2.ZERO
var way := Vector2.DOWN
## The button of the mouse that has to be pressed there.
var button: StringName = &""
var box := Rect2()
var _scale := 1.0
var _time := 0.0
var _age := 0.0
var _plate: StyleBoxFlat


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiKit.sticker(UiKit.YELLOW, 14, 4, 4)
	# After the camera has moved.
	process_priority = 11


func off() -> void:
	_show_as(NONE)


## At something of the display: the arrow stands on its upper edge, smaller
## where there is little room.
func on_display(place: Rect2, p_button: StringName, grow: float = 1.0) -> void:
	at = Vector2(place.get_center().x, place.position.y - 4.0)
	button = p_button
	_scale = grow
	way = Vector2.DOWN
	_show_as(SPOT)


## At a place in the yard, seen at `spot`; `there` leads to it from the middle
## of the picture. Without a button there is nothing to click, only to look at.
func in_yard(spot: Vector2, there: Vector2, ahead: bool, p_button: StringName) -> void:
	var free := Rect2(FREE_SIDE, FREE_TOP, size.x - FREE_SIDE * 2.0, size.y - FREE_TOP - FREE_BOTTOM)
	button = p_button
	_scale = 1.0
	if ahead and free.has_point(spot):
		at = spot
		way = Vector2.DOWN
		_show_as(SPOT)
		return
	# From above the middle: the coach needs the lower right corner.
	var from := free.position + free.size * Vector2(0.5, 0.36)
	var high := free.end.y - from.y if there.y > 0.0 else from.y - free.position.y
	var part := minf(free.size.x * 0.5 / maxf(absf(there.x), 0.001), high / maxf(absf(there.y), 0.001))
	at = from + there * part
	way = there.normalized()
	_show_as(EDGE)


## Around troops.
func around(p_box: Rect2) -> void:
	box = p_box.intersection(Rect2(Vector2.ZERO, size).grow(-8.0))
	_show_as(BAND)


## Enough of this box is free to be pulled with the mouse.
func can_pull(p_box: Rect2) -> bool:
	var free := Rect2(0.0, FREE_TOP * 0.5, size.x, size.y - FREE_TOP * 0.5 - FREE_BOTTOM * 0.8)
	return free.grow(-20.0).has_point(p_box.get_center())


func _show_as(p_what: int) -> void:
	if p_what != what:
		what = p_what
		_age = 0.0
	visible = what != NONE


func _process(delta: float) -> void:
	_time += delta
	_age += delta
	if visible:
		queue_redraw()


func _draw() -> void:
	var pop := clampf(_age / 0.25, 0.0, 1.0)
	pop = maxf(pop * (1.0 + 0.4 * sin(pop * PI)), 0.001)
	match what:
		SPOT:
			var tip := at - way * (6.0 + 9.0 * absf(sin(_time * 4.2)))
			_arrow(tip, pop * _scale)
			if button != &"":
				_mouse(tip + Vector2(54.0 if tip.x < size.x - 100.0 else -54.0, -46.0), pop)
		EDGE:
			var tip := at + way * (4.0 + 12.0 * absf(sin(_time * 4.2)))
			_arrow(tip, pop)
			_say(tr("TUTOR_EDGE"), tip)
		BAND:
			_draw_band()


func _arrow(tip: Vector2, grow: float) -> void:
	draw_set_transform(tip, way.angle() - PI * 0.5, Vector2.ONE * grow)
	var shape := PackedVector2Array([Vector2(0, 0), Vector2(-32, -36), Vector2(-14, -36), Vector2(-14, -76), Vector2(14, -76), Vector2(14, -36), Vector2(32, -36)])
	var dark := shape.duplicate()
	dark.append(shape[0])
	draw_set_transform(tip + Vector2(0, 5), way.angle() - PI * 0.5, Vector2.ONE * grow)
	draw_colored_polygon(shape, UiKit.SHADOW)
	draw_set_transform(tip, way.angle() - PI * 0.5, Vector2.ONE * grow)
	draw_polyline(dark, UiKit.INK, 13.0, true)
	for p in shape:
		draw_circle(p, 6.5, UiKit.INK, true, -1.0, true)
	draw_colored_polygon(shape, UiKit.YELLOW)
	draw_line(Vector2(-7, -70), Vector2(-7, -34), Color(1, 1, 1, 0.65), 6.0, true)
	draw_set_transform(Vector2.ZERO)


## The mouse nods whenever its button goes down.
func _mouse(spot: Vector2, grow: float) -> void:
	var beat := fposmod(_time, 1.1)
	var down := beat < 0.24
	draw_set_transform(spot, 0.12, Vector2.ONE * grow * (0.92 if down else 1.0))
	UiKit.disc(self, Vector2.ZERO, 32.0, UiKit.PAPER, 4.0, 4.0)
	UiKit.icon(self, button, Vector2(0, 1), 18.0, UiKit.RED if down else UiKit.INK)
	if down:
		draw_arc(Vector2.ZERO, 34.0 + beat * 60.0, 0.0, TAU, 40, Color(UiKit.PAPER, 1.0 - beat * 4.0), 4.0, true)
	draw_set_transform(Vector2.ZERO)


## A plate behind the arrow with this tip.
func _say(text: String, tip: Vector2) -> void:
	var wide := UiKit.text_width(text, 24) + 36.0
	var spot := tip - way * (94.0 + absf(way.x) * wide * 0.5 + absf(way.y) * 21.0)
	var room := Rect2(spot.x - wide * 0.5, spot.y - 21.0, wide, 42.0)
	room.position.x = clampf(room.position.x, 16.0, size.x - wide - 16.0)
	draw_style_box(_plate, room)
	UiKit.text(self, room.get_center() + Vector2(0, -1), text, 24, UiKit.INK, 0)


func _draw_band() -> void:
	var t := fposmod(_age, ROUND)
	var pull := smoothstep(0.35, 1.35, t)
	var pale := clampf((ROUND - t) / 0.35, 0.0, 1.0) * clampf(t / 0.2, 0.0, 1.0)
	var hand := box.position + box.size * pull
	if pull > 0.0:
		var rect := Rect2(box.position, hand - box.position)
		draw_rect(rect, Color(color, 0.18 * pale), true)
		draw_rect(rect, Color(1, 1, 1, 0.95 * pale), false, 4.0)
		draw_rect(rect.grow(-4.0), Color(color, 0.9 * pale), false, 3.0)
	modulate.a = 1.0
	var cursor := PackedVector2Array([Vector2(0, 0), Vector2(0, 40), Vector2(10, 31), Vector2(17, 46), Vector2(24, 43), Vector2(17, 28), Vector2(30, 28)])
	var ring := cursor.duplicate()
	ring.append(cursor[0])
	draw_set_transform(hand)
	draw_colored_polygon(cursor, Color(UiKit.PAPER, pale))
	draw_polyline(ring, Color(UiKit.INK, pale), 4.0, true)
	draw_set_transform(Vector2.ZERO)
	if pale > 0.4:
		var held := t > 0.3 and t < 1.7
		draw_set_transform(hand + Vector2(58.0, 26.0), 0.12, Vector2.ONE * (0.92 if held else 1.0))
		UiKit.disc(self, Vector2.ZERO, 30.0, UiKit.PAPER, 4.0, 4.0)
		UiKit.icon(self, LEFT, Vector2(0, 1), 17.0, UiKit.RED if held else UiKit.INK)
		draw_set_transform(Vector2.ZERO)
