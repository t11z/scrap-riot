class_name SimSites
extends RefCounted
## Where buildings may stand, and the plan of the next ones. A gang points at
## a place, its headquarters builds in the next cycle, and the building drops
## there. A tower goes anywhere in an own supplied sector where troops still
## get past it; a wall fills one of the passages of such a sector.
##
## The functions take the world they work on and keep nothing themselves.


## The exact place for a building near the one pointed at, or Vector2.INF if
## it cannot stand there. With `planned` false the gang's own plan is not in
## the way: that is how a plan is looked at again.
static func place_for(w: SimWorld, g: SimGang, kind: int, pos: Vector2, planned: bool = true) -> Vector2:
	if kind < 0 or kind >= SimDefs.UNIT_COUNT or not pos.is_finite():
		return Vector2.INF
	var d := SimDefs.unit(kind)
	if not d.structure or not w.unit_available(g, kind):
		return Vector2.INF
	if d.wall:
		var gate := gate_near(w, g, pos)
		if gate < 0:
			return Vector2.INF
		var at := w.map.link_gates[gate]
		for o in w.bodies:
			if o.gate == gate and not o.dead:
				return Vector2.INF
		if planned and g.site_places.has(at):
			return Vector2.INF
		return at
	if not _own_ground(w, g, w.map.sector_at(pos)) or not w.map.is_open(pos):
		return Vector2.INF
	for s in w.sectors:
		if s.flag.distance_to(pos) < SimDefs.SITE_FROM_FLAG + d.radius or s.spawn.distance_to(pos) < SimDefs.SITE_FROM_SPAWN + d.radius:
			return Vector2.INF
	for i in w.map.link_gates.size():
		if _off_the_gate(w, i, pos) < SimDefs.SITE_FROM_GATE + d.radius:
			return Vector2.INF
	for o in w.bodies:
		if o.def.structure and not o.def.wall and not o.dead and o.pos.distance_to(pos) < o.def.radius + d.radius + SimDefs.SITE_GAP:
			return Vector2.INF
	if planned:
		for i in g.site_places.size():
			var other := SimDefs.unit(g.site_kinds[i])
			if not other.wall and g.site_places[i].distance_to(pos) < other.radius + d.radius + SimDefs.SITE_GAP:
				return Vector2.INF
	return pos


## Why a building cannot stand at a place: &"full" the plan holds enough,
## &"gate" no passage of an own supplied sector is near, &"ground" the sector
## is not an own supplied one, &"room" something is in the way. Empty if it
## can.
static func problem(w: SimWorld, g: SimGang, kind: int, pos: Vector2) -> StringName:
	if g.site_kinds.size() >= SimDefs.SITES:
		return &"full"
	if place_for(w, g, kind, pos).is_finite():
		return &""
	if SimDefs.unit(kind).wall:
		return &"gate" if gate_near(w, g, pos) < 0 else &"room"
	return &"room" if _own_ground(w, g, w.map.sector_at(pos)) else &"ground"


## The passage of an own supplied sector closest to a place, or -1.
static func gate_near(w: SimWorld, g: SimGang, pos: Vector2) -> int:
	var best := -1
	var best_d := SimDefs.GATE_REACH
	for i in w.map.link_gates.size():
		var d := w.map.link_gates[i].distance_to(pos)
		if d < best_d and (_own_ground(w, g, w.map.links[i * 2]) or _own_ground(w, g, w.map.links[i * 2 + 1])):
			best_d = d
			best = i
	return best


## The passage whose middle is at a place, as with a planned wall.
static func gate_at(w: SimWorld, pos: Vector2) -> int:
	return maxi(w.map.link_gates.find(pos), 0)


## The direction that leads through a passage, as an angle.
static func through(w: SimWorld, gate: int) -> float:
	return (w.map.sector_seeds[w.map.links[gate * 2 + 1]] - w.map.sector_seeds[w.map.links[gate * 2]]).angle()


static func plan(w: SimWorld, g: SimGang, kind: int, pos: Vector2) -> void:
	if g.site_kinds.size() >= SimDefs.SITES:
		return
	var at := place_for(w, g, kind, pos)
	if not at.is_finite():
		return
	g.site_kinds.append(kind)
	g.site_places.append(at)
	w.events.append([SimWorld.EV_SITE, g.id, kind, at, SimWorld.SITE_PLANNED])


## Takes the planned building closest to a place off the plan.
static func cancel(w: SimWorld, g: SimGang, pos: Vector2) -> void:
	var best := -1
	var best_d := SimDefs.GATE_REACH
	for i in g.site_places.size():
		var d := g.site_places[i].distance_to(pos)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		_drop(w, g, best)


## Gives up planned buildings whose ground or doctrine has been lost.
static func review(w: SimWorld, g: SimGang) -> void:
	for i in range(g.site_kinds.size() - 1, -1, -1):
		if not place_for(w, g, g.site_kinds[i], g.site_places[i], false).is_finite():
			_drop(w, g, i)


## Builds the first planned building if there is room for it. Returns
## whether it took the cycle.
static func build(w: SimWorld, g: SimGang) -> bool:
	while not g.site_kinds.is_empty():
		var kind := g.site_kinds[0]
		var at := place_for(w, g, kind, g.site_places[0], false)
		if not at.is_finite():
			_drop(w, g, 0)
			continue
		var d := SimDefs.unit(kind)
		if SimDefs.TROOP_CAP - g.used_slots < d.slots - 0.001:
			return true  # No room: the headquarters waits with the finished piece.
		g.site_kinds.remove_at(0)
		g.site_places.remove_at(0)
		var b := w._spawn(g, kind, g.home_sector, 0, 1)
		b.pos = at
		b.prev_pos = at
		b.anchor = at
		if d.wall:
			b.gate = gate_near(w, g, at)
			b.half = w.map.link_widths[b.gate] * 0.5
			b.facing = through(w, b.gate)
		else:
			b.facing = (-at).angle() if at.length_squared() > 1.0 else 0.0
		g.build_progress = 0.0
		w.events.append([SimWorld.EV_BUILT, g.id, kind, 1, w.map.sector_at(at)])
		return true
	return false


static func _drop(w: SimWorld, g: SimGang, index: int) -> void:
	w.events.append([SimWorld.EV_SITE, g.id, g.site_kinds[index], g.site_places[index], SimWorld.SITE_GIVEN_UP])
	g.site_kinds.remove_at(index)
	g.site_places.remove_at(index)


static func _own_ground(w: SimWorld, g: SimGang, sector: int) -> bool:
	return sector >= 0 and w.sectors[sector].owner == g.id and w.sectors[sector].supplied


## Metres from a place to the line a wall in this passage would stand on.
static func _off_the_gate(w: SimWorld, gate: int, pos: Vector2) -> float:
	var to := pos - w.map.link_gates[gate]
	var along := Vector2.from_angle(through(w, gate)).orthogonal()
	var half := w.map.link_widths[gate] * 0.5
	return to.distance_to(along * clampf(to.dot(along), -half, half))
