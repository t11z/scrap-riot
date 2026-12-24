class_name BuildPanel
extends Control
## What the headquarters builds, and with which two doctrines.
##
## On the left the Rabauken, who are always there. Then a group for each of
## the two slots: a tile with the building of its doctrine, and what that
## gives at level 1, 2 and 3: two kinds of troops and an ability. At the
## foot of each of the three hangs the sign of the building that unlocks it,
## lit once the gang holds it. Along the top the troops in the field, a pip
## for every place, and the buildings on the plan.

signal build_chosen(kind: int)
## A building: the next click on the ground says where it goes.
signal site_chosen(kind: int)
signal slot_pressed(slot: int)
signal ability_pressed(doctrine: int)
## A building is taken off the plan.
signal site_dropped(at: Vector2)

const CELL := Vector2(88.0, 124.0)
const TILE_WIDE := 96.0
const GROUP := TILE_WIDE + CELL.x * 3.0 + 6.0
const GAP := 8.0
const PAD := 12.0
const HEIGHT := 190.0
const ROW := 52.0
## Middle of a button inside its cell, and of the sign at its foot.
const MIDDLE := Vector2(CELL.x * 0.5, 49.0)
const FOOT := 47.0
const DARK := Color("5b4a3a")


## Something round to click on that grows under the mouse and pops. What it
## looks like is drawn around the middle of `body`.
class Knob:
	extends Control

	var body: Node2D
	var is_over := false
	var _down := false
	var _grow := 0.0
	var _pop := 0.0
	var _time := 0.0

	func _init(cell: Vector2, middle: Vector2) -> void:
		custom_minimum_size = cell
		size = cell
		body = Node2D.new()
		body.position = middle
		add_child(body)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: is_over = true)
		mouse_exited.connect(func() -> void:
			is_over = false
			_down = false)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb == null:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_down = true
			elif _down:
				_down = false
				_clicked()
		accept_event()

	## To be filled in.
	func _clicked() -> void:
		pass

	func pop() -> void:
		_pop = 1.0

	func _process(delta: float) -> void:
		_time += delta
		var goal := -0.6 if _down else (1.0 if is_over else 0.0)
		if _grow != goal or _pop > 0.0:
			_grow = lerpf(_grow, goal, 1.0 - exp(-22.0 * delta))
			if absf(_grow - goal) < 0.002:
				_grow = goal
			_pop = maxf(0.0, _pop - delta * 2.5)
			var s := 1.0 + 0.07 * _grow + 0.16 * sin(_pop * PI)
			body.scale = Vector2(s, s)


## The sign of a building at the foot of what it unlocks.
static func _foot(part: CanvasItem, at: Vector2, sign: int, lit: bool) -> void:
	UiKit.disc(part, at, 11.0, UiKit.YELLOW if lit else DARK, 3.0, 2.0)
	UiKit.building(part, sign, at, 8.0, UiKit.INK if lit else Color(UiKit.PAPER, 0.55))


