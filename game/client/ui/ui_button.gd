class_name UiButton
extends Control
## A round button with a drawn sign. Grows a little under the pointer and
## dips when pressed.

signal pressed

## Name of the sign (see UiKit.icon).
var sign: StringName = &""
var fill: Color = UiKit.PAPER
var ink: Color = UiKit.INK
var radius: float = 26.0
## Drawn as switched on: the fill turns to `glow`.
var active: bool = false:
	set(v):
		if active != v:
			active = v
			queue_redraw()
var glow: Color = UiKit.YELLOW
var enabled: bool = true:
	set(v):
		if enabled != v:
			enabled = v
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
			queue_redraw()

## Key of the text that shows when the pointer rests on the button.
var tip_key: String = "":
	set(v):
		tip_key = v
		tooltip_text = tr(v) if v != "" else ""

var _over := false
var _down := false
var _grow := 0.0


func _init(p_sign: StringName = &"", p_radius: float = 26.0, tip: String = "") -> void:
	sign = p_sign
	radius = p_radius
	tooltip_auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tip_key = tip
	custom_minimum_size = Vector2.ONE * (radius * 2.0 + 14.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: _over = true)
	mouse_exited.connect(func() -> void:
		_over = false
		_down = false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and tip_key != "":
		tooltip_text = tr(tip_key)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_down = true
			elif _down:
				_down = false
				if enabled:
					UiKit.sound(&"click")
					pressed.emit()
				else:
					UiKit.sound(&"deny")
			accept_event()
			queue_redraw()


func _process(delta: float) -> void:
	var goal := 0.0
	if enabled:
		goal = -0.6 if _down else (1.0 if _over else 0.0)
	if absf(goal - _grow) > 0.005:
		_grow = lerpf(_grow, goal, 1.0 - exp(-22.0 * delta))
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var s := 1.0 + 0.09 * _grow
	draw_set_transform(c, 0.0, Vector2(s, s))
	var body := glow if active else fill
	if not enabled:
		body = UiKit.PAPER_SHADE
	UiKit.disc(self, Vector2.ZERO, radius, body, 4.0, 5.0 if not _down else 2.0)
	UiKit.icon(self, sign, Vector2.ZERO, radius * 0.56, ink if enabled else Color(ink, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
