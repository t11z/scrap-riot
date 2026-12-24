class_name FxLayer
extends Node3D
## Everything that flies, bursts and drifts: shots, stars, dust and
## confetti. One MultiMesh of quads that face the camera.

const CAPACITY := 720

const STAR := 0.0
const PUFF := 1.0
const CONFETTI := 2.0
const SPARK := 3.0
const STONE := 4.0
const CAN := 5.0
const WAVE := 6.0
const BUBBLE := 7.0

const STAR_YELLOW := Color(1.0, 0.86, 0.25)
const DUST := Color(0.80, 0.70, 0.55)
const STEEL := Color(0.86, 0.94, 1.0)
const PEBBLE := Color(0.62, 0.58, 0.52)
const CLOD := Color(0.42, 0.33, 0.24)
const FOAM := Color(0.93, 0.97, 1.0)
const VOLT := Color(0.62, 0.86, 1.0)


class Bit:
	var kind: float = 0.0
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var gravity: float = 0.0
	var drag: float = 0.0
	var size0: float = 0.5
	var size1: float = 0.5
	var color: Color = Color.WHITE
	var life: float = 1.0
	var age: float = 0.0
	var angle: float = 0.0
	var spin: float = 0.0
	var phase: float = 0.0
	## Lowest height it falls to, or far below for no floor.
	var floor_y: float = -1000.0


class Shot:
	var kind: float = 4.0
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	var target: int = 0
	var age: float = 0.0
	var life: float = 0.3
	var arc: float = 1.0
	var angle: float = 0.0
	var spin: float = 0.0
	var color: Color = Color.WHITE
	var size: float = 0.3
	## The rules do not know this one.
	var extra: bool = false


## A shot the rules do not know has landed. Whoever hears of it shows how.
signal landed(at: Vector3, target: int, from: Vector3)

## Asked where a body is, so that shots follow a target that moves.
var units: UnitLayer = null

var _bits: Array[Bit] = []
var _shots: Array[Shot] = []
var _mm: MultiMesh
var _buf := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func setup(bounds: AABB) -> void:
	_rng.seed = 4242
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_mm.mesh = quad
	_mm.instance_count = CAPACITY
	_mm.visible_instance_count = 0
	_mm.custom_aabb = bounds
	_buf.resize(CAPACITY * 20)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/particle.gdshader")
	mat.render_priority = 2
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = _mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


# --- What the match asks for -----------------------------------------------------

## A stone or a can on its way to a body.
func shot(kind: float, from: Vector3, to: Vector3, target: int, seconds: float, extra: bool = false) -> void:
	var s := Shot.new()
	s.extra = extra
	s.kind = kind
	s.from = from
	s.to = to
	s.target = target
	s.life = maxf(seconds, 0.05)
	var dist := from.distance_to(to)
	if kind == CAN:
		s.arc = clampf(dist * 0.28, 1.2, 4.5)
		s.spin = _rng.randf_range(9.0, 14.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
		s.size = 0.42
		s.color = Color(0.86, 0.30, 0.24)
	else:
		s.arc = clampf(dist * 0.07, 0.3, 1.2)
		s.size = 0.26
		s.color = PEBBLE
	_shots.append(s)


## Stars that burst from a point.
func stars(at: Vector3, count: int, speed: float = 7.0, size: float = 0.55, color: Color = STAR_YELLOW) -> void:
	for i in count:
		var b := _bit(STAR, at)
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 1.3), _rng.randf_range(-1, 1)).normalized()
		b.vel = dir * speed * _rng.randf_range(0.6, 1.2)
		b.gravity = 14.0
		b.drag = 1.6
		b.size0 = size * _rng.randf_range(0.7, 1.2)
		b.size1 = 0.0
		b.color = color
		b.life = _rng.randf_range(0.45, 0.8)
		b.spin = _rng.randf_range(-7, 7)


