class_name PauseScreen
extends UiOverlay
## The match stands still: go on, start over, read the how-to, change
## language, volume and graphics, or leave. A match with others does not wait
## and cannot be started over; the rest is the same.

signal resume_pressed
signal restart_pressed
signal help_pressed
signal menu_pressed

var _full: StickerButton


func _init(shared: bool = false) -> void:
	super._init(0.6)
	box.add_child(UiHeadline.new("MENU_TITLE" if shared else "PAUSE_TITLE", 60, UiKit.YELLOW, 12))
	if shared:
		var goes_on := Label.new()
		goes_on.text = "MENU_GOES_ON"
		goes_on.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		goes_on.add_theme_font_size_override(&"font_size", 24)
		box.add_child(goes_on)
	var resume := StickerButton.new("PAUSE_RESUME", UiKit.YELLOW, 36)
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	box.add_child(resume)
	var restart := StickerButton.new("PAUSE_RESTART", UiKit.PAPER, 28)
	restart.pressed.connect(func() -> void: restart_pressed.emit())
	restart.visible = not shared
	box.add_child(restart)
	var help := StickerButton.new("PAUSE_HELP", UiKit.PAPER, 28)
	help.pressed.connect(func() -> void: help_pressed.emit())
	box.add_child(help)
	var lang := StickerButton.new("PAUSE_LANG", UiKit.PAPER, 28)
	lang.pressed.connect(func() -> void: GameSettings.next_language())
	box.add_child(lang)
	box.add_child(VolumeBar.new(false, true))
	box.add_child(VolumeBar.new(true, true))
	var graphics := StickerButton.new(Quality.text_key(), UiKit.PAPER, 28)
	graphics.pressed.connect(func() -> void:
		GameSettings.next_quality()
		graphics.text = Quality.text_key())
	box.add_child(graphics)
	var screen := ScreenMode.one
	if screen != null and screen.possible:
		_full = StickerButton.new(_full_key(), UiKit.PAPER, 28)
		_full.pressed.connect(screen.toggle)
		screen.changed.connect(func() -> void: _full.text = _full_key())
		box.add_child(_full)
	space(6)
	var menu := StickerButton.new("ROOM_LEAVE" if shared else "PAUSE_MENU", UiKit.PAPER_SHADE, 28)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	box.add_child(menu)
	for child in box.get_children():
		if child is Button:
			(child as Button).custom_minimum_size.x = 380.0


func _full_key() -> String:
	return "PAUSE_FULL_ON" if ScreenMode.is_full() else "PAUSE_FULL_OFF"


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.keycode == KEY_P):
		get_viewport().set_input_as_handled()
		resume_pressed.emit()
