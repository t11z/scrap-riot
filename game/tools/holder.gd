extends AiHard
## The hard opponent with one more idea, for series.gd: as soon as it has
## more lives than the others it goes home and only holds its headquarters,
## or that and the scrap press in front of it. If that won more often than
## playing on, the rule that lives decide when the time runs out would make
## for dull matches.

var _wide := false


func _init(wide: bool) -> void:
	super()
	_wide = wide


func _think(world: SimWorld, g: SimGang) -> void:
	for other in world.gangs:
		if other.alive and not world.friends(other.id, gang) and world.lives_by_side(other.id) >= world.lives_by_side(gang):
			super(world, g)
			return
	_left = minf(SAVED_UP, _left + PACE * (world.time - _time))
	_time = world.time
	var mine := _mine(world)
	var foes := _foes(world)
	_manage_build(world, g, mine, foes)
	if mine.is_empty():
		return
	var home := world.sectors[g.home_sector]
	if _wide:
		for n in home.neighbors:
			if world.sectors[n].owner == gang and world.sectors[n].type == SimDefs.DOCTRINE_MASSE:
				home = world.sectors[n]
	_order(world, mine, TASK_GATHER + home.id, home.flag, 9.0)
	var close := _within(foes, home.flag, NEAR)
	if not close.is_empty():
		_aim(world, mine, close)