## One kind of troop or building to choose.
class BuildButton:
	extends Knob

	signal chosen_by_click(kind: int)

	const R := 34.0

	var kind: int = -1
	var icon: Texture2D = null
	var color: Color = Color.WHITE
	## It is what comes next whenever nothing is on the plan.
	var chosen := false
	## The place for one is being looked for.
	var active := false
	## Part of the running build that is done, or below nought if this kind is
	## not being built.
	var progress := -1.0
	## The yard is full: the build waits.
	var waiting := false
	var locked := false
	var batch := 1
	## So many are on the plan.
	var planned := 0
	## The building that unlocks it, or SimDefs.SECTOR_HOME for none.
	var sign := SimDefs.SECTOR_HOME
	var lit := false
	var _base: Node2D
	var _ring: Node2D
	var _top: Node2D
	var _ring_color := UiKit.YELLOW
	var _shown: Array = []
	var _shown_progress := -1.0
	var _shown_ring := Color.TRANSPARENT

	func _init() -> void:
		super._init(CELL, MIDDLE)
		_base = UiKit.layer(body, _draw_base)
		_ring = UiKit.layer(body, _draw_ring)
		_top = UiKit.layer(body, _draw_top)

	func _clicked() -> void:
		UiKit.sound(&"deny" if locked else &"pick")
		chosen_by_click.emit(kind)

	func _process(delta: float) -> void:
		super._process(delta)
		var now := [kind, icon, chosen, active, progress >= 0.0, locked, batch, planned, sign, lit]
		if now != _shown:
			_shown = now
			_base.queue_redraw()
			_ring.queue_redraw()
			_top.queue_redraw()
		if progress >= 0.0:
			_ring_color = UiKit.YELLOW
			if waiting:
				# A build that waits for room blinks, in twenty steps a second.
				_ring_color = UiKit.RED.lerp(UiKit.YELLOW, 0.5 + 0.5 * sin(floorf(_time * 20.0) * 0.35))
			# The ring is drawn again once it has moved by a third of a pixel.
			if absf(progress - _shown_progress) > 0.0014 or _ring_color != _shown_ring:
				_ring.queue_redraw()

	func _draw_base(part: CanvasItem) -> void:
		var ringed := chosen or progress >= 0.0
		part.draw_circle(Vector2(0, 5), R + (8.0 if ringed else 4.0), UiKit.SHADOW)
		if ringed:
			# The bed of the ring of the running build.
			part.draw_circle(Vector2.ZERO, R + 9.5, UiKit.INK)
			part.draw_arc(Vector2.ZERO, R + 4.5, 0.0, TAU, 44, Color(1, 1, 1, 0.16), 7.0, true)
		else:
			part.draw_circle(Vector2.ZERO, R + 4.0, UiKit.INK)
		var fill := UiKit.PAPER
		if active:
			fill = UiKit.YELLOW
		elif locked:
			fill = UiKit.PAPER_SHADE
		elif chosen:
			fill = color.lerp(Color.WHITE, 0.62)
		part.draw_circle(Vector2.ZERO, R, fill)

	func _draw_ring(part: CanvasItem) -> void:
		_shown_progress = progress
		_shown_ring = _ring_color
		if progress > 0.005:
			part.draw_arc(Vector2.ZERO, R + 4.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 44, _ring_color, 7.0, true)

	func _draw_top(part: CanvasItem) -> void:
		if icon != null:
			var tint := Color.WHITE if not locked else Color(0.3, 0.27, 0.24, 0.5)
			part.draw_texture_rect(icon, Rect2(-49, -57, 98, 98), false, tint)
		if locked:
			UiKit.disc(part, Vector2(0, 2), 16.0, UiKit.INK, 0.0, 0.0)
			UiKit.icon(part, &"lock", Vector2(0, 1), 10.0, UiKit.PAPER)
		elif kind >= 0 and SimDefs.unit(kind).structure:
			# A hammer: this one needs a place.
			UiKit.disc(part, Vector2(28, 22), 13.0, UiKit.YELLOW if planned > 0 else UiKit.PAPER, 3.0, 2.0)
			if planned > 0:
				UiKit.text(part, Vector2(28, 21), str(planned), 18, UiKit.INK, 0)
			else:
				UiKit.icon(part, &"build", Vector2(28, 22), 7.5, UiKit.INK)
		elif batch > 1:
			UiKit.disc(part, Vector2(28, 22), 14.0, UiKit.YELLOW, 3.0, 2.0)
			UiKit.text(part, Vector2(28, 21), "×%d" % batch, 17, UiKit.INK, 0)
		if sign != SimDefs.SECTOR_HOME:
			BuildPanel._foot(part, Vector2(0, FOOT), sign, lit)


