class_name Hud
extends CanvasLayer
## Everything a match shows on top of the yard: who is winning, the clock,
## what the headquarters builds, the picked troops and their orders, and a
## short line whenever something happens.

signal again_pressed
signal leave_pressed
signal pause_pressed
signal help_pressed
## A sticker for the others in the match.
signal emote_chosen(id: int)

## As large as four in a row can be beside the opponent's portrait.
const CORNER_BUTTON := 21.0


## A plate that says what the next click on the ground will do.
class ModeHint:
	extends Control

	var key: String = "":
		set(v):
			key = v
			visible = v != ""
			_body.queue_redraw()
	## It will not do there: the plate is red, and `key` says why.
	var bad: bool = false
	var _plate: StyleBoxFlat
	var _red: StyleBoxFlat
	var _time := 0.0
	## The plate with its text: drawn once, then it only bobs.
	var _body: Node2D

	func say(p_key: String, p_bad: bool) -> void:
		if p_key != key or p_bad != bad:
			bad = p_bad
			key = p_key

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = UiKit.sticker(UiKit.YELLOW, 16, 4, 5)
		_red = UiKit.sticker(UiKit.RED, 16, 4, 5)
		_body = UiKit.layer(self, _draw_body)
		visible = false

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and _body != null:
			_body.queue_redraw()

	func _process(delta: float) -> void:
		_time += delta
		if visible:
			_body.position.y = sin(_time * 5.0) * 2.5

	func _draw_body(part: CanvasItem) -> void:
		var s := tr(key)
		var w := UiKit.text_width(s, 26) + 48.0
		var r := Rect2(-w * 0.5, -22.0, w, 44.0)
		part.draw_style_box(_red if bad else _plate, r)
		UiKit.text(part, r.get_center() + Vector2(0, -1), s, 26, Color.WHITE if bad else UiKit.INK, 5 if bad else 0)


var scene: MatchScene
## The gang shown on the left: the one played at this screen.
var gang: int = 0
var rival: int = 1
## Nobody plays here: the computer plays both sides.
var watching: bool = false
## Off while a menu lies over a match that goes on: the keys are for it then.
var awake: bool = true
## Counted for the end of the match.
var built: int = 0
var sent_flying: int = 0
var lost: int = 0

