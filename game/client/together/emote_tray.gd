class_name EmoteTray
extends Control
## The stickers to choose from, on a plate. After one is sent the tray rests
## for a moment, as the server takes only so many.

signal chosen(id: int)

const REST := 1.0

## Whose stickers they are.
var animal := Animals.RACCOON:
	set(value):
		if value != animal:
			animal = value
			queue_redraw()

var _side := 84.0
var _columns := 8
var _over := -1
var _down := -1
var _grow := PackedFloat32Array()
var _rest := 0.0
var _plate: StyleBoxFlat
var _tag: StyleBoxFlat


func _init(columns: int, side: float) -> void:
	_columns = columns
	_side = side
	var rows := ceili(float(NetProtocol.EMOTES) / float(columns))
	custom_minimum_size = Vector2(float(columns), float(rows)) * side + Vector2(28.0, 20.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_grow.resize(NetProtocol.EMOTES)
	_plate = UiKit.sticker(UiKit.PAPER, 24, 4, 6)
	_tag = UiKit.sticker(UiKit.YELLOW, 12, 3, 3)
	mouse_exited.connect(func() -> void:
		_over = -1
		_down = -1)


func _spot(id: int) -> Vector2:
	return Vector2(14.0, 10.0) + Vector2(float(id % _columns) + 0.5, float(id / _columns) + 0.5) * _side


func _at(at: Vector2) -> int:
	for id in NetProtocol.EMOTES:
		if Rect2(_spot(id) - Vector2(_side, _side) * 0.5, Vector2(_side, _side)).has_point(at):
			return id
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _at((event as InputEventMouseMotion).position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if over >= 0 else Control.CURSOR_ARROW
			if over >= 0:
				UiKit.sound(&"hover")
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var id := _at((event as InputEventMouseButton).position)
		if (event as InputEventMouseButton).pressed:
			_down = id
		elif id >= 0 and id == _down:
			_down = -1
			if _rest <= 0.0:
				_rest = REST
				chosen.emit(id)
			else:
				UiKit.sound(&"deny")
		accept_event()


func _process(delta: float) -> void:
	var busy := _rest > 0.0
	_rest = maxf(0.0, _rest - delta)
	for id in NetProtocol.EMOTES:
		var goal := 0.0
		if id == _over and _rest <= 0.0:
			goal = -0.5 if id == _down else 1.0
		if absf(goal - _grow[id]) > 0.004:
			_grow[id] = lerpf(_grow[id], goal, 1.0 - exp(-18.0 * delta))
			busy = true
	if busy:
		queue_redraw()


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	var wait := 0.45 if _rest > 0.0 else 1.0
	for id in NetProtocol.EMOTES:
		if id != _over:
			_draw_one(id, wait)
	if _over >= 0:
		_draw_one(_over, wait)
		var word := tr(EmoteArt.key(_over))
		var w := UiKit.text_width(word, 22) + 28.0
		var at := _spot(_over) - Vector2(0.0, _side * 0.72)
		draw_style_box(_tag, Rect2(at.x - w * 0.5, at.y - 17.0, w, 34.0))
		UiKit.text(self, at + Vector2(0, -1), word, 22, UiKit.INK, 0)


func _draw_one(id: int, strength: float) -> void:
	var grow := _grow[id]
	draw_set_transform(_spot(id), 0.06 * sin(float(id) * 2.0) * (1.0 - grow))
	EmoteArt.draw(self, animal, id, Vector2.ZERO, _side * (0.94 + 0.24 * grow), strength)
	draw_set_transform(Vector2.ZERO)
