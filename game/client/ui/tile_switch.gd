class_name TileSwitch
extends Control
## A few choices side by side on one plate, each with its name and a picture
## below it. A yellow tile lies under the one that is chosen and slides over
## when somebody clicks another.

signal chosen(which: int)

const TALL := 80.0
const TEXT := 27

## The one that is marked.
var shown: int = 0:
	set(v):
		if shown != v:
			shown = v
			_names.queue_redraw()
## Only to look at: somebody else chooses.
var locked: bool = false:
	set(v):
		if locked != v:
			locked = v
			_over = -1
			_names.queue_redraw()
## Those that cannot be had at the moment.
var barred: Array[int] = []:
	set(v):
		if barred != v:
			barred = v
			_names.queue_redraw()

var _count := 1
var _tile_size := Vector2.ZERO
var _over := -1:
	set(v):
		if _over != v:
			_over = v
			_names.queue_redraw()
## Where the tile lies: 0 under the first choice, 1 under the second ...
var _at := -1.0
var _nod := 0.0
var _plate: StyleBoxFlat
var _tile: StyleBoxFlat
var _mark: Node2D
var _names: Node2D


func _init(count: int, wide: float) -> void:
	_count = count
	_tile_size = Vector2(wide, TALL)
	custom_minimum_size = Vector2(wide * float(count), TALL)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.PAPER_SHADE, 26, 5, 6)
	_tile = UiKit.sticker(UiKit.YELLOW, 20, 4, 0)
	UiKit.layer(self, func(part: CanvasItem) -> void: part.draw_style_box(_plate, Rect2(Vector2.ZERO, size)))
	_mark = UiKit.layer(self, func(part: CanvasItem) -> void: part.draw_style_box(_tile, Rect2(_tile_size * -0.5, _tile_size).grow(-5.0)))
	_names = UiKit.layer(self, _draw_names)
	mouse_exited.connect(func() -> void: _over = -1)


## The name of a choice, in the language of the moment.
func _title(_which: int) -> String:
	return ""


## Draws the picture of a choice around a spot, with as much ink as the name
## above it (see `on_plate`).
func _picture(_part: CanvasItem, _which: int, _spot: Vector2, _ink: float) -> void:
	pass


## A colour as it looks on the plate with only so much ink. Nothing shows
## through, so shapes may overlap.
static func on_plate(color: Color, ink: float) -> Color:
	return UiKit.PAPER_SHADE.lerp(color, ink)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _names != null:
		_names.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var spot := event as InputEventMouse
	if spot == null or locked:
		return
	var at := clampi(int(spot.position.x / _tile_size.x), 0, _count - 1)
	if barred.has(at):
		_over = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	if at != _over and at != shown:
		UiKit.sound(&"hover")
	_over = at
	mouse_default_cursor_shape = Control.CURSOR_ARROW if at == shown else Control.CURSOR_POINTING_HAND
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			choose(at)
		accept_event()


func choose(which: int) -> void:
	if locked or which == shown or barred.has(which):
		return
	shown = which
	_nod = 1.0
	UiKit.sound(&"pick")
	chosen.emit(which)


## The next choice to the right, or to the left, that can be had.
func step(way: int) -> void:
	var to := shown + way
	while to >= 0 and to < _count:
		if not barred.has(to):
			choose(to)
			return
		to += way


func _process(delta: float) -> void:
	var goal := float(shown)
	_at = goal if _at < 0.0 else lerpf(_at, goal, 1.0 - exp(-16.0 * delta))
	_nod = maxf(0.0, _nod - delta * 3.0)
	_mark.position = Vector2(_tile_size.x * (_at + 0.5), TALL * 0.5)
	_mark.scale = Vector2.ONE * (1.0 + 0.05 * sin(_nod * PI))


func _draw_names(part: CanvasItem) -> void:
	for i in _count:
		var ink := 1.0 if i == shown or i == _over else 0.2 if barred.has(i) else 0.5
		var x := _tile_size.x * (float(i) + 0.5)
		UiKit.text(part, Vector2(x, 26.0), _title(i), TEXT, Color(UiKit.INK, ink), 0)
		_picture(part, i, Vector2(x, 56.0), ink)