## One small star that hangs in the air for a moment: the trail of a figure
## that flies away.
func trail_star(at: Vector3) -> void:
	var b := _bit(STAR, at + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.3, 0.3)))
	b.vel = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 1.0), _rng.randf_range(-1, 1))
	b.gravity = 3.0
	b.size0 = _rng.randf_range(0.35, 0.6)
	b.size1 = 0.0
	b.color = STAR_YELLOW
	b.life = _rng.randf_range(0.35, 0.6)
	b.spin = _rng.randf_range(-5, 5)


## The twinkle where a figure leaves the sky.
func twinkle(at: Vector3) -> void:
	var b := _bit(STAR, at)
	b.size0 = 0.3
	b.size1 = 2.4
	b.color = Color(1.0, 0.95, 0.6)
	b.life = 0.32
	b.spin = 5.0
	for i in 4:
		var c := _bit(SPARK, at)
		c.vel = Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6), _rng.randf_range(-3, 3))
		c.size0 = 0.6
		c.size1 = 0.0
		c.color = Color(1.0, 0.95, 0.7)
		c.life = 0.3


## Dust or smoke.
func puff(at: Vector3, count: int = 4, color: Color = DUST, size: float = 0.9, rise: float = 1.2, spread: float = 2.2) -> void:
	for i in count:
		var b := _bit(PUFF, at + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.0, 0.3), _rng.randf_range(-0.3, 0.3)))
		var a := _rng.randf() * TAU
		b.vel = Vector3(cos(a) * spread, rise * _rng.randf_range(0.5, 1.3), sin(a) * spread) * _rng.randf_range(0.5, 1.0)
		b.drag = 2.6
		b.size0 = size * _rng.randf_range(0.5, 0.8)
		b.size1 = size * _rng.randf_range(1.3, 1.9)
		b.color = Color(color.r, color.g, color.b, 0.75)
		b.life = _rng.randf_range(0.45, 0.85)
		b.angle = _rng.randf() * TAU
		b.phase = _rng.randf() * TAU


## A ball of smoke out of a chimney, or a cloud of them: it rises, grows and
## drifts off with the wind that blows the flags.
func smoke(at: Vector3, heavy: bool = false) -> void:
	for i in (5 if heavy else 1):
		var b := _bit(PUFF, at + Vector3(_rng.randf_range(-0.12, 0.12), 0.35 * float(i), _rng.randf_range(-0.12, 0.12)))
		b.vel = Vector3(_rng.randf_range(0.7, 1.3), _rng.randf_range(1.9, 2.5) + 0.35 * float(i), _rng.randf_range(-0.5, -0.1))
		b.drag = 0.4
		b.size0 = 0.6 if heavy else 0.38
		b.size1 = _rng.randf_range(1.6, 2.1) if heavy else _rng.randf_range(1.0, 1.35)
		var grey := _rng.randf_range(0.72, 0.84)
		b.color = Color(grey, grey * 0.98, grey * 0.95, 0.78)
		b.life = _rng.randf_range(1.5, 2.2)
		b.angle = _rng.randf() * TAU
		b.spin = _rng.randf_range(-0.5, 0.5)
		b.phase = _rng.randf() * TAU


## The spark and dust where a shot lands.
func impact(at: Vector3, heavy: bool = false) -> void:
	var b := _bit(SPARK, at)
	b.size0 = 1.3 if heavy else 0.9
	b.size1 = 0.2
	b.color = Color(1.0, 0.95, 0.75)
	b.life = 0.13
	b.angle = _rng.randf() * TAU
	stars(at, 2 if heavy else 1, 5.0, 0.42)
	if heavy:
		puff(at - Vector3(0, 0.6, 0), 2, DUST, 0.7, 0.8, 1.6)


