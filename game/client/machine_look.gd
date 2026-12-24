class_name MachineLook
extends RefCounted
## Vehicles, guns and buildings of the gangs: how they roll, lean, shoot and
## shake, with their crew and the loose parts on them.
##
## A machine is one figure that stands or drives (see tools/bake_figures.gd,
## MACHINES); its wheels turn in the shader. Everything else that moves on it
## is a further figure that is placed here. Places are in metres in the space
## of the machine: x ahead, y up, z to the right.

## What stays the same for a kind:
##   fig     its figure
##   ring    how wide the ring with its health is
##   slot    where it stands in its troop
##   wheel   radius of the wheels
##   base    half the way between the wheels, ahead and across
##   spots   dark spots under it: how far ahead, how wide
##   margin  how far it reaches from the middle of the troop
##   soft    how far it leans when it speeds up, brakes and turns
##   spring  how stiff the springs are, and how quickly they come to rest
##   bump    how much the ground shakes it at full speed
##   turn    how fast it turns, per second
##   crew    who sits or stands on it: [figure, place, clip at rest]
##   stack   where the smoke comes from when it is damaged
##   sign    where the sign of the gang stands on it (see FigureCrowd.MASCOT),
##           and how high that is
const SPECS := {
	SimDefs.UNIT_BLECHKARREN: {"fig": FigureCrowd.CART, "ring": 1.34, "slot": Vector2(0.55, 0.0), "wheel": 0.3, "base": Vector2(0.6, 0.5),
		"spots": [Vector2(0.0, 1.05)], "margin": 3.2, "soft": 0.0, "spring": Vector2(210.0, 12.0), "bump": 0.0, "turn": 14.0,
		"crew": [], "stack": Vector3(0, 1.2, 0), "sign": [Vector3(1.1, 0.60, 0.0), 1.45]},
	SimDefs.UNIT_BUGGY: {"fig": FigureCrowd.BUGGY, "ring": 2.05, "slot": Vector2.ZERO, "wheel": 0.457, "base": Vector2(1.2, 1.0),
		"spots": [Vector2(-1.0, 1.25), Vector2(1.0, 1.2)], "margin": 3.6, "soft": 0.03, "spring": Vector2(150.0, 8.0), "bump": 1.3, "turn": 9.0,
		"crew": [[FigureCrowd.DRIVER, Vector3(-0.45, 0.42, 0.0), &"sit"]], "stack": Vector3(-1.3, 1.3, 0), "sign": [Vector3(-0.95, 2.40, 0.0), 1.45]},
	SimDefs.UNIT_STOERSENDER: {"fig": FigureCrowd.JAMMER, "ring": 2.15, "slot": Vector2(0.15, 0.0), "wheel": 0.386, "base": Vector2(1.15, 0.8),
		"spots": [Vector2(-0.9, 1.3), Vector2(0.9, 1.3)], "margin": 5.0, "soft": 0.03, "spring": Vector2(120.0, 7.0), "bump": 0.8, "turn": 6.0,
		"crew": [[FigureCrowd.HAND, Vector3(-1.75, 0.45, 0.1), &"idle"]], "stack": Vector3(0, 2.6, 0), "sign": [Vector3(1.1, 1.46, 0.42), 1.55]},
	SimDefs.UNIT_MAGNETKRAN: {"fig": FigureCrowd.CRANE, "ring": 2.9, "slot": Vector2(-0.3, 0.0), "wheel": 0.586, "base": Vector2(1.8, 1.1),
		"spots": [Vector2(-1.8, 1.7), Vector2(0.0, 1.7), Vector2(1.7, 1.7)], "margin": 6.5, "soft": 0.02, "spring": Vector2(90.0, 9.0), "bump": 0.35, "turn": 4.0,
		"crew": [[FigureCrowd.DRIVER, Vector3(0.05, 0.86, 0.0), &"sit"]], "stack": Vector3(1.2, 2.0, 0), "sign": [Vector3(0.1, 2.50, 0.86), 1.7]},
	SimDefs.UNIT_KATAPULT: {"fig": FigureCrowd.CATAPULT, "ring": 2.25, "slot": Vector2(0.45, 0.0), "wheel": 0.41, "base": Vector2(1.13, 1.1),
		"spots": [Vector2(-1.0, 1.35), Vector2(1.0, 1.35)], "margin": 5.0, "soft": 0.02, "spring": Vector2(170.0, 9.0), "bump": 0.4, "turn": 5.0,
		"crew": [], "stack": Vector3(0, 1.4, 0), "sign": [Vector3(1.5, 1.28, 0.0), 1.6]},
	SimDefs.UNIT_DROHNE: {"fig": FigureCrowd.DRONE, "ring": 1.15, "slot": Vector2.ZERO, "wheel": 0.0, "base": Vector2(1.0, 1.0),
		"spots": [], "margin": 8.5, "soft": 0.0, "spring": Vector2(40.0, 7.0), "bump": 0.0, "turn": 5.0,
		"crew": [], "stack": Vector3(0, 1.0, 0), "sign": [Vector3(0.0, 1.88, 0.0), 1.3]},
	SimDefs.UNIT_TOASTERTURM: {"fig": FigureCrowd.TOWER, "ring": 2.75, "slot": Vector2.ZERO, "wheel": 0.0, "base": Vector2(1.0, 1.0),
		"spots": [Vector2(0.0, 2.2)], "margin": 5.0, "soft": 0.0, "spring": Vector2(260.0, 10.0), "bump": 0.0, "turn": 8.0,
		# Behind the slots of the toaster, and turns with it.
		"crew": [], "stack": Vector3(0, 3.6, 0), "sign": [Vector3(-0.78, 1.36, 0.0), 1.5]},
	SimDefs.UNIT_REIFENWALL: {"fig": FigureCrowd.BARRICADE, "ring": 2.1, "slot": Vector2.ZERO, "wheel": 0.0, "base": Vector2(1.0, 1.0),
		"spots": [], "margin": 10.5, "soft": 0.0, "spring": Vector2(240.0, 9.0), "bump": 0.0, "turn": 0.0,
		# On the piece in the middle.
		"crew": [], "stack": Vector3(0, 1.8, 0), "sign": [Vector3(0.0, 1.76, 0.0), 1.8]},
}

