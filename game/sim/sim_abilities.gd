class_name SimAbilities
extends RefCounted
## What every doctrine can do at level 3. Three of them are used on command
## and need a while until they are ready again: Zielmarkierung lays a sector
## open, Turbo speeds up everything on wheels, Kurzschluss puts machines and
## buildings around a place out of action. The other two are always on:
## Nachschubwelle (see SimWorld.batch_size) and Flickschuster, which mends
## whatever stands in own supplied sectors.
##
## The functions take the world they work on and keep nothing themselves.


## Whether the ability of a doctrine has to be used, instead of being on.
static func on_command(doctrine: int) -> bool:
	return doctrine == SimDefs.DOCTRINE_SICHT or doctrine == SimDefs.DOCTRINE_MOBIL or doctrine == SimDefs.DOCTRINE_TECHNIK


static func ready(g: SimGang, doctrine: int) -> bool:
	return on_command(doctrine) and g.levels[doctrine] >= SimDefs.MAX_DOCTRINE_LEVEL and g.ability_wait[doctrine] <= 0.0


static func use(w: SimWorld, g: SimGang, doctrine: int, pos: Vector2) -> void:
	if doctrine < 0 or doctrine >= SimDefs.DOCTRINE_COUNT or not pos.is_finite() or not ready(g, doctrine):
		return
	var at := w.map.hold_in(pos)
	match doctrine:
		SimDefs.DOCTRINE_SICHT:
			g.mark_sector = w.map.sector_at(at)
			g.mark_left = SimDefs.MARK_SECONDS
			at = w.sectors[g.mark_sector].flag
		SimDefs.DOCTRINE_MOBIL:
			g.turbo_left = SimDefs.TURBO_SECONDS
			at = w.sectors[g.home_sector].flag
		SimDefs.DOCTRINE_TECHNIK:
			for b in w.bodies:
				if b.def.machine and not b.dead and not w.friends(b.gang, g.id) and w.gap(b, at) <= SimDefs.SHORT_RADIUS:
					b.stunned_until = w.tick + roundi(SimDefs.SHORT_SECONDS / SimDefs.TICK)
	g.ability_wait[doctrine] = SimDefs.ABILITY_SECONDS
	w.events.append([SimWorld.EV_ABILITY, g.id, doctrine, at])


static func tick(w: SimWorld) -> void:
	for g in w.gangs:
		if not g.alive:
			continue
		for d in SimDefs.DOCTRINE_COUNT:
			if g.ability_wait[d] > 0.0:
				g.ability_wait[d] = maxf(0.0, g.ability_wait[d] - SimDefs.TICK)
		g.turbo_left = maxf(0.0, g.turbo_left - SimDefs.TICK)
		if g.mark_left > 0.0:
			g.mark_left = maxf(0.0, g.mark_left - SimDefs.TICK)
			if g.mark_left <= 0.0:
				g.mark_sector = -1
	if w.tick % SimDefs.TICKS_PER_SECOND == 0:
		for g in w.gangs:
			if g.alive and g.levels[SimDefs.DOCTRINE_FESTUNG] >= SimDefs.MAX_DOCTRINE_LEVEL:
				_mend(w, g)


static func _mend(w: SimWorld, g: SimGang) -> void:
	for b in w.bodies:
		if b.gang != g.id or b.dead or b.hp >= b.def.hp:
			continue
		var s := w.sectors[w.map.sector_at(b.pos)]
		if b.gate >= 0 and s.owner != g.id:
			# A wall stands on the border. Either side of it will do.
			var a := w.sectors[w.map.links[b.gate * 2]]
			s = a if a.owner == g.id else w.sectors[w.map.links[b.gate * 2 + 1]]
		if s.owner == g.id and s.supplied:
			var before := b.hp
			b.hp = minf(b.def.hp, b.hp + b.def.hp * SimDefs.MEND_PER_SECOND)
			w.events.append([SimWorld.EV_MENDED, b.id, b.hp - before])
