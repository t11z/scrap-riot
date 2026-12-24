class_name StartShow
extends Control
## Before a shared match: waits for the yards of the others, then counts
## down.

signal counted(number: int)

const GO_SHOWN := 0.9

var _left := -1.0
var _number := 9
var _age := 0.0
var _turn := 0.0
var _plate: StyleBoxFlat


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiKit.sticker(UiKit.PAPER, 24, 4, 6)


## Everybody is here: `seconds` from now the clock runs.
func count_down(seconds: float) -> void:
	_left = seconds


func _process(delta: float) -> void:
	_turn += delta
	_age += delta
	queue_redraw()
	if _number > 3 and _left < 0.0:
		return
	_left -= delta
	# The last word comes with the first step of the match.
	var number := clampi(ceili(_left), 0, 3)
	if number != _number:
		_number = number
		_age = 0.0
		counted.emit(number)
	if _left < -GO_SHOWN:
		queue_free()


func _draw() -> void:
	var middle := Vector2(size.x * 0.5, size.y * 0.42)
	if _number > 3:
		var s := tr("WAIT_YARD")
		var w := UiKit.text_width(s, 32) + 124.0
		var come := clampf(_age / 0.25, 0.0, 1.0)
		draw_style_box(_plate, Rect2(middle.x - w * 0.5, middle.y - 34.0 - (1.0 - come) * 30.0, w, 68.0))
		var at := middle + Vector2(-w * 0.5 + 44.0, -(1.0 - come) * 30.0)
		draw_set_transform(at, _turn * 2.4)
		UiKit.icon(self, &"nut", Vector2.ZERO, 21.0, UiKit.INK)
		draw_set_transform(Vector2.ZERO)
		UiKit.text(self, at + Vector2(38.0, -1.0), s, 32, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
		return
	var word := str(_number) if _number > 0 else tr("COUNT_GO")
	var tall := 230 if _number > 0 else 170
	var t := clampf(_age / 0.22, 0.0, 1.0)
	var grow := lerpf(1.9, 1.0, t * t * (3.0 - 2.0 * t)) + 0.05 * sin(clampf((_age - 0.22) / 0.2, 0.0, 1.0) * PI)
	var gone := clampf((_age - 0.78) / 0.2, 0.0, 1.0) if _number > 0 else clampf((_age - GO_SHOWN + 0.25) / 0.25, 0.0, 1.0)
	var colors: Array[Color] = [UiKit.YELLOW, UiKit.RED, Palette.gang(0), UiKit.PAPER]
	modulate.a = minf(t * 3.0, 1.0) * (1.0 - gone)
	draw_set_transform(middle, -0.05, Vector2.ONE * grow * (1.0 - 0.3 * gone))
	UiKit.text(self, Vector2.ZERO, word, tall, colors[_number], 34)
	draw_set_transform(Vector2.ZERO)
