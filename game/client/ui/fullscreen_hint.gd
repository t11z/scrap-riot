class_name FullscreenHint
extends Control
## A small tag in the corner while the game does not fill the screen: the
## key that changes that, and what it does. A click on the tag does the
## same. Gone as soon as the screen is full.

const TALL := 46.0

var _body: Node2D
var _plate: StyleBoxFlat
var _cap: StyleBoxFlat
var _over := false
var _down := false
var _grow := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	process_mode = Node.PROCESS_MODE_ALWAYS
	_plate = UiKit.sticker(UiKit.PAPER, 16, 4, 5)
	_cap = UiKit.sticker(UiKit.YELLOW, 8, 3, 3)
	_body = UiKit.layer(self, _draw_body)
	mouse_entered.connect(func() -> void: _over = true)
	mouse_exited.connect(func() -> void:
		_over = false
		_down = false)
	_fit()


func _ready() -> void:
	var screen := ScreenMode.one
	if screen != null:
		screen.changed.connect(_show)
	_show()


func _show() -> void:
	var screen := ScreenMode.one
	visible = screen != null and screen.possible and not ScreenMode.is_full()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _body != null:
		_fit()


func _fit() -> void:
	size = Vector2(UiKit.text_width(tr("HINT_FULLSCREEN"), 22) + 74.0, TALL)
	_body.position = size * 0.5
	_body.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if mb.pressed:
		_down = true
	elif _down:
		_down = false
		UiKit.sound(&"click")
		if ScreenMode.one != null:
			ScreenMode.one.toggle()


func _process(delta: float) -> void:
	var goal := -0.6 if _down else (1.0 if _over else 0.0)
	if absf(goal - _grow) > 0.005:
		_grow = lerpf(_grow, goal, 1.0 - exp(-22.0 * delta))
		_body.scale = Vector2.ONE * (1.0 + 0.06 * _grow)


func _draw_body(part: CanvasItem) -> void:
	var r := Rect2(-size * 0.5, size)
	part.draw_style_box(_plate, r)
	var key := Rect2(r.position + Vector2(11.0, 8.0), Vector2(30.0, 28.0))
	part.draw_style_box(_cap, key)
	UiKit.text(part, key.get_center() + Vector2(0, -0.5), OS.get_keycode_string(ScreenMode.KEY), 20, UiKit.INK, 0)
	UiKit.text(part, Vector2(key.end.x + 11.0, -1.0), tr("HINT_FULLSCREEN"), 22, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
