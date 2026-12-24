class_name BuildingSigns
extends Control
## What every building is called: a small plate over its roof with the sign
## of the building, in the colour and the shape of whoever holds it, and the
## name. The small map wears the same signs.
##
## A plate is drawn once and then only moved, until its building changes
## hands.

## Texts per type of sector.
const NAMES := {
	SimDefs.SECTOR_HOME: "BUILDING_HQ",
	SimDefs.DOCTRINE_MASSE: "BUILDING_PRESS",
	SimDefs.DOCTRINE_MOBIL: "BUILDING_GARAGE",
	SimDefs.DOCTRINE_TECHNIK: "BUILDING_WORKSHOP",
	SimDefs.DOCTRINE_SICHT: "BUILDING_DISH",
	SimDefs.DOCTRINE_FESTUNG: "BUILDING_FORT",
	SimDefs.SECTOR_MARKET: "BUILDING_MARKET",
	SimDefs.SECTOR_CLOSED: "BUILDING_CLOSED",
}

## A plate stays this far away from the sides of the screen, below the score
## and the buttons at the top, and below the clock, which hangs lower.
const EDGE := 8.0
const TOP := 78.0
const CLOCK := 140.0
const CLOCK_HALF := 66.0
## The top while hearts hang under the badges of the score.
const TOP_HEARTS := 122.0


