class_name OpponentBubble
extends Control
## The opponent speaks up: he leans in from the right edge of the screen, a
## bubble next to him, and is gone again after some seconds.

const LIFE := 5.2
const TALL := 236.0
const TEXT_WIDTH := 400.0

var level: int = 0
var animal: int = 0
## Whether there are more gangs than his to fight. Then the sign of his is on
## the portrait.
var among_others: bool = false

var _age := 0.0
var _life := LIFE
var _text := ""
var _plate: StyleBoxFlat
var _portrait: Node2D
var _bubble: Node2D


func _init(p_level: int, p_animal: int, p_among_others: bool) -> void:
	level = p_level
	animal = p_animal
	among_others = p_among_others
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.PAPER, 22, 4, 6)
	_bubble = UiKit.layer(self, _draw_bubble)
	_portrait = UiKit.layer(self, func(part: CanvasItem) -> void:
		OpponentArt.stand(part, OpponentArt.of(level, animal), Vector2.ZERO, TALL)
		OpponentArt.name_plate(part, level, Vector2(-6.0, -4.0), 24, 0.06)
		if among_others:
			UiKit.disc(part, Vector2(-92.0, -TALL + 34.0), 24.0, UiKit.PAPER)
			UiKit.shape(part, animal, Vector2(-92.0, -TALL + 34.0), 13.0, Palette.GANGS[animal]))
	visible = false


## Says the text with this key.
func say(key: String) -> void:
	_text = tr(key)
	_age = 0.0
	_life = LIFE
	visible = true
	_bubble.queue_redraw()
	_process(0.0)
	UiKit.sound(&"greeting")


## Something else needs the place: he goes at once.
func hush() -> void:
	_life = minf(_life, _age + 0.3)


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if _age >= _life:
		visible = false
		return
	var come := clampf(_age / 0.35, 0.0, 1.0)
	var go := clampf((_life - _age) / 0.3, 0.0, 1.0)
	var here := 1.0 - (1.0 - come) * (1.0 - come)
	here *= go * go
	# From the origin, the edge of the screen, to the left.
	_portrait.position = Vector2(-120.0 * here + 130.0 * (1.0 - here), TALL)
	_portrait.rotation = -0.10 * here + 0.03 * sin(_age * 6.0) * clampf(2.4 - _age, 0.0, 1.0)
	var pop := clampf((_age - 0.28) / 0.25, 0.0, 1.0)
	_bubble.position = Vector2(-226.0, 96.0)
	_bubble.scale = Vector2.ONE * maxf((0.5 + 0.5 * pop + 0.16 * sin(pop * PI)) * minf(pop * 4.0, 1.0) * go, 0.001)


## The bubble, drawn from the tip of its tail to the left.
func _draw_bubble(part: CanvasItem) -> void:
	var f := UiKit.font()
	var lines := f.get_multiline_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH, 25)
	var w := minf(lines.x, TEXT_WIDTH) + 44.0
	var h := lines.y + 32.0
	var r := Rect2(-24.0 - w, -h * 0.5, w, h)
	part.draw_style_box(_plate, r)
	part.draw_colored_polygon(PackedVector2Array([Vector2(-30, -14), Vector2(4, 2), Vector2(-30, 16)]), UiKit.INK)
	part.draw_colored_polygon(PackedVector2Array([Vector2(-32, -8), Vector2(-8, 2), Vector2(-32, 11)]), UiKit.PAPER)
	part.draw_multiline_string(f, r.position + Vector2(22.0, 16.0 + f.get_ascent(25)), _text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH, 25, -1, UiKit.INK)
