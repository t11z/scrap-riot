class_name UnitLayer
extends Node3D
## Draws every troop of the simulation: animals on foot here, machines and
## buildings by MachineLook, what flies by Flights. All figures of a kind
## share one MultiMesh (see FigureCrowd), and their animation plays in the
## shader, so the cost of a full army is a handful of draw calls and one loop.

const MARK_CAPACITY := 640
## Seconds after its last shot that a troop keeps its weapons up.
const COMBAT_SECONDS := 2.2
## Seconds a figure takes from the pose it has into the next clip, and into a
## throw, which has to be quick.
const INTO_CLIP := 0.14
const INTO_THROW := 0.07
## Seconds a walking figure may stop before it is seen to stand: in a crowd
## many a step is late.
const STANDS_AFTER := 0.12
## How far outside the picture a troop is still drawn: its figures stand
## around its middle and rise above the ground.
const SIGHT_MARGIN := 3.2
## What animals do, by figure: at rest, on their way and while they fight.
const MOVES := {
	FigureCrowd.RABAUKE: [&"idle", &"run", &"aim"],
	FigureCrowd.PUSHER: [&"idle", &"push", &"idle"],
	FigureCrowd.THROWER: [&"idle", &"run", &"idle"],
	FigureCrowd.ROLLER: [&"ride", &"ride", &"ride"],
	FigureCrowd.HAND: [&"idle", &"push", &"idle"],
}


class Fig:
	## What it does (see FigureCrowd), and where it is drawn.
	var kind: int = 0
	var row: int = 0
	## Place in the formation, in body space (x points forward).
	var slot: Vector2 = Vector2.ZERO
	var pos: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	## The clip the figure is asked to play, and where the one it shows lies
	## in the animation images (see FigureData.clips).
	var clip: StringName = &""
	## The clip it goes back to on a machine.
	var rest: StringName = &"idle"
	var place: Vector3 = Vector3(0, 1, 1)
	var rate: float = 15.0
	var t0: float = 0.0
	## The row of the images nearest to the pose it shows. It takes some time
	## from the pose it had into a new clip: the row of that pose, when it
	## arrives, and how long all of the way takes.
	var shown: float = 0.0
	var from: float = 0.0
	var arrives: float = 0.0
	var way: float = 1.0
	## When it last took a step.
	var walked: float = -1.0
	var phase: float = 0.0
	var lunge: float = 0.0
	var busy_until: float = 0.0
	## Height of the ground under the figure, and where it was read.
	var ground: float = 0.0
	var ground_at: Vector2 = Vector2(INF, INF)


class BodyView:
	var id: int = 0
	var body: SimBody = null
	var kind: int = 0
	var gang: int = 0
	## The shape of its gang on the ring, see UiKit.shape.
	var shape: float = 0.0
	var radius: float = 1.5
	var pos: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	## Who goes on foot.
	var figs: Array[Fig] = []
	## What it drives or is, or null.
	var machine: MachineLook.Machine = null
	## How far it reaches from its middle, and how wide its ring is.
	var margin: float = SIGHT_MARGIN
	var ring: float = 1.7
	## Members that count for health, now and at full health.
	var living: int = 0
	var full_figs: int = 1
	var flash: float = 0.0
	var selected: bool = false
	var hovered: bool = false
	var shots: int = 0
	var born: float = 0.0
	var hp_shown: float = 1.0
	var cheer_until: float = 0.0
	var hop_at: float = -10.0
	var combat_until: float = -10.0
	## Its crew has its hands full until then.
	var working_until: float = -10.0
	## Out of the picture: its figures are not moved along.
	var unseen: bool = false
	## Height and rise of the ground under the troop, and where each was read.
	var ground: float = 0.0
	var ground_at: Vector2 = Vector2(INF, INF)
	var slope: Vector2 = Vector2.ZERO
	var slope_at: Vector2 = Vector2(INF, INF)
	var base_color: Color = Color.WHITE
	var ring_color: Color = Color.WHITE
	var hover_color: Color = Color.WHITE


## The next figure of a troop takes its turn to throw (see `on_fire`).
signal turn_to_throw(attacker_id: int, target_id: int, flight: float)
## Wheels throw up dust here.
signal wheels_spin(at: Vector3, ahead: Vector2)
## A machine gives off "smoke", "spark", "exhaust", "flame" or a "muzzle"
## puff.
signal fumes(what: StringName, at: Vector3, ahead: Vector2)
## A troop comes out of the dust here, or goes into it.
signal veiled(at: Vector2)
## The jammer roars at somebody.
signal shouts(from: Vector3, to: Vector3)

