class_name UiHeadline
extends Control
## A line of big outlined text, as on a sticker. Pops in with a bounce.

## Key of the language file. Wins over `plain`.
var key: String = "":
	set(v):
		key = v
		_fit()
## Text that is shown as it is.
var plain: String = "":
	set(v):
		plain = v
		_fit()
var font_size: int = 64
var color: Color = UiKit.PAPER
var outline: int = 12
var outline_color: Color = UiKit.INK
var bounce: bool = true

var _age := 0.0


func _init(p_key: String = "", p_size: int = 64, p_color: Color = UiKit.PAPER, p_outline: int = 12) -> void:
	font_size = p_size
	color = p_color
	outline = p_outline
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	key = p_key


func shown() -> String:
	return tr(key) if key != "" else plain


func _fit() -> void:
	custom_minimum_size = Vector2(
			UiKit.text_width(shown(), font_size) + float(outline) * 2.0 + 8.0,
			float(font_size) * 1.25 + float(outline))
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_fit()


func _process(delta: float) -> void:
	if bounce and _age < 0.6:
		_age += delta
		queue_redraw()


func _draw() -> void:
	var s := 1.0
	if bounce and _age < 0.6:
		var t := clampf(_age / 0.6, 0.0, 1.0)
		s = 1.0 + 0.4 * sin(t * PI) * (1.0 - t)
	draw_set_transform(size * 0.5, 0.0, Vector2(s, s))
	UiKit.text(self, Vector2(0, float(font_size) * 0.04), shown(), font_size, color, outline,
			HORIZONTAL_ALIGNMENT_CENTER, outline_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