## What a doctrine can do at level 3. Its corners tell it from the troops.
class AbilityButton:
	extends Knob

	signal pressed(doctrine: int)

	const R := 37.0

	var doctrine: int = -1
	var locked := true
	## The place for it is being looked for.
	var active := false
	## Seconds until it can be used again.
	var wait := 0.0
	var sign := SimDefs.SECTOR_HOME
	var lit := false
	## The key that does the same.
	var key: String = ""
	var _glow: Node2D
	var _base: Node2D
	var _top: Node2D
	var _shown: Array = []

	func _init() -> void:
		super._init(CELL, MIDDLE)
		_glow = UiKit.layer(body, func(part: CanvasItem) -> void:
			part.draw_colored_polygon(_plate(R + 11.0), Color(UiKit.YELLOW, 0.75)))
		_glow.visible = false
		_base = UiKit.layer(body, _draw_base)
		_top = UiKit.layer(body, _draw_top)

	func on_command() -> bool:
		return SimAbilities.on_command(doctrine)

	func _clicked() -> void:
		if on_command():
			UiKit.sound(&"deny" if locked or wait > 0.0 else &"pick")
			pressed.emit(doctrine)

	func _process(delta: float) -> void:
		super._process(delta)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on_command() else Control.CURSOR_ARROW
		# While it cools down it is drawn ten times a second.
		var now := [doctrine, locked, active, ceili(wait * 10.0), sign, lit]
		if now != _shown:
			if not _shown.is_empty() and _shown[0] == doctrine and _shown[1] and not locked:
				pop()
			_shown = now
			_base.queue_redraw()
			_top.queue_redraw()
		# Ready to go: it glows.
		_glow.visible = not locked and wait <= 0.0 and on_command() and not active
		if _glow.visible:
			_glow.modulate.a = 0.35 + 0.35 * sin(_time * 4.0)

	static func _plate(r: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 8:
			out.append(Vector2.from_angle(TAU * (float(i) + 0.5) / 8.0) * r)
		return out

	func _draw_base(part: CanvasItem) -> void:
		var shadow := _plate(R + 3.0)
		for i in shadow.size():
			shadow[i].y += 5.0
		part.draw_colored_polygon(shadow, UiKit.SHADOW)
		part.draw_colored_polygon(_plate(R + 3.0), UiKit.INK)
		var ready := not locked and wait <= 0.0
		part.draw_colored_polygon(_plate(R - 1.5), Color.WHITE if active else (UiKit.YELLOW if ready else UiKit.PAPER_SHADE))

	func _draw_top(part: CanvasItem) -> void:
		if doctrine < 0:
			return
		UiKit.icon(part, DoctrineLook.SIGNS[doctrine], Vector2(0, -1), 20.0, Color(UiKit.INK, 0.3 if locked else 1.0))
		if locked:
			UiKit.disc(part, Vector2(0, 2), 16.0, UiKit.INK, 0.0, 0.0)
			UiKit.icon(part, &"lock", Vector2(0, 1), 10.0, UiKit.PAPER)
		elif wait > 0.0:
			# What is left of the wait, as a slice that shrinks.
			var left := clampf(wait / SimDefs.ABILITY_SECONDS, 0.0, 1.0)
			var slice := PackedVector2Array([Vector2.ZERO])
			var steps := maxi(2, int(32.0 * left))
			for i in steps + 1:
				var turn := TAU * (1.0 - left * (1.0 - float(i) / float(steps))) - PI * 0.5
				slice.append(Vector2.from_angle(turn) * (R - 3.0))
			if left > 0.01:
				part.draw_colored_polygon(slice, Color(UiKit.INK, 0.62))
			UiKit.text(part, Vector2(0, -1), str(ceili(wait)), 27, Color.WHITE, 7)
		elif on_command() and key != "":
			var cap := Rect2(-42, -44, 24, 22)
			part.draw_style_box(UiKit.sticker(UiKit.PAPER, 6, 3, 2), cap)
			UiKit.text(part, cap.get_center() + Vector2(0, -1), key, 15, UiKit.INK, 0)
		elif not on_command():
			# It is on, all the time.
			UiKit.disc(part, Vector2(29, 24), 11.0, UiKit.GREEN, 3.0, 2.0)
			part.draw_polyline(PackedVector2Array([Vector2(24, 24), Vector2(28, 28), Vector2(34, 20)]), Color.WHITE, 3.0, true)
		if sign != SimDefs.SECTOR_HOME:
			BuildPanel._foot(part, Vector2(0, FOOT), sign, lit)


## The doctrine of a slot, as the building it comes from.
class SlotTile:
	extends Knob

	signal pressed

	enum {
		LATER,  ## Empty, and it is the turn of the other slot.
		EMPTY,  ## Empty, and there is nothing yet to put in.
		READY,  ## Empty, and something can go in.
		RUNS,
		OFF,    ## Its doctrine has lost its last building.
		CHANGES,  ## Another doctrine moves in, which takes a while.
	}

	var state := EMPTY
	var doctrine: int = -1
	var icon: Texture2D = null
	var color: Color = Color.WHITE
	## Seconds until the change is done.
	var wait := 0.0
	## Another doctrine could go in here.
	var other := false
	## The list of doctrines is open for this slot.
	var active := false
	var _base: Node2D
	var _top: Node2D
	var _arrow: Node2D
	var _shown: Array = []

	func _init() -> void:
		super._init(Vector2(TILE_WIDE, CELL.y), Vector2(TILE_WIDE * 0.5 + 2.0, MIDDLE.y))
		_base = UiKit.layer(body, _draw_base)
		_top = UiKit.layer(body, _draw_top)
		_arrow = UiKit.layer(self, func(part: CanvasItem) -> void:
			var tip := PackedVector2Array([Vector2(0, 26), Vector2(-24, -2), Vector2(-10, -2), Vector2(-10, -26), Vector2(10, -26), Vector2(10, -2), Vector2(24, -2)])
			var line := tip.duplicate()
			line.append(tip[0])
			part.draw_colored_polygon(tip, UiKit.YELLOW)
			part.draw_polyline(line, UiKit.INK, 5.0, true))
		_arrow.visible = false

	func _clicked() -> void:
		UiKit.sound(&"pick")
		pressed.emit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and _top != null:
			_top.queue_redraw()

	func _process(delta: float) -> void:
		super._process(delta)
		var now := [state, doctrine, icon, ceili(wait * 5.0), other, active, is_over]
		if now != _shown:
			if not _shown.is_empty() and (_shown[0] != state or _shown[1] != doctrine):
				pop()
			_shown = now
			_base.queue_redraw()
			_top.queue_redraw()
		_arrow.visible = state == READY and not active
		if _arrow.visible:
			_arrow.position = Vector2(TILE_WIDE * 0.5 + 2.0, -44.0 - 12.0 * absf(sin(_time * 4.2)))
			var s := 1.0 + 0.035 * sin(_time * 5.0)
			body.scale = Vector2(s, s) * (1.06 if is_over else 1.0)

	const PLATE := Rect2(-41, -39, 82, 78)

	func _draw_base(part: CanvasItem) -> void:
		if state <= EMPTY:
			# Room for something: dashes around a plus.
			var ink := Color(UiKit.INK, 0.42 if state == EMPTY else 0.22)
			var r := PLATE.grow(-3.0)
			var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
			for i in 4:
				part.draw_dashed_line(corners[i], corners[(i + 1) % 4], ink, 4.0, 10.0)
			return
		var fill := UiKit.PAPER_SHADE
		if state == READY or active:
			fill = UiKit.YELLOW
		elif state == RUNS:
			fill = color.lerp(Color.WHITE, 0.55)
		part.draw_style_box(UiKit.sticker(fill, 16, 4, 5), PLATE)

	func _draw_top(part: CanvasItem) -> void:
		var ink := Color(UiKit.INK, 0.42 if state == EMPTY else 0.22)
		if state <= EMPTY:
			UiKit.icon(part, &"plus", Vector2.ZERO, 17.0, ink)
			return
		var dark := state == OFF or state == CHANGES
		if icon != null:
			part.draw_texture_rect(icon, Rect2(-47, -53, 94, 94), false, Color(0.3, 0.27, 0.24, 0.5) if dark else Color.WHITE)
		match state:
			READY:
				UiKit.disc(part, Vector2(31, 27), 15.0, UiKit.PAPER, 3.0, 2.0)
				UiKit.icon(part, &"plus", Vector2(31, 27), 8.0, UiKit.INK)
			OFF:
				UiKit.disc(part, Vector2(0, 0), 17.0, UiKit.INK, 0.0, 0.0)
				UiKit.icon(part, &"lock", Vector2(0, -1), 11.0, UiKit.PAPER)
			CHANGES:
				UiKit.disc(part, Vector2.ZERO, 25.0, UiKit.PAPER, 4.0, 0.0)
				part.draw_arc(Vector2.ZERO, 20.5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - clampf(wait / SimDefs.SLOT_SWITCH_LOCK, 0.0, 1.0)), 32, UiKit.YELLOW, 5.0, true)
				UiKit.text(part, Vector2(0, -1), str(ceili(wait)), 22, UiKit.INK, 0)
		if state != READY:
			# It can be changed.
			var mark := is_over or active or other
			UiKit.disc(part, Vector2(31, 27), 12.5, UiKit.YELLOW if mark else UiKit.PAPER, 3.0, 2.0)
			UiKit.icon(part, &"swap", Vector2(31, 27), 8.5, UiKit.INK if mark else Color(UiKit.INK, 0.55))
		if doctrine >= 0:
			UiKit.text(part, Vector2(-1, FOOT + 7.0), tr(DoctrineLook.NAMES[doctrine]), 17, Color(UiKit.INK, 0.5 if dark else 1.0), 0)