var _root: Control
var _studio: IconStudio
var _tug: TugBar
## In its place when more than two gangs play, else null.
var _many: GangBar
var _banners: BannerStack
var _build: BuildPanel
var _chooser: DoctrineChooser
var _select: SelectPanel
var _hint: ModeHint
var _map: MiniMap
var _card: TroopCard
var _bubble: OpponentBubble
var _face: UiButton
var _tray: EmoteTray
var _sound: UiButton
var _music: UiButton
## In place of the build panel once the own gang is out, else null.
var _bench: BenchPanel
## Leads the view of somebody who looks on, until he moves it himself.
var _director: Director
var _jump_target := Vector2.ZERO
var _jump_until := -1.0
var _minute_said := false
var _lives_said := false
## When each sector was last taken, by its id.
var _taken: Dictionary = {}
## When this person last took a building off the plan.
var _unplanned := -10.0
## Where the mouse was when the tutorial went on. No card comes up while it
## rests there.
var _hushed_at := Vector2.INF


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	layer = 10
	watching = scene.local_gang < 0
	gang = maxi(scene.local_gang, 0)
	rival = scene.rival()

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	# The signs of the buildings are one large picture for all sizes.
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_root)

	# Under everything else on the screen.
	var names := BuildingSigns.new()
	_root.add_child(names)
	names.setup(scene)

	_tug = TugBar.new()
	_tug.left_gang = gang
	_tug.right_gang = rival
	_place(_tug, 0.5, 0.0, Vector2(-_tug.size.x * 0.5, 12.0))
	if scene.world.gangs.size() > 2:
		_tug.visible = false
		_many = GangBar.new(scene.world, gang, watching)
		_place(_many, 0.5, 0.0, Vector2(-_many.size.x * 0.5, 6.0))
	_banners = BannerStack.new()
	_place(_banners, 0.5, 0.0, Vector2(-_banners.size.x * 0.5, 138.0))

	var shared := scene.session != null
	var pause := UiButton.new(&"menu" if shared else &"pause", CORNER_BUTTON, "CMD_MENU" if shared else "CMD_PAUSE")
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	var help := UiButton.new(&"help", CORNER_BUTTON, "CMD_HELP")
	help.pressed.connect(func() -> void: help_pressed.emit())
	_sound = UiButton.new(&"sound", CORNER_BUTTON, "CMD_SOUND")
	_sound.pressed.connect(func() -> void:
		GameSettings.toggle_effects()
		_show_sound())
	_music = UiButton.new(&"note", CORNER_BUTTON, "CMD_MUSIC")
	_music.pressed.connect(func() -> void:
		GameSettings.toggle_music()
		_show_sound())
	var x := -8.0
	for button: UiButton in [pause, help, _sound, _music]:
		x -= button.size.x
		_place(button, 1.0, 0.0, Vector2(x, 12.0))
	_show_sound()

	_map = MiniMap.new()
	_map.setup(scene)
	_place(_map, 1.0, 1.0, Vector2(-_map.size.x - 16.0, -_map.size.y - 18.0))
	var signs := PingSigns.new()
	_root.add_child(signs)
	signs.setup(scene)
	var hammers := SiteSigns.new()
	_root.add_child(hammers)
	hammers.setup(scene)

	scene.sim_event.connect(_on_event)
	scene.siege_counts.connect(_on_siege_counts)
	scene.benched.connect(_on_benched)
	if watching:
		if _many != null:
			_many.set_opponents(scene.level, -1)
		_process(0.0)
		return
	if shared:
		_face = UiButton.new(&"face", 21.0, "CMD_EMOTE")
		_face.pressed.connect(_toggle_tray)
		_place(_face, 1.0, 1.0, _map.position - _root.size + Vector2(-_face.size.x * 0.45, _face.size.y * 0.55 + 4.0))
		# Above the map: beside it the panel of the picked troops needs the room.
		_tray = EmoteTray.new(4, 82.0)
		_tray.animal = Animals.of(gang)
		_tray.visible = false
		_tray.chosen.connect(func(id: int) -> void:
			_toggle_tray()
			emote_chosen.emit(id))
		_place(_tray, 1.0, 1.0, _map.position - _root.size + Vector2(_map.size.x - _tray.size.x, -_tray.size.y - 30.0))
	else:
		_tug.opponent = scene.level
		if _many != null:
			_many.set_opponents(scene.level, rival)
		_bubble = OpponentBubble.new(scene.level, Animals.of(rival), _many != null)
		_place(_bubble, 1.0, 0.0, Vector2(0.0, 92.0))
		scene.opponent_spoke.connect(func(kind: String, from: int) -> void:
			if from == rival:
				_bubble.say(AiLevels.text(scene.level, kind)))

	_studio = IconStudio.new()
	_studio.setup(scene.units)
	add_child(_studio)

	_build = BuildPanel.new()
	_build.setup(gang, _studio, scene.world)
	_place(_build, 0.0, 1.0, Vector2(16.0, -_build.size.y - 18.0))
	_build.build_chosen.connect(_on_build_chosen)
	_build.site_chosen.connect(_on_site_chosen)
	_build.slot_pressed.connect(_on_slot_pressed)
	_build.ability_pressed.connect(_use_ability)
	_build.site_dropped.connect(func(at: Vector2) -> void:
		_unplanned = scene.clock
		scene.order_site_off(at))
	_chooser = DoctrineChooser.new()
	_chooser.setup(gang, scene.world, _studio)
	_place(_chooser, 0.0, 1.0, Vector2(16.0, -_build.size.y - _chooser.size.y - 20.0))
	_chooser.chosen.connect(func(slot: int, doctrine: int) -> void:
		scene.order_slot(slot, doctrine)
		_chooser.close())

	_select = SelectPanel.new()
	_root.add_child(_select)
	_select.setup(gang, _studio, scene.world)
	_select.attack_move_pressed.connect(scene.input.start_attack_move)
	_select.stop_pressed.connect(scene.input.stop)
	_select.rally_pressed.connect(scene.input.start_rally)
	_select.all_pressed.connect(scene.input.select_all)
	_select.scrap_pressed.connect(scene.input.scrap)

	_hint = ModeHint.new()
	_place(_hint, 0.5, 0.0, Vector2(0.0, 346.0))

	_card = TroopCard.new()
	_root.add_child(_card)
	_card.setup(gang, rival, _studio, scene.world)

	scene.input.mode_changed.connect(_on_mode_changed)
	scene.input.order_missed.connect(_on_order_missed)
	scene.input.selection_changed.connect(func(ids: PackedInt32Array) -> void:
		if not ids.is_empty():
			_banners.drop(tr("BANNER_PICK_FIRST"))
			_banners.drop(tr("BANNER_NO_TROOPS")))
	scene.input.order_given.connect(func(kind: StringName, _at: Vector2) -> void:
		_chooser.close()
		if kind == &"site_off":
			_unplanned = scene.clock
		_banners.drop(tr("BANNER_RIGHT_CLICK"))
		if _tray != null:
			_tray.visible = false)
	scene.input.jump_requested.connect(_on_jump)
	# Right from the start, also while the match waits behind the help.
	_process(0.0)


