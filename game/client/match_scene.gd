class_name MatchScene
extends Node3D
## One match: owns the simulation and everything that shows it. Steps the
## rules at their fixed rate and turns what happened into pictures and sound.
## Of a match with others the server steps the rules (see NetWorld), and
## this shows what it says at the pace NetFeed sets.

signal match_ended(winner: int, reason: int)
## Everything the rules report, one call per event, before the view acts on it.
signal sim_event(e: Array)
## A figure throws along with its troop, without a shot of its own in the rules.
signal thrown_along(from: Vector3)
## The own gang is out of a match that goes on.
signal benched
## The computer that plays this gang says something (see GangAi.spoke).
signal opponent_spoke(kind: String, gang: int)
## A siege is about to cost a gang a life: the last seconds, one by one.
signal siege_counts(gang: int, seconds: int)

var options: Dictionary = {}
## A match nobody plays, as the backdrop of the title: the computer plays
## both sides and nothing listens to mouse or keys.
var demo: bool = false
## How much of the rules it is played with, one of RiotSize.
var riot: int = RiotSize.BIG
## The line to the others, in a match that is played together. Has to be set
## before start().
var session: NetSession = null
## The gang the person at this screen plays, or -1 when only watching.
var local_gang: int = 0
## That gang is out of a match that goes on. Its player looks on.
var out: bool = false
var map: SimMapData
var nav: SimNav
var world: SimWorld
var terrain: TerrainView
var litter: LitterView
var props: PropsView
var buildings: BuildingView
var shadows: SunShadow
var supply: SupplyLines
var units: UnitLayer
var sites: SiteView
var ranges: RangeView
## What the side at this screen sees of the yard, or null when all is open.
var fog: FogView = null
var fx: FxLayer
var cam: CameraRig
var input: InputController
## The gangs the computer plays.
var ais: Array[GangAi] = []
## Who the opponent is, one of AiLevels.
var level: int = AiLevels.MEDIUM
## What is taught in a match with the option `tutorial`, or null.
var lesson: Lesson = null
## Seconds a blow that throws everybody out takes for one metre of the yard.
const WAVE := 0.014
## From here on the seconds of a siege are counted aloud.
const SIEGE_COUNT := 10
const MENDED := Color(0.55, 0.95, 0.40)
## Seconds of match time the view has shown; stands still while paused.
var clock: float = 0.0

var _acc: float = 0.0
## The last second counted for each gang.
var _counted: Dictionary = {}
## Troops the side at this screen sees now, and those it saw a step ago.
var _seen: Dictionary = {}
var _known: Dictionary = {}


