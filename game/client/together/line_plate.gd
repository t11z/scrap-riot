class_name LinePlate
extends Control
## Says that the line to the server is gone, or that nothing comes over it.

var key := "":
	set(v):
		if key != v:
			key = v
			visible = v != ""
			_age = 0.0
			queue_redraw()

var _age := 0.0
var _plate: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiKit.sticker(UiKit.RED, 22, 4, 6)
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	visible = false


func _process(delta: float) -> void:
	if visible:
		_age += delta
		queue_redraw()


func _draw() -> void:
	var s := tr(key)
	var w := UiKit.text_width(s, 30) + 118.0
	var pop := clampf(_age / 0.25, 0.0, 1.0)
	draw_set_transform(Vector2(0.0, 0.0), 0.0, Vector2.ONE * (0.7 + 0.3 * pop + 0.12 * sin(pop * PI)))
	draw_style_box(_plate, Rect2(-w * 0.5, -30.0, w, 60.0))
	var dot := Vector2(-w * 0.5 + 38.0, 0.0)
	# The plug tries to get back in.
	UiKit.disc(self, dot, 21.0, UiKit.PAPER, 3.0, 0.0)
	UiKit.icon(self, &"cable", dot + Vector2(sin(_age * 6.0) * 1.5, 0.0), 13.0, UiKit.INK)
	UiKit.text(self, Vector2(-w * 0.5 + 74.0, -1.0), s, 30, Color.WHITE, 6, HORIZONTAL_ALIGNMENT_LEFT)
	draw_set_transform(Vector2.ZERO)