func _place(c: Control, ax: float, ay: float, offset: Vector2) -> void:
	var s := c.size
	_root.add_child(c)
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + s.x
	c.offset_bottom = offset.y + s.y


func _show_sound() -> void:
	_sound.sign = &"sound" if GameSettings.effects_on else &"mute"
	_sound.queue_redraw()
	_music.sign = &"note" if GameSettings.music_on else &"note_off"
	_music.queue_redraw()


## The opponent says hello.
func greet() -> void:
	if _bubble != null:
		_bubble.say(AiLevels.text(scene.level, "HELLO"))


## Saves the pictures on the buttons, for check runs.
func dump_icons(dir: String) -> void:
	if _studio != null:
		_studio.dump(dir)


## Shown again after the language or the sound was changed somewhere else.
func refresh() -> void:
	_show_sound()


# --- The tutorial -----------------------------------------------------------------------

## The coach leans over the small map, and the pointer lies over everything.
func add_tutorial(coach: Coach, pointer: Pointer) -> void:
	_place(coach, 1.0, 1.0, Vector2(-16.0, -_map.size.y - 18.0))
	_root.move_child(coach, _map.get_index())
	_root.add_child(pointer)


func slot_spot(slot: int) -> Rect2:
	return _spot(_build.tile(maxi(slot, 0)))


func troop_spot(kind: int) -> Rect2:
	var button := _build.button_of(kind)
	return _spot(button if button != null else _build.button_of(SimDefs.UNIT_RABAUKEN))


func all_spot() -> Rect2:
	return _select.all_spot()


## Where a place of the yard is on the small map.
func map_spot(at: Vector2) -> Vector2:
	return _map.spot_of(at)


## Puts away what could cover the next place the tutorial points at: the choice
## of doctrines, and the card of what the mouse still rests on.
func make_room() -> void:
	_chooser.close()
	_hushed_at = get_viewport().get_mouse_position()


func opponent_says(kind: String) -> void:
	if _bubble != null:
		_bubble.say(AiLevels.text(scene.level, kind))


## The place of a button of the build panel on the screen.
func _spot(knob: Control) -> Rect2:
	return Rect2(knob.global_position - _root.global_position, knob.size)


# --- The others in a shared match ------------------------------------------------------

## Who sits where, as the server says it (see NetSession.room).
func show_people(seats: Array) -> void:
	if _many != null:
		_many.set_seats(seats, -1 if watching else gang)
	if rival < seats.size():
		var other: Dictionary = seats[rival]
		_tug.other_name = Nickname.of_seat(other)
		_tug.opponent = int(other["level"]) if other["himself"] else -1
		_tug.other_gone = other["person"] and other["computer"]


## How everybody stands at the end when more than two play, the best first
## (see GangBar.places).
func places(winner: int) -> Array[Dictionary]:
	return _many.places(scene.world, winner) if _many != null else ([] as Array[Dictionary])


## Somebody came or went.
func tell_news(what: String, at: int, seat: Dictionary) -> void:
	var name := Nickname.of_seat(seat)
	match what:
		NetProtocol.JOINED:
			_banners.push(tr("BANNER_JOINED") % name, Palette.gang(at), at)
		NetProtocol.LEFT:
			_banners.push(tr("BANNER_LEFT") % name, Palette.gang(at), at)
		NetProtocol.REPLACED:
			_banners.push(tr("BANNER_AWAY") % name, Palette.gang(at), at)
		NetProtocol.BACK:
			_banners.push(tr("BANNER_BACK") % name, Palette.gang(at), at)


## Where a sticker of this gang shows up: at its name.
func emote_spot(from: int) -> Vector2:
	if _many != null:
		return _many.position + _many.tag_spot(from)
	return _tug.position + _tug.tag_spot(from == gang)