## The leaf blower on the buggy that shoots nuts, and its exhaust.
const MUZZLE := Vector3(1.75, 1.25, 0.0)
const EXHAUST := Vector3(-1.6, 1.5, 0.35)
## The horns of the jammer.
const HORNS := Vector3(0.5, 2.3, 0.0)
## Where the magnet hangs on the boom of the crane, and how long it is.
const BOOM := Vector3(2.45, 3.62, 0.0)
const MAGNET_LONG := 1.5
## The axle of the arm of the catapult, how it lies when it is loaded and
## how far it swings, as angles from ahead over the top, and where the
## washing machine lies on it.
const AXLE := Vector3(0.19, 2.26, 0.0)
const ARM_LOADED := deg_to_rad(212.0)
const ARM_THROWN := deg_to_rad(58.0)
const TUB := Vector3(1.66, 0.50, 0.0)
## Seconds of a throw: the swing, how long the arm stays, winding back, and
## when the next machine lies in the tub.
const SWING := 0.13
const ARM_STAYS := 0.55
const WOUND := 2.35
const RELOADED := 2.55
## How high the drone hovers.
const HOVER := 5.0
## The toaster on its tower, and how high it is.
const TOWER_TOP := 2.28
const TOASTER_HIGH := 1.4
## Length of one piece of a barricade.
const PIECE := 5.0
## The signs of the gangs turn on their feet like weathercocks and always look
## at the camera, a little past it: some of them are flat.
const SIGN_LOOKS := Vector3(0.3, 0.0, 0.95)


