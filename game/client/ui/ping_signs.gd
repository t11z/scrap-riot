class_name PingSigns
extends Control
## Places somebody points at, shown where they are on the screen: a sign on
## a peg that hops there for a few seconds. A place out of sight gets its
## sign at the edge of the screen, with a tip that says which way to look.
## Whoever may see a sign is settled before it gets here.

const LIFE := 5.0
const R := 25.0
## Signs at the edge keep this far away from it, and further at the top and
## at the bottom, where the cards of the display are.
const SIDE := 58.0
const TOP := 150.0
const BOTTOM := 262.0

var scene: MatchScene
var _signs: Array[Sign] = []


class Sign:
	extends Node2D
	var gang: int = 0
	var place := Vector3.ZERO
	var age: float = 0.0
	## Which way the tip points; down at the place itself.
	var tip := Vector2.DOWN

	func _draw() -> void:
		var color := Palette.gang(gang)
		var side := tip.orthogonal()
		var root := tip * R * 0.55
		var point := tip * (R + 19.0)
		draw_colored_polygon(PackedVector2Array([root + side * 17.0, point + tip * 5.0, root - side * 17.0]), UiKit.INK)
		UiKit.disc(self, Vector2.ZERO, R, color, 4.5, 0.0)
		draw_colored_polygon(PackedVector2Array([root + side * 10.0, point - tip * 3.0, root - side * 10.0]), color)
		UiKit.text(self, Vector2(0, -1), "!", 38, Color.WHITE, 8)


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.sim_event.connect(_on_event)


func _on_event(e: Array) -> void:
	if int(e[0]) != SimWorld.EV_PING:
		return
	var at: Vector2 = e[2]
	var s := Sign.new()
	s.gang = int(e[1])
	s.place = Vector3(at.x, scene.map.height_at(at.x, at.y), at.y)
	s.scale = Vector2.ZERO
	add_child(s)
	_signs.append(s)
	var color := Palette.gang(s.gang).lightened(0.35)
	for i in 3:
		scene.units.ring(at, color, 3.4, 0.6, 0.35 * float(i))


func _process(delta: float) -> void:
	var i := 0
	while i < _signs.size():
		var s := _signs[i]
		s.age += delta
		if s.age >= LIFE:
			_signs.remove_at(i)
			s.queue_free()
			continue
		_place(s)
		i += 1


func _place(s: Sign) -> void:
	var camera := scene.cam.camera
	var inner := Rect2(SIDE, TOP, size.x - 2.0 * SIDE, size.y - TOP - BOTTOM)
	var mid := size * 0.5
	var ahead := not camera.is_position_behind(s.place)
	var spot := camera.unproject_position(s.place) if ahead else Vector2(INF, INF)
	var hop := absf(sin(s.age * 6.0)) * 17.0 * maxf(0.0, 1.0 - s.age / (LIFE * 0.8))
	var at := spot - Vector2(0, R + 26.0)
	var tip := Vector2.DOWN
	if inner.has_point(at):
		at.y -= hop
	else:
		# Off to the side. What lies far below the picture has no place on
		# the screen any more, but a direction all the same: the yard runs
		# up the screen, a little shorter than it is.
		var way := Vector2(s.place.x, s.place.z) - scene.cam.focus
		way.y *= sin(CameraRig.PITCH)
		if Rect2(Vector2.ZERO, size).has_point(spot):
			way = spot - mid
		tip = way.normalized() if way.length() > 0.01 else Vector2.DOWN
		var t := INF
		if absf(tip.x) > 0.001:
			t = minf(t, ((inner.end.x if tip.x > 0.0 else inner.position.x) - mid.x) / tip.x)
		if absf(tip.y) > 0.001:
			t = minf(t, ((inner.end.y if tip.y > 0.0 else inner.position.y) - mid.y) / tip.y)
		at = mid + tip * (t - hop * 0.6)
	if not tip.is_equal_approx(s.tip):
		s.tip = tip
		s.queue_redraw()
	s.position = at
	var pop := clampf(s.age / 0.22, 0.0, 1.0)
	var fade := clampf((LIFE - s.age) / 0.3, 0.0, 1.0)
	s.scale = Vector2.ONE * (pop + 0.35 * sin(pop * PI)) * fade