## A slot with all that its doctrine gives.
class SlotGroup:
	extends Control

	var tile: SlotTile
	var troops: Array[BuildButton] = []
	var ability: AbilityButton
	## Which buildings could give a doctrine, while the slot is empty.
	var wanted: Array[int] = []:
		set(v):
			if wanted != v:
				wanted = v
				_note.queue_redraw()
	## Seconds since the slot has been filled: the buttons pop up one by one.
	var _note: Node2D
	var _age := 10.0
	var _was_empty := true

	func _init() -> void:
		size = Vector2(GROUP, CELL.y)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var back := StyleBoxFlat.new()
		back.bg_color = Color(UiKit.INK, 0.08)
		back.set_corner_radius_all(18)
		back.anti_aliasing = true
		UiKit.layer(self, func(part: CanvasItem) -> void: part.draw_style_box(back, Rect2(Vector2.ZERO, size)))
		_note = UiKit.layer(self, _draw_note)
		for i in 2:
			var b := BuildButton.new()
			b.position = Vector2(TILE_WIDE + CELL.x * float(i), 0.0)
			b.visible = false
			add_child(b)
			troops.append(b)
		ability = AbilityButton.new()
		ability.position = Vector2(TILE_WIDE + CELL.x * 2.0, 0.0)
		ability.visible = false
		add_child(ability)
		tile = SlotTile.new()
		add_child(tile)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and _note != null:
			_note.queue_redraw()

	func _process(delta: float) -> void:
		var empty := tile.state <= SlotTile.READY
		if empty != _was_empty:
			_was_empty = empty
			_age = 0.0
			_note.queue_redraw()
		_age += delta
		var parts: Array[Knob] = [troops[0], troops[1], ability]
		for i in 3:
			var show := not empty and _age > 0.12 + 0.13 * float(i)
			if show and not parts[i].visible:
				parts[i].pop()
			parts[i].visible = show

	func redraw_note() -> void:
		_note.queue_redraw()

	## What to do about an empty slot.
	func _draw_note(part: CanvasItem) -> void:
		var x := TILE_WIDE + CELL.x * 1.5
		match tile.state:
			SlotTile.LATER:
				var lines := tr("HUD_SLOT_LATER").split("\n")
				for i in lines.size():
					UiKit.text(part, Vector2(x, CELL.y * 0.5 - 2.0 + 26.0 * (float(i) - float(lines.size() - 1) * 0.5)), lines[i], 19, Color(UiKit.INK, 0.45), 0)
			SlotTile.EMPTY:
				UiKit.text(part, Vector2(x, 34.0), tr("HUD_SLOT_EMPTY"), 20, Color(UiKit.INK, 0.8), 0)
				for i in wanted.size():
					var at := Vector2(x + (float(i) - float(wanted.size() - 1) * 0.5) * 46.0, 78.0)
					UiKit.badge(part, wanted[i], -1, at, 18.0, Color.WHITE)
			SlotTile.READY:
				UiKit.text(part, Vector2(x, 44.0), tr("HUD_SLOT_READY"), 29, UiKit.INK, 0)
				UiKit.text(part, Vector2(x, 80.0), tr("HUD_SLOT_READY_HINT"), 18, Color(UiKit.INK, 0.8), 0)


