class_name Flights
extends RefCounted
## What is in the air and too large for a speck of the effects: whoever has
## been knocked out of the match and flies away with stars, and the washing
## machines, slices of toast and nuts that are thrown.

## Somebody takes off.
signal lost(at: Vector3, gang: int)
signal trail(at: Vector3)
signal gone(at: Vector3)
## A thrown thing the rules do not know has landed.
signal landed(at: Vector3, target: int, from: Vector3)

const GRAVITY := 30.0
## Seconds that a flight out of the picture takes.
const AWAY := 1.5


class Flyer:
	var kind: int = 0
	var gang: int = 0
	## How it stood before, and how high its middle is above its foot there.
	var stand: Transform3D = Transform3D.IDENTITY
	var middle: float = 1.0
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var axis: Vector3 = Vector3.RIGHT
	var spin: float = 0.0
	var angle: float = 0.0
	var age: float = 0.0
	var t0: float = 0.0
	var trail: float = 0.0
	## Seconds it still stands there before it takes off.
	var wait: float = 0.0


class Thrown:
	var kind: int = 0
	var gang: int = 0
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	## Whom it follows, or 0.
	var target: int = 0
	var life: float = 0.3
	var arc: float = 1.0
	var axis: Vector3 = Vector3.RIGHT
	var spin: float = 0.0
	var turn: Basis = Basis.IDENTITY
	## Seconds until it leaves, then how long it has been in the air.
	var wait: float = 0.0
	var age: float = 0.0
	## The rules do not know this one.
	var extra: bool = false


var layer: UnitLayer

var _flyers: Array[Flyer] = []
var _thrown: Array[Thrown] = []
var _rng := RandomNumberGenerator.new()


func _init(p_layer: UnitLayer) -> void:
	layer = p_layer
	_rng.seed = 77


## A figure leaves the match, away from `from`. `wait` is how long the blow
## takes to reach it. Heavy things fly lower and turn more slowly.
func knock_out(kind: int, gang: int, stand: Transform3D, from: Vector2, wait: float = 0.0) -> void:
	var data := layer.crowd.figures[kind]
	var fl := Flyer.new()
	fl.kind = kind
	fl.gang = gang
	fl.stand = stand
	fl.middle = 1.0 if data.has_clip(&"fall") else data.height * 0.5
	fl.pos = stand * Vector3(0, fl.middle, 0)
	var at := Vector2(stand.origin.x, stand.origin.z)
	var away := at - from
	if away.length_squared() < 0.01:
		away = Vector2.from_angle(_rng.randf() * TAU)
	away = away.normalized().rotated(_rng.randf_range(-0.5, 0.5))
	var light := clampf(2.2 / maxf(data.height, 1.6), 0.62, 1.0)
	var speed := _rng.randf_range(9.0, 15.0) * light
	fl.vel = Vector3(away.x * speed, _rng.randf_range(26.0, 34.0) * light, away.y * speed)
	fl.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1, 1)).normalized()
	fl.spin = _rng.randf_range(7.0, 13.0) * light * light
	fl.t0 = layer.now - _rng.randf() * 2.0
	fl.wait = wait
	_flyers.append(fl)
	if wait <= 0.0:
		lost.emit(fl.pos, gang)


## Something on its way to a troop (`target`) or a place.
func fling(kind: int, gang: int, from: Vector3, to: Vector3, target: int, seconds: float, arc: float, spin: float, extra: bool = false, wait: float = 0.0) -> void:
	var t := Thrown.new()
	t.kind = kind
	t.gang = gang
	t.from = from
	t.to = to
	t.target = target
	t.life = maxf(seconds - wait, 0.05)
	t.arc = arc
	t.spin = spin
	t.wait = wait
	t.extra = extra
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	way = way.normalized() if way.length_squared() > 0.001 else Vector3.RIGHT
	# It turns over ahead, and a little askew.
	t.axis = (Vector3(way.z, 0.0, -way.x) + Vector3(0, _rng.randf_range(-0.5, 0.5), 0)).normalized()
	t.turn = Basis(Vector3.UP, atan2(-way.z, way.x))
	_thrown.append(t)