func start(p_options: Dictionary) -> void:
	options = p_options
	local_gang = int(options.get("gang", 0))
	var animals: Variant = options.get("animals", PackedInt32Array())
	Animals.sit(Animals.parse_all(animals as String) if animals is String else animals as PackedInt32Array)
	map = load("res://maps/%s.res" % String(options.get("map", "duel_yard")))
	nav = SimNav.new()
	nav.setup(map.navmesh)
	world = SimWorld.new() if session == null else NetWorld.new()
	world.hq_lives = maxi(1, int(options.get("lives", SimDefs.HQ_LIVES)))
	world.build_seconds = clampf(float(options.get("build", SimDefs.BUILD_SECONDS)), 5.0, 60.0)
	riot = RiotSize.parse(str(options.get("size", "")))
	RiotSize.apply(world, riot)
	if options.has("fog"):
		world.fog = str(options["fog"]) != "off"
	if options.has("doctrines"):
		world.doctrines = HeadStart.doctrines(str(options["doctrines"]))
	if demo or options.has("ai-both"):
		world.fog = false
	world.setup(map, nav, int(options.get("seed", 20261222)), Lineup.read_sides(options.get("teams", PackedInt32Array())))
	LoadClock.mark("map and rules")

	Stage.build(self, map)
	LoadClock.mark("light")
	terrain = TerrainView.new()
	terrain.setup(map)
	add_child(terrain)
	litter = LitterView.new()
	litter.setup(map)
	add_child(litter)
	LoadClock.mark("ground")
	props = PropsView.new()
	props.setup(map)
	add_child(props)
	LoadClock.mark("scrap")
	buildings = BuildingView.new()
	buildings.setup(map, world, terrain)
	add_child(buildings)
	LoadClock.mark("buildings")
	# Nothing of this ever moves: one picture from the sun's side holds all
	# its shadows.
	shadows = SunShadow.new()
	shadows.setup(map, Stage.sun_direction(), [props, buildings])
	add_child(shadows)
	LoadClock.mark("shadows")
	supply = SupplyLines.new()
	supply.setup(map, nav, world)
	add_child(supply)
	LoadClock.mark("supply lines")
	units = UnitLayer.new()
	units.setup(map, world)
	add_child(units)
	LoadClock.mark("figures")
	fx = FxLayer.new()
	fx.setup(AABB(Vector3(-map.size.x, -20, -map.size.y), Vector3(map.size.x * 2.0, 160, map.size.y * 2.0)))
	fx.units = units
	add_child(fx)
	cam = CameraRig.new()
	var home := world.sectors[world.gangs[maxi(local_gang, 0)].home_sector]
	# In a duel the first scrap press stands so close that it fits into the
	# picture, too. That is worth more than all of the own house.
	cam.setup(map, home_view(home) if map.gang_count > 2 else Vector2(home.flag.x * 0.88, home.flag.y))
	add_child(cam)
	units.rig = cam
	units.crowd.pin_mesh = int(options.get("figures", -1))

	units.turn_to_throw.connect(_on_turn_to_throw)
	units.wheels_spin.connect(fx.wheel_dust)
	units.veiled.connect(func(at: Vector2) -> void: fx.puff(_ground(at) + Vector3(0, 0.6, 0), 4, FxLayer.DUST, 1.3, 0.8, 2.6))
	units.fumes.connect(fx.fumes)
	units.shouts.connect(fx.roar)
	fx.landed.connect(_on_landed)
	units.flights.landed.connect(_on_landed)
	units.flights.lost.connect(_on_figure_lost)
	units.flights.trail.connect(fx.trail_star)
	units.flights.gone.connect(fx.twinkle)
	buildings.smoke.connect(fx.smoke)
	buildings.gleamed.connect(fx.twinkle)
	buildings.dust.connect(func(at: Vector3) -> void: fx.puff(at, 7, FxLayer.DUST, 1.0, 0.9, 4.2))

	input = InputController.new()
	input.setup(self)
	add_child(input)
	sites = SiteView.new()
	sites.setup(self)
	add_child(sites)
	ranges = RangeView.new()
	ranges.setup(self)
	add_child(ranges)

	# The computer plays every gang that nobody sits at.
	level = AiLevels.parse(str(options.get("level", "")))
	var own := AiLevels.parse(str(options.get("bot", "")))
	for g in world.gangs:
		if options.has("bench") or options.has("clash") or options.has("tutorial"):
			break
		# In a shared match the server does that. Only to try one out may a
		# computer sit at this screen as well.
		if session != null and not (OS.is_debug_build() and g.id == local_gang and options.has("bot")):
			continue
		if g.id != local_gang or options.has("ai-both") or options.has("bot"):
			var ai := AiLevels.make(level if g.id != local_gang else own)
			ai.setup(g.id, world.match_seed)
			if not world.friends(g.id, local_gang):
				ai.spoke.connect(func(kind: String) -> void: opponent_spoke.emit(kind, g.id))
			ais.append(ai)
	if options.has("ai-both"):
		local_gang = -1
	if demo:
		input.enabled = false
		cam.enabled = false
	if world.fog and local_gang >= 0:
		units.side = local_gang
		fog = FogView.new()
		fog.setup(world, map, local_gang)
		add_child(fog)

	if session != null:
		# The first frame comes when the server knows that the yard stands.
		session.ready_to_play(world as NetWorld)
		LoadClock.mark("effects and view")
		return
	# The first step at once: it works out who holds and supplies what, so
	# that flags and display are right before the clock runs.
	_before_step()
	world.step()
	_show_events()
	LoadClock.mark("effects, view and first step")

	for side in 2:
		var what := ["hold", "hold2"][side] as String
		if options.has(what):
			HeadStart.give(world, side, str(options[what]))
	if options.has("tutorial"):
		lesson = Lesson.new()
		lesson.setup(world, local_gang)
		ais.append(lesson.partner)
	if options.has("parade"):
		_parade()
	if options.has("bench"):
		_bench(bench_kind(options))
	if options.has("dump-sun"):
		_dump_sun(String(options["dump-sun"]))


