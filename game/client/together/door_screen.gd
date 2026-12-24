class_name DoorScreen
extends Control
## The way into a room: open a new one, or type the code of one that is
## there. Above it stands what everybody else will call this person.

signal open_wanted
signal join_wanted(code: String)
signal name_wanted
signal back_pressed

const CARD := Vector2(500.0, 430.0)
const GAP := 44.0

var _shade: TextureRect
var _head: UiHeadline
var _name: NamePlate
var _left: PanelContainer
var _right: PanelContainer
var _open: StickerButton
var _field: CodeField
var _back: StickerButton
var _trouble: TroublePlate
## What may help when it did not work.
var _next: StickerButton
var _does := Callable()
var _age := 0.0


## The nickname on a tag, and the die that rolls another one.
class NamePlate:
	extends Control
	signal rolled
	var name_text := "":
		set(v):
			if name_text != v:
				name_text = v
				_pop = 0.0
				_fit()
	var _pop := 1.0
	var _dice: UiButton
	var _plate: StyleBoxFlat

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = UiKit.sticker(UiKit.PAPER, 20, 4, 6)
		_dice = UiButton.new(&"dice", 25.0, "DOOR_DICE")
		_dice.fill = UiKit.YELLOW
		_dice.pressed.connect(func() -> void: rolled.emit())
		add_child(_dice)
		_fit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and _dice != null:
			_fit()

	func _fit() -> void:
		size = Vector2(UiKit.text_width(tr("DOOR_NAME"), 26) + UiKit.text_width(name_text, 40) + 132.0, 68.0)
		_dice.position = Vector2(size.x - _dice.size.x - 6.0, (size.y - _dice.size.y) * 0.5)
		queue_redraw()

	func _process(delta: float) -> void:
		if _pop < 1.0:
			_pop = minf(1.0, _pop + delta / 0.3)
			queue_redraw()

	func _draw() -> void:
		draw_style_box(_plate, Rect2(Vector2.ZERO, size))
		var word := tr("DOOR_NAME")
		UiKit.text(self, Vector2(26.0, size.y * 0.5), word, 26, Color(UiKit.INK, 0.75), 0, HORIZONTAL_ALIGNMENT_LEFT)
		var x := 26.0 + UiKit.text_width(word, 26) + 16.0
		var tall := int(40.0 * (1.0 + 0.16 * sin(_pop * PI)))
		UiKit.text(self, Vector2(x, size.y * 0.5 - 1.0), name_text, tall, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)


## Says why it did not work.
class TroublePlate:
	extends Control
	var key := "":
		set(v):
			key = v
			_age = 0.0
			visible = v != ""
			queue_redraw()
	var _age := 0.0
	var _plate: StyleBoxFlat

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = UiKit.sticker(UiKit.RED, 18, 4, 5)
		visible = false

	func _process(delta: float) -> void:
		if visible and _age < 0.4:
			_age += delta
			queue_redraw()

	func _draw() -> void:
		var s := tr(key)
		var w := UiKit.text_width(s, 27) + 56.0
		var pop := clampf(_age / 0.3, 0.0, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * (0.7 + 0.3 * pop + 0.12 * sin(pop * PI)))
		draw_style_box(_plate, Rect2(-w * 0.5, -25.0, w, 50.0))
		UiKit.text(self, Vector2(0, -1), s, 27, Color.WHITE, 6)
		draw_set_transform(Vector2.ZERO)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiKit.theme()
	_shade = UiKit.shade(0.55, 0.9)
	add_child(_shade)
	_head = UiHeadline.new("DOOR_TITLE", 62, UiKit.PAPER, 13)
	add_child(_head)
	_name = NamePlate.new()
	_name.rolled.connect(func() -> void: name_wanted.emit())
	add_child(_name)

	_open = StickerButton.new("DOOR_NEW", UiKit.YELLOW, 46)
	_open.pressed.connect(func() -> void: open_wanted.emit())
	_left = _card([_open, _hint("DOOR_NEW_HINT")])
	_field = CodeField.new()
	_field.complete.connect(func(code: String) -> void: join_wanted.emit(code))
	_right = _card([_title("DOOR_CODE"), _field])

	_trouble = TroublePlate.new()
	add_child(_trouble)
	_back = StickerButton.new("BACK", UiKit.PAPER, 28)
	_back.pressed.connect(func() -> void: back_pressed.emit())
	add_child(_back)
	_next = StickerButton.new("DOOR_AGAIN", UiKit.YELLOW, 28)
	_next.pressed.connect(func() -> void: _does.call())
	_next.visible = false
	add_child(_next)
	resized.connect(_layout)


func _card(inside: Array[Control]) -> PanelContainer:
	var card := PanelContainer.new()
	var plate := UiKit.sticker(UiKit.PAPER, 34, 6, 10)
	plate.set_content_margin_all(30)
	card.add_theme_stylebox_override(&"panel", plate)
	card.custom_minimum_size = CARD
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override(&"separation", 22)
	for c in inside:
		c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(c)
	card.add_child(box)
	add_child(card)
	return card


func _title(key: String) -> Label:
	var label := Label.new()
	label.text = key
	label.add_theme_font_size_override(&"font_size", 34)
	return label


func _hint(key: String) -> Label:
	var label := Label.new()
	label.text = key
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = CARD.x - 110.0
	label.add_theme_font_size_override(&"font_size", 25)
	return label


func show_name(words: PackedInt32Array) -> void:
	_name.name_text = Nickname.text(words)
	_layout()


## Knocks at a door and waits for the answer.
func wait(code: String = "") -> void:
	if code != "":
		_field.fill(code)
	else:
		_open.text = "DOOR_KNOCKING"
	_field.busy = true
	_open.disabled = true
	_trouble.key = ""
	_next.visible = false
	_layout()


## The answer was no. The code stays if it was not to blame.
func refuse(key: String, keep: bool = false) -> void:
	if keep:
		_field.busy = false
	else:
		_field.refuse()
	_open.disabled = false
	_open.text = "DOOR_NEW"
	_trouble.key = key
	UiKit.sound(&"deny")


## Puts a button beside the way back.
func offer(key: String, does: Callable) -> void:
	_next.text = key
	_does = does
	_next.visible = true
	_layout()


func _ready() -> void:
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _back != null:
		_layout.call_deferred()


func _layout() -> void:
	var s := size
	var top := maxf(s.y * 0.5 - CARD.y * 0.5 + 34.0, 230.0)
	_head.size = _head.custom_minimum_size
	_head.position = Vector2((s.x - _head.size.x) * 0.5, top * 0.24 - _head.size.y * 0.5)
	_name.position = Vector2((s.x - _name.size.x) * 0.5, top * 0.67 - _name.size.y * 0.5)
	_left.size = CARD
	_right.size = CARD
	_left.position = Vector2(s.x * 0.5 - GAP * 0.5 - CARD.x, top)
	_right.position = Vector2(s.x * 0.5 + GAP * 0.5, top)
	_back.reset_size()
	_next.reset_size()
	var below := top + CARD.y
	_trouble.position = Vector2(s.x * 0.5, below + (s.y - below) * 0.30)
	var row := _back.size.x + (_next.size.x + 20.0 if _next.visible else 0.0)
	_back.position = Vector2((s.x - row) * 0.5, below + (s.y - below) * 0.72 - _back.size.y * 0.5)
	_next.position = _back.position + Vector2(_back.size.x + 20.0, 0.0)


func _process(delta: float) -> void:
	_age += delta
	modulate.a = clampf(_age / 0.18, 0.0, 1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		back_pressed.emit()
