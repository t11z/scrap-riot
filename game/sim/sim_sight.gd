class_name SimSight
extends RefCounted
## Who sees what. The ground lies open from the start, and so does who owns
## which sector; hostile troops and buildings are seen only where troops of
## the own side or supplied sectors look. Walls and hills hide nothing: every
## eye is a plain circle, so that anybody can tell what it covers.
##
## A jammer fills a circle around it with noise. Hostile eyes in there, and
## those that look into it from outside, see no farther than JAM_SIGHT.
##
## All functions take the world they work on; what they find out is kept
## there: `seen` and `jammed` of every body, the places of the jammers, and
## the eyes of every team.

## Steps between two looks.
const EVERY := 3
## Whoever is in sight stays in it for so much farther, in metres. Without
## it troops at the edge would come and go with every step.
const EDGE := 1.5


## Finds out anew who sees whom.
static func refresh(w: SimWorld) -> void:
	_find_jammers(w)
	_open_eyes(w)
	var teams := w.eyes.size()
	for b in w.bodies:
		var own := w.gangs[b.gang].team
		var seen := 1 << own
		for team in teams:
			if team == own:
				continue
			var bit := 1 << team
			if b.shown_to & bit != 0:
				if w.tick < b.shown_until:
					seen |= bit
					continue
				b.shown_to &= ~bit
			if _sees_body(w, team, b, EDGE if b.seen & bit != 0 else 0.0):
				seen |= bit
		b.seen = seen
		b.jammed = in_noise(w, own, b.pos)


## The same for a screen that gets the match from a server: it knows only the
## troops its side sees, and has been told where the noise is.
static func refresh_mirror(w: SimWorld) -> void:
	_open_eyes(w)
	for b in w.bodies:
		b.seen = -1
		b.jammed = in_noise(w, w.gangs[b.gang].team, b.pos)


## Whether a team sees a place on the ground. `extra` metres are added to
## every eye.
static func sees(w: SimWorld, team: int, pos: Vector2, extra: float = 0.0) -> bool:
	if not w.fog:
		return true
	if team >= w.eyes.size():
		return false
	for g in w.gangs:
		if g.mark_left > 0.0 and g.team == team and w.map.sector_at(pos) == g.mark_sector:
			return true
	var most := SimDefs.JAM_SIGHT if in_noise(w, team, pos) else INF
	var eyes := w.eyes[team]
	var i := 0
	while i < eyes.size():
		var dx := pos.x - eyes[i]
		var dz := pos.y - eyes[i + 1]
		var r := minf(eyes[i + 2], most) + extra
		if dx * dx + dz * dz <= r * r:
			return true
		i += 3
	return false


## Whether a place lies in the noise of a jammer that is hostile to a team.
static func in_noise(w: SimWorld, team: int, pos: Vector2) -> bool:
	for i in w.jam_places.size():
		if w.jam_teams[i] != team and w.jam_places[i].distance_squared_to(pos) <= w.jam_radii[i] * w.jam_radii[i]:
			return true
	return false


## How far a body sees by itself, without jammers. The view draws it.
static func sight_of(w: SimWorld, b: SimBody) -> float:
	return b.def.sight * factor(w, b.gang)


static func factor(w: SimWorld, gang: int) -> float:
	return SimDefs.SICHT_FACTOR if w.gangs[gang].levels[SimDefs.DOCTRINE_SICHT] > 0 else 1.0


## How far a sector sees for its owner: not at all while it is cut off.
static func sight_of_sector(w: SimWorld, s: SimSector) -> float:
	if s.owner == SimDefs.NEUTRAL or not s.supplied:
		return 0.0
	return (SimDefs.HOME_SIGHT if s.type == SimDefs.SECTOR_HOME else SimDefs.FLAG_SIGHT) * factor(w, s.owner)


static func _sees_body(w: SimWorld, team: int, b: SimBody, extra: float) -> bool:
	if b.half <= 0.0:
		return sees(w, team, b.pos, extra)
	# Of a wall any part will do.
	var along := Vector2.from_angle(b.facing).orthogonal() * b.half
	return sees(w, team, b.pos, extra) or sees(w, team, b.pos + along, extra) or sees(w, team, b.pos - along, extra)


static func _find_jammers(w: SimWorld) -> void:
	w.jam_places.clear()
	w.jam_teams.clear()
	w.jam_radii.clear()
	for b in w.bodies:
		if b.def.jam > 0.0 and not b.dead and w.tick >= b.stunned_until:
			w.jam_places.append(b.pos)
			w.jam_teams.append(w.gangs[b.gang].team)
			w.jam_radii.append(b.def.jam)


static func _open_eyes(w: SimWorld) -> void:
	w.eyes.clear()
	for g in w.gangs:
		while w.eyes.size() <= g.team:
			w.eyes.append(PackedFloat32Array())
	for b in w.bodies:
		if b.dead or w.tick < b.stunned_until:
			continue
		_add_eye(w, w.gangs[b.gang].team, b.pos, sight_of(w, b))
	for s in w.sectors:
		var r := sight_of_sector(w, s)
		if r > 0.0:
			_add_eye(w, w.gangs[s.owner].team, s.flag, r)


static func _add_eye(w: SimWorld, team: int, pos: Vector2, r: float) -> void:
	var e := w.eyes[team]
	e.append(pos.x)
	e.append(pos.y)
	e.append(minf(r, SimDefs.JAM_SIGHT) if in_noise(w, team, pos) else r)
	w.eyes[team] = e