## The buildings on the plan, in the order they are built.
class PlanRow:
	extends Control

	signal dropped(at: Vector2)

	const STEP := 40.0

	var kinds: Array[int] = []
	var places := PackedVector2Array()
	var icons: Dictionary = {}
	var _over := -1

	func _init() -> void:
		size = Vector2(STEP * float(SimDefs.SITES) + 34.0, 36.0)
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_exited.connect(func() -> void:
			_over = -1
			queue_redraw())

	func show_plan(g: SimGang) -> void:
		var now: Array[int] = []
		now.assign(g.site_kinds)
		if now != kinds or places != g.site_places:
			kinds = now
			places = g.site_places.duplicate()
			visible = not kinds.is_empty()
			queue_redraw()

	func _at(i: int) -> Vector2:
		return Vector2(size.x - STEP * (float(kinds.size() - i) - 0.5), size.y * 0.5)

	func under_mouse() -> int:
		return _over

	func _gui_input(event: InputEvent) -> void:
		var spot := event as InputEventMouse
		if spot == null:
			return
		var over := -1
		for i in kinds.size():
			if _at(i).distance_to(spot.position) < STEP * 0.5:
				over = i
		if over != _over:
			_over = over
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if over >= 0 else Control.CURSOR_ARROW
			queue_redraw()
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and over >= 0:
			UiKit.sound(&"click")
			dropped.emit(places[over])
			accept_event()

	func _draw() -> void:
		if kinds.is_empty():
			return
		UiKit.icon(self, &"build", _at(0) - Vector2(STEP * 0.86, 0), 11.0, Color(UiKit.INK, 0.75))
		for i in kinds.size():
			var at := _at(i)
			UiKit.disc(self, at, 16.0, UiKit.PAPER if i != _over else UiKit.RED.lerp(Color.WHITE, 0.4), 3.0, 2.0)
			var icon: Texture2D = icons.get(kinds[i])
			if icon != null:
				draw_texture_rect(icon, Rect2(at - Vector2(21, 23), Vector2(42, 42)), false, Color.WHITE if i != _over else Color(1, 1, 1, 0.45))
			if i == _over:
				UiKit.icon(self, &"cross", at, 9.0, UiKit.INK)


