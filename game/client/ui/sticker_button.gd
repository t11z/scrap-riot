class_name StickerButton
extends Button
## A text button of the menus: a sticker that grows under the pointer and
## dips when pressed. Its text is a key of the language file.

var _grow := 0.0
var _goal := 0.0


func _init(key: String = "", fill: Color = UiKit.YELLOW, font_size: int = 30) -> void:
	text = key
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_size_override(&"font_size", font_size)
	if not fill.is_equal_approx(UiKit.YELLOW):
		var boxes := UiKit.button_boxes(fill)
		add_theme_stylebox_override(&"normal", boxes[0])
		add_theme_stylebox_override(&"hover", boxes[1])
		add_theme_stylebox_override(&"pressed", boxes[2])
		add_theme_stylebox_override(&"disabled", boxes[3])
	mouse_entered.connect(func() -> void:
		_goal = 1.0
		UiKit.sound(&"hover"))
	mouse_exited.connect(func() -> void: _goal = 0.0)
	button_down.connect(func() -> void: _goal = -0.7)
	button_up.connect(func() -> void: _goal = 1.0 if is_hovered() else 0.0)
	pressed.connect(func() -> void: UiKit.sound(&"click"))
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _process(delta: float) -> void:
	_grow = lerpf(_grow, _goal, 1.0 - exp(-20.0 * delta))
	scale = Vector2.ONE * (1.0 + 0.06 * _grow)