func _toggle_tray() -> void:
	if _tray != null:
		_tray.visible = not _tray.visible
		_face.active = _tray.visible


func _process(delta: float) -> void:
	var w := scene.world
	var a := w.gangs[gang]
	var b := w.gangs[rival]
	_tug.set_lives(w.hq_lives, maxi(0, w.hq_lives - a.falls), maxi(0, w.hq_lives - b.falls))
	# One after the other: first the opponent has his say.
	if not _lives_said and w.hq_lives > 1 and w.time > 0.8 and not (_bubble != null and _bubble.visible):
		_lives_said = true
		_banners.push(tr("BANNER_LIVES") % w.hq_lives, UiKit.RED, -1, &"heart")
	_tug.set_sieges(ceili(a.siege_left), ceili(b.siege_left))
	_tug.set_counts(w.sectors.size(), a.supplied_count, a.owned_count - a.supplied_count,
			b.supplied_count, b.owned_count - b.supplied_count)
	_tug.set_doctrines(true, a.slots, a.levels)
	_tug.set_doctrines(false, b.slots, b.levels)
	var ahead := w.leader()
	_tug.set_lead(1 if w.friends(ahead, gang) else (-1 if w.friends(ahead, rival) else 0))

	var left := maxf(0.0, SimDefs.MATCH_SECONDS - w.time)
	var alarm := left <= 60.0 and w.phase == SimWorld.PHASE_RUNNING
	var text := _clock_text(left)
	if w.phase == SimWorld.PHASE_OVERTIME:
		text = "+" + _clock_text(w.overtime_left)
		alarm = true
	_tug.set_clock(text, alarm)
	if _many != null:
		_many.set_clock(text, alarm)
		_many.watch(w)
	if not _minute_said and left <= 60.0 and w.phase == SimWorld.PHASE_RUNNING:
		_minute_said = true
		_banners.push(tr("BANNER_LAST_" + ("MINUTE" if watching or scene.out else _how_it_stands())), UiKit.RED, -1, &"pause", true)

	if watching:
		return
	if _bench != null:
		_bench.tell(scene.partner_plays(), _director != null)
		return
	if scene.input.mode == InputController.MODE_PLACE:
		var why := scene.sites.why
		var wall := SimDefs.unit(scene.input.what).wall
		_hint.say(("HUD_CLICK_WALL" if wall else "HUD_CLICK_TOWER") if why == &"" else "BANNER_SITE_" + String(why).to_upper(), why != &"")
	_chooser.show_choice(w, a)
	_build.open_slot = _chooser.slot
	_build.show_gang(w, a)
	_select.show_selection(w, scene.input.selected)
	_show_card(delta)


# --- Out of a match that goes on ------------------------------------------------------

func _on_benched() -> void:
	for part: Control in [_build, _chooser, _select, _hint, _card]:
		part.visible = false
	_chooser.close()
	_bench = BenchPanel.new(gang, scene.session != null)
	_bench.tell(scene.partner_plays(), true)
	_bench.follow_pressed.connect(_follow)
	_bench.again_pressed.connect(func() -> void: again_pressed.emit())
	_bench.leave_pressed.connect(func() -> void: leave_pressed.emit())
	_root.add_child(_bench)
	_bench.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	_bench.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bench.offset_left += 16.0
	_bench.offset_right += 16.0
	_bench.offset_top -= 22.0
	_bench.offset_bottom -= 22.0
	scene.cam.steered.connect(_follow_no_more)
	_follow()


func _follow() -> void:
	if _director == null:
		_director = Director.new()
		scene.add_child(_director)
		_director.setup(scene)


func _follow_no_more() -> void:
	if _director != null:
		_director.queue_free()
		_director = null


## What puts this gang ahead of all others or behind them, as the last part
## of the key of a text.
func _how_it_stands() -> String:
	var w := scene.world
	var lives := 0
	var sectors := 0
	for g in w.gangs:
		if not g.alive or w.friends(g.id, gang):
			continue
		var l := w.lives_by_side(g.id)
		var s := w.supplied_by_side(g.id)
		if l > lives or l == lives and s > sectors:
			lives = l
			sectors = s
	if w.lives_by_side(gang) != lives:
		return "LIVES_AHEAD" if w.lives_by_side(gang) > lives else "LIVES_BEHIND"
	if w.supplied_by_side(gang) != sectors:
		return "SECTORS_AHEAD" if w.supplied_by_side(gang) > sectors else "SECTORS_BEHIND"
	return "TIE"


