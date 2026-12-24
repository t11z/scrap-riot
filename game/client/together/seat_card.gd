class_name SeatCard
extends Control
## A seat in the room, in the colour and with the sign of the gang that plays
## there: who sits on it, or whom the computer plays. Everybody chooses a gang
## on the own card, by its face or with a click on the boss. Whoever has the
## room changes the computer's opponents with a click on theirs.

signal level_wanted(seat: int, level: int)
signal seat_wanted(seat: int)
signal kick_wanted(seat: int)
signal animal_wanted(animal: int)
signal name_wanted

const SIZE := Vector2(300.0, 436.0)
## The portrait sticks out over the plate by this much.
const OVER := 46.0
const WINDOW := 264.0
## The faces of the four gangs, in front of the boss's belly.
const FACE := 22.0
const FACE_FIRST := Vector2(37.0, OVER + WINDOW - 19.0)
const FACE_STEP := 56.0

## Which seat it is, counted like the gangs of the match.
var gang: int = 0

var _seat: Dictionary = {}
## The gang that plays here, one of Animals, and those that other people have.
var _animal := 0
var _taken := PackedInt32Array()
var _me := false
var _crown := false
var _may := false
var _shown := ""
var _over := false
var _over_face := -1:
	set(v):
		if _over_face != v:
			_over_face = v
			_faces.queue_redraw()
var _down := false
var _grow := 0.0
var _pop := 1.0
var _time := 0.0
var _plate: StyleBoxFlat
var _pill: StyleBoxFlat
var _back: Node2D
var _portrait: Node2D
var _front: Node2D
var _faces: Node2D
var _dice: UiButton
var _kick: UiButton
var _sit: UiButton


func _init(p_gang: int) -> void:
	gang = p_gang
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE * Vector2(0.5, 0.6)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_time = float(gang) * 1.7
	_plate = UiKit.sticker(UiKit.PAPER, 30, 6, 10)
	_pill = UiKit.sticker(UiKit.PAPER_SHADE, 17, 4, 0)
	_back = UiKit.layer(self, _draw_back)
	_portrait = UiKit.layer(self, _draw_portrait)
	_portrait.position = Vector2(SIZE.x * 0.5, OVER + WINDOW + 4.0)
	_front = UiKit.layer(self, _draw_front)
	_faces = UiKit.layer(self, _draw_faces)
	_dice = _button(&"dice", "DOOR_DICE", Vector2(SIZE.x - 34.0, FACE_FIRST.y), func() -> void: name_wanted.emit())
	_dice.fill = UiKit.YELLOW
	_kick = _button(&"cross", "ROOM_KICK", Vector2(SIZE.x - 20.0, OVER + 14.0), func() -> void: kick_wanted.emit(gang))
	_sit = _button(&"sit", "ROOM_SIT", Vector2(SIZE.x - 34.0, OVER + WINDOW - 12.0), func() -> void: seat_wanted.emit(gang))
	mouse_entered.connect(func() -> void: _over = true)
	mouse_exited.connect(func() -> void:
		_over = false
		_over_face = -1
		_down = false)


func _button(sign: StringName, tip: String, at: Vector2, then: Callable) -> UiButton:
	var button := UiButton.new(sign, 23.0, tip)
	button.position = at - button.size * 0.5
	button.pressed.connect(then)
	button.visible = false
	add_child(button)
	return button


## What the server says about the seat. `me`: this person sits here;
## `crown`: whoever has the room does; `may`: this person has the room;
## `taken`: the gangs that belong to other people.
func show_seat(seat: Dictionary, me: bool, crown: bool, may: bool, taken: PackedInt32Array) -> void:
	var person: bool = seat["person"]
	var who := "%d %s" % [seat["animal"], Nickname.of_seat(seat)]
	if _shown != "" and who != _shown:
		_pop = 0.0
	_shown = who
	_seat = seat
	_animal = int(seat["animal"])
	_taken = taken
	_me = me
	_crown = crown
	_may = may
	_dice.visible = me
	_faces.visible = me
	_kick.visible = may and person and not me
	_sit.visible = not person
	for part: Node2D in [_back, _portrait, _front, _faces]:
		part.queue_redraw()


