class_name BenchPanel
extends PanelContainer
## Where the build panel was, once the own gang is out of a match that goes on
## without it: says so, and leads the view back to where things happen, into a
## new match or out.

signal follow_pressed
signal again_pressed
signal leave_pressed

var _text: Label
var _follow: StickerButton
var _key := ""


## `shared` is a match with others: that one cannot be started over.
func _init(gang: int, shared: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var plate := UiKit.sticker(UiKit.PAPER, 22, 4, 6)
	plate.set_content_margin_all(18)
	plate.content_margin_left = 24
	plate.content_margin_right = 24
	add_theme_stylebox_override(&"panel", plate)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 12)
	add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 14)
	rows.add_child(top)
	var sign := Control.new()
	sign.custom_minimum_size = Vector2(52, 52)
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign.draw.connect(func() -> void:
		UiKit.symbol(sign, gang, Vector2(26, 26), 26.0, UiKit.INK)
		UiKit.symbol(sign, gang, Vector2(26, 26), 21.5, Palette.gang(gang))
		UiKit.star(sign, Vector2(26, 25), 12.0, 0.2, UiKit.PAPER))
	top.add_child(sign)
	_text = Label.new()
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.size_flags_vertical = Control.SIZE_FILL
	_text.add_theme_font_size_override(&"font_size", 28)
	top.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	rows.add_child(row)
	_follow = StickerButton.new("BENCH_FOLLOW", UiKit.YELLOW, 26)
	_follow.pressed.connect(func() -> void: follow_pressed.emit())
	row.add_child(_follow)
	if not shared:
		var again := StickerButton.new("END_AGAIN", UiKit.PAPER, 26)
		again.pressed.connect(func() -> void: again_pressed.emit())
		row.add_child(again)
	var leave := StickerButton.new("ROOM_LEAVE" if shared else "END_MENU", UiKit.PAPER, 26)
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	row.add_child(leave)


## `partner`: somebody on the own side is still in it. `follows`: the view
## finds its way by itself right now.
func tell(partner: bool, follows: bool) -> void:
	var key := "BENCH_PARTNER" if partner else "BENCH_ALONE"
	if key != _key:
		_key = key
		_text.text = key
	_follow.disabled = follows