## The card of what the mouse is on: a part of the build panel, a picked
## kind, or any troop in the yard.
func _show_card(delta: float) -> void:
	if _hushed_at.is_finite():
		if _hushed_at.distance_to(get_viewport().get_mouse_position()) < 12.0:
			_card.off(delta)
			return
		_hushed_at = Vector2.INF
	var knob := _build.under_mouse()
	if knob != null and _chooser.slot < 0:
		_show_knob(delta, knob)
		return
	var planned := _build.planned_under_mouse()
	if planned >= 0:
		_card.over(delta, planned, gang, Rect2(_build.position + Vector2(_build.size.x - 60.0, 0.0), Vector2(1.0, 1.0)), false, "", tr("CMD_UNPLAN"))
		return
	var over := get_viewport().gui_get_hovered_control()
	if over == _select:
		var picked := _select.kind_under_mouse()
		if picked.z >= 0.0:
			_card.over(delta, int(picked.z), gang, Rect2(_select.position + Vector2(picked.x, 0.0), Vector2(picked.y, 1.0)), false)
			return
	elif over == null and scene.input.may_point():
		var v := scene.units.view(scene.units.hovered_id)
		if v != null:
			var at := scene.cam.camera.unproject_position(scene.units.view_position(v.id) + Vector3(0, 0.9, 0))
			var reach := scene.cam.camera.unproject_position(scene.units.view_position(v.id) + Vector3(v.radius * 1.7, 0.9, 0)).x - at.x
			_card.over(delta, v.kind, v.gang, Rect2(at - Vector2(reach, reach), Vector2(reach, reach) * 2.0), true)
			return
	_card.off(delta)


func _show_knob(delta: float, knob: BuildPanel.Knob) -> void:
	var w := scene.world
	var g := w.gangs[gang]
	var box := _build.spot_of(knob)
	var button := knob as BuildPanel.BuildButton
	if button != null:
		var d := SimDefs.unit(button.kind)
		_card.over(delta, button.kind, gang, box, false, DoctrineLook.missing(w, g, d.doctrine, d.level) if button.locked else "")
		return
	var sheet := TroopCard.Sheet.new()
	sheet.gang = gang
	var ability := knob as BuildPanel.AbilityButton
	if ability != null:
		sheet.title = tr(DoctrineLook.ABILITIES[ability.doctrine])
		sheet.sign = DoctrineLook.SIGNS[ability.doctrine]
		sheet.hint = DoctrineLook.ability_hint(ability.doctrine)
		if ability.locked:
			sheet.missing = DoctrineLook.missing(w, g, ability.doctrine, 3)
		elif ability.wait > 0.0:
			sheet.missing = tr("HUD_WAITS") % ceili(ability.wait)
		_card.show_sheet(delta, sheet, box)
		return
	var tile := knob as BuildPanel.SlotTile
	if tile.doctrine < 0:
		_card.off(delta)
		return
	sheet.doctrine = tile.doctrine
	sheet.title = tr(DoctrineLook.NAMES[tile.doctrine])
	sheet.hint = tr(DoctrineLook.NAMES[tile.doctrine] + "_HINT")
	if tile.state in [BuildPanel.SlotTile.OFF, BuildPanel.SlotTile.CHANGES]:
		sheet.missing = DoctrineLook.missing(w, g, tile.doctrine, 1)
	if tile.state != BuildPanel.SlotTile.READY:
		sheet.click = tr("HUD_SWAP")
	_card.show_sheet(delta, sheet, box)


func _clock_text(seconds: float) -> String:
	var s := int(ceilf(seconds - 0.001))
	return "%d:%02d" % [s / 60, s % 60]


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not awake:
		return
	match key.keycode:
		KEY_T:
			_toggle_tray()
			get_viewport().set_input_as_handled()
		KEY_P:
			pause_pressed.emit()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			# With troops to command, Esc first drops a pending order (see
			# InputController); a watcher has none.
			if _chooser != null and _chooser.slot >= 0:
				_chooser.close()
				get_viewport().set_input_as_handled()
			elif watching:
				pause_pressed.emit()
				get_viewport().set_input_as_handled()
		KEY_F1, KEY_H:
			help_pressed.emit()
			get_viewport().set_input_as_handled()
		KEY_TAB, KEY_B:
			if not watching:
				_next_build()
				get_viewport().set_input_as_handled()
		KEY_C, KEY_V:
			var slots := scene.world.gangs[gang].slots
			var slot := 0 if key.keycode == KEY_C else 1
			if not watching and slot < slots.size():
				_use_ability(slots[slot])
				get_viewport().set_input_as_handled()