## Whether a click brings in another opponent.
func _may_choose() -> bool:
	return _may and not _seat.is_empty() and not _seat["person"]


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _front != null:
		_front.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var spot := event as InputEventMouse
	if spot == null:
		return
	var face := _face_at(spot.position) if _me else -1
	if face != _over_face and face >= 0 and _is_free(face):
		UiKit.sound(&"hover")
	_over_face = face
	var live := _may_choose() or (_me and (_is_free(face) if face >= 0 else spot.position.y < OVER + WINDOW))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if live else Control.CURSOR_ARROW
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT or not (_me or _may_choose()):
		return
	if button.pressed:
		_down = live
	elif _down:
		_down = false
		if not _me:
			UiKit.sound(&"click")
			level_wanted.emit(gang, (int(_seat["level"]) + 1) % AiLevels.COUNT)
		elif live:
			_choose(face if face >= 0 else _next())
	accept_event()


## This gang is neither the own one nor that of another person.
func _is_free(animal: int) -> bool:
	return animal != _animal and not _taken.has(animal)


func _next() -> int:
	for step in range(1, Animals.COUNT):
		if _is_free((_animal + step) % Animals.COUNT):
			return (_animal + step) % Animals.COUNT
	return _animal


func _choose(animal: int) -> void:
	if animal != _animal:
		UiKit.sound(&"pick")
		animal_wanted.emit(animal)


static func _face_spot(animal: int) -> Vector2:
	return FACE_FIRST + Vector2(FACE_STEP * float(animal), 0.0)


## The face there, or -1.
static func _face_at(at: Vector2) -> int:
	for i in Animals.COUNT:
		if at.distance_to(_face_spot(i)) < FACE_STEP * 0.5:
			return i
	return -1


func _get_tooltip(at: Vector2) -> String:
	var face := _face_at(at) if _me else -1
	if face < 0:
		return ""
	return tr("ROOM_TAKEN") if _taken.has(face) else tr(Animals.text(face))


func _process(delta: float) -> void:
	_time += delta
	var goal := 0.0
	if _may_choose():
		goal = -0.7 if _down else (1.0 if _over else 0.0)
	_grow = lerpf(_grow, goal, 1.0 - exp(-16.0 * delta))
	scale = Vector2.ONE * (1.0 + 0.03 * _grow)
	_pop = minf(1.0, _pop + delta / 0.3)
	var hop := sin(_pop * PI)
	var breath := sin(_time * 2.1)
	_portrait.scale = Vector2(1.0 - 0.006 * breath + 0.06 * hop, 1.0 + 0.010 * breath - 0.05 * hop)
	_portrait.rotation = sin(_time * 1.3) * 0.012 + maxf(_grow, 0.0) * sin(_time * 7.0) * 0.03
	_portrait.modulate.a = 0.45 if not _seat.is_empty() and _seat["person"] and not _seat["here"] else 1.0


func _draw_back(part: CanvasItem) -> void:
	part.draw_style_box(_plate, Rect2(0.0, OVER, SIZE.x, SIZE.y - OVER))
	var color := Palette.GANGS[_animal]
	var window := Rect2(6.0, OVER + 6.0, SIZE.x - 12.0, WINDOW - 6.0)
	var pane := StyleBoxFlat.new()
	pane.bg_color = color
	pane.corner_radius_top_left = 24
	pane.corner_radius_top_right = 24
	part.draw_style_box(pane, window)
	var middle := Vector2(SIZE.x * 0.5, OVER + WINDOW * 0.6)
	var frame := OpponentCard._rounded(window.grow(0.5), 24.0)
	for i in 12:
		var a := TAU * (float(i) + 0.25) / 12.0
		var ray := PackedVector2Array([middle, middle + Vector2.from_angle(a) * 500.0, middle + Vector2.from_angle(a + TAU / 24.0) * 500.0])
		for piece in Geometry2D.intersect_polygons(ray, frame):
			part.draw_colored_polygon(piece, color.lightened(0.22))