var map: SimMapData
var world: SimWorld
var crowd: FigureCrowd
var machines: MachineLook
var flights: Flights
## The figures throw shadows in the sun. Without them only the dark spot
## under each figure is left, which is deeper then.
var sun_shadows := true:
	set(on):
		sun_shadows = on
		if crowd != null:
			crowd.sun_shadows = on
## Part of the current simulation step that has passed, 0 to 1.
var alpha: float = 0.0
## Clock of the view in seconds. Stands still while the match is paused.
var now: float = 0.0
## The camera of the match. With it, troops outside the picture are left
## out and small figures are drawn with fewer triangles.
var rig: CameraRig = null
## The troop the mouse is on, or 0.
var hovered_id: int = 0
## Whose side looks: in the fog only the troops it sees are drawn. -1 shows
## them all.
var side: int = -1
var _views: Dictionary = {}
var _order: Array[BodyView] = []
var _marks: MarkBatch
var _extra_marks: Array = []
## Throws still to come: [time, who, at whom, seconds in the air].
var _turns: Array = []
var _rng := RandomNumberGenerator.new()
var _under := Color.BLACK
## The four sides of the picture, each facing outwards.
var _cull := false
var _side_a := Plane()
var _side_b := Plane()
var _side_c := Plane()
var _side_d := Plane()


func setup(p_map: SimMapData, p_world: SimWorld) -> void:
	map = p_map
	world = p_world
	_rng.seed = 99
	crowd = FigureCrowd.new()
	crowd.setup(map.size, world.gangs.size())
	crowd.sun_shadows = sun_shadows
	add_child(crowd)
	machines = MachineLook.new(self)
	flights = Flights.new(self)
	_marks = MarkBatch.new()
	_marks.setup(MARK_CAPACITY, AABB(Vector3(-map.size.x, -10, -map.size.y), Vector3(map.size.x * 2.0, 60, map.size.y * 2.0)))
	add_child(_marks)

	for b in world.bodies:
		add_body(b, false)


# --- Bodies come and go ---------------------------------------------------------

func add_body(b: SimBody, pop: bool = true) -> void:
	if _views.has(b.id):
		return
	var v := BodyView.new()
	v.id = b.id
	v.body = b
	v.kind = b.kind
	v.gang = b.gang
	v.shape = float(Animals.of(b.gang))
	v.radius = b.def.radius
	v.ring = v.radius * 1.12
	v.pos = b.pos
	v.yaw = b.facing
	v.born = now if pop else now - 10.0
	match b.kind:
		SimDefs.UNIT_RABAUKEN:
			_add_fig(v, FigureCrowd.RABAUKE, Vector2(0.62, 0.0))
			_add_fig(v, FigureCrowd.RABAUKE, Vector2(-0.48, 0.66))
			_add_fig(v, FigureCrowd.RABAUKE, Vector2(-0.48, -0.66))
		SimDefs.UNIT_DOSENWERFER:
			_add_fig(v, FigureCrowd.THROWER, Vector2.ZERO)
		SimDefs.UNIT_BLECHKARREN:
			_add_fig(v, FigureCrowd.PUSHER, Vector2(-1.15, 0.0))
		SimDefs.UNIT_ROLLBRETT:
			_add_fig(v, FigureCrowd.ROLLER, Vector2(0.85, 0.0))
			_add_fig(v, FigureCrowd.ROLLER, Vector2(-0.55, 0.72))
			_add_fig(v, FigureCrowd.ROLLER, Vector2(-0.55, -0.72))
		SimDefs.UNIT_KATAPULT:
			_add_fig(v, FigureCrowd.HAND, Vector2(-1.95, 0.0))
	v.machine = machines.make(v)
	v.living = maxi(v.figs.size(), 1)
	v.full_figs = v.living
	var col := Palette.gang(v.gang)
	v.base_color = Color(col.r, col.g, col.b, 0.96)
	v.ring_color = Color(col.r, col.g, col.b, 1.0)
	v.hover_color = Color(col.r, col.g, col.b, 0.55)
	_views[b.id] = v
	_order.append(v)