func _exit_tree() -> void:
	if nav != null:
		nav.free_rids()


# --- Running the rules -------------------------------------------------------------

func _process(delta: float) -> void:
	if session != null:
		_follow_server(delta)
		return
	_acc += delta
	var steps := 0
	while _acc >= SimDefs.TICK and steps < 6:
		_acc -= SimDefs.TICK
		_before_step()
		world.step()
		_show_events()
		steps += 1
	if steps >= 6:
		_acc = 0.0  # Fell behind: do not try to catch up.
	clock += delta
	units.alpha = clampf(_acc / SimDefs.TICK, 0.0, 1.0)
	units.now = clock


## Shows the frames of the server that are due.
func _follow_server(delta: float) -> void:
	var feed := session.feed
	if feed == null or feed.world != world:
		return
	var shared := world as NetWorld
	var due := feed.advance(delta)
	# Nobody has looked for a while: no show for what is long over, on to the
	# last frame, and from there as usual.
	var behind := feed.far_behind()
	var jumped := behind
	if behind:
		due = shared.waiting.size()
	for i in due:
		_before_step()
		world.step()
		jumped = jumped or shared.jumped
		if behind and i < due - 1:
			_tell_end()
		else:
			_show_events()
	if behind:
		feed.start_over()
	if due > 0:
		units.sync()
	if jumped:
		for s in world.sectors:
			buildings.refresh(s.id)
	clock += delta
	units.alpha = feed.alpha()
	units.now = clock


## The one thing nobody may miss.
func _tell_end() -> void:
	for e: Array in world.events:
		if int(e[0]) == SimWorld.EV_MATCH_END:
			match_ended.emit(int(e[1]), int(e[2]))


func _before_step() -> void:
	for ai in ais:
		ai.tick(world)


## The opponent as the display and the voices see it: the first gang after ours
## that is not on our side.
func rival() -> int:
	var me := maxi(local_gang, 0)
	var other := me
	for step in range(1, world.gangs.size()):
		other = (me + step) % world.gangs.size()
		if not world.friends(me, other):
			break
	return other


## Where to look to see a headquarters: between its flag and its building. If
## the flag were in the middle, the bar or the small map could hide the house.
func home_view(home: SimSector) -> Vector2:
	var house := map.sector_buildings[home.id]
	return (home.flag + Vector2(house.x, house.y)) * 0.5


# --- Orders of the person at this screen --------------------------------------------

func order_move(ids: PackedInt32Array, at: Vector2, attack_move: bool) -> void:
	world.cmd_move(local_gang, ids, at, attack_move)


func order_attack(ids: PackedInt32Array, target: int) -> void:
	world.cmd_attack(local_gang, ids, target)


func order_stop(ids: PackedInt32Array) -> void:
	world.cmd_stop(local_gang, ids)


func order_rally(at: Vector2, on: bool) -> void:
	world.cmd_set_rally(local_gang, at, on)


func order_ping(at: Vector2) -> void:
	world.cmd_ping(local_gang, at)


func order_build(kind: int) -> void:
	world.cmd_set_build(local_gang, kind)