## A stone that glances off sheet metal: a flash, sparks, and the stone
## itself hops away over the heads.
func ricochet(at: Vector3, from: Vector3) -> void:
	var back := Vector3(from.x - at.x, 0.0, from.z - at.z)
	back = back.normalized() if back.length_squared() > 0.001 else Vector3.RIGHT
	var side := Vector3(-back.z, 0.0, back.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var flash := _bit(SPARK, at)
	flash.size0 = 1.15
	flash.size1 = 0.3
	flash.color = STEEL
	flash.life = 0.14
	flash.angle = _rng.randf() * TAU
	for i in 3:
		var s := _bit(SPARK, at)
		s.vel = back * _rng.randf_range(3.0, 7.0) + side * _rng.randf_range(-3.0, 6.0) + Vector3(0, _rng.randf_range(2.0, 6.0), 0)
		s.gravity = 18.0
		s.size0 = _rng.randf_range(0.30, 0.45)
		s.size1 = 0.05
		s.color = STAR_YELLOW
		s.life = _rng.randf_range(0.20, 0.34)
		s.spin = 9.0
	var stone := _bit(STONE, at)
	stone.vel = back * _rng.randf_range(1.5, 4.0) + side * _rng.randf_range(3.0, 7.0) + Vector3(0, _rng.randf_range(9.0, 12.0), 0)
	stone.gravity = 26.0
	stone.size0 = 0.24
	stone.size1 = 0.20
	stone.color = PEBBLE
	stone.life = 0.75


## What the wheels of a charging cart throw up behind it.
func wheel_dust(at: Vector3, ahead: Vector2) -> void:
	var b := _bit(PUFF, at + Vector3(_rng.randf_range(-0.35, 0.35), 0.15, _rng.randf_range(-0.35, 0.35)))
	b.vel = Vector3(-ahead.x * 2.2, _rng.randf_range(0.8, 1.8), -ahead.y * 2.2)
	b.drag = 2.4
	b.size0 = _rng.randf_range(0.35, 0.5)
	b.size1 = _rng.randf_range(1.2, 1.7)
	b.color = Color(DUST.r, DUST.g, DUST.b, 0.7)
	b.life = _rng.randf_range(0.45, 0.7)
	b.angle = _rng.randf() * TAU
	b.phase = _rng.randf() * TAU
	if _rng.randf() < 0.45:
		var clod := _bit(STONE, at + Vector3(0, 0.1, 0))
		clod.vel = Vector3(-ahead.x * _rng.randf_range(2.0, 5.0), _rng.randf_range(4.0, 6.5), -ahead.y * _rng.randf_range(2.0, 5.0))
		clod.gravity = 24.0
		clod.size0 = _rng.randf_range(0.10, 0.17)
		clod.size1 = clod.size0
		clod.color = CLOD
		clod.life = 0.42


## What machines give off: see UnitLayer.fumes.
func fumes(what: StringName, at: Vector3, ahead: Vector2) -> void:
	match what:
		&"smoke":
			var b := _bit(PUFF, at)
			b.vel = Vector3(_rng.randf_range(0.5, 1.1), _rng.randf_range(1.8, 2.6), _rng.randf_range(-0.4, 0.2))
			b.drag = 0.5
			b.size0 = _rng.randf_range(0.3, 0.45)
			b.size1 = _rng.randf_range(1.0, 1.5)
			var grey := _rng.randf_range(0.26, 0.40)
			b.color = Color(grey, grey * 0.97, grey * 0.95, 0.75)
			b.life = _rng.randf_range(0.8, 1.3)
			b.angle = _rng.randf() * TAU
			b.phase = _rng.randf() * TAU
		&"exhaust":
			var b := _bit(PUFF, at)
			b.vel = Vector3(-ahead.x * 1.5, _rng.randf_range(0.8, 1.4), -ahead.y * 1.5)
			b.drag = 2.0
			b.size0 = 0.14
			b.size1 = _rng.randf_range(0.40, 0.55)
			b.color = Color(0.72, 0.72, 0.74, 0.5)
			b.life = _rng.randf_range(0.25, 0.4)
			b.angle = _rng.randf() * TAU
			b.phase = _rng.randf() * TAU
		&"flame":
			for i in 2:
				var b := _bit(PUFF if i == 0 else SPARK, at)
				b.vel = Vector3(-ahead.x * 5.0, _rng.randf_range(0.6, 1.6), -ahead.y * 5.0)
				b.drag = 3.0
				b.size0 = _rng.randf_range(0.45, 0.6)
				b.size1 = 0.1
				b.color = Color(1.0, 0.62, 0.18, 0.9) if i == 0 else Color(1.0, 0.9, 0.5)
				b.life = _rng.randf_range(0.18, 0.3)
				b.angle = _rng.randf() * TAU
				b.phase = _rng.randf() * TAU
		&"spark":
			for i in 2:
				var b := _bit(SPARK, at)
				b.vel = Vector3(_rng.randf_range(-3, 3), _rng.randf_range(0.5, 4.0), _rng.randf_range(-3, 3))
				b.gravity = 12.0
				b.size0 = _rng.randf_range(0.5, 0.9)
				b.size1 = 0.1
				b.color = VOLT
				b.life = _rng.randf_range(0.12, 0.25)
				b.angle = _rng.randf() * TAU
		&"muzzle":
			var b := _bit(PUFF, at)
			b.vel = Vector3(ahead.x * 2.5, 0.8, ahead.y * 2.5)
			b.drag = 4.0
			b.size0 = 0.22
			b.size1 = 0.6
			b.color = Color(0.92, 0.90, 0.84, 0.6)
			b.life = 0.22
			b.angle = _rng.randf() * TAU
			b.phase = _rng.randf() * TAU


## Noise that rolls from a horn to somebody: ring after ring.
func roar(from: Vector3, to: Vector3) -> void:
	var way := to - from
	for i in 4:
		var b := _bit(WAVE, from - way * 0.09 * float(i))
		b.life = 0.42 + 0.05 * float(i)
		b.vel = way * (1.0 + 0.09 * float(i)) / b.life
		b.size0 = 0.35
		b.size1 = 1.5 - 0.15 * float(i)
		b.color = Color(1.0, 0.95, 0.75, 0.85)


## A washing machine comes down: foam all around, bubbles, and a few of its
## screws.
func splash(at: Vector3, radius: float) -> void:
	var flash := _bit(SPARK, at + Vector3(0, 0.8, 0))
	flash.size0 = 3.4
	flash.size1 = 0.8
	flash.color = Color(1.0, 1.0, 1.0)
	flash.life = 0.13
	flash.angle = _rng.randf() * TAU
	for i in 18:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * (float(i) + _rng.randf() * 0.7) / 18.0)
		var b := _bit(PUFF, at + dir * 0.5 + Vector3(0, 0.35, 0))
		# Slowed by the air it comes to rest at the edge of what it hits.
		b.drag = 3.4
		b.vel = dir * radius * b.drag * _rng.randf_range(0.62, 1.0) + Vector3(0, _rng.randf_range(0.5, 3.0), 0)
		b.size0 = 0.6
		b.size1 = _rng.randf_range(1.3, 1.9)
		b.color = Color(FOAM.r, FOAM.g, FOAM.b, 0.85) if i % 3 != 0 else Color(DUST.r, DUST.g, DUST.b, 0.75)
		b.life = _rng.randf_range(0.55, 0.9)
		b.angle = _rng.randf() * TAU
		b.phase = _rng.randf() * TAU
	for i in 14:
		var out := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(0.5, radius * 0.8)
		var b := _bit(BUBBLE, at + out * 0.3 + Vector3(0, 0.5, 0))
		b.vel = out * 1.4 + Vector3(_rng.randf_range(0.2, 0.9), _rng.randf_range(2.2, 5.0), 0)
		b.drag = 1.5
		b.gravity = -0.8
		b.size0 = _rng.randf_range(0.14, 0.34)
		b.size1 = b.size0 * 1.15
		b.color = Color(0.86, 0.95, 1.0, 0.95)
		b.life = _rng.randf_range(0.9, 1.9)
	for i in 6:
		var b := _bit(STONE, at + Vector3(0, 0.6, 0))
		b.vel = Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(3.0, 8.0) + Vector3(0, _rng.randf_range(6.0, 11.0), 0)
		b.gravity = 26.0
		b.size0 = _rng.randf_range(0.12, 0.2)
		b.size1 = b.size0
		b.color = Color(0.78, 0.82, 0.86)
		b.life = 0.7
		b.floor_y = at.y + 0.1