var gang: int = 0
## The kind a place is being looked for, or -1.
var placing: int = -1
## The doctrine whose ability waits for a place, or -1.
var aiming: int = -1
## The slot the list of doctrines is open for, or -1.
var open_slot: int = -1

var _studio: IconStudio
var _base: BuildButton
var _groups: Array[SlotGroup] = []
var _plan: PlanRow
var _plate: StyleBoxFlat
## The row of pips is a part of its own: it changes, the plate does not.
var _pips: Node2D
var _used := 0.0
var _cap := SimDefs.TROOP_CAP
var _time := 0.0
var _blink_step := -1


## It is as wide as it has slots.
static func width(slots: int) -> float:
	return PAD * 2.0 + CELL.x + (GROUP + GAP) * float(slots)


func setup(p_gang: int, studio: IconStudio, world: SimWorld) -> void:
	gang = p_gang
	_studio = studio
	custom_minimum_size = Vector2(width(world.slot_count), HEIGHT)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_plate = UiKit.sticker(UiKit.PAPER, 22, 4, 6)
	_pips = UiKit.layer(self, _draw_pips)
	_base = BuildButton.new()
	_base.kind = SimDefs.UNIT_RABAUKEN
	_base.icon = studio.unit_icon(_base.kind, gang)
	_base.color = Palette.gang(gang)
	_base.position = Vector2(PAD - 2.0, ROW)
	_base.chosen_by_click.connect(_on_kind)
	add_child(_base)
	for i in world.slot_count:
		var group := SlotGroup.new()
		group.position = Vector2(PAD + CELL.x + GAP * 0.5 + (GROUP + GAP) * float(i), ROW)
		group.tile.color = Palette.gang(gang)
		group.tile.pressed.connect(func() -> void: slot_pressed.emit(i))
		group.ability.key = "C" if i == 0 else "V"
		group.ability.pressed.connect(func(d: int) -> void: ability_pressed.emit(d))
		for b in group.troops:
			b.color = Palette.gang(gang)
			b.chosen_by_click.connect(_on_kind)
		add_child(group)
		_groups.append(group)
	_plan = PlanRow.new()
	_plan.position = Vector2(size.x - _plan.size.x - 14.0, 10.0)
	_plan.visible = false
	_plan.dropped.connect(func(at: Vector2) -> void: site_dropped.emit(at))
	add_child(_plan)
	# All pictures now, not in the middle of a fight.
	for kind in SimDefs.kinds_in_play(world.doctrines):
		var icon := studio.unit_icon(kind, gang)
		if SimDefs.unit(kind).structure:
			_plan.icons[kind] = icon
	for d in world.doctrines:
		studio.building_icon(BuildingView.MODELS[d], gang)


