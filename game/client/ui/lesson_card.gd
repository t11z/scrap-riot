class_name LessonCard
extends Control
## The way into the tutorial, below the opponents: the coach looks out of a
## round window, next to it a word to newcomers. All of it is a button.

signal chosen

const SIZE := Vector2(560, 104)

## Nobody has been here yet: the card draws attention.
var fresh: bool = false

var _over := false
var _down := false
var _grow := 0.0
var _time := 0.0
var _plate: StyleBoxFlat
var _ribbon: StyleBoxFlat
var _body: Node2D


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.PAPER, 30, 5, 7)
	_ribbon = UiKit.sticker(UiKit.INK, 12, 4, 4)
	_ribbon.border_color = UiKit.PAPER
	_body = UiKit.layer(self, _draw_body)
	mouse_entered.connect(func() -> void:
		_over = true
		UiKit.sound(&"hover"))
	mouse_exited.connect(func() -> void:
		_over = false
		_down = false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _body != null:
		_body.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if button.pressed:
		_down = true
	elif _down:
		_down = false
		choose()
	accept_event()


func choose() -> void:
	UiKit.sound(&"click")
	chosen.emit()


func _process(delta: float) -> void:
	_time += delta
	_grow = lerpf(_grow, -0.6 if _down else (1.0 if _over else 0.0), 1.0 - exp(-18.0 * delta))
	scale = Vector2.ONE * (1.0 + 0.04 * _grow + (0.012 * sin(_time * 3.4) if fresh else 0.0))


func _draw_body(part: CanvasItem) -> void:
	part.draw_style_box(_plate, Rect2(Vector2.ZERO, SIZE))
	OpponentArt.coach_face(part, Vector2(58.0, SIZE.y * 0.5 - 6.0), 56.0)
	UiKit.text(part, Vector2(130.0, 34.0), tr("LESSON_TITLE"), 32, OpponentArt.COACH_COLOR, 0, HORIZONTAL_ALIGNMENT_LEFT)
	UiKit.text(part, Vector2(130.0, 71.0), tr("LESSON_HINT"), 21, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	if fresh:
		var s := tr("LEVEL_START")
		var room := Vector2(UiKit.text_width(s, 22) + 30.0, 38.0)
		part.draw_set_transform(Vector2(SIZE.x - room.x * 0.5 - 4.0, 2.0), 0.05)
		part.draw_style_box(_ribbon, Rect2(room * -0.5, room))
		UiKit.text(part, Vector2(0, -1), s, 22, UiKit.PAPER, 0)
		part.draw_set_transform(Vector2.ZERO)