## The small sign of a stone that only looks like a hit of its own.
func touch(at: Vector3) -> void:
	var b := _bit(SPARK, at)
	b.size0 = 0.65
	b.size1 = 0.15
	b.color = Color(1.0, 0.95, 0.75)
	b.life = 0.11
	b.angle = _rng.randf() * TAU
	puff(at - Vector3(0, 0.3, 0), 1, DUST, 0.45, 0.8, 1.2)


## A blow that sweeps a whole yard: a flash, a wall of dust that runs outward
## and stars all over the place.
## The power goes out in a machine: a flash and a shower of sparks.
func zap(at: Vector3) -> void:
	var flash := _bit(SPARK, at)
	flash.size0 = 4.5
	flash.size1 = 1.0
	flash.color = Color(0.85, 0.96, 1.0)
	flash.life = 0.16
	flash.angle = _rng.randf() * TAU
	for i in 12:
		var b := _bit(SPARK, at)
		b.vel = Vector3(_rng.randf_range(-6, 6), _rng.randf_range(2.0, 8.0), _rng.randf_range(-6, 6))
		b.gravity = 16.0
		b.size0 = _rng.randf_range(0.7, 1.2)
		b.size1 = 0.1
		b.color = VOLT if i % 3 > 0 else STAR_YELLOW
		b.life = _rng.randf_range(0.25, 0.5)
		b.angle = _rng.randf() * TAU