func _on_kind(kind: int) -> void:
	if SimDefs.unit(kind).structure:
		site_chosen.emit(kind)
	else:
		build_chosen.emit(kind)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _pips != null:
		_pips.queue_redraw()


## What the mouse is on: a BuildButton, an AbilityButton, a SlotTile, or null.
func under_mouse() -> Knob:
	if _base.is_over:
		return _base
	for group in _groups:
		for knob: Knob in [group.tile, group.troops[0], group.troops[1], group.ability]:
			if knob.is_over and knob.visible:
				return knob
	return null


## The building on the plan that the mouse is on, or -1.
func planned_under_mouse() -> int:
	var i := _plan.under_mouse()
	return _plan.kinds[i] if i >= 0 and i < _plan.kinds.size() else -1


func tile(slot: int) -> SlotTile:
	return _groups[slot].tile


func ability(slot: int) -> AbilityButton:
	return _groups[slot].ability


## The button for a kind of troop, or null while there is none.
func button_of(kind: int) -> BuildButton:
	if kind == _base.kind:
		return _base
	for group in _groups:
		for b in group.troops:
			if b.visible and b.kind == kind:
				return b
	return null


## The place of a part of the panel, up to the top of the panel, in the space
## the panel stands in.
func spot_of(knob: Control) -> Rect2:
	var at := knob.position
	if knob.get_parent() != self:
		at += (knob.get_parent() as Control).position
	return Rect2(position.x + at.x, position.y, knob.size.x, at.y + knob.size.y)


## Doctrines that could go into a slot now and are in none.
static func free_doctrines(world: SimWorld, g: SimGang) -> Array[int]:
	var out: Array[int] = []
	for d in world.doctrines:
		if not g.slots.has(d) and world.doctrine_available(g, d):
			out.append(d)
	return out


## Reads the state of the gang. Called every frame.
func show_gang(world: SimWorld, g: SimGang) -> void:
	var building := g.build_kind
	if not g.site_kinds.is_empty():
		building = g.site_kinds[0]
	elif not world.unit_available(g, building):
		building = SimDefs.UNIT_RABAUKEN
	var part := clampf(g.build_progress / world.build_time(g), 0.0, 1.0)
	_show_button(_base, world, g, building, part)
	var free := free_doctrines(world, g)
	var first_empty := g.slots.find(SimDefs.DOCTRINE_NONE)
	for i in _groups.size():
		var group := _groups[i]
		var t := group.tile
		var d := g.slots[i]
		t.active = open_slot == i
		t.other = d >= 0 and not free.is_empty() and first_empty < 0
		t.wait = g.slot_lock[i]
		var before := t.state
		if d < 0:
			t.state = SlotTile.LATER if i != first_empty else (SlotTile.READY if not free.is_empty() else SlotTile.EMPTY)
			t.doctrine = free[0] if t.state == SlotTile.READY else -1
			var wanted: Array[int] = []
			for other in world.doctrines:
				if not g.slots.has(other):
					wanted.append(other)
			group.wanted = wanted
		else:
			t.doctrine = d
			t.state = SlotTile.CHANGES if g.slot_lock[i] > 0.0 else (SlotTile.RUNS if g.levels[d] > 0 else SlotTile.OFF)
		if t.state != before:
			group.redraw_note()
		t.icon = _studio.building_icon(BuildingView.MODELS[t.doctrine], gang) if t.doctrine >= 0 else null
		if d < 0:
			continue
		var kinds := DoctrineLook.kinds(d)
		var signs := _signs_of(world, g, d)
		var strength := world.strength(g, d)
		for k in 2:
			var b := group.troops[k]
			if b.kind != kinds[k]:
				b.kind = kinds[k]
				b.icon = _studio.unit_icon(kinds[k], gang)
			b.sign = signs[k]
			b.lit = strength > k
			_show_button(b, world, g, building, part)
		var a := group.ability
		a.doctrine = d
		a.sign = signs[2]
		a.lit = strength > 2
		a.locked = g.levels[d] < SimDefs.MAX_DOCTRINE_LEVEL
		a.wait = g.ability_wait[d] if a.on_command() else 0.0
		a.active = aiming == d
	_plan.show_plan(g)
	if not is_equal_approx(_used, g.used_slots):
		_used = g.used_slots
		_pips.queue_redraw()