class Machine:
	var spec: Dictionary = {}
	var fig: int = 0
	var slot: Vector2 = Vector2.ZERO
	var wheel: float = 0.0
	var base: Vector2 = Vector2.ONE
	var soft: float = 0.0
	var spring: Vector2 = Vector2.ZERO
	var bump: float = 0.0
	var turn: float = 14.0
	var crew: Array[UnitLayer.Fig] = []
	var seats: PackedVector3Array = PackedVector3Array()
	## Where it was drawn last, and where it stands on the ground.
	var at: Transform3D = Transform3D.IDENTITY
	var pos: Vector2 = Vector2.ZERO
	var ground: float = 0.0
	var ground_at: Vector2 = Vector2(INF, INF)
	var ground_yaw: float = INF
	## Rise of the ground under it for each metre ahead and to the right, as
	## it is and as the machine has followed so far.
	var rise: float = 0.0
	var cant: float = 0.0
	var rise_shown: float = 0.0
	var cant_shown: float = 0.0
	## It has just come: it stands where it belongs at once.
	var fresh: bool = true
	var yaw: float = 0.0
	var speed: float = 0.0
	## How far it leans, nose down and right side up, and how fast that
	## changes.
	var tilt: float = 0.0
	var tilt_speed: float = 0.0
	var bank: float = 0.0
	var bank_speed: float = 0.0
	## Angles of the wheels, the winch and the rotors.
	var turns: Vector3 = Vector3.ZERO
	var lunge: float = 0.0
	var phase: float = 0.0
	## When it last shot or struck, and at what.
	var shot_at: float = -10.0
	var shot_to: Vector3 = Vector3.ZERO
	## Where the magnet hangs, or how high the drone flies.
	var hang: Vector3 = Vector3.ZERO
	var hang_speed: Vector3 = Vector3.ZERO
	var arm: float = ARM_LOADED
	var next_bump: float = 0.0
	var next_dust: float = 0.0
	var next_smoke: float = 0.0
	var next_spark: float = 0.0
	## The loose parts as they were drawn last: [figure, where].
	var loose: Array = []


var layer: UnitLayer
var _rng := RandomNumberGenerator.new()


func _init(p_layer: UnitLayer) -> void:
	layer = p_layer
	_rng.seed = 5


## The machine of a troop, or null if it goes on foot.
func make(v: UnitLayer.BodyView) -> Machine:
	if not SPECS.has(v.kind):
		return null
	var spec: Dictionary = SPECS[v.kind]
	var m := Machine.new()
	m.spec = spec
	m.fig = spec["fig"]
	m.slot = spec["slot"]
	m.wheel = spec["wheel"]
	m.base = spec["base"]
	m.soft = spec["soft"]
	m.spring = spec["spring"]
	m.bump = spec["bump"]
	m.turn = spec["turn"]
	m.phase = _rng.randf() * TAU
	m.yaw = v.yaw
	v.margin = spec["margin"]
	v.ring = spec["ring"]
	for who: Array in spec["crew"]:
		var f := UnitLayer.Fig.new()
		f.kind = who[0]
		f.row = FigureCrowd.of(f.kind, v.gang)
		f.rest = who[2]
		f.phase = _rng.randf() * 4.0
		m.crew.append(f)
		m.seats.append(who[1])
	return m


# --- Every frame ------------------------------------------------------------------

func draw(v: UnitLayer.BodyView, delta: float, grow: float, hop: float, w: float) -> void:
	var m := v.machine
	m.loose.clear()
	match v.kind:
		SimDefs.UNIT_REIFENWALL:
			_draw_wall(v, m, delta, grow, w)
		SimDefs.UNIT_TOASTERTURM:
			_draw_tower(v, m, delta, grow, w)
		SimDefs.UNIT_DROHNE:
			_draw_drone(v, m, delta, grow, hop, w)
		_:
			_drive(v, m, delta, grow, hop)
			_put(v, m, m.fig, m.at, m.turns, w)
			_put_sign(v, m, m.at, w)
			match v.kind:
				SimDefs.UNIT_MAGNETKRAN:
					_draw_magnet(v, m, delta, grow, w)
				SimDefs.UNIT_KATAPULT:
					_draw_arm(v, m, delta, grow, w)
			_draw_crew(v, m, w)
	_wear(v, m)


