class_name Director
extends Node
## Keeps the view of a match where things happen, for recordings and check
## runs (--follow): every few seconds it turns to the busiest place its gang
## can see. In quiet moments that is where most of its troops are. It also
## leads whoever is out of the match and looks on (see BenchPanel).

const CELL := 26.0
const LOOK_SECONDS := 2.5
## What stays of the heat of a place after each look.
const MEMORY := 0.4
## A place with less heat than this is forgotten.
const COLD := 0.01
## The place in view counts for more, so that the view does not flit.
const STAY := 1.6
## So does what the side does that the display belongs to: a recording shows
## the match from there.
const OWN := 2.0
## What a troop of that side counts just for being there.
const TROOP := 0.2

var scene: MatchScene

var _heat: Dictionary = {}
var _goal := Vector2.ZERO
var _goal_cell := Vector2i(9999, 9999)
var _next := 0.0


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	scene.sim_event.connect(_on_event)
	_goal = scene.cam.focus


func _on_event(e: Array) -> void:
	match int(e[0]):
		SimWorld.EV_HIT:
			var v := scene.units.view(int(e[1]))
			if v != null:
				_add(v.pos, _of([v.gang], 1.0))
		SimWorld.EV_DEFEATED:
			var v := scene.units.view(int(e[1]))
			if v != null:
				_add(v.pos, _of([v.gang, int(e[3])], 4.0))
		SimWorld.EV_CAPTURE_STARTED:
			_add(scene.world.sectors[int(e[1])].flag, _of([int(e[2])], 3.0))
		SimWorld.EV_CAPTURED:
			_add(scene.world.sectors[int(e[1])].flag, _of([int(e[2]), int(e[3])], 8.0))
		SimWorld.EV_THROWN_OUT:
			_add(scene.world.sectors[scene.world.gangs[int(e[1])].home_sector].flag, 60.0)
		SimWorld.EV_SIEGE:
			if bool(e[2]):
				_add(scene.world.sectors[scene.world.gangs[int(e[1])].home_sector].flag, 12.0)


func _of(gangs: Array[int], weight: float) -> float:
	return weight * (OWN if gangs.any(_ours) else 1.0)


func _ours(gang: int) -> bool:
	return gang >= 0 and scene.local_gang >= 0 and scene.world.friends(gang, scene.local_gang)


func _add(p: Vector2, weight: float) -> void:
	var cell := Vector2i((p / CELL).floor())
	var entry: Array = _heat.get(cell, [0.0, Vector2.ZERO])
	var sum: Vector2 = entry[1]
	_heat[cell] = [float(entry[0]) + weight, sum + p * weight]


func _process(delta: float) -> void:
	if scene.clock >= _next:
		_next = scene.clock + LOOK_SECONDS
		for b in scene.world.bodies:
			if _ours(b.gang) and not b.dead and not b.def.structure:
				_add(b.pos, TROOP)
		_look()
	var cam := scene.cam
	cam.jump_to(cam.focus.lerp(_goal, 1.0 - exp(-1.5 * delta)))


## Turns to the busiest place in sight; without one the view stays where it
## is. Every place cools down with each look. A cold one has to go: after five
## quiet minutes there would be nothing left to divide by.
func _look() -> void:
	var best := 0.0
	for cell: Vector2i in _heat.keys():
		var entry: Array = _heat[cell]
		var weight := float(entry[0])
		if weight < COLD:
			_heat.erase(cell)
			continue
		var sum: Vector2 = entry[1]
		var score := weight * (STAY if cell == _goal_cell else 1.0)
		if score > best and _in_sight(sum / weight):
			best = score
			_goal = sum / weight
			_goal_cell = cell
		_heat[cell] = [weight * MEMORY, sum * MEMORY]


func _in_sight(p: Vector2) -> bool:
	return scene.fog == null or scene.fog.open or scene.world.sees(scene.local_gang, p)
