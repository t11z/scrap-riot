class_name GangCard
extends Control
## The gang one plays oneself: its boss looks out of a window in its colour,
## below are its name and what it is known for, and the faces of all four to
## choose from. A click on the boss brings in the next one.

signal chosen(animal: int)

const SIZE := Vector2(324, 560)
const OVER := OpponentCard.OVER
const WINDOW := OpponentCard.WINDOW
const FACE := 28.0
const STEP := 73.0
const FACES := OVER + WINDOW + 156.0

var animal: int = 0

var _over := -1:
	set(v):
		if _over != v:
			_over = v
			_faces.queue_redraw()
var _pop := 1.0
var _time := 0.0
var _plate: StyleBoxFlat
var _ribbon: StyleBoxFlat
var _back: Node2D
var _portrait: Node2D
var _front: Node2D
var _faces: Node2D
var _hint: Label


func _init(p_animal: int) -> void:
	animal = p_animal
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE * Vector2(0.5, 0.6)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.PAPER, 34, 6, 10)
	_ribbon = UiKit.sticker(UiKit.INK, 12, 4, 4)
	_ribbon.border_color = UiKit.PAPER
	_back = UiKit.layer(self, _draw_back)
	_portrait = UiKit.layer(self, func(part: CanvasItem) -> void:
		OpponentArt.stand(part, OpponentArt.boss_of(animal), Vector2.ZERO, OVER + WINDOW - 6.0))
	_portrait.position = Vector2(SIZE.x * 0.5, OVER + WINDOW + 8.0)
	_front = UiKit.layer(self, _draw_front)
	_faces = UiKit.layer(self, _draw_faces)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override(&"font_size", 20)
	_hint.add_theme_constant_override(&"line_spacing", -2)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.position = Vector2(16.0, OVER + WINDOW + 61.0)
	_hint.size = Vector2(SIZE.x - 32.0, 54.0)
	_hint.text = Animals.text(animal, "HINT")
	add_child(_hint)
	mouse_exited.connect(func() -> void: _over = -1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _front != null:
		_front.queue_redraw()


func choose(which: int) -> void:
	if which == animal:
		return
	animal = which
	_pop = 0.0
	_hint.text = Animals.text(animal, "HINT")
	for part: Node2D in [_back, _portrait, _front, _faces]:
		part.queue_redraw()
	UiKit.sound(&"pick")
	chosen.emit(which)


func next() -> void:
	choose((animal + 1) % Animals.COUNT)


func _gui_input(event: InputEvent) -> void:
	var spot := event as InputEventMouse
	if spot == null:
		return
	var at := _face_at(spot.position)
	if at != _over and at >= 0 and at != animal:
		UiKit.sound(&"hover")
	_over = at
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			if at >= 0:
				choose(at)
			elif spot.position.y < OVER + WINDOW:
				next()
		accept_event()


static func _spot(which: int) -> Vector2:
	return Vector2(SIZE.x * 0.5 + (float(which) - float(Animals.COUNT - 1) * 0.5) * STEP, FACES)


## The face there, or -1.
static func _face_at(at: Vector2) -> int:
	for i in Animals.COUNT:
		if at.distance_to(_spot(i)) < STEP * 0.5:
			return i
	return -1


func _process(delta: float) -> void:
	_time += delta
	_pop = minf(1.0, _pop + delta / 0.32)
	var hop := sin(_pop * PI)
	var breath := sin(_time * 2.1)
	_portrait.scale = Vector2(1.0 - 0.006 * breath + 0.07 * hop, 1.0 + 0.009 * breath - 0.06 * hop)
	_portrait.rotation = sin(_time * 1.3) * 0.012 + (1.0 - _pop) * sin(_time * 30.0) * 0.05


func _draw_back(part: CanvasItem) -> void:
	part.draw_style_box(_plate, Rect2(0.0, OVER, SIZE.x, SIZE.y - OVER))
	OpponentCard.draw_window(part, SIZE.x, Palette.GANGS[animal])


func _draw_front(part: CanvasItem) -> void:
	OpponentCard.draw_sill(part, SIZE.x)
	# The sign of the gang, as on its flags.
	var corner := Vector2(38.0, OVER + 38.0)
	UiKit.shape(part, animal, corner + Vector2(0, 3), 22.0, UiKit.SHADOW)
	UiKit.shape(part, animal, corner, 22.0, UiKit.INK)
	UiKit.shape(part, animal, corner, 17.5, Color.WHITE)
	UiKit.text(part, Vector2(SIZE.x * 0.5, OVER + WINDOW + 36.0), tr(Animals.text(animal)), 40, Palette.GANGS[animal], 12)
	var s := tr("GANG_YOURS")
	var tw := UiKit.text_width(s, 25) + 34.0
	part.draw_set_transform(Vector2(14.0 + tw * 0.5, OVER + WINDOW - 26.0), 0.07)
	part.draw_style_box(_ribbon, Rect2(-tw * 0.5, -22.0, tw, 44.0))
	UiKit.text(part, Vector2(0, -1), s, 25, UiKit.YELLOW, 0)
	part.draw_set_transform(Vector2.ZERO)


func _draw_faces(part: CanvasItem) -> void:
	for i in Animals.COUNT:
		var at := _spot(i)
		var mine := i == animal
		var r := FACE + (3.0 if mine else 0.0)
		if mine:
			part.draw_circle(at, r + 7.5, UiKit.INK, true, -1.0, true)
			part.draw_circle(at, r + 4.5, UiKit.YELLOW, true, -1.0, true)
		OpponentArt.boss_face(part, i, at, r)
		if not mine and i != _over:
			part.draw_circle(at, r + 2.0, Color(UiKit.PAPER, 0.22), true, -1.0, true)