## Moves a machine on wheels to where its troop is and lets it lean.
func _drive(v: UnitLayer.BodyView, m: Machine, delta: float, grow: float, hop: float) -> void:
	var now := layer.now
	var beat := minf(delta, 0.033)
	var ahead := Vector2.from_angle(v.yaw)
	var want := v.pos + m.slot.rotated(v.yaw)
	var before := m.pos
	if m.fresh:
		m.pos = want
		before = want
		m.yaw = v.yaw
	else:
		m.pos = want if m.slot == Vector2.ZERO else before.lerp(want, 1.0 - exp(-11.0 * delta))
	_feel_ground(m, ahead)
	var follow := 1.0 if m.fresh else 1.0 - exp(-10.0 * delta)
	m.rise_shown = lerpf(m.rise_shown, m.rise, follow)
	m.cant_shown = lerpf(m.cant_shown, m.cant, follow)

	var step := (m.pos - before).dot(ahead)
	m.turns.x = fposmod(m.turns.x - step / m.wheel, TAU)
	var second := maxf(delta, 0.001)
	var speed := step / second
	m.speed = lerpf(m.speed, speed, 1.0 - exp(-4.0 * delta))
	var turned := angle_difference(m.yaw, v.yaw) / second
	m.yaw = v.yaw
	m.fresh = false
	var charging := v.body.moving and v.body.charging
	# It dives when it brakes, sits back when it speeds up and leans out of
	# a turn.
	var nose := clampf((m.speed - speed) * m.soft, -0.13, 0.13) - (0.12 if charging else 0.0)
	var side := clampf(turned * speed * m.soft * 0.4, -0.20, 0.20)
	if m.bump > 0.0 and now >= m.next_bump and speed > 1.0:
		m.next_bump = now + _rng.randf_range(0.05, 0.15)
		var hard := m.bump * minf(speed / v.body.def.speed, 1.0)
		m.tilt_speed += _rng.randf_range(-1.0, 1.0) * hard
		m.bank_speed += _rng.randf_range(-1.0, 1.0) * hard
	_swing(m, nose, side, beat)

	var rattle := 0.0
	if charging:
		rattle = absf(sin(now * 26.0 + m.phase)) * 0.12
	elif v.kind == SimDefs.UNIT_BLECHKARREN and v.body.moving and absf(step) > delta * 0.6:
		rattle = absf(sin(now * 17.0 + m.phase)) * 0.06
	var spot := Vector3(m.pos.x, m.ground + hop + rattle, m.pos.y)
	if m.lunge > 0.0:
		m.lunge = maxf(0.0, m.lunge - delta * 5.0)
		var reach := sin(m.lunge * PI) * 0.7
		spot += Vector3(ahead.x, m.rise_shown, ahead.y) * reach
	m.at = _leaning(m, ahead, spot, grow)

	if charging and now >= m.next_dust:
		m.next_dust = now + 0.075
		layer.wheels_spin.emit(Vector3(v.pos.x - ahead.x * 0.9, v.ground, v.pos.y - ahead.y * 0.9), ahead)
	elif m.bump > 0.0 and speed > 5.0 and now >= m.next_dust:
		m.next_dust = now + _rng.randf_range(0.05, 0.11)
		var side_on := Vector2(-ahead.y, ahead.x) * (0.95 if _rng.randf() < 0.5 else -0.95)
		layer.wheels_spin.emit(Vector3(m.pos.x - ahead.x * 1.3 + side_on.x, m.ground, m.pos.y - ahead.y * 1.3 + side_on.y), ahead)


func _swing(m: Machine, nose: float, side: float, beat: float) -> void:
	m.tilt_speed += ((nose - m.tilt) * m.spring.x - m.tilt_speed * m.spring.y) * beat
	m.tilt += m.tilt_speed * beat
	m.bank_speed += ((side - m.bank) * m.spring.x - m.bank_speed * m.spring.y) * beat
	m.bank += m.bank_speed * beat


## Height and rise of the ground between the wheels. The ground does not
## move: it is felt anew only where the machine has moved or turned.
func _feel_ground(m: Machine, ahead: Vector2) -> void:
	if m.pos == m.ground_at and is_equal_approx(m.yaw, m.ground_yaw):
		return
	m.ground_at = m.pos
	m.ground_yaw = m.yaw
	var map := layer.map
	var far := ahead * m.base.x
	var wide := Vector2(-ahead.y, ahead.x) * m.base.y
	var front := map.height_at(m.pos.x + far.x, m.pos.y + far.y)
	var back := map.height_at(m.pos.x - far.x, m.pos.y - far.y)
	var right := map.height_at(m.pos.x + wide.x, m.pos.y + wide.y)
	var left := map.height_at(m.pos.x - wide.x, m.pos.y - wide.y)
	m.ground = (front + back) * 0.5
	m.rise = (front - back) / (2.0 * m.base.x)
	m.cant = (right - left) / (2.0 * m.base.y)


## Where a machine is that follows the ground and leans on its springs. The
## end that goes down does not sink into the ground.
func _leaning(m: Machine, ahead: Vector2, spot: Vector3, grow: float) -> Transform3D:
	var x := Vector3(ahead.x, m.rise_shown, ahead.y).normalized()
	var z := Vector3(-ahead.y, m.cant_shown, ahead.x)
	var y := z.cross(x).normalized()
	z = x.cross(y)
	var c := cos(m.tilt)
	var s := sin(m.tilt)
	var lifted := absf(s) * m.base.x * (1.3 if m.fig == FigureCrowd.CART else 0.8)
	var nose := x * c - y * s
	var up := y * c + x * s
	c = cos(m.bank)
	s = sin(m.bank)
	lifted += absf(s) * m.base.y * 0.8
	return Transform3D(Basis(nose * grow, (up * c - z * s) * grow, (z * c + up * s) * grow), spot + Vector3(0, lifted, 0))