func order_slot(slot: int, doctrine: int) -> void:
	world.cmd_set_slot(local_gang, slot, doctrine)


func order_site(kind: int, at: Vector2) -> void:
	world.cmd_place(local_gang, kind, at)


func order_site_off(at: Vector2) -> void:
	world.cmd_cancel_site(local_gang, at)


func order_ability(doctrine: int, at: Vector2 = Vector2.ZERO) -> void:
	world.cmd_ability(local_gang, doctrine, at)


func order_scrap(ids: PackedInt32Array) -> void:
	world.cmd_scrap(local_gang, ids)


## Everything that has happened in the last step, as far as the side at this
## screen gets to know of it. A server only sends that much (see NetCodec).
func _news() -> Array:
	if session != null or fog == null or fog.open:
		return world.events
	var before := _known
	_known = _seen
	_seen = before
	_seen.clear()
	for b in world.bodies:
		if world.sees_body(local_gang, b):
			_seen[b.id] = true
	return world.events.filter(func(e: Array) -> bool: return NetCodec.hears(world, local_gang, e, _seen, _known))


func _show_events() -> void:
	# The gang that throws everybody out of its yard in this step.
	var thrower := -1
	for e: Array in _news():
		sim_event.emit(e)
		match int(e[0]):
			SimWorld.EV_SPAWN:
				var b := world.body(int(e[1]))
				if b != null:
					units.add_body(b)
					fx.puff(_ground(b.pos) + Vector3(0, 0.4, 0), 5, FxLayer.DUST, 1.0)
			SimWorld.EV_FIRE:
				_show_fire(int(e[1]), int(e[2]), float(e[3]))
			SimWorld.EV_LOB:
				var thrower_view := units.view(int(e[1]))
				units.on_lob(int(e[1]), thrower_view.gang if thrower_view != null else 0, e[2], e[3], float(e[4]))
			SimWorld.EV_IMPACT:
				var spot: Vector2 = e[1]
				fx.splash(_ground(spot), float(e[2]))
				units.ring(spot, Color(1.0, 1.0, 1.0, 0.8), float(e[2]), 0.4)
				cam.shake(spot, 0.25)
			SimWorld.EV_HIT:
				var v := units.view(int(e[1]))
				if v != null:
					units.on_hit(v.id, int(e[4]))
					var by := units.view(int(e[3]))
					var at := units.middle(v.id, by.pos if by != null else v.pos)
					if int(e[4]) == SimWorld.HIT_GLANCED and by != null:
						fx.ricochet(units.front(v.id, by.pos), units.view_position(by.id))
					else:
						fx.impact(at, by != null and by.kind in [SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_MAGNETKRAN])
						if int(e[4]) == SimWorld.HIT_BRAKED:
							fx.puff(at - Vector3(0, 0.8, 0), 5, FxLayer.DUST, 0.9, 0.9, 3.2)
			SimWorld.EV_THROWN_OUT:
				thrower = int(e[1])
				var home := world.sectors[world.gangs[thrower].home_sector]
				buildings.on_thrown_out(home.id)
				fx.blast(_ground(home.flag))
				fx.confetti(buildings.flag_top(home.id) - Vector3(0, 2.5, 0), Palette.gang(thrower))
				units.cheer(thrower, home.flag, 60.0)
				cam.shake(home.flag)
			SimWorld.EV_DEFEATED:
				units.on_defeated(int(e[1]), e[2], WAVE if int(e[3]) == thrower and thrower >= 0 else 0.0)
			SimWorld.EV_CAPTURED:
				var sector := int(e[1])
				var new_owner := int(e[2])
				buildings.on_captured(sector)
				if new_owner >= 0:
					fx.confetti(buildings.flag_top(sector) - Vector3(0, 2.5, 0), Palette.gang(new_owner))
					units.cheer(new_owner, world.sectors[sector].flag, 16.0)
			SimWorld.EV_SIEGE:
				if bool(e[2]):
					buildings.shake(world.gangs[int(e[1])].home_sector, 1.6)
			SimWorld.EV_SUPPLY:
				buildings.refresh(int(e[1]))
			SimWorld.EV_BUILT:
				buildings.on_built(int(e[4]))
			SimWorld.EV_SITE:
				if int(e[4]) == SimWorld.SITE_PLANNED or int(e[1]) == local_gang:
					fx.puff(_ground(e[3]) + Vector3(0, 0.4, 0), 6, FxLayer.DUST, 1.1)
			SimWorld.EV_ABILITY:
				_show_ability(int(e[1]), int(e[2]), e[3])
			SimWorld.EV_MENDED:
				if units.view(int(e[1])) != null:
					fx.stars(units.view_position(int(e[1])) + Vector3(0, 1.4, 0), 1, 2.6, 0.42, MENDED)
			SimWorld.EV_SCRAPPED:
				_show_taken_down(int(e[1]))
			SimWorld.EV_ELIMINATED:
				var fallen := world.sectors[world.gangs[int(e[1])].home_sector]
				buildings.on_thrown_out(fallen.id)
				fx.blast(_ground(fallen.flag))
				cam.shake(fallen.flag)
			SimWorld.EV_MATCH_END:
				_lift_fog()
				match_ended.emit(int(e[1]), int(e[2]))
	if local_gang >= 0 and not world.gangs[local_gang].alive and world.phase != SimWorld.PHASE_ENDED:
		_look_on()
	if units.side >= 0 and session == null:
		units.sync()
	for g in world.gangs:
		var seconds := ceili(g.siege_left)
		if seconds != int(_counted.get(g.id, 0)):
			_counted[g.id] = seconds
			if seconds > 0 and seconds <= SIEGE_COUNT:
				buildings.shake(g.home_sector, 0.8 if seconds > 3 else 1.5)
				siege_counts.emit(g.id, seconds)