## Shows the troops the side at this screen sees right now and no others,
## without a pop for who is new and without a flight for who is missing: for
## troops that come into sight or leave it, and after a jump in time. Whoever
## comes and goes with an event has to have had it before.
func sync() -> void:
	var there := {}
	for b in world.bodies:
		if side >= 0 and not world.sees_body(side, b):
			continue
		there[b.id] = true
		if not _views.has(b.id):
			add_body(b, false)
			veiled.emit(b.pos)
	if there.size() == _order.size():
		return
	for v: BodyView in _order.filter(func(v: BodyView) -> bool: return not there.has(v.id)):
		_views.erase(v.id)
		_order.erase(v)
		veiled.emit(v.pos)


## Takes a troop out of the picture without any show.
func take_away(id: int) -> void:
	var v: BodyView = _views.get(id)
	if v != null:
		_views.erase(id)
		_order.erase(v)


func _add_fig(v: BodyView, kind: int, slot: Vector2) -> void:
	var f := Fig.new()
	f.kind = kind
	f.row = FigureCrowd.of(kind, v.gang)
	f.slot = slot
	f.pos = v.pos + slot.rotated(v.yaw)
	f.yaw = v.yaw
	f.phase = _rng.randf() * 4.0
	v.figs.append(f)


func view(id: int) -> BodyView:
	return _views.get(id)


## What the figure of a kind is made of, for pictures of it.
func figure_data(fig: int) -> FigureData:
	return crowd.figure(fig)


## Where a body is drawn right now.
func view_position(id: int) -> Vector3:
	var v: BodyView = _views.get(id)
	if v == null:
		return Vector3.ZERO
	return Vector3(v.pos.x, map.height_at(v.pos.x, v.pos.y), v.pos.y)


## The middle of a troop as it is drawn, for what flies at it. Of a wall it
## is the part closest to `from`.
func middle(id: int, from: Vector2) -> Vector3:
	var v: BodyView = _views.get(id)
	if v == null:
		return Vector3.ZERO
	match v.kind:
		SimDefs.UNIT_DROHNE:
			return v.machine.at.origin + Vector3(0, 0.8, 0)
		SimDefs.UNIT_REIFENWALL:
			var at := world.nearest_part(v.body, from)
			return Vector3(at.x, map.height_at(at.x, at.y) + 1.2, at.y)
		SimDefs.UNIT_TOASTERTURM, SimDefs.UNIT_MAGNETKRAN:
			return view_position(id) + Vector3(0, 1.7, 0)
	return view_position(id) + Vector3(0, 1.1, 0)


func body_views() -> Array[BodyView]:
	return _order


# --- Events ---------------------------------------------------------------------

## A body fires. Returns the place the shot leaves from.
func on_fire(attacker_id: int, target_id: int, flight: float = 0.0) -> Vector3:
	var v: BodyView = _views.get(attacker_id)
	if v == null:
		return Vector3.ZERO
	# To the rules a troop is one body with one shot. All of it is seen to
	# throw: the figures take turns until the next shot is due.
	if v.kind == SimDefs.UNIT_RABAUKEN and flight > 0.0:
		for i in range(1, v.living):
			_turns.append([now + v.body.def.cooldown * float(i) / float(v.living), attacker_id, target_id, flight])
	elif v.kind == SimDefs.UNIT_BUGGY:
		_turns.append([now + v.body.def.cooldown * 0.5, attacker_id, target_id, flight])
	return throw(attacker_id, target_id, flight)


## The catapult throws at a place. With no catapult in sight the thing comes
## from wherever it stands.
func on_lob(attacker_id: int, gang: int, from: Vector2, to: Vector2, flight: float) -> void:
	var goal := Vector3(to.x, map.height_at(to.x, to.y) + 0.5, to.y)
	var v: BodyView = _views.get(attacker_id)
	if v == null or v.machine == null:
		machines.hurl(gang, Vector3(from.x, map.height_at(from.x, from.y) + 3.5, from.y), goal, flight)
		return
	_settle(v)
	v.combat_until = now + COMBAT_SECONDS
	machines.lob(v, goal, flight)