func _put(v: UnitLayer.BodyView, m: Machine, fig: int, at: Transform3D, pose: Vector3, w: float) -> void:
	# Height above the ground as the slope under the machine has it.
	var o := at.origin
	var below := v.ground + v.slope.x * (o.x - v.pos.x) + v.slope.y * (o.z - v.pos.y)
	layer.crowd.put(fig, at, pose, w, v.slope, maxf(o.y - below, 0.0))
	m.loose.append([fig, at])


## The sign of the gang is only stuck on: it nods and sways further than what
## it stands on.
func _put_sign(v: UnitLayer.BodyView, m: Machine, on: Transform3D, w: float) -> void:
	var beat := layer.now * 8.0 + m.phase
	var loose := clampf(absf(m.speed) * 0.2, 0.15, 1.0)
	var sway := Basis(Vector3.BACK, sin(beat) * 0.05 * loose - m.tilt * 1.5) * Basis(Vector3.RIGHT, sin(beat * 0.77 + 1.0) * 0.06 * loose - m.bank * 1.5)
	_put(v, m, FigureCrowd.mascot(v.gang), sign_place(m.spec, on, SIGN_LOOKS, sway), Vector3.ZERO, w)


## Where the sign of the gang stands on a machine that is at `on`, and which
## way it looks. `sway` is how far it has leaned in the space of the machine.
static func sign_place(spec: Dictionary, on: Transform3D, looks: Vector3, sway: Basis = Basis.IDENTITY) -> Transform3D:
	var spot: Array = spec["sign"]
	var leaning := on.basis * sway
	var up := leaning.y.normalized()
	var ahead := (looks - up * looks.dot(up)).normalized()
	return Transform3D(Basis(ahead, up, ahead.cross(up)) * Basis.from_scale(Vector3.ONE * leaning.y.length() * float(spot[1])), on * (spot[0] as Vector3))


func _draw_crew(v: UnitLayer.BodyView, m: Machine, w: float) -> void:
	var now := layer.now
	for i in m.crew.size():
		var f := m.crew[i]
		var clip := f.rest
		if now < v.cheer_until and not v.body.moving:
			clip = &"sit_cheer" if f.kind == FigureCrowd.DRIVER else &"cheer"
		elif f.kind == FigureCrowd.HAND and now < v.combat_until:
			clip = &"crank"
		if f.clip != clip:
			layer.play(f, clip)
		_put(v, m, f.row, m.at * Transform3D(Basis.IDENTITY, m.seats[i]), layer.rows(f), w)


## The magnet sways on its rope, and flies at whatever the crane strikes.
func _draw_magnet(v: UnitLayer.BodyView, m: Machine, delta: float, grow: float, w: float) -> void:
	var tip := m.at * BOOM
	var rest := tip + Vector3(0, -MAGNET_LONG * grow, 0)
	if m.hang == Vector3.ZERO or m.hang.distance_squared_to(rest) > 200.0:
		m.hang = rest
	var t := layer.now - m.shot_at
	if t < 0.62:
		# Out in no time, a moment on the target, and back in a bow.
		var out := smoothstep(0.0, 0.11, t) - smoothstep(0.20, 0.62, t)
		m.hang = rest.lerp(m.shot_to, out) + Vector3(0, sin(out * PI) * 1.4, 0)
		m.hang_speed = Vector3.ZERO if t < 0.5 else (m.shot_to - rest) * -0.35
	else:
		var beat := minf(delta, 0.033)
		m.hang_speed += ((rest - m.hang) * 20.0 - m.hang_speed * 1.5) * beat
		m.hang += m.hang_speed * beat
	var rope := tip - m.hang
	var long := maxf(rope.length(), 0.1)
	var up := rope / long
	var side := up.cross(m.at.basis.x)
	side = side.normalized() if side.length_squared() > 0.0001 else m.at.basis.z.normalized()
	var turned := Basis(side.cross(up) * -grow, up * grow, side * grow)
	var ring := m.hang + up * minf(MAGNET_LONG * grow, long)
	_put(v, m, FigureCrowd.MAGNET, Transform3D(turned, ring), Vector3.ZERO, w)
	var left := long - MAGNET_LONG * grow
	if left > 0.05:
		_put(v, m, FigureCrowd.ROPE, Transform3D(Basis(turned.x, up * left, turned.z), tip), Vector3.ZERO, w)