## Something is taken apart: its pieces tumble to the ground in the dust.
func crumble(at: Vector3) -> void:
	puff(at, 12, DUST, 1.5, 1.0, 4.5)
	for i in 14:
		var b := _bit(STONE, at + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.0, 2.0), _rng.randf_range(-1.2, 1.2)))
		b.vel = Vector3(_rng.randf_range(-4, 4), _rng.randf_range(2.0, 6.0), _rng.randf_range(-4, 4))
		b.gravity = 18.0
		b.size0 = _rng.randf_range(0.25, 0.5)
		b.size1 = b.size0
		b.color = [STEEL.darkened(0.35), Color(0.16, 0.15, 0.15), CLOD][i % 3]
		b.life = _rng.randf_range(0.5, 0.8)
		b.spin = _rng.randf_range(-12, 12)
		b.angle = _rng.randf() * TAU


func blast(at: Vector3) -> void:
	var flash := _bit(SPARK, at + Vector3(0, 1.5, 0))
	flash.size0 = 9.0
	flash.size1 = 2.0
	flash.color = Color(1.0, 0.96, 0.8)
	flash.life = 0.2
	flash.angle = _rng.randf() * TAU
	for ring in 2:
		var count := 34 - ring * 10
		for i in count:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * (float(i) + _rng.randf() * 0.6) / float(count))
			var b := _bit(PUFF, at + dir * 1.5 + Vector3(0, _rng.randf_range(0.2, 0.7), 0))
			b.vel = dir * _rng.randf_range(52.0, 60.0) * (1.0 - 0.45 * float(ring)) + Vector3(0, _rng.randf_range(0.5, 2.5), 0)
			b.drag = 2.1
			b.size0 = _rng.randf_range(0.8, 1.2)
			b.size1 = _rng.randf_range(2.6, 3.6)
			b.color = Color(DUST.r, DUST.g, DUST.b, 0.8)
			b.life = _rng.randf_range(0.7, 1.0)
			b.angle = _rng.randf() * TAU
			b.phase = _rng.randf() * TAU
	for i in 34:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
		var s := _bit(STAR, at + Vector3(0, 1.0, 0))
		s.vel = dir * _rng.randf_range(8.0, 30.0) + Vector3(0, _rng.randf_range(8.0, 22.0), 0)
		s.gravity = 24.0
		s.drag = 1.2
		s.size0 = _rng.randf_range(0.6, 1.1)
		s.size1 = 0.0
		s.color = STAR_YELLOW
		s.life = _rng.randf_range(0.7, 1.3)
		s.spin = _rng.randf_range(-8, 8)