## Tab and B walk through the troops that can be built.
func _next_build() -> void:
	var w := scene.world
	var g := w.gangs[gang]
	var kinds := SimDefs.kinds_in_play(w.doctrines).filter(func(kind: int) -> bool: return not SimDefs.unit(kind).structure)
	for step in range(1, kinds.size() + 1):
		var kind: int = kinds[(kinds.find(g.build_kind) + step) % kinds.size()]
		if w.unit_available(g, kind):
			if kind != g.build_kind:
				UiKit.sound(&"pick")
				scene.order_build(kind)
			return


func _on_build_chosen(kind: int) -> void:
	var w := scene.world
	if w.unit_available(w.gangs[gang], kind):
		scene.order_build(kind)
	else:
		_tell_missing(SimDefs.unit(kind).doctrine, SimDefs.unit(kind).level)


## A building waits for a click on its place.
func _on_site_chosen(kind: int) -> void:
	var g := scene.world.gangs[gang]
	if not scene.world.unit_available(g, kind):
		_tell_missing(SimDefs.unit(kind).doctrine, SimDefs.unit(kind).level)
	elif g.site_kinds.size() >= SimDefs.SITES:
		_on_order_missed(&"site_full")
	else:
		scene.input.start_place(kind)


func _tell_missing(doctrine: int, level: int) -> void:
	_banners.push(DoctrineLook.missing(scene.world, scene.world.gangs[gang], doctrine, level), UiKit.STEEL, -1, &"lock")


## An empty slot takes the only doctrine there is at once. Otherwise there is
## something to choose from, or at least to look at.
func _on_slot_pressed(slot: int) -> void:
	var w := scene.world
	var g := w.gangs[gang]
	if g.slots[slot] < 0:
		slot = g.slots.find(SimDefs.DOCTRINE_NONE)
	if _chooser.slot == slot:
		_chooser.close()
		return
	scene.input.cancel()
	var free := BuildPanel.free_doctrines(w, g)
	if g.slots[slot] < 0 and free.size() == 1:
		scene.order_slot(slot, free[0])
		_chooser.close()
		return
	_chooser.open(slot, _build.spot_of(_build.tile(slot)).get_center().x - _chooser.position.x)


func _use_ability(doctrine: int) -> void:
	var g := scene.world.gangs[gang]
	if doctrine < 0 or not SimAbilities.on_command(doctrine):
		return
	if g.levels[doctrine] < SimDefs.MAX_DOCTRINE_LEVEL:
		_tell_missing(doctrine, 3)
	elif g.ability_wait[doctrine] > 0.0:
		UiKit.sound(&"deny")
	elif doctrine == SimDefs.DOCTRINE_MOBIL:
		scene.order_ability(doctrine)
	else:
		scene.input.start_ability(doctrine)


func _on_mode_changed(mode: int) -> void:
	_select.show_mode(mode)
	_hint.bad = false
	var what := scene.input.what
	_build.placing = what if mode == InputController.MODE_PLACE else -1
	_build.aiming = what if mode == InputController.MODE_ABILITY else -1
	if mode != InputController.MODE_NONE:
		_chooser.close()
	match mode:
		InputController.MODE_PLACE:
			_hint.key = "HUD_CLICK_WALL" if SimDefs.unit(what).wall else "HUD_CLICK_TOWER"
		InputController.MODE_ABILITY:
			_hint.key = "HUD_CLICK_MARK" if what == SimDefs.DOCTRINE_SICHT else "HUD_CLICK_SHORT"
		InputController.MODE_ATTACK_MOVE:
			_hint.key = "HUD_CLICK_TARGET"
		InputController.MODE_RALLY:
			_hint.key = "HUD_CLICK_RALLY"
		InputController.MODE_PING:
			_hint.key = "HUD_CLICK_PING"
		_:
			_hint.key = ""