## The arm of the catapult throws, is wound back and gets the next machine.
func _draw_arm(v: UnitLayer.BodyView, m: Machine, _delta: float, grow: float, w: float) -> void:
	var t := layer.now - m.shot_at
	var before := m.arm
	if t < SWING:
		m.arm = lerpf(ARM_LOADED, ARM_THROWN, t * t / (SWING * SWING))
	elif t < ARM_STAYS:
		# It hits the pad and trembles.
		m.arm = ARM_THROWN + sin((t - SWING) * 60.0) * 0.12 * exp(-(t - SWING) * 11.0)
	elif t < WOUND:
		# In pulls, as somebody cranks.
		var part := (t - ARM_STAYS) / (WOUND - ARM_STAYS)
		m.arm = lerpf(ARM_THROWN, ARM_LOADED, part + sin(part * TAU * 5.0) * 0.022)
	else:
		m.arm = ARM_LOADED
	if t > ARM_STAYS and t < WOUND:
		m.turns.y = fposmod(m.turns.y + (m.arm - before) * 5.0, TAU)
	var swing := m.at * _arm_at(m.arm)
	_put(v, m, FigureCrowd.ARM, swing, Vector3.ZERO, w)
	if t > RELOADED:
		var pop := clampf((t - RELOADED) / 0.25, 0.0, 1.0)
		var size := pop * (1.0 + 0.5 * sin(pop * PI))
		# On its back, with the door up.
		_put(v, m, FigureCrowd.WASHER, swing * Transform3D(Basis(Vector3(0, size, 0), Vector3(-size, 0, 0), Vector3(0, 0, size)), TUB), Vector3.ZERO, w)
	if t > ARM_STAYS and t < WOUND and v.figs.size() > 0:
		v.working_until = layer.now + 0.1


## The arm at an angle from ahead over the top. The mouth of its tub looks to
## where it is going.
static func _arm_at(angle: float) -> Transform3D:
	var along := Vector3(cos(angle), sin(angle), 0.0)
	return Transform3D(Basis(along, Vector3(along.y, -along.x, 0.0), Vector3(0, 0, -1)), AXLE)


func _draw_drone(v: UnitLayer.BodyView, m: Machine, delta: float, grow: float, hop: float, w: float) -> void:
	var now := layer.now
	var ahead := Vector2.from_angle(v.yaw)
	var speed := (v.pos - m.pos).length() / maxf(delta, 0.001) if not m.fresh else 0.0
	var turned := angle_difference(m.yaw, v.yaw) / maxf(delta, 0.001) if not m.fresh else 0.0
	m.pos = v.pos
	m.yaw = v.yaw
	# It flies over heaps in a soft line.
	var high := v.ground + HOVER
	m.hang.y = high if m.fresh else lerpf(m.hang.y, high, 1.0 - exp(-3.0 * delta))
	m.fresh = false
	m.speed = lerpf(m.speed, speed, 1.0 - exp(-5.0 * delta))
	_swing(m, clampf(m.speed * 0.022, 0.0, 0.28), clampf(-turned * 0.10, -0.3, 0.3), minf(delta, 0.033))
	var bob := sin(now * 1.9 + m.phase) * 0.22 + sin(now * 3.1 + m.phase * 2.0) * 0.07
	m.turns.z = fposmod(now * 29.0 + m.phase, TAU)
	var spot := Vector3(v.pos.x, m.hang.y + bob + hop * 1.5, v.pos.y)
	var c := cos(m.tilt)
	var s := sin(m.tilt)
	var x := Vector3(ahead.x * c, -s, ahead.y * c)
	var y := Vector3(ahead.x * s, c, ahead.y * s)
	var z := Vector3(-ahead.y, 0.0, ahead.x)
	c = cos(m.bank)
	s = sin(m.bank)
	m.at = Transform3D(Basis(x * grow, (y * c - z * s) * grow, (z * c + y * s) * grow), spot)
	layer.crowd.put(m.fig, m.at, m.turns, w, v.slope, spot.y - v.ground, 0.8)
	m.loose.append([m.fig, m.at])
	_put_sign(v, m, m.at, w)