## A building falls into its parts, because its own gang took it down.
func _show_taken_down(id: int) -> void:
	var v := units.view(id)
	if v == null:
		return
	units.take_away(id)
	var along := Vector2.from_angle(v.body.facing).orthogonal()
	var pieces := 3 if v.body.half > 0.0 else 1
	for i in pieces:
		var at := v.pos + along * v.body.half * 0.66 * float(i - (pieces - 1) / 2)
		fx.crumble(_ground(at) + Vector3(0, 0.9, 0))


func _show_ability(gang: int, doctrine: int, at: Vector2) -> void:
	var color := Palette.gang(gang).lightened(0.35)
	match doctrine:
		SimDefs.DOCTRINE_SICHT:
			ranges.mark(map.sector_at(at), gang)
			for i in 3:
				units.ring(at, color, 9.0 + 7.0 * float(i), 0.7, 0.12 * float(i))
		SimDefs.DOCTRINE_TECHNIK:
			ranges.shock(at, gang)
			units.ring(at, Color(0.75, 0.95, 1.0), SimDefs.SHORT_RADIUS, 0.45)
			cam.shake(at, 0.5)
			var rng := RandomNumberGenerator.new()
			rng.seed = world.tick
			for i in 26:
				var p := at + Vector2.from_angle(rng.randf() * TAU) * SimDefs.SHORT_RADIUS * sqrt(rng.randf())
				fx.fumes(&"spark", _ground(p) + Vector3(0, rng.randf_range(0.2, 1.2), 0), Vector2.RIGHT)
			for b in world.bodies:
				if world.tick < b.stunned_until and units.view(b.id) != null:
					fx.zap(units.view_position(b.id) + Vector3(0, 1.2, 0))
		SimDefs.DOCTRINE_MOBIL:
			for b in world.bodies:
				if b.gang == gang and b.def.vehicle and units.view(b.id) != null:
					units.ring(b.pos, color, 3.4, 0.45)
					fx.puff(_ground(b.pos) + Vector3(0, 0.4, 0), 6, FxLayer.DUST, 1.1, 1.0, 3.5)


