class_name HelpScreen
extends UiOverlay
## The rules on one sheet, a sign and a short line each: on the left what it
## is about, on the right what the hands do. Or only what the big riot has
## more than the little one.

signal closed

const COLUMNS: Array = [
	[
		[&"goal", "HELP_GOAL"],
		[&"home", "HELP_SIEGE"],
		[&"link", "HELP_SUPPLY"],
		[&"swap", "HELP_CHOICE"],
		[&"market", "HELP_LEVELS"],
		[&"eye", "HELP_FOG"],
	],
	[
		[&"mouse_left", "HELP_SELECT"],
		[&"mouse_right", "HELP_ORDER"],
		[&"rally", "HELP_FLAG"],
		[&"build", "HELP_BUILD"],
		[&"camera", "HELP_CAMERA"],
		[&"map", "HELP_MAP"],
		[&"keys", "HELP_KEYS"],
	],
]
const NEWS: Array = [[&"garage", "HELP_MORE"], [&"swap", "HELP_TWO"], [&"eye", "HELP_FOG"]]
## What reads differently in the little riot.
const LITTLE := {
	"HELP_CHOICE": [&"swap", "HELP_CHOICE_ONE"],
	"HELP_FOG": [&"boards", "HELP_CLOSED"],
}
const WIDE := 590.0


## The sign in front of a line.
class Sign:
	extends Control

	var sign: StringName = &""
	var fill: Color = UiKit.YELLOW

	func _init(p_sign: StringName, p_fill: Color) -> void:
		sign = p_sign
		fill = p_fill
		custom_minimum_size = Vector2(56, 50)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(26, size.y * 0.5 - 2.0)
		UiKit.disc(self, c, 22.0, fill, 4.0, 3.0)
		var type := UiKit.BUILDING_SIGNS.find(sign)
		if type >= 0:
			UiKit.building(self, type, c, 14.0, UiKit.INK)
		else:
			UiKit.icon(self, sign, c, 12.5, UiKit.INK)


func _init(gang: int = 0, lives: int = SimDefs.HQ_LIVES, riot: int = RiotSize.BIG, news: bool = false) -> void:
	super._init(0.66)
	box.add_theme_constant_override(&"separation", 4)
	box.add_child(UiHeadline.new("HELP_NEWS" if news else "HELP_TITLE", 54, UiKit.YELLOW, 12))
	var tints: Array[Color] = [UiKit.YELLOW, Palette.gang(gang).lerp(Color.WHITE, 0.3)]
	var sheet := HBoxContainer.new()
	sheet.add_theme_constant_override(&"separation", 40)
	box.add_child(sheet)
	var columns: Array = [NEWS] if news else COLUMNS
	for c in columns.size():
		var column := VBoxContainer.new()
		column.add_theme_constant_override(&"separation", 8)
		sheet.add_child(column)
		for spec: Array in columns[c]:
			column.add_child(_line(LITTLE.get(spec[1], spec) if riot == RiotSize.SMALL else spec, tints[c], lives, riot))
	space(8)
	var ok := StickerButton.new("HELP_OK", UiKit.YELLOW, 36)
	ok.pressed.connect(func() -> void: closed.emit())
	row([ok])


func _line(spec: Array, tint: Color, lives: int, riot: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 14)
	line.add_child(Sign.new(spec[0], tint))
	var label := Label.new()
	label.text = spec[1]
	if spec[0] == &"goal" and lives > 1:
		label.text = tr("HELP_GOAL_LIVES") % lives
	elif spec[1] == "HELP_SIEGE":
		label.text = tr("HELP_SIEGE") % int(SimDefs.SIEGE_SECONDS)
	elif spec[1] == "HELP_KEYS":
		# A key for the special move of every slot.
		label.text = tr("HELP_KEYS") % ("C" if RiotSize.slots(riot) == 1 else "C V")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(WIDE, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_size_override(&"font_size", 24)
	label.add_theme_constant_override(&"line_spacing", -2)
	line.add_child(label)
	return line


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.keycode == KEY_ENTER or key.keycode == KEY_SPACE):
		get_viewport().set_input_as_handled()
		closed.emit()
