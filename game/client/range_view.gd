class_name RangeView
extends Node
## What the ground shows around troops and places: how far something sees
## and reaches, the noise of the jammers, where the power is out, and the
## sectors somebody looks into. Everything is drawn by the shader of the
## ground (see TerrainView.circle).

## With more troops picked than this only the one under the mouse has its
## circles; how far a crowd sees shows at the edge of the dust.
const FEW := 4
## Noise follows its jammer a little softly: the rules tell where it is only
## a few times a second.
const FOLLOW := 12.0

var scene: MatchScene
## Where the noise is drawn: [place, radius, gang].
var _noise: Array = []
## Places without power and sectors that lie open: [place or sector, gang,
## when it ends].
var _shocks: Array = []
var _marks: Array = []


func setup(p_scene: MatchScene) -> void:
	scene = p_scene


## The power is out around a place.
func shock(at: Vector2, gang: int) -> void:
	_shocks.append([at, gang, scene.clock + SimDefs.SHORT_SECONDS])


## A gang looks into a sector.
func mark(sector: int, gang: int) -> void:
	_marks.append([sector, gang, scene.clock + SimDefs.MARK_SECONDS])


func _process(delta: float) -> void:
	var w := scene.world
	var ground := scene.terrain
	ground.clear_circles()
	ground.clear_lights()
	_shocks = _shocks.filter(func(it: Array) -> bool: return scene.clock < it[2])
	_marks = _marks.filter(func(it: Array) -> bool: return scene.clock < it[2])
	for it: Array in _shocks:
		ground.circle(it[0], SimDefs.SHORT_RADIUS, TerrainView.SHOCK, it[1])
	for it: Array in _marks:
		var left: float = it[2] - scene.clock
		ground.light(it[0], it[1], clampf(minf(left, SimDefs.MARK_SECONDS - left) * 2.0, 0.0, 1.0))
	_follow_noise(w, delta)
	for it: Array in _noise:
		ground.circle(it[0], it[1], TerrainView.NOISE, it[2])
	if scene.local_gang >= 0:
		_aim(w, ground)
		_show_troops(w, ground)
	ground.show_circles()


func _follow_noise(w: SimWorld, delta: float) -> void:
	var now: Array = []
	for i in w.jam_places.size():
		var at := w.jam_places[i]
		var gang := 0
		for g in w.gangs:
			if g.team == w.jam_teams[i]:
				gang = g.id
				break
		for it: Array in _noise:
			var was: Vector2 = it[0]
			if it[2] == gang and was.distance_to(at) < 6.0:
				at = was.lerp(at, 1.0 - exp(-FOLLOW * delta))
				_noise.erase(it)
				break
		now.append([at, w.jam_radii[i], gang])
	_noise = now


## The order that waits for a place.
func _aim(w: SimWorld, ground: TerrainView) -> void:
	var input := scene.input
	var gang := scene.local_gang
	if input.mode == InputController.MODE_PLACE and scene.sites.spot.is_finite():
		var d := SimDefs.unit(input.what)
		if not d.wall:
			ground.circle(scene.sites.spot, d.weapon_range, TerrainView.REACH, gang)
			ground.circle(scene.sites.spot, d.sight * SimSight.factor(w, gang), TerrainView.SIGHT, gang)
	elif input.mode == InputController.MODE_ABILITY and input.on_the_yard():
		var at := input.target_at(input.get_viewport().get_mouse_position())
		if input.what == SimDefs.DOCTRINE_TECHNIK:
			ground.circle(at, SimDefs.SHORT_RADIUS, TerrainView.SHOCK, gang)
		else:
			var sector := w.map.sector_at(at)
			if sector >= 0:
				ground.light(sector, gang, 0.8)


func _show_troops(w: SimWorld, ground: TerrainView) -> void:
	var input := scene.input
	var ids := PackedInt32Array()
	if scene.units.hovered_id > 0:
		ids.append(scene.units.hovered_id)
	if input.selected.size() <= FEW:
		for id in input.selected:
			if not ids.has(id):
				ids.append(id)
	# How far they reach matters more, should the room run out.
	for sight: bool in [false, true]:
		for id in ids:
			var b := w.body(id)
			if b == null or b.def.wall:
				continue
			var at := scene.units.view_position(id)
			var r := SimSight.sight_of(w, b) if sight else (w.range_of(b) if b.def.damage > 0.0 else 0.0)
			if sight and not w.fog:
				continue
			ground.circle(Vector2(at.x, at.z), r, TerrainView.SIGHT if sight else TerrainView.REACH, b.gang)
	if w.fog and input.over >= 0:
		var s := w.sectors[input.over]
		if w.friends(s.owner, scene.local_gang):
			ground.circle(s.flag, SimSight.sight_of_sector(w, s), TerrainView.SIGHT, s.owner)