## What has come down with a crash bounces off once and is gone.
func bounce(kind: int, gang: int, at: Vector3, way: Vector3) -> void:
	var fl := Flyer.new()
	fl.kind = kind
	fl.gang = gang
	fl.middle = 0.0
	fl.pos = at + Vector3(0, 0.6, 0)
	fl.vel = way * _rng.randf_range(4.0, 7.0) + Vector3(0, _rng.randf_range(11.0, 14.0), 0)
	fl.axis = Vector3(way.z, _rng.randf_range(-0.4, 0.4), -way.x).normalized()
	fl.spin = _rng.randf_range(8.0, 12.0)
	fl.age = AWAY - 0.85
	fl.trail = 10.0
	_flyers.append(fl)


## Whether anything is in the air.
func busy() -> bool:
	return not _flyers.is_empty() or not _thrown.is_empty()


func tick(delta: float) -> void:
	if not _thrown.is_empty():
		_tick_thrown(delta)
	if not _flyers.is_empty():
		_tick_flyers(delta)


func _tick_thrown(delta: float) -> void:
	var kept: Array[Thrown] = []
	for t in _thrown:
		if t.wait > 0.0:
			t.wait -= delta
			kept.append(t)
			continue
		t.age += delta
		if t.age >= t.life:
			if t.extra:
				landed.emit(t.to, t.target, t.from)
			if t.kind == FigureCrowd.WASHER:
				var way := Vector3(t.to.x - t.from.x, 0.0, t.to.z - t.from.z).normalized()
				bounce(t.kind, t.gang, t.to, way)
			continue
		kept.append(t)
		if t.target != 0 and layer.view(t.target) != null:
			t.to = layer.middle(t.target, Vector2(t.from.x, t.from.z))
		var part := t.age / t.life
		var at := t.from.lerp(t.to, part)
		at.y += t.arc * 4.0 * part * (1.0 - part)
		_put(t.kind, t.gang, Transform3D(Basis(t.axis, t.spin * t.age) * t.turn, at), Vector3.ZERO)
	_thrown = kept


func _tick_flyers(delta: float) -> void:
	var kept: Array[Flyer] = []
	for fl in _flyers:
		var data := layer.crowd.figures[fl.kind]
		if fl.wait > 0.0:
			fl.wait -= delta
			if fl.wait <= 0.0:
				lost.emit(fl.pos, fl.gang)
			_put(fl.kind, fl.gang, fl.stand, _pose(data, &"idle", fl.t0))
			kept.append(fl)
			continue
		fl.age += delta
		fl.vel.y -= GRAVITY * delta
		fl.pos += fl.vel * delta
		fl.angle += fl.spin * delta
		fl.trail -= delta
		if fl.trail <= 0.0:
			fl.trail = 0.07
			trail.emit(fl.pos)
		if fl.age > AWAY:
			if fl.trail < 1.0:
				gone.emit(fl.pos)
			continue
		kept.append(fl)
		var shrink := 1.0 - smoothstep(AWAY - 0.4, AWAY, fl.age)
		var basis := (Basis(fl.axis, fl.angle) * fl.stand.basis).scaled(Vector3.ONE * shrink)
		var origin := fl.pos
		if not data.has_clip(&"fall"):
			# A model that stands on its feet spins around its middle. The
			# clip of a falling figure is already centred.
			origin = fl.pos - basis * Vector3(0, fl.middle, 0)
		_put(fl.kind, fl.gang, Transform3D(basis, origin), _pose(data, &"fall", fl.t0))
	_flyers = kept


func _pose(data: FigureData, clip: StringName, t0: float) -> Vector3:
	return Vector3.ZERO if data.solid else UnitLayer.between(data.clip(clip), layer.now - t0, data.rate(clip))


## Its shadow glides over the ground where the ray of the sun through it
## ends, and pales the higher it flies.
func _put(kind: int, gang: int, at: Transform3D, pose: Vector3) -> void:
	var map := layer.map
	var ray := Stage.sun_direction()
	var high := maxf(at.origin.y - map.height_at(at.origin.x, at.origin.z), 0.0)
	var spot := at.origin + ray * (high / -ray.y)
	var lift := at.origin.y - map.height_at(spot.x, spot.z)
	layer.crowd.put(kind, at, pose, float(gang), Vector2.ZERO, lift, 1.0 - smoothstep(4.0, 24.0, lift) * 0.6)