## The tower stands still, only its toaster turns, ducks when it shoots and
## springs back.
func _draw_tower(v: UnitLayer.BodyView, m: Machine, delta: float, grow: float, w: float) -> void:
	if m.fresh:
		m.pos = v.pos
		m.fresh = false
	_swing(m, 0.0, 0.0, minf(delta, 0.033))
	m.at = Transform3D(Basis(Vector3.UP, -m.yaw).scaled(Vector3.ONE * grow), Vector3(v.pos.x, v.ground, v.pos.y))
	_put(v, m, m.fig, m.at, Vector3.ZERO, w)
	var t := layer.now - m.shot_at
	var duck := exp(-t * 9.0) * cos(t * 26.0) if t < 0.6 else 0.0
	var turned := Basis(Vector3.UP, -v.yaw) * Basis(Vector3.BACK, -m.tilt - duck * 0.10)
	var top := Vector3(v.pos.x, v.ground + TOWER_TOP * grow, v.pos.y) - Vector3(cos(v.yaw), 0.0, sin(v.yaw)) * maxf(duck, 0.0) * 0.18
	var toaster := Transform3D(turned.scaled(Vector3(1.0 + duck * 0.06, 1.0 - duck * 0.16, 1.0 + duck * 0.06) * grow), top)
	_put(v, m, FigureCrowd.TOASTER, toaster, Vector3.ZERO, w)
	_put_sign(v, m, toaster, w)


## A wall fills its whole passage, piece by piece, each on the ground under
## it.
func _draw_wall(v: UnitLayer.BodyView, m: Machine, delta: float, grow: float, w: float) -> void:
	var b := v.body
	var pieces := wall_pieces(b.half)
	_swing(m, 0.0, 0.0, minf(delta, 0.033))
	for i in pieces:
		# Damaged pieces lean, each to its own side.
		var worn := (1.0 - v.hp_shown) * 0.22 * (1.0 if i % 2 == 0 else -1.0)
		var lean := m.tilt * (1.0 - 0.3 * absf(float(i) - float(pieces - 1) * 0.5)) + worn
		var place := wall_piece(layer.map, v.pos, b.facing, b.half, i, lean)
		place.basis = place.basis * Basis.from_scale(Vector3.ONE * grow)
		if i == pieces / 2:
			m.at = place
		_put(v, m, m.fig, place, Vector3.ZERO, w)
		if i == pieces / 2:
			_put_sign(v, m, place, w)
		layer.spot(Vector2(place.origin.x, place.origin.z), place.origin.y, 1.9, v.slope)


static func wall_pieces(half: float) -> int:
	return maxi(1, roundi(half * 2.0 / PIECE))


## Where a piece of a wall stands. `facing` leads through the passage.
static func wall_piece(map: SimMapData, at: Vector2, facing: float, half: float, index: int, lean: float) -> Transform3D:
	var ahead := Vector2.from_angle(facing)
	var along := Vector2(-ahead.y, ahead.x)
	var apart := half * 2.0 / float(wall_pieces(half))
	var p := at + along * ((float(index) + 0.5) * apart - half)
	var rise := (map.height_at(p.x + along.x * 2.0, p.y + along.y * 2.0) - map.height_at(p.x - along.x * 2.0, p.y - along.y * 2.0)) * 0.25
	var z := Vector3(along.x, rise, along.y).normalized()
	var flat := Vector3(ahead.x, 0.0, ahead.y)
	var up := z.cross(flat).normalized() * -1.0
	if up.y < 0.0:
		up = -up
	return Transform3D(Basis(flat * cos(lean) - up * sin(lean), up * cos(lean) + flat * sin(lean), z), Vector3(p.x, map.height_at(p.x, p.y) - 0.05, p.y))


## Dark spots under a machine.
func spots(v: UnitLayer.BodyView) -> void:
	var m := v.machine
	var ahead := Vector2.from_angle(v.yaw)
	for s: Vector2 in m.spec["spots"]:
		layer.spot(m.pos + ahead * s.x, m.ground + m.rise * s.x if m.wheel > 0.0 else v.ground, s.y, v.slope)
	if v.kind == SimDefs.UNIT_DROHNE:
		layer.spot(v.pos, v.ground, 0.9, v.slope)


