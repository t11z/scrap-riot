class_name SoundBoard
extends Control
## Every sound of the game on a button, to listen through them. Each press
## plays the next recording of that sound, as it is: no variation, no place
## in the yard. The pieces of music come first; the button of the one that
## plays stops it. What the gangs say has a button for each of the animals.
## Opened with --soundboard.

var _bank: SoundBank


func _init(bank: SoundBank, music: Music) -> void:
	_bank = bank
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var back := ColorRect.new()
	back.color = Color(0.13, 0.10, 0.08)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24.0
	scroll.offset_top = 24.0
	scroll.offset_right = -24.0
	scroll.offset_bottom = -24.0
	add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	scroll.add_child(grid)

	for piece in music.names():
		var button := Button.new()
		button.custom_minimum_size = Vector2(290.0, 52.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text = "music: %s" % piece
		button.pressed.connect(func() -> void: music.audition(piece))
		grid.add_child(button)

	for sound in bank.names():
		for animal in Animals.COUNT if SoundBank.is_voice(sound) else 1:
			var button := Button.new()
			button.custom_minimum_size = Vector2(290.0, 52.0)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.text = _label(sound, animal, 0)
			button.pressed.connect(func() -> void:
				var played := _bank.audition(sound, animal)
				button.text = _label(sound, animal, played + 1))
			grid.add_child(button)


func _label(sound: StringName, animal: int, played: int) -> String:
	var said := SoundBank.spoken(sound, animal)
	var n := _bank.variants(sound, animal)
	if played <= 0:
		return "%s  (%d)" % [said, n]
	return "%s  %d / %d" % [said, played, n]