## Somebody clicked and nothing came of it: says how it is done, until it is.
func _on_order_missed(why: StringName) -> void:
	UiKit.sound(&"deny")
	if _bubble != null:
		_bubble.hush()
	match why:
		&"nobody":
			_banners.push(tr("BANNER_PICK_FIRST"), UiKit.STEEL, -1, &"mouse_left")
		&"button":
			_banners.push(tr("BANNER_RIGHT_CLICK"), UiKit.STEEL, -1, &"mouse_right")
		&"none":
			_banners.push(tr("BANNER_NO_TROOPS"), UiKit.STEEL, -1, &"build")
		&"site_full", &"site_gate", &"site_ground", &"site_room":
			_banners.push(tr("BANNER_" + String(why).to_upper()), UiKit.STEEL, -1, &"build")


## Space: to the place of the last alarm, or home.
func _on_jump() -> void:
	if scene.clock < _jump_until:
		scene.cam.jump_to(_jump_target)
		_jump_until = -1.0
	else:
		scene.cam.jump_to(scene.home_view(scene.world.sectors[scene.world.gangs[gang].home_sector]))


func _alarm_at(at: Vector2) -> void:
	_jump_target = at
	_jump_until = scene.clock + 12.0


## The last seconds of a siege have begun.
func _on_siege_counts(who: int, seconds: int) -> void:
	if watching or seconds != MatchScene.SIEGE_COUNT:
		return
	if who == gang:
		_banners.push(tr("BANNER_SIEGE_LATE_OURS") % seconds, UiKit.RED, -1, &"hourglass", true)
	else:
		_banners.push(tr("BANNER_SIEGE_LATE" + _whose(who)) % seconds, Palette.gang(who), -1, &"hourglass")


## The last part of the key of a text about what happens to a gang.
func _whose(who: int) -> String:
	if watching or scene.out:
		return ""
	if who == gang:
		return "_OURS"
	if _many == null:
		return "_THEIRS"
	# Among many the others are not "them": the badge says who it is.
	return "_PARTNER" if scene.world.friends(who, gang) else ""


## A doctrine of ours gives more or less than before.
func _tell_level(doctrine: int, level: int, old: int) -> void:
	var g := scene.world.gangs[gang]
	var sign := UiKit.building_sign(doctrine)
	for step in range(old + 1, level + 1):
		var what := tr(DoctrineLook.ABILITIES[doctrine]) if step >= 3 else DoctrineLook.unit_name(DoctrineLook.kinds(doctrine)[step - 1])
		_banners.push(tr("BANNER_NEW") % what, UiKit.YELLOW, -1, sign)
	# One that moves out of its slot is not lost: that was meant.
	if level < old and g.slots.has(doctrine) and g.alive:
		var name := tr(DoctrineLook.NAMES[doctrine])
		if level == 0:
			_banners.push(tr("BANNER_LEVEL_GONE") % [name, DoctrineLook.building(doctrine)], UiKit.STEEL, -1, &"lock")
		else:
			_banners.push(tr("BANNER_LEVEL_DOWN") % name, UiKit.STEEL, -1, sign)