## The next figure of a troop throws, or strikes. Returns the place its hand
## is at.
func throw(attacker_id: int, target_id: int, flight: float = 0.0, extra: bool = false) -> Vector3:
	var v: BodyView = _views.get(attacker_id)
	if v == null:
		return Vector3.ZERO
	_settle(v)
	v.combat_until = now + COMBAT_SECONDS
	if v.machine != null:
		return machines.fire(v, target_id, flight, extra)
	if v.figs.is_empty():
		return view_position(attacker_id)
	var t: BodyView = _views.get(target_id)
	# In a brawl on wheels all of them strike, one after the other.
	var strikers := 1
	if v.kind == SimDefs.UNIT_ROLLBRETT:
		strikers = 1 if v.living < 3 else 2
	var hand := Vector3.ZERO
	for i in strikers:
		var f := v.figs[v.shots % v.figs.size()]
		v.shots += 1
		if t != null:
			var to := t.pos - f.pos
			if to.length_squared() > 0.01:
				f.yaw = to.angle()
		var ahead := Vector2.from_angle(f.yaw)
		hand = Vector3(f.pos.x, map.height_at(f.pos.x, f.pos.y) + 1.3, f.pos.y)
		match f.kind:
			FigureCrowd.RABAUKE:
				play(f, &"shoot", INTO_THROW)
				f.busy_until = now + crowd.figures[f.row].seconds(&"shoot")
				hand += Vector3(ahead.x * 0.9, 0.0, ahead.y * 0.9)
			FigureCrowd.THROWER:
				play(f, &"throw", INTO_THROW)
				f.busy_until = now + crowd.figures[f.row].seconds(&"throw")
				hand += Vector3(ahead.x * 0.5, 0.7, ahead.y * 0.5)
			FigureCrowd.ROLLER:
				play(f, &"mop", INTO_THROW)
				f.busy_until = now + crowd.figures[f.row].seconds(&"mop")
				f.lunge = 1.0
	return hand


## Lets the figures throw whose turn has come. Nobody throws at someone who
## is gone or whom the troop has turned away from.
func _tick_turns() -> void:
	if _turns.is_empty():
		return
	var kept: Array = []
	for t: Array in _turns:
		if float(t[0]) > now:
			kept.append(t)
			continue
		var v: BodyView = _views.get(int(t[1]))
		if v != null and v.body.target_id == int(t[2]) and _views.has(int(t[2])):
			if v.machine != null:
				throw(int(t[1]), int(t[2]), float(t[3]), true)
			else:
				turn_to_throw.emit(int(t[1]), int(t[2]), float(t[3]))
	_turns = kept


func on_hit(target_id: int, how: int = SimWorld.HIT_PLAIN) -> void:
	var v: BodyView = _views.get(target_id)
	if v == null:
		return
	# A large machine that is hit by many would never lose its white again.
	var bright := 1.0 if v.machine == null or v.kind == SimDefs.UNIT_BLECHKARREN else 0.4
	v.flash = maxf(v.flash, 0.3 if how == SimWorld.HIT_GLANCED else bright)
	if v.machine != null:
		machines.on_hit(v, how)


## The place on the front of a troop that faces somewhere, at the height of
## its load.
func front(id: int, towards: Vector2) -> Vector3:
	var at := view_position(id)
	var v: BodyView = _views.get(id)
	if v == null:
		return at + Vector3(0, 1.0, 0)
	var to := (towards - v.pos).normalized() * v.radius
	return at + Vector3(to.x, 0.95, to.y)


## A body is out: everything that is left of it flies away.
## `wave` is for a blow that runs outward from `from`: so many seconds pass
## for every metre until it reaches a figure.
func on_defeated(id: int, from: Vector2, wave: float = 0.0) -> void:
	var v: BodyView = _views.get(id)
	if v == null:
		return
	_settle(v)
	for f in v.figs:
		_launch(v, f, from, wave)
	if v.machine != null:
		machines.knock_out(v, from, wave * v.pos.distance_to(from))
	v.figs.clear()
	_views.erase(id)
	_order.erase(v)


## The troops of a gang cheer for a moment.
func cheer(gang: int, near: Vector2, radius: float) -> void:
	for v in _order:
		if v.gang == gang and v.pos.distance_to(near) <= radius:
			v.cheer_until = now + 1.6


## A short hop that says "got it" when an order arrives.
func acknowledge(ids: PackedInt32Array) -> void:
	for id in ids:
		var v: BodyView = _views.get(id)
		if v != null:
			v.hop_at = now + _rng.randf() * 0.12


