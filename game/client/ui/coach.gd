class_name Coach
extends Control
## Granny Sprocket, who shows newcomers how it is done: she leans over the
## small map and calls through her traffic cone what to do next. Below the
## text a nut fills for every step that is done. The origin is the upper
## right corner of the small map.

signal skip_pressed

const TALL := 226.0
const TEXT := 24
const WIDE := 396.0
const PAD := 22.0
## Her bubble pops up first.
const SPEAKS_AFTER := 0.22
## The mouth of the cone, seen from the foot of the picture.
const CONE := Vector2(-126.0, -166.0)

var steps: int = 0
var done: int = 0
## Speaks what she says, if there is somebody who can.
var voice: CoachVoice = null

var _key := ""
var _next := ""
var _age := 0.0
var _said := 0.0
var _cheer := 0.0
var _speaks := 0.0
var _happy := false
var _plate: StyleBoxFlat
var _tag: StyleBoxFlat
var _portrait: Node2D
var _bubble: Node2D
var _skip: StickerButton
var _room := Rect2()


func _init(p_steps: int) -> void:
	steps = p_steps
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate = UiKit.sticker(UiKit.PAPER, 22, 4, 6)
	_tag = UiKit.sticker(OpponentArt.COACH_COLOR, 11, 4, 3)
	_portrait = UiKit.layer(self, func(part: CanvasItem) -> void: OpponentArt.coach(part, Vector2.ZERO, TALL, _happy))
	_bubble = UiKit.layer(self, _draw_bubble)
	_skip = StickerButton.new("TUTOR_SKIP", UiKit.PAPER_SHADE, 17)
	_skip.pressed.connect(func() -> void: skip_pressed.emit())
	add_child(_skip)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _skip != null:
		_layout.call_deferred()


## Says the text with this key; `next` is what probably follows.
func say(key: String, next: String = "") -> void:
	_key = key
	_next = next
	_said = 0.0
	_happy = false
	_portrait.queue_redraw()
	_layout()
	_call_out()


## Something has been done: the next nut fills, and she is glad.
func cheer(p_done: int) -> void:
	done = p_done
	_cheer = 1.0
	_happy = true
	_portrait.queue_redraw()
	_bubble.queue_redraw()
	if voice != null:
		voice.hush()
	UiKit.sound(&"nut")


## She still waits: a nod, and she says it once more.
func nudge() -> void:
	if voice != null and voice.is_busy():
		return
	_said = 0.0
	_call_out()


## Something beside her text that somebody else shows (see Pointer), said when
## she has nothing else to say. Returns whether she could.
func add(key: String) -> bool:
	if voice == null or not voice.has(key):
		return true
	if voice.is_busy():
		return false
	voice.say(key, 0.0, _next)
	return true


## Her voice, or a sound in its place.
func _call_out() -> void:
	if voice != null and voice.has(_key):
		UiKit.sound(&"coach_speaks")
		voice.say(_key, SPEAKS_AFTER, _next)
	else:
		UiKit.sound(&"coach")


func _layout() -> void:
	var lines := UiKit.font().get_multiline_string_size(tr(_key), HORIZONTAL_ALIGNMENT_LEFT, WIDE, TEXT)
	_skip.reset_size()
	var high := lines.y + 34.0 + maxf(_skip.size.y, 30.0) + 20.0
	_room = Rect2(-WIDE - PAD * 2.0, -high * 0.5, WIDE + PAD * 2.0, high)
	_bubble.queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	_said += delta
	var come := clampf(_age / 0.4, 0.0, 1.0)
	come = 1.0 - (1.0 - come) * (1.0 - come)
	_cheer = maxf(0.0, _cheer - delta)
	# Her feet are behind the small map.
	var foot := Vector2(-138.0, 14.0 + TALL * (1.0 - come) - absf(sin(_cheer * PI * 2.0)) * 20.0)
	_portrait.position = foot
	_speaks = move_toward(_speaks, 1.0 if voice != null and voice.is_speaking() else 0.0, delta * 6.0)
	_portrait.rotation = 0.035 * sin(_age * 1.6) + 0.09 * sin(_said * 16.0) * clampf(1.0 - _said * 1.6, 0.0, 1.0) + 0.022 * _speaks * sin(_age * 11.0) * sin(_age * 2.3)
	_portrait.scale = Vector2(1.0, 1.0 + 0.012 * _speaks * sin(_age * 17.0))
	var pop := clampf((_said - 0.05) / 0.22, 0.0, 1.0) * come
	_bubble.position = foot + CONE + Vector2(-16.0, 14.0 - maxf(0.0, _room.end.y - 128.0))
	_bubble.scale = Vector2.ONE * maxf(0.75 + 0.25 * pop + 0.12 * sin(pop * PI), 0.001)
	_bubble.visible = _key != "" and come >= 1.0
	_skip.visible = _bubble.visible
	_skip.position = _bubble.position + Vector2(_room.end.x - 22.0 - PAD - _skip.size.x, _room.end.y - _skip.size.y - 12.0)
	if _cheer > 0.0:
		_bubble.queue_redraw()


## Drawn from the tip of the tail to the left.
func _draw_bubble(part: CanvasItem) -> void:
	var f := UiKit.font()
	var r := Rect2(_room.position + Vector2(-22.0, 0.0), _room.size)
	part.draw_style_box(_plate, r)
	part.draw_colored_polygon(PackedVector2Array([Vector2(-28, -15), Vector2(6, -4), Vector2(-28, 15)]), UiKit.INK)
	part.draw_colored_polygon(PackedVector2Array([Vector2(-30, -9), Vector2(-7, -3), Vector2(-30, 9)]), UiKit.PAPER)
	var name := tr("COACH_NAME")
	var tag := Rect2(r.position + Vector2(18.0, -19.0), Vector2(UiKit.text_width(name, 18) + 26.0, 31.0))
	part.draw_style_box(_tag, tag)
	UiKit.text(part, tag.get_center() + Vector2(0, -1), name, 18, UiKit.PAPER, 4)
	part.draw_multiline_string(f, r.position + Vector2(PAD, 24.0 + f.get_ascent(TEXT)), tr(_key), HORIZONTAL_ALIGNMENT_LEFT, WIDE, TEXT, -1, UiKit.INK)
	for i in steps:
		var at := Vector2(r.position.x + PAD + 9.0 + 21.0 * float(i), r.end.y - 28.0)
		var full := i < done
		var grow := 1.0 + (0.9 * sin(clampf(_cheer, 0.0, 1.0) * PI) if i == done - 1 else 0.0)
		UiKit.icon(part, &"nut" if full else &"nut_empty", at, 8.5 * grow, OpponentArt.COACH_COLOR if full else Color(UiKit.INK, 0.55))