func _show_button(b: BuildButton, world: SimWorld, g: SimGang, building: int, part: float) -> void:
	var d := SimDefs.unit(b.kind)
	b.locked = not world.unit_available(g, b.kind)
	b.chosen = g.build_kind == b.kind and not b.locked
	b.active = placing == b.kind
	b.progress = part if building == b.kind else -1.0
	b.batch = world.batch_size(g, b.kind) if not d.structure else 1
	b.waiting = building == b.kind and g.used_slots + d.slots * float(b.batch) > SimDefs.TROOP_CAP + 0.001
	var planned := 0
	for kind in g.site_kinds:
		if kind == b.kind:
			planned += 1
	b.planned = planned


## The buildings that make up the three levels of a doctrine: those the gang
## holds first, then the market, and the one to get next right after them.
static func _signs_of(world: SimWorld, g: SimGang, doctrine: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in world.supplied_of_type(g, doctrine):
		out.append(doctrine)
	if out.is_empty():
		out.append(doctrine)
	out.append(SimDefs.SECTOR_MARKET)
	out.append(doctrine)
	out.resize(SimDefs.MAX_DOCTRINE_LEVEL)
	return out


## A build has left the yard.
func on_built(kind: int) -> void:
	var button := button_of(kind)
	if button != null:
		button.pop()


func _process(delta: float) -> void:
	_time += delta
	if _used >= _cap - 0.001:
		# A full yard blinks, in twenty steps a second.
		var step := int(_time * 20.0)
		if step != _blink_step:
			_blink_step = step
			_pips.queue_redraw()


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))


func _draw_pips(part: CanvasItem) -> void:
	# The troops in the field: one pip per place, half a pip for the small ones.
	var color := Palette.gang(gang)
	var full := _used >= _cap - 0.001
	var n := int(_cap)
	var x := 22.0
	# Beside them the planned buildings need their room.
	var step := 25.0 if _groups.size() > 1 else 17.0
	for i in n:
		var r := Rect2(x + float(i) * step, 17.0, step - 6.0, 22.0)
		part.draw_rect(r.grow(3.0), UiKit.INK)
		part.draw_rect(r, DARK)
		var share := clampf(_used - float(i), 0.0, 1.0)
		if share > 0.0:
			var fill := color
			if full:
				fill = UiKit.RED.lerp(color, 0.5 + 0.5 * sin(_time * 7.0))
			part.draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - share)), Vector2(r.size.x, r.size.y * share)), fill)
			part.draw_rect(Rect2(r.position + Vector2(2, r.size.y * (1.0 - share) + 2.0), Vector2(r.size.x - 4.0, 4.0)), Color(1, 1, 1, 0.25))
	var count := "%s/%d" % [_number(_used), n]
	UiKit.text(part, Vector2(x + step * float(n) + 8.0, 27.0), tr("HUD_FULL") if full else count, 26,
			UiKit.RED if full else UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)


func _number(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return "%.1f" % v