func _launch(v: BodyView, f: Fig, from: Vector2, wave: float = 0.0) -> void:
	var stand := Transform3D(Basis(Vector3.UP, -f.yaw), Vector3(f.pos.x, map.height_at(f.pos.x, f.pos.y), f.pos.y))
	flights.knock_out(f.row, v.gang, stand, from, wave * f.pos.distance_to(from))


## Starts a clip. The pose the figure has turns into the one the clip will
## have after `into` seconds, rounded to whole frames, and from there the
## clip goes on.
func play(f: Fig, clip: StringName, into: float = INTO_CLIP) -> void:
	var data := crowd.figures[f.row]
	var known := clip if data.has_clip(clip) else &"idle"
	f.place = data.clip(known)
	f.rate = data.rate(known)
	f.t0 = now
	if f.place.z > 0.5:
		# A clip that goes round starts anywhere, so that nobody marches in step.
		f.t0 -= floorf(f.phase * f.rate) / f.rate
	f.from = f.shown
	f.way = maxf(roundf(into * f.rate), 1.0) / f.rate
	# Whoever has just come does not come from any pose.
	f.arrives = now + f.way if f.clip != &"" else now
	f.clip = clip


## The two rows of the animation images between which the pose of a figure
## is, and how far it is on its way from the first to the second.
func rows(f: Fig) -> Vector3:
	var rows: Vector3
	if now < f.arrives:
		rows = Vector3(f.from, between(f.place, f.arrives - f.t0 + 0.5 / f.rate, f.rate).x, 1.0 - (f.arrives - now) / f.way)
	else:
		rows = between(f.place, now - f.t0, f.rate)
	f.shown = rows.x if rows.z < 0.5 else rows.y
	return rows


## The same for a clip that has been playing for `t` seconds.
static func between(place: Vector3, t: float, fps: float) -> Vector3:
	var at := maxf(t, 0.0) * fps
	if place.z > 0.5:
		at = fmod(at, place.y)
	else:
		at = minf(at, place.y - 1.0)
	var row := floorf(at)
	var next := row + 1.0
	if next >= place.y:
		next = 0.0 if place.z > 0.5 else row
	return Vector3(place.x + row, place.x + next, at - row)


# --- Selection ------------------------------------------------------------------

func set_selected(ids: PackedInt32Array) -> void:
	for v in _order:
		v.selected = false
	for id in ids:
		var v: BodyView = _views.get(id)
		if v != null:
			v.selected = true


func set_hovered(id: int) -> void:
	hovered_id = id
	for v in _order:
		v.hovered = v.id == id


## Nearest body to a point on the ground, or 0. `gang` -1 takes any gang,
## `not_gang` leaves one out.
func pick(ground: Vector2, reach: float, gang: int = -1, not_gang: int = -1) -> int:
	var best := 0
	var best_d := INF
	for v in _order:
		if gang >= 0 and v.gang != gang:
			continue
		if not_gang >= 0 and world.friends(v.gang, not_gang):
			continue
		var d := v.pos.distance_to(ground) - v.radius
		if v.kind == SimDefs.UNIT_DROHNE:
			# It hovers: on screen it is over a place further back.
			d = minf(d, v.pos.distance_to(ground + Vector2(0.0, MachineLook.HOVER / tan(CameraRig.PITCH))) - v.radius)
		elif v.kind == SimDefs.UNIT_REIFENWALL:
			d = world.nearest_part(v.body, ground).distance_to(ground) - v.radius
		if d < reach and d < best_d:
			best_d = d
			best = v.id
	return best


## A ring on the ground that spreads and fades, for orders and pings.
func ring(at: Vector2, color: Color, size: float = 2.4, seconds: float = 0.45, delay: float = 0.0) -> void:
	_extra_marks.append([at, color, size, now + delay, seconds])


## Ground rise per unit along x and z at a point.
func _slope(p: Vector2) -> Vector2:
	return Vector2(
		(map.height_at(p.x + 1.0, p.y) - map.height_at(p.x - 1.0, p.y)) * 0.5,
		(map.height_at(p.x, p.y + 1.0) - map.height_at(p.x, p.y - 1.0)) * 0.5)


# --- Every frame ----------------------------------------------------------------