## Smoke when it is badly damaged, sparks when it is dead for a moment, and
## what comes out of its exhaust.
func _wear(v: UnitLayer.BodyView, m: Machine) -> void:
	var now := layer.now
	if v.kind != SimDefs.UNIT_BLECHKARREN and v.hp_shown < 0.5 and now >= m.next_smoke:
		m.next_smoke = now + lerpf(0.10, 0.40, v.hp_shown * 2.0)
		layer.fumes.emit(&"smoke", m.at * (m.spec["stack"] as Vector3), Vector2.ZERO)
	if now < m.next_spark:
		return
	m.next_spark = now + _rng.randf_range(0.07, 0.14)
	if layer.world.tick < v.body.stunned_until:
		var high := layer.crowd.figures[m.fig].height
		layer.fumes.emit(&"spark", m.at * Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.4, high), _rng.randf_range(-0.8, 0.8)), Vector2.ZERO)
	elif v.kind == SimDefs.UNIT_BUGGY and v.body.moving:
		var turbo := layer.world.gangs[v.gang].turbo_left > 0.0
		layer.fumes.emit(&"flame" if turbo else &"exhaust", m.at * EXHAUST, Vector2.from_angle(v.yaw))


# --- Events ----------------------------------------------------------------------

## It shoots at a troop or strikes it. Returns where the shot leaves from.
## `extra`: the rules do not know this one.
func fire(v: UnitLayer.BodyView, target_id: int, flight: float, extra: bool = false) -> Vector3:
	var m := v.machine
	var to := layer.middle(target_id, v.pos)
	match v.kind:
		SimDefs.UNIT_BLECHKARREN:
			m.lunge = 1.0
			for f in v.figs:
				f.lunge = 1.0
		SimDefs.UNIT_BUGGY:
			var from := m.at * MUZZLE
			m.tilt_speed -= 0.5
			layer.flights.fling(FigureCrowd.BOLT, v.gang, from, to, target_id, flight, 0.25, 22.0, extra)
			layer.fumes.emit(&"muzzle", from, Vector2.from_angle(v.yaw))
			return from
		SimDefs.UNIT_TOASTERTURM:
			m.shot_at = layer.now
			var from := Vector3(v.pos.x, v.ground + TOWER_TOP + TOASTER_HIGH, v.pos.y)
			layer.flights.fling(FigureCrowd.TOAST, v.gang, from, to, target_id, flight, clampf(from.distance_to(to) * 0.10, 0.6, 2.0), 17.0, extra)
			layer.fumes.emit(&"muzzle", from, Vector2.from_angle(v.yaw))
			return from
		SimDefs.UNIT_MAGNETKRAN:
			m.shot_at = layer.now
			m.shot_to = to + Vector3(0, 0.4, 0)
			m.tilt_speed += 1.4
		SimDefs.UNIT_STOERSENDER:
			m.tilt_speed -= 1.2
			layer.shouts.emit(m.at * HORNS, to)
	return m.at * Vector3(0, 1.3, 0)


## The catapult throws at a place.
func lob(v: UnitLayer.BodyView, to: Vector3, flight: float) -> void:
	var m := v.machine
	m.shot_at = layer.now
	m.tilt_speed += 2.6
	# It lets go when the arm points up.
	var from := m.at * (_arm_at(deg_to_rad(100.0)) * TUB)
	hurl(v.gang, from, to, flight, SWING * 0.7)


func hurl(gang: int, from: Vector3, to: Vector3, flight: float, wait: float = 0.0) -> void:
	var far := Vector2(to.x - from.x, to.z - from.z).length()
	layer.flights.fling(FigureCrowd.WASHER, gang, from, to, 0, flight, clampf(far * 0.30, 4.0, 9.5), 9.0, false, wait)


func on_hit(v: UnitLayer.BodyView, how: int) -> void:
	var m := v.machine
	match how:
		SimWorld.HIT_GLANCED:
			# It hardly feels that: only the sheet metal shakes.
			m.tilt_speed -= 1.6
		SimWorld.HIT_BRAKED:
			# The can is between the wheels: the cart stands on its nose.
			m.tilt_speed += 9.0
		_:
			if v.kind != SimDefs.UNIT_BLECHKARREN:
				m.tilt_speed += _rng.randf_range(-0.8, 0.8)
				m.bank_speed += _rng.randf_range(-0.8, 0.8)


## All of it flies away.
func knock_out(v: UnitLayer.BodyView, from: Vector2, wait: float) -> void:
	for part: Array in v.machine.loose:
		if int(part[0]) != FigureCrowd.ROPE:
			layer.flights.knock_out(int(part[0]), v.gang, part[1], from, wait)