## Paper in the colour of a gang, thrown up when a flag is taken.
func confetti(at: Vector3, color: Color, count: int = 46) -> void:
	for i in count:
		var b := _bit(CONFETTI, at + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.0, 1.0), _rng.randf_range(-0.5, 0.5)))
		var a := _rng.randf() * TAU
		var out := _rng.randf_range(1.0, 6.5)
		b.vel = Vector3(cos(a) * out, _rng.randf_range(9.0, 17.0), sin(a) * out)
		b.gravity = 16.0
		b.drag = 1.9
		b.size0 = _rng.randf_range(0.22, 0.36)
		b.size1 = b.size0
		var roll := _rng.randf()
		b.color = color if roll < 0.6 else (Color(1.0, 0.97, 0.88) if roll < 0.82 else color.lightened(0.45))
		b.life = _rng.randf_range(1.3, 2.3)
		b.angle = _rng.randf() * TAU
		b.spin = _rng.randf_range(-6, 6)
		b.phase = _rng.randf() * TAU
		b.floor_y = at.y - 5.5


func _bit(kind: float, at: Vector3) -> Bit:
	var b := Bit.new()
	b.kind = kind
	b.pos = at
	if _bits.size() < CAPACITY - 40:
		_bits.append(b)
	return b


# --- Every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	var n := 0
	if not _shots.is_empty():
		var kept: Array[Shot] = []
		for s in _shots:
			s.age += delta
			if s.age >= s.life:
				if s.extra:
					landed.emit(s.to, s.target, s.from)
				continue
			kept.append(s)
			if units != null and s.target != 0 and units.view(s.target) != null:
				s.to = units.middle(s.target, Vector2(s.from.x, s.from.z))
			var t := s.age / s.life
			var p := s.from.lerp(s.to, t)
			p.y += s.arc * 4.0 * t * (1.0 - t)
			s.angle += s.spin * delta
			n = _write(n, p, s.size, s.color, s.kind, s.angle, 0.0)
		_shots = kept
	if not _bits.is_empty():
		var kept_bits: Array[Bit] = []
		for b in _bits:
			b.age += delta
			if b.age >= b.life:
				continue
			kept_bits.append(b)
			b.vel.y -= b.gravity * delta
			if b.drag > 0.0:
				b.vel *= maxf(0.0, 1.0 - b.drag * delta)
			b.pos += b.vel * delta
			if b.pos.y < b.floor_y:
				b.pos.y = b.floor_y
				b.vel = Vector3.ZERO
				b.spin = 0.0
			b.angle += b.spin * delta
			var t := b.age / b.life
			var size := lerpf(b.size0, b.size1, t)
			var c := b.color
			# Everything but stars fades out at the end; stars shrink away.
			if b.kind != STAR:
				c.a *= 1.0 - smoothstep(0.6, 1.0, t)
			n = _write(n, b.pos, size, c, b.kind, b.angle, b.phase)
		_bits = kept_bits
	_mm.visible_instance_count = n
	if n > 0:
		_mm.buffer = _buf


func _write(n: int, at: Vector3, size: float, color: Color, kind: float, angle: float, phase: float) -> int:
	if n >= CAPACITY:
		return n
	var o := n * 20
	_buf[o] = size
	_buf[o + 1] = 0.0
	_buf[o + 2] = 0.0
	_buf[o + 3] = at.x
	_buf[o + 4] = 0.0
	_buf[o + 5] = size
	_buf[o + 6] = 0.0
	_buf[o + 7] = at.y
	_buf[o + 8] = 0.0
	_buf[o + 9] = 0.0
	_buf[o + 10] = size
	_buf[o + 11] = at.z
	_buf[o + 12] = color.r
	_buf[o + 13] = color.g
	_buf[o + 14] = color.b
	_buf[o + 15] = color.a
	_buf[o + 16] = kind
	_buf[o + 17] = angle
	_buf[o + 18] = phase
	_buf[o + 19] = 0.0
	return n + 1
