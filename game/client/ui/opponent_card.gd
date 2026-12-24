class_name OpponentCard
extends Control
## An opponent to choose: the portrait looks out of a window in the colour
## that says how hard he is, below it his name, the plain word for the level
## and what he is up to. The whole card is a button.

signal chosen(level: int)

const SIZE := Vector2(372, 560)
## The portrait sticks out over the plate by this much.
const OVER := 74.0
const WINDOW := 284.0

var level: int = 0
## What he comes as.
var animal: int = 0:
	set(v):
		if animal != v:
			animal = v
			_pop = 0.0
			_portrait.queue_redraw()
## Key of a short text on a ribbon over the portrait's lower corner, or
## nothing.
var tag: String = "":
	set(v):
		tag = v
		_front.queue_redraw()
## Wears a cup: beaten before.
var beaten: bool = false

var _over := false
var _down := false
var _grow := 0.0
var _pop := 1.0
var _time := 0.0
var _plate: StyleBoxFlat
var _pill: StyleBoxFlat
var _ribbon: StyleBoxFlat
var _back: Node2D
var _portrait: Node2D
var _front: Node2D
var _hint: Label


func _init(p_level: int) -> void:
	level = p_level
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE * Vector2(0.5, 0.6)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.PAPER, 34, 6, 10)
	_pill = UiKit.sticker(OpponentArt.COLORS[level], 20, 4, 0)
	_ribbon = UiKit.sticker(UiKit.INK, 12, 4, 4)
	_ribbon.border_color = UiKit.PAPER
	_back = UiKit.layer(self, _draw_back)
	_portrait = UiKit.layer(self, func(part: CanvasItem) -> void:
		OpponentArt.stand(part, OpponentArt.of(level, animal), Vector2.ZERO, OVER + WINDOW + 16.0))
	_portrait.position = Vector2(SIZE.x * 0.5, OVER + WINDOW + 10.0)
	_front = UiKit.layer(self, _draw_front)
	_hint = Label.new()
	_hint.text = AiLevels.text(level, "HINT")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override(&"font_size", 21)
	_hint.add_theme_constant_override(&"line_spacing", -1)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.position = Vector2(22.0, OVER + WINDOW + 116.0)
	_hint.size = Vector2(SIZE.x - 44.0, 60.0)
	add_child(_hint)
	mouse_entered.connect(func() -> void:
		_over = true
		UiKit.sound(&"hover"))
	mouse_exited.connect(func() -> void:
		_over = false
		_down = false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _front != null:
		_front.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_down = true
	elif _down:
		_down = false
		choose()
	accept_event()


func choose() -> void:
	UiKit.sound(&"click")
	chosen.emit(level)


func _process(delta: float) -> void:
	_time += delta
	var goal := -0.7 if _down else (1.0 if _over else 0.0)
	_grow = lerpf(_grow, goal, 1.0 - exp(-16.0 * delta))
	scale = Vector2.ONE * (1.0 + 0.035 * _grow)
	# He breathes, and gets lively as soon as someone looks at him.
	var life := maxf(_grow, 0.0)
	var breath := sin(_time * 2.1 + float(level) * 1.9)
	_pop = minf(1.0, _pop + delta / 0.32)
	var hop := sin(_pop * PI)
	_portrait.scale = Vector2(1.0 - 0.006 * breath + 0.07 * hop, 1.0 + 0.009 * breath - 0.06 * hop) * (1.0 + 0.05 * life)
	_portrait.rotation = life * sin(_time * 7.0) * 0.035


func _draw_back(part: CanvasItem) -> void:
	part.draw_style_box(_plate, Rect2(0.0, OVER, SIZE.x, SIZE.y - OVER))
	draw_window(part, SIZE.x, OpponentArt.COLORS[level])


## The window of a card that is so wide: rays from behind the portrait.
static func draw_window(part: CanvasItem, wide: float, color: Color) -> void:
	var pane := StyleBoxFlat.new()
	pane.bg_color = color
	pane.corner_radius_top_left = 28
	pane.corner_radius_top_right = 28
	var window := Rect2(6.0, OVER + 6.0, wide - 12.0, WINDOW - 6.0)
	part.draw_style_box(pane, window)
	var middle := Vector2(wide * 0.5, OVER + WINDOW * 0.62)
	var frame := _rounded(window.grow(0.5), 28.0)
	for i in 12:
		var a := TAU * (float(i) + 0.25) / 12.0
		var ray := PackedVector2Array([middle, middle + Vector2.from_angle(a) * 600.0, middle + Vector2.from_angle(a + TAU / 24.0) * 600.0])
		for piece in Geometry2D.intersect_polygons(ray, frame):
			part.draw_colored_polygon(piece, color.lightened(0.24))


## The lower part of the plate covers where the portrait ends.
static func draw_sill(part: CanvasItem, wide: float) -> void:
	part.draw_rect(Rect2(6.0, OVER + WINDOW, wide - 12.0, 26.0), UiKit.PAPER)
	part.draw_rect(Rect2(3.0, OVER + WINDOW - 3.0, wide - 6.0, 6.0), UiKit.INK)


## A rectangle with round upper corners, as a polygon.
static func _rounded(r: Rect2, by: float) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)])
	for i in 9:
		out.append(r.position + Vector2(by, by) + Vector2.from_angle(PI + PI * 0.5 * float(i) / 8.0) * by)
	for i in 9:
		out.append(Vector2(r.end.x - by, r.position.y + by) + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * float(i) / 8.0) * by)
	return out


func _draw_front(part: CanvasItem) -> void:
	var y := OVER + WINDOW
	draw_sill(part, SIZE.x)
	UiKit.text(part, Vector2(SIZE.x * 0.5, y + 36.0), tr(AiLevels.text(level, "NAME")), 42, OpponentArt.COLORS[level], 12)
	var word := tr(AiLevels.text(level))
	var w := UiKit.text_width(word, 23) + 118.0
	var pill := Rect2(SIZE.x * 0.5 - w * 0.5, y + 70.0, w, 38.0)
	part.draw_style_box(_pill, pill)
	OpponentArt.nuts(part, level, Vector2(pill.position.x + 50.0, pill.get_center().y), 10.5, UiKit.INK)
	UiKit.text(part, Vector2(pill.end.x - 20.0, pill.get_center().y - 1.0), word, 23, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_RIGHT)
	if beaten:
		var at := Vector2(36.0, OVER + 36.0)
		UiKit.disc(part, at, 25.0, UiKit.PAPER, 4.0, 4.0)
		UiKit.icon(part, &"goal", at + Vector2(0, 1), 14.0, UiKit.INK)
	if tag != "":
		var s := tr(tag)
		var tw := UiKit.text_width(s, 25) + 34.0
		part.draw_set_transform(Vector2(SIZE.x - 14.0 - tw * 0.5, OVER + WINDOW - 26.0), -0.09)
		part.draw_style_box(_ribbon, Rect2(-tw * 0.5, -22.0, tw, 44.0))
		UiKit.text(part, Vector2(0, -1), s, 25, UiKit.YELLOW, 0)
		part.draw_set_transform(Vector2.ZERO)