func _on_event(e: Array) -> void:
	var w := scene.world
	match int(e[0]):
		SimWorld.EV_CAPTURED:
			var s := w.sectors[int(e[1])]
			var now_owner := int(e[2])
			var before := int(e[3])
			if watching:
				if now_owner >= 0:
					_banners.push(tr("BANNER_CAPTURED") % tr(BuildingSigns.NAMES[s.type]), Palette.gang(now_owner), now_owner)
			elif now_owner == gang:
				_taken[s.id] = w.time
				var text := tr("BANNER_CAPTURED") % tr(BuildingSigns.NAMES[s.type])
				if s.type == SimDefs.SECTOR_MARKET and s.supplied:
					var helps := false
					for d in SimDefs.DOCTRINE_COUNT:
						helps = helps or w.strength(w.gangs[gang], d) > 0
					text = tr("BANNER_MARKET" if helps else "BANNER_MARKET_ALONE")
				_banners.push(text, Palette.gang(gang), gang)
				if not s.supplied:
					_banners.push(tr("BANNER_ALONE"), UiKit.STEEL, -1, &"link")
			elif before == gang and w.gangs[gang].alive:
				_alarm_at(s.flag)
				var taker := now_owner if now_owner >= 0 else rival
				_banners.push(tr("BANNER_LOST") % tr(BuildingSigns.NAMES[s.type]), Palette.gang(taker), taker, &"", true, true)
		SimWorld.EV_CAPTURE_STARTED:
			var s := w.sectors[int(e[1])]
			if not watching and s.owner == gang and int(e[2]) != gang and s.home_of != gang:
				_alarm_at(s.flag)
				_banners.push(tr("BANNER_UNDER_ATTACK"), Palette.gang(int(e[2])), int(e[2]), &"", false, true)
		SimWorld.EV_SUPPLY:
			var s := w.sectors[int(e[1])]
			# The first step of a match reports every sector once.
			if watching or s.owner != gang or w.time < 1.0:
				return
			if not bool(e[2]):
				_banners.push(tr("BANNER_CUT"), UiKit.STEEL, -1, &"link")
			elif _taken.get(s.id, 0.0) != w.time:
				# It was ours already, and now the way to it is.
				_banners.push(tr("BANNER_LINKED"), Palette.gang(gang), -1, &"link")
		SimWorld.EV_SLOT:
			var who := int(e[1])
			if watching or not w.friends(who, gang):
				_banners.push(tr("BANNER_SLOT_THEIRS") % tr(DoctrineLook.NAMES[int(e[3])]), Palette.gang(who), -1, UiKit.building_sign(int(e[3])))
		SimWorld.EV_LEVEL:
			if not watching and int(e[1]) == gang:
				_tell_level(int(e[2]), int(e[3]), int(e[4]))
		SimWorld.EV_SITE:
			if not watching and int(e[1]) == gang and int(e[4]) == SimWorld.SITE_GIVEN_UP and scene.clock > _unplanned + 1.0:
				_banners.push(tr("BANNER_SITE_LOST") % DoctrineLook.unit_name(int(e[2])), UiKit.STEEL, -1, &"build")
		SimWorld.EV_ABILITY:
			var who := int(e[1])
			var doctrine := int(e[2])
			var text := tr(DoctrineLook.ABILITIES[doctrine]) + "!"
			var aimed := w.sectors[w.map.sector_at(e[3])]
			var at_us := not watching and doctrine == SimDefs.DOCTRINE_SICHT and aimed.owner == gang and who != gang
			if at_us:
				text = tr("BANNER_MARKED")
				_alarm_at(aimed.flag)
			_banners.push(text, Palette.gang(who), -1, DoctrineLook.SIGNS[doctrine], false, at_us)
		SimWorld.EV_BUILT:
			if not watching and int(e[1]) == gang:
				built += int(e[3])
				_build.on_built(int(e[2]))
		SimWorld.EV_DEFEATED:
			var v := scene.units.view(int(e[1]))
			if v != null:
				if v.gang == gang:
					lost += 1
				elif int(e[3]) == gang:
					sent_flying += 1
		SimWorld.EV_HQ_ALARM:
			if not watching and int(e[1]) == gang:
				_alarm_at(w.sectors[w.gangs[gang].home_sector].flag)
				_banners.push(tr("BANNER_HQ_ALARM"), UiKit.RED, -1, &"home", true, true)
		SimWorld.EV_ELIMINATED:
			# With two the match is over then, and the end card says it all.
			var gone := int(e[1])
			if _many != null and w.phase != SimWorld.PHASE_ENDED:
				if gone == gang and not watching:
					_banners.push(tr("BANNER_OUT_OURS"), UiKit.RED, -1, &"heart", true)
				else:
					_banners.push(tr("BANNER_OUT") % _many.title_of(gone), Palette.gang(gone), gone)
		SimWorld.EV_THROWN_OUT:
			var thrower := int(e[1])
			if not watching:
				_alarm_at(w.sectors[w.gangs[thrower].home_sector].flag)
			var text := ("BANNER_SIEGE_LIFE" if int(e[2]) < 0 else "BANNER_THROWN_OUT") + _whose(thrower)
			_banners.push(tr(text) % int(e[3]), Palette.gang(thrower), thrower, &"", false, not watching)
		SimWorld.EV_SIEGE:
			var who := int(e[1])
			if bool(e[2]):
				if not watching:
					_alarm_at(w.sectors[w.gangs[who].home_sector].flag)
				var ours := who == gang and not watching
				_banners.push(tr("BANNER_SIEGE" + _whose(who)), UiKit.RED if ours else Palette.gang(who), -1, &"hourglass", ours, not watching)
			else:
				_banners.push(tr("BANNER_BROKEN_OUT" + _whose(who)), Palette.gang(who), who)
		SimWorld.EV_OVERTIME:
			_banners.push(tr("BANNER_OVERTIME"), UiKit.RED, -1, &"pause", true)
		SimWorld.EV_PING:
			# Somebody else wants to show something: space looks there.
			if not watching and int(e[1]) != gang:
				_alarm_at(e[2])