## The own gang is out. There is nothing left to command, and once nobody on
## its side is in the match any more, everything may be seen: a server sends
## it all then, too.
func _look_on() -> void:
	if not out:
		out = true
		input.stand_down()
		benched.emit()
	if fog != null and not fog.open and not partner_plays():
		_lift_fog()


## Whether somebody else on the side at this screen is still in the match.
func partner_plays() -> bool:
	return world.gangs.any(func(g: SimGang) -> bool:
		return g.alive and g.id != local_gang and world.friends(g.id, local_gang))


## Everybody may see what the others have.
func _lift_fog() -> void:
	if fog != null:
		fog.open = true
		units.side = -1


func _show_fire(attacker: int, target: int, flight: float) -> void:
	var a := units.view(attacker)
	if a == null:
		return
	var from := units.on_fire(attacker, target, flight)
	if flight <= 0.0 or a.machine != null:
		return
	var to := units.middle(target, a.pos)
	fx.shot(FxLayer.CAN if a.kind == SimDefs.UNIT_DOSENWERFER else FxLayer.STONE, from, to, target, flight)


## The others of a troop throw along: seen and heard, but without a hit of
## their own in the rules.
func _on_turn_to_throw(attacker: int, target: int, flight: float) -> void:
	var from := units.throw(attacker, target)
	fx.shot(FxLayer.STONE, from, units.middle(target, Vector2(from.x, from.z)), target, flight, true)
	thrown_along.emit(from)


func _on_landed(at: Vector3, target: int, from: Vector3) -> void:
	if glances_off(target, from):
		fx.ricochet(units.front(target, Vector2(from.x, from.z)), from)
	else:
		fx.touch(at)


## Whether a stone from there glances off this troop.
func glances_off(target: int, from: Vector3) -> bool:
	var b := world.body(target)
	return b != null and world.covered(b, Vector2(from.x, from.z))


func _on_figure_lost(at: Vector3, _gang: int) -> void:
	fx.stars(at + Vector3(0, 1.0, 0), 6, 8.0, 0.6)
	fx.puff(at, 3, FxLayer.DUST, 0.9)


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, map.height_at(p.x, p.y), p.y)


# --- Helpers for checks ---------------------------------------------------------------

## Saves the picture the shadows on the ground are read from.
func _dump_sun(path: String) -> void:
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := shadows.picture()
	img.save_png(path)
	print("sun picture saved: %s, %s" % [path, str(img.get_size())])


## Where the troops of a measuring run meet.
const BENCH_MEET := Vector2(0, 5)


## The heaviest load the game must carry, for measuring (see BenchMeter):
## two gangs get the troops of four full ones, meet in the middle and brawl
## without tiring. `mix` says of what kind: "masse" (carts and can throwers,
## the most troops), "rabauken" (the most figures) or "mix" (everything that
## can walk, roll or fly).
static func bench_kind(o: Dictionary) -> String:
	var kind := str(o.get("bench", ""))
	return kind if kind in ["rabauken", "mix"] else "masse"


func _bench(mix: String) -> void:
	var kinds: Array[int] = [SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_DOSENWERFER]
	if mix == "rabauken":
		kinds = [SimDefs.UNIT_RABAUKEN]
	elif mix == "mix":
		kinds = [
			SimDefs.UNIT_RABAUKEN, SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_BUGGY, SimDefs.UNIT_DOSENWERFER, SimDefs.UNIT_KATAPULT, SimDefs.UNIT_BLECHKARREN,
			SimDefs.UNIT_STOERSENDER, SimDefs.UNIT_DROHNE, SimDefs.UNIT_ROLLBRETT, SimDefs.UNIT_DOSENWERFER, SimDefs.UNIT_MAGNETKRAN,
		]
	var share := SimDefs.TROOP_CAP * 4.0 / float(world.gangs.size())
	for g in world.gangs:
		var n := 0
		while g.used_slots + SimDefs.unit(kinds[n % kinds.size()]).slots <= share + 0.001:
			var b: SimBody = world._spawn(g, kinds[n % kinds.size()], g.home_sector, n % 12, 12)
			units.add_body(b, false)
			n += 1
		var ids := PackedInt32Array()
		for b in world.bodies:
			if b.gang == g.id:
				b.hp = 100000.0
				ids.append(b.id)
		world.cmd_move(g.id, ids, BENCH_MEET, true)