class Plate:
	extends Node2D

	const TEXT := 17
	const HIGH := 27.0
	const BADGE := 15.0
	const TIP := 8.0
	const HEART := 15.0
	## The count of a siege at the end of the plate.
	const COUNT := 34.0

	static var _box: StyleBoxFlat = null

	var type: int = 0
	var gang: int = -1
	var supplied: bool = true
	## The middle of the roof, the side of the building and its front foot.
	var roof := Vector3.ZERO
	var side := Vector3.ZERO
	var foot := Vector3.ZERO
	var wide: float = 0.0
	## Lives of a headquarters, shown if it began with more than one.
	var lives: int = 1
	var lives_total: int = 1
	## Whole seconds until a siege costs a life, 0 without one.
	var siege: int = 0
	## Runs down from 1 after the building has changed hands, or after troops
	## were sent there.
	var pop: float = 0.0
	## Up to 1 while the mouse is on the building and troops wait for an order.
	var near: float = 0.0

	func measure() -> void:
		wide = BADGE + 7.0 + UiKit.text_width(tr(NAMES[type]), TEXT) + 11.0
		if lives_total > 1:
			wide += HEART * float(lives_total) + 1.0
		if siege > 0:
			wide += COUNT
		queue_redraw()

	func _draw() -> void:
		if _box == null:
			_box = UiKit.sticker(UiKit.PAPER, 10, 3, 3)
		var r := Rect2(-wide * 0.5, -TIP - HIGH, wide, HIGH)
		var mid := r.get_center().y
		draw_colored_polygon(PackedVector2Array([Vector2(-9.5, -TIP - 2.0), Vector2(9.5, -TIP - 2.0), Vector2(0, 1.5)]), UiKit.INK)
		draw_style_box(_box, r)
		draw_colored_polygon(PackedVector2Array([Vector2(-5.5, -TIP - 3.5), Vector2(5.5, -TIP - 3.5), Vector2(0, -3.0)]), UiKit.PAPER)
		UiKit.text(self, Vector2(r.position.x + BADGE + 7.0, mid - 0.5), tr(NAMES[type]), TEXT, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
		var hearts := r.end.x - 11.0 - (COUNT if siege > 0 else 0.0)
		for i in (lives_total if lives_total > 1 else 0):
			var at := Vector2(hearts - HEART * (float(lives_total - i) - 0.5), mid)
			# The heart that is about to go blinks along with the count.
			var pale := i >= lives or (i == lives - 1 and siege % 2 == 1)
			UiKit.icon(self, &"heart", at, 6.8, UiKit.PAPER_SHADE if pale else UiKit.RED)
		if siege > 0:
			var tag := Rect2(r.end.x - COUNT - 5.0, r.position.y + 2.0, COUNT + 3.0, HIGH - 4.0)
			draw_style_box(UiKit.sticker(UiKit.RED, 9, 0, 0), tag)
			UiKit.text(self, tag.get_center() + Vector2(0, -0.5), str(siege), TEXT, Color.WHITE, 3)
		var color := Palette.gang(gang)
		UiKit.badge(self, type, gang, Vector2(r.position.x + 3.0, mid), BADGE, color if supplied else color.lerp(UiKit.STEEL, 0.6))


var scene: MatchScene
var _plates: Array[Plate] = []


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# After the camera has moved.
	process_priority = 10
	for s in scene.world.sectors:
		var p := Plate.new()
		p.type = s.type
		p.gang = s.owner
		p.supplied = s.supplied
		if s.home_of >= 0:
			p.lives_total = scene.world.hq_lives
			p.lives = p.lives_total
		var room := scene.buildings.bounds(s.id)
		var middle := room.get_center()
		p.roof = Vector3(middle.x, room.end.y + (BuildingView.SIGN_OVER if s.home_of >= 0 else 0.0), middle.z)
		p.side = Vector3(room.end.x, room.end.y, middle.z)
		p.foot = Vector3(middle.x, room.position.y, room.end.z)
		p.visible = false
		add_child(p)
		p.measure()
		_plates.append(p)
	scene.input.sign_at = sector_at
	scene.input.order_given.connect(_on_order)


## The sector whose sign lies at a place on the screen, or -1.
func sector_at(at: Vector2) -> int:
	for i in _plates.size():
		var p := _plates[i]
		var left := p.wide * 0.5 + Plate.BADGE
		if p.visible and Rect2(-left, -Plate.TIP - Plate.HIGH, left + p.wide * 0.5, Plate.HIGH + Plate.TIP).has_point(at - p.position):
			return i
	return -1


## An order that means a building goes to its flag: the sign nods.
func _on_order(_kind: StringName, at: Vector2) -> void:
	for i in _plates.size():
		if scene.world.sectors[i].flag == at:
			_plates[i].pop = 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for p in _plates:
			p.measure()


func _process(delta: float) -> void:
	var grain := get_viewport().get_final_transform().x.x
	for i in _plates.size():
		var p := _plates[i]
		var s := scene.world.sectors[i]
		if s.owner != p.gang or s.supplied != p.supplied:
			if s.owner != p.gang:
				p.pop = 1.0
			p.gang = s.owner
			p.supplied = s.supplied
			p.queue_redraw()
		if p.lives_total > 1:
			var left := maxi(0, p.lives_total - scene.world.gangs[s.home_of].falls)
			if left != p.lives:
				p.lives = left
				p.pop = 1.0
				p.queue_redraw()
		if s.home_of >= 0:
			var count := ceili(scene.world.gangs[s.home_of].siege_left)
			if count != p.siege:
				p.siege = count
				p.measure()
				if count > 0 and count <= MatchScene.SIEGE_COUNT:
					p.pop = 1.0
		var near := move_toward(p.near, 1.0 if scene.input.over == i else 0.0, delta * 8.0)
		if p.pop > 0.0 or near != p.near:
			p.near = near
			p.pop = maxf(0.0, p.pop - delta * 2.6)
			var k := 1.0 + 0.14 * p.near + 0.3 * sin(p.pop * PI)
			p.scale = Vector2(k, k)
		_place(p, grain)


## Over the roof, and at the edge of the screen while the roof is out of
## sight but the building is not.
func _place(p: Plate, grain: float) -> void:
	var camera := scene.cam.camera
	p.visible = not camera.is_position_behind(p.roof) and not camera.is_position_behind(p.foot)
	if not p.visible:
		return
	var at := camera.unproject_position(p.roof)
	var reach := camera.unproject_position(p.side).x - at.x
	p.visible = at.x > -reach and at.x < size.x + reach and at.y < size.y \
			and camera.unproject_position(p.foot).y > TOP + Plate.HIGH
	if not p.visible:
		return
	var half := p.wide * 0.5 * p.scale.x + EDGE
	at.x = clampf(at.x, half + Plate.BADGE * 0.5 * p.scale.x, size.x - half)
	# A plate that comes along under the score slides around the clock.
	var room := absf(at.x - size.x * 0.5) - CLOCK_HALF - half
	var top := lerpf(CLOCK, TOP if scene.world.hq_lives < 2 else TOP_HEARTS, clampf(room / (CLOCK - TOP), 0.0, 1.0))
	at.y = maxf(at.y, top + (Plate.HIGH + Plate.TIP) * p.scale.y)
	# On whole pixels, or the letters blur.
	p.position = (at * grain).round() / grain