## Stands on the origin.
func _draw_portrait(part: CanvasItem) -> void:
	if _seat.is_empty():
		return
	var name := OpponentArt.of(int(_seat["level"]), _animal) if _seat["himself"] else OpponentArt.boss_of(_animal)
	OpponentArt.stand(part, name, Vector2(0.0, 8.0), OVER + WINDOW - 24.0)


func _draw_front(part: CanvasItem) -> void:
	if _seat.is_empty():
		return
	var y := OVER + WINDOW
	part.draw_rect(Rect2(6.0, y, SIZE.x - 12.0, 24.0), UiKit.PAPER)
	part.draw_rect(Rect2(3.0, y - 3.0, SIZE.x - 6.0, 6.0), UiKit.INK)
	# The sign of the gang, as on its flags.
	var corner := Vector2(34.0, OVER + 34.0)
	UiKit.shape(part, _animal, corner + Vector2(0, 3), 21.0, UiKit.SHADOW)
	UiKit.shape(part, _animal, corner, 21.0, UiKit.INK)
	UiKit.shape(part, _animal, corner, 16.5, Color.WHITE)
	if _crown:
		var top := Vector2(SIZE.x * 0.5, OVER - 22.0)
		UiKit.icon(part, &"crown", top, 25.0, UiKit.INK)
		UiKit.icon(part, &"crown", top + Vector2(0, 0.6), 19.0, UiKit.YELLOW)
	var person: bool = _seat["person"]
	var name := Nickname.of_seat(_seat)
	var tall := 34
	while tall > 20 and UiKit.text_width(name, tall) > SIZE.x - 40.0:
		tall -= 1
	UiKit.text(part, Vector2(SIZE.x * 0.5, y + 34.0), name, tall, UiKit.INK, 0)
	var word := ""
	var color := UiKit.PAPER_SHADE
	if not person:
		word = tr(AiLevels.text(int(_seat["level"])))
		color = OpponentArt.COLORS[int(_seat["level"])]
	elif not _seat["here"]:
		word = tr("ROOM_GONE")
	elif _me:
		word = tr("HUD_YOU")
		color = UiKit.YELLOW
	else:
		word = tr("ROOM_HERE")
		color = UiKit.GREEN
	_pill.bg_color = color
	var nuts := 0.0 if person else 84.0
	var w := UiKit.text_width(word, 22) + 40.0 + nuts
	var pill := Rect2(SIZE.x * 0.5 - w * 0.5, y + 64.0, w, 38.0)
	part.draw_style_box(_pill, pill)
	if not person:
		OpponentArt.nuts(part, int(_seat["level"]), Vector2(pill.position.x + 48.0, pill.get_center().y), 10.0, UiKit.INK)
	UiKit.text(part, Vector2(pill.end.x - 20.0, pill.get_center().y - 1.0), word, 22, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_RIGHT)
	if _may_choose():
		# Two tips say that there is more to choose from.
		for side: float in [-1.0, 1.0]:
			var tip := pill.get_center() + Vector2(side * (w * 0.5 + 20.0), 0.0)
			part.draw_colored_polygon(PackedVector2Array([tip + Vector2(side * 9.0, 0.0), tip + Vector2(-side * 5.0, -9.0), tip + Vector2(-side * 5.0, 9.0)]), UiKit.INK)


## As on GangCard. A gang somebody else has lies in the dark.
func _draw_faces(part: CanvasItem) -> void:
	for i in Animals.COUNT:
		var at := _face_spot(i)
		var mine := i == _animal
		var r := FACE + (2.5 if mine else 0.0)
		if mine:
			part.draw_circle(at, r + 6.0, UiKit.INK, true, -1.0, true)
			part.draw_circle(at, r + 3.5, UiKit.YELLOW, true, -1.0, true)
		OpponentArt.boss_face(part, i, at, r)
		if _taken.has(i):
			part.draw_circle(at, r + 2.0, Color(UiKit.INK, 0.66), true, -1.0, true)
		elif not mine and i != _over_face:
			part.draw_circle(at, r + 2.0, Color(UiKit.PAPER, 0.22), true, -1.0, true)