## Two groups meet around a place, to see a fight: `1:3,0:3,24` are three
## build cycles of carts that go for three of Rabauken from 24 metres away.
## Everybody else stays at home.
func clash(text: String, at: Vector2) -> void:
	var parts := text.split(",", false)
	var apart := float(parts[2]) if parts.size() > 2 else 24.0
	for side in 2:
		var ahead := Vector2.RIGHT if side == 0 else Vector2.LEFT
		var kind := int(parts[side].get_slice(":", 0))
		var count := int(parts[side].get_slice(":", 1)) * SimDefs.unit(kind).batch
		var from := at - ahead * apart * 0.5
		var ids := PackedInt32Array()
		for spot in world._formation(from, count, 3.6, ahead.angle()):
			var b: SimBody = world._spawn(world.gangs[side], kind, world.gangs[side].home_sector, 0, 1)
			b.pos = world._on_ground(spot)
			b.prev_pos = b.pos
			b.anchor = b.pos
			b.facing = ahead.angle()
			units.add_body(b, false)
			ids.append(b.id)
		if side == 0:
			world.cmd_move(0, ids, at + ahead * apart * 0.5, true)


## So many troops of the first gang stand around the flag of the second one's
## headquarters and take it within a moment.
func storm(count: int) -> void:
	var home := world.sectors[world.gangs[1].home_sector]
	# Nobody is at home.
	for b in world.bodies:
		if b.gang == 1:
			b.pos = world._on_ground(home.flag * 0.4 + Vector2(0.0, 5.0 * float(b.id % 3)))
			b.prev_pos = b.pos
			b.anchor = b.pos
	var spots := world._formation(home.flag, count, 3.0, PI)
	var kinds := SimDefs.kinds_in_play()
	for i in count:
		var b: SimBody = world._spawn(world.gangs[0], kinds[i % kinds.size()], world.gangs[0].home_sector, 0, 1)
		b.pos = world._on_ground(spots[i])
		b.prev_pos = b.pos
		b.anchor = b.pos
		units.add_body(b, false)
	home.cap_gang = 0
	home.cap_progress = home.cap_needed - 1.5


## A gang has been driven back to its headquarters, and so many seconds are
## left until that costs a life.
func besiege(who: int, seconds: float) -> void:
	for s in world.sectors:
		if s.owner == who and s.home_of != who:
			s.owner = SimDefs.NEUTRAL
	world.gangs[who].been_out = true
	world.gangs[who].siege_left = seconds
	# Once the display is there to say it.
	sim_event.emit.call_deferred([SimWorld.EV_SIEGE, who, true])


## Puts troops of every kind next to each headquarters, to look at them.
func _parade() -> void:
	for g in world.gangs:
		var flag := world.sectors[g.home_sector].flag
		var inward := -signf(flag.x)
		for kind in range(1, SimDefs.UNIT_COUNT):
			for i in 2:
				var b: SimBody = world._spawn(g, kind, g.home_sector, 0, 1)
				b.pos = world._on_ground(flag + Vector2(inward * (float((kind - 1) % 5) * 7.0 - 8.0), float(i) * 6.0 + (4.0 if kind > 5 else -14.0)))
				b.prev_pos = b.pos
				b.anchor = b.pos
				b.facing = 0.0 if inward > 0.0 else PI
				if b.def.wall:
					b.half = 7.0
				units.add_body(b, false)
