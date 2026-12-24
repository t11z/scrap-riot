class_name AiPractice
extends GangAi
## The other gang while somebody learns the game (see Lesson). It builds
## nothing and stays at home. Only two of its troops go out: they lie in wait,
## and steal a flag when they are told to.

const THIEVES := 2

## Where they wait. INF: they stay at home as well.
var hideout := Vector2.INF
## The sector they are after, or -1 while they wait.
var loot: int = -1
var thieves := PackedInt32Array()


func tick(world: SimWorld) -> void:
	# Nobody can learn in peace while the other side grows.
	world.gangs[gang].build_progress = 0.0
	super.tick(world)


func _think(world: SimWorld, _g: SimGang) -> void:
	if hideout == Vector2.INF:
		return
	if thieves.is_empty():
		for b in _mine(world).slice(0, THIEVES):
			thieves.append(b.id)
	_send(world, alive(world), loot, hideout if loot < 0 else world.sectors[loot].flag, 4.0, false)


## Those of the thieves nobody has sent flying yet.
func alive(world: SimWorld) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for id in thieves:
		var b := world.body(id)
		if b != null and not b.dead:
			out.append(b)
	return out