## Takes from the camera how large the figures are and what is in sight.
func _look() -> void:
	_cull = false
	if rig == null:
		return
	crowd.look(rig.pixels_per_ground())
	var planes := rig.camera.get_frustum()
	if planes.size() < 6:
		return
	# Near and far come first, then left, top, right and bottom. The point
	# the camera looks at is inside, which says which way each side faces.
	var inside := Vector3(rig.focus.x, map.height_at(rig.focus.x, rig.focus.y), rig.focus.y)
	_side_a = _outwards(planes[2], inside)
	_side_b = _outwards(planes[3], inside)
	_side_c = _outwards(planes[4], inside)
	_side_d = _outwards(planes[5], inside)
	_cull = true


func _outwards(side: Plane, inside: Vector3) -> Plane:
	return -side if side.distance_to(inside) > 0.0 else side


## Puts the figures of a troop that was out of sight where they belong.
func _settle(v: BodyView) -> void:
	if not v.unseen:
		return
	v.unseen = false
	for f in v.figs:
		f.pos = v.pos + f.slot.rotated(v.yaw)
		f.yaw = v.yaw
	if v.machine != null:
		v.machine.fresh = true


## A dark spot on the ground under something.
func spot(at: Vector2, y: float, size: float, slope: Vector2) -> void:
	_marks.put(at, y, size, _under, MarkBatch.SHADOW, 0.0, 0.0, slope)


