class_name SiteView
extends Node3D
## Buildings that are not there yet: the one at the mouse that looks for a
## place, green where it can stand and red where it cannot, the passages a
## wall could close, and what is on the plan of the gang at this screen.

const GOOD := Color(0.45, 1.0, 0.45, 0.78)
const BAD := Color(1.0, 0.30, 0.22, 0.78)
## The passages that would do are only hinted at.
const HINT := Color(0.75, 1.0, 0.75, 0.30)

var scene: MatchScene
## Where the building at the mouse would stand, and why it cannot (see
## SimSites.problem). Vector2.INF while none looks for a place.
var spot := Vector2.INF
var why: StringName = &""
## The planned building the mouse is on, or -1. A click takes it off.
var planned := -1

var _pointer: Ghost
var _plan: Array[Ghost] = []
var _gates: Array[Ghost] = []
var _look_again := 0.0


## One building in one colour.
class Ghost:
	extends Node3D

	var kind := -1
	var _parts: Array[MeshInstance3D] = []
	var _tint := Color.TRANSPARENT

	func show_as(units: UnitLayer, p_kind: int, half: float) -> void:
		var figs: Array[int] = [FigureCrowd.TOWER, FigureCrowd.TOASTER]
		if SimDefs.unit(p_kind).wall:
			figs.clear()
			for i in MachineLook.wall_pieces(half):
				figs.append(FigureCrowd.BARRICADE)
		if p_kind == kind and figs.size() == _parts.size():
			return
		kind = p_kind
		_tint = Color.TRANSPARENT
		for p in _parts:
			p.queue_free()
		_parts.clear()
		var made := {}
		for fig in figs:
			var data := units.figure_data(fig)
			if not made.has(fig):
				var mat := ShaderMaterial.new()
				mat.shader = preload("res://client/shaders/ghost.gdshader")
				mat.render_priority = 1
				mat.set_shader_parameter(&"albedo_tex", Pictures.take(data.colours))
				made[fig] = mat
			var one := MeshInstance3D.new()
			one.mesh = data.mesh
			one.material_override = made[fig]
			one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(one)
			_parts.append(one)

	## `facing` leads through the passage, or where the tower looks.
	func lay(map: SimMapData, at: Vector2, facing: float, half: float) -> void:
		if SimDefs.unit(kind).wall:
			for i in _parts.size():
				_parts[i].transform = MachineLook.wall_piece(map, at, facing, half, i, 0.0)
			return
		var turn := Basis(Vector3.UP, -facing)
		var foot := Vector3(at.x, map.height_at(at.x, at.y), at.y)
		_parts[0].transform = Transform3D(turn, foot)
		_parts[1].transform = Transform3D(turn, foot + Vector3(0, MachineLook.TOWER_TOP, 0))

	func paint(tint: Color) -> void:
		if tint == _tint:
			return
		_tint = tint
		for p in _parts:
			(p.material_override as ShaderMaterial).set_shader_parameter(&"tint", tint)


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	_pointer = _ghost()


func _ghost() -> Ghost:
	var g := Ghost.new()
	g.visible = false
	add_child(g)
	return g


func _process(delta: float) -> void:
	var w := scene.world
	if scene.local_gang < 0:
		return
	var g := w.gangs[scene.local_gang]
	_show_plan(w, g)
	var input := scene.input
	var placing := input.mode == InputController.MODE_PLACE and input.enabled
	_show_gates(w, g, input.what if placing and SimDefs.unit(input.what).wall else -1, delta)
	spot = Vector2.INF
	why = &""
	planned = -1
	if not placing or not input.on_the_yard():
		_pointer.visible = false
		return
	var ground := scene.cam.ground_at(get_viewport().get_mouse_position())
	planned = input.planned_at(ground)
	if planned >= 0:
		_pointer.visible = false
		return
	why = SimSites.problem(w, g, input.what, ground)
	spot = ground
	var half := 0.0
	var facing := (-ground).angle()
	if SimDefs.unit(input.what).wall:
		# It snaps to the passage it would close; elsewhere a piece of it
		# hangs on the mouse.
		half = 7.0
		facing = 0.0
		var gate := SimSites.gate_near(w, g, ground)
		if gate >= 0:
			spot = w.map.link_gates[gate]
			half = w.map.link_widths[gate] * 0.5
			facing = SimSites.through(w, gate)
	_pointer.show_as(scene.units, input.what, half)
	_pointer.lay(w.map, spot, facing, half)
	_pointer.paint(GOOD if why == &"" else BAD)
	_pointer.visible = true


func _show_plan(w: SimWorld, g: SimGang) -> void:
	while _plan.size() < g.site_kinds.size():
		_plan.append(_ghost())
	var tint := Palette.gang(g.id).lightened(0.1)
	tint.a = 0.68
	for i in _plan.size():
		var ghost := _plan[i]
		ghost.visible = i < g.site_kinds.size()
		if not ghost.visible:
			continue
		var at := g.site_places[i]
		var half := 0.0
		var facing := (-at).angle()
		if SimDefs.unit(g.site_kinds[i]).wall:
			var gate := SimSites.gate_at(w, at)
			half = w.map.link_widths[gate] * 0.5
			facing = SimSites.through(w, gate)
		ghost.show_as(scene.units, g.site_kinds[i], half)
		ghost.lay(w.map, at, facing, half)
		ghost.paint(BAD if i == planned else tint)


## Shows every passage a wall could close.
func _show_gates(w: SimWorld, g: SimGang, kind: int, delta: float) -> void:
	_look_again -= delta
	if kind < 0:
		if _look_again > -100.0:
			for ghost in _gates:
				ghost.visible = false
			_look_again = -100.0
		return
	if _look_again > 0.0:
		return
	_look_again = 0.25
	var n := 0
	for i in w.map.link_gates.size():
		var at := w.map.link_gates[i]
		if not w.place_for(g.id, kind, at).is_finite():
			continue
		if n == _gates.size():
			_gates.append(_ghost())
		var half := w.map.link_widths[i] * 0.5
		_gates[n].show_as(scene.units, kind, half)
		_gates[n].lay(w.map, at, SimSites.through(w, i), half)
		_gates[n].paint(HINT)
		_gates[n].visible = at != spot
		n += 1
	for i in range(n, _gates.size()):
		_gates[i].visible = false