func _process(delta: float) -> void:
	if world == null:
		return
	if sun_shadows != YardPicture.shadows:
		sun_shadows = YardPicture.shadows
	_look()
	_tick_turns()
	crowd.begin()
	_marks.begin()
	var turn := 1.0 - exp(-14.0 * delta)
	var follow := 1.0 - exp(-11.0 * delta)
	var heal := 1.0 - exp(-10.0 * delta)
	var walk_min := delta * 0.6 * delta * 0.6
	_under = Color(0.0, 0.0, 0.0, 0.6 if sun_shadows else 1.0)

	for v in _order:
		var b := v.body
		v.pos = b.prev_pos.lerp(b.pos, alpha)
		if v.machine == null:
			v.yaw = lerp_angle(v.yaw, b.facing, turn)
		else:
			# Wheels go where they point, whatever the crew shoots at.
			var way := b.pos - b.prev_pos
			var heading := way.angle() if b.moving and way.length_squared() > 0.0001 else b.facing
			v.yaw = lerp_angle(v.yaw, heading, 1.0 - exp(-v.machine.turn * delta))
		v.flash = maxf(0.0, v.flash - delta * 6.0)
		var hp := clampf(b.hp / b.def.hp, 0.0, 1.0)
		v.hp_shown = lerpf(v.hp_shown, hp, heal)

		# Shared health: a troop of three loses a member at two thirds and at
		# one third of its health.
		if v.full_figs > 1:
			var want := clampi(ceili(hp * float(v.full_figs) - 0.001), 1, v.full_figs)
			if v.living > want:
				_settle(v)
				while v.living > want:
					var gone: Fig = v.figs.pop_back()
					v.living -= 1
					_launch(v, gone, v.pos - Vector2.from_angle(v.yaw) * 4.0)
				# Who is left closes ranks: two side by side, one in the middle.
				for i in v.figs.size():
					v.figs[i].slot = Vector2(0.0, 0.62 - 1.24 * float(i)) if v.living == 2 else Vector2.ZERO

		# The ground does not move: its height is read anew only where a
		# troop or a figure has moved.
		if v.pos != v.ground_at:
			v.ground_at = v.pos
			v.ground = map.height_at(v.pos.x, v.pos.y)
		var ground_y := v.ground
		if _cull:
			var at := Vector3(v.pos.x, ground_y, v.pos.y)
			if (_side_a.distance_to(at) > v.margin or _side_b.distance_to(at) > v.margin
					or _side_c.distance_to(at) > v.margin or _side_d.distance_to(at) > v.margin):
				v.unseen = true
				continue
			if v.unseen:
				_settle(v)
		if v.pos != v.slope_at:
			v.slope_at = v.pos
			v.slope = _slope(v.pos)
		var grow := 1.0
		if now - v.born < 0.3:
			var pop := clampf((now - v.born) / 0.3, 0.0, 1.0)
			grow = pop * (1.0 + 0.6 * sin(pop * PI))
		var hop := 0.0
		var hop_t := (now - v.hop_at) / 0.28
		if hop_t > 0.0 and hop_t < 1.0:
			hop = sin(hop_t * PI) * 0.55
		var moving := b.moving
		var cheering := now < v.cheer_until and not moving
		var fighting := now < v.combat_until and b.target_id != 0
		var w := float(v.gang) + clampf(v.flash, 0.0, 1.0) * 0.9
		var charging := moving and b.charging
		var nose := 0.0
		if v.machine != null:
			machines.draw(v, delta, grow, hop, w)
			machines.spots(v)
			nose = v.machine.tilt if v.kind == SimDefs.UNIT_BLECHKARREN else 0.0

		for f in v.figs:
			var kind := f.kind
			var before := f.pos
			f.pos = before.lerp(v.pos + f.slot.rotated(v.yaw), follow)
			var step := f.pos - before
			var walking := moving and step.length_squared() > walk_min
			if now >= f.busy_until:
				f.yaw = lerp_angle(f.yaw, step.angle() if walking else v.yaw, turn)
				var moves: Array = MOVES[kind]
				var clip: StringName = moves[0]
				if walking:
					clip = moves[1]
					f.walked = now
				elif now < v.working_until:
					clip = &"crank"
				elif fighting and kind == FigureCrowd.RABAUKE:
					clip = moves[2]
				elif cheering:
					clip = &"cheer"
				elif now - f.walked < STANDS_AFTER:
					clip = f.clip
				if f.clip != clip:
					play(f, clip)
			if f.pos != f.ground_at:
				f.ground_at = f.pos
				f.ground = map.height_at(f.pos.x, f.pos.y)
			var ox := f.pos.x
			var oy := f.ground + hop
			var oz := f.pos.y
			if f.lunge > 0.0:
				f.lunge = maxf(0.0, f.lunge - delta * 5.0)
				var reach := sin(f.lunge * PI) * 0.7
				ox += cos(f.yaw) * reach
				oz += sin(f.yaw) * reach
			if charging:
				f.t0 -= delta * 0.7  # Its legs keep up.
			if nose > 0.0:
				oy += nose * 1.3
			# The figure turned by its facing around the upright axis, written
			# straight into the row of its instance.
			var line := f.row
			var n := crowd.counts[line]
			if n < FigureCrowd.ROOM:
				var buf := crowd.buffers[line]
				var i := n * 20
				var c := cos(f.yaw) * grow
				var s := sin(f.yaw) * grow
				buf[i] = c
				buf[i + 1] = 0.0
				buf[i + 2] = -s
				buf[i + 3] = ox
				buf[i + 4] = 0.0
				buf[i + 5] = grow
				buf[i + 6] = 0.0
				buf[i + 7] = oy
				buf[i + 8] = s
				buf[i + 9] = 0.0
				buf[i + 10] = c
				buf[i + 11] = oz
				buf[i + 12] = v.slope.x
				buf[i + 13] = v.slope.y
				buf[i + 14] = buf[i + 7] - f.ground
				buf[i + 15] = 1.0
				var pose := rows(f)
				buf[i + 16] = pose.x
				buf[i + 17] = pose.y
				buf[i + 18] = pose.z
				buf[i + 19] = w
				crowd.counts[line] = n + 1
			_marks.put(f.pos, f.ground, 0.62, _under, MarkBatch.SHADOW, 0.0, 0.0, v.slope)

		_marks.put(v.pos, ground_y, v.ring, v.base_color, MarkBatch.BASE, v.hp_shown, v.shape, v.slope)
		if v.selected:
			_marks.put(v.pos, ground_y, v.ring * 1.27, v.ring_color, MarkBatch.SELECT, 0.0, v.shape, v.slope)
		elif v.hovered:
			_marks.put(v.pos, ground_y, v.ring * 1.27, v.hover_color, MarkBatch.SELECT, 0.0, v.shape, v.slope)

	flights.tick(delta)

	if not _extra_marks.is_empty():
		var kept: Array = []
		for m: Array in _extra_marks:
			var age: float = (now - float(m[3])) / float(m[4])
			if age >= 1.0:
				continue
			kept.append(m)
			if age < 0.0:
				continue
			var at: Vector2 = m[0]
			_marks.put(at, map.height_at(at.x, at.y), float(m[2]), m[1], MarkBatch.RING, age, 0.0, _slope(at))
		_extra_marks = kept

	crowd.commit()
	_marks.commit()
