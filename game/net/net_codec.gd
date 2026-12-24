class_name NetCodec
extends RefCounted
## Turns what happens in a match into bytes and back. The server writes a
## frame after every step of the rules: the whole state that a gang may know
## and the events of that step. The browser writes orders.
##
## Everything that travels is listed in the tables below, one line for each
## field, event and order. Something new in the rules needs its line here;
## net_tests.gd says so when it is missing.

# --- Ways to write a value -----------------------------------------------------

const BOOL := 0
const U8 := 1
const I8 := 2
const U16 := 3
const I32 := 4
const REAL := 5
## A place or a direction, two numbers.
const PLACE := 6
## Rows of numbers, at most 255 of them.
const I8S := 7
const REALS := 8
## Numbers of troops.
const IDS := 9
## Places, at most 255 of them.
const PLACES := 10

# --- Kinds of messages, the first byte ---------------------------------------------

## From the server: a step of the match.
const FRAME := 1
## From the browser: an order, and the number of the last frame taken in.
const ORDER := 2
const SEEN := 3

# --- State: [field, way to write it] ---------------------------------------------

const WORLD: Array = [
	[&"tick", I32],
	[&"time", REAL],
	[&"phase", U8],
	[&"winner", I8],
	[&"end_reason", I8],
	[&"overtime_left", REAL],
	# Noise tells everybody where it is, though not who makes it.
	[&"jam_places", PLACES],
	[&"jam_teams", I8S],
	[&"jam_radii", REALS],
]
const BODY: Array = [
	[&"id", U16],
	[&"kind", U8],
	[&"gang", U8],
	[&"pos", PLACE],
	[&"facing", REAL],
	[&"hp", REAL],
	[&"target_id", U16],
	[&"moving", BOOL],
	[&"charging", BOOL],
	[&"gate", I8],
	[&"stunned_until", I32],
]
const SECTOR: Array = [
	[&"owner", I8],
	[&"supplied", BOOL],
	[&"cap_gang", I8],
	[&"cap_progress", REAL],
	[&"cap_needed", REAL],
	[&"contested", BOOL],
]
## What everybody may know about a gang ...
const GANG: Array = [
	[&"alive", BOOL],
	[&"supplied_count", U8],
	[&"owned_count", U8],
	[&"falls", U8],
	[&"siege_left", REAL],
	[&"slots", I8S],
	[&"slot_lock", REALS],
	[&"levels", I8S],
	# Its buggies spit fire then.
	[&"turbo_left", REAL],
]
## ... and what only its own side may.
const GANG_OWN: Array = [
	[&"build_kind", U8],
	[&"build_progress", REAL],
	[&"used_slots", REAL],
	[&"spawn_sector", I8S],
	[&"has_rally", BOOL],
	[&"rally", PLACE],
	[&"site_kinds", I8S],
	[&"site_places", PLACES],
	[&"ability_wait", REALS],
	[&"mark_sector", I8],
	[&"mark_left", REAL],
]

## Fields of the rules that stay on the server, that both sides know from the
## map and the start of the match, or that the browser works out by itself.
const NOT_SENT := {
	"SimWorld": [&"map", &"nav", &"rng", &"match_seed", &"hq_lives", &"build_seconds", &"gangs", &"sectors", &"bodies", &"events", &"doctrines", &"slot_count", &"fog", &"eyes"],
	"SimBody": [
		&"def", &"prev_pos", &"dead", &"order", &"order_pos", &"order_target", &"anchor", &"path", &"path_i",
		&"chasing", &"chase_goal", &"repath_tick", &"ignore_until", &"braked_until", &"reload", &"attack_tick",
		&"hit_tick", &"stuck", &"repaths", &"side", &"half", &"seen", &"shown_to", &"shown_until", &"jammed",
		&"blocked_by",
	],
	"SimSector": [&"id", &"type", &"flag", &"spawn", &"neighbors", &"home_of"],
	"SimGang": [&"id", &"team", &"home_sector", &"been_out", &"last_alarm_tick", &"ping_ticks", &"ping_next"],
}

# --- Events: who hears of them, and what they are made of ------------------------------

## Everybody.
const ALL := 0
## The side of the gang that is named first.
const SIDE := 1
## Whoever sees one of the troops named: the first value, or the first two.
const TROOP := 2
const TROOPS := 3
## Whoever sees one of the places named, or the troop if one comes first.
const SPOT := 4
## The side of the gang that is named first, and whoever sees the building of
## the sector named last.
const SECTOR_SPOT := 5

const EVENTS := {
	SimWorld.EV_SPAWN: [TROOP, U16],
	SimWorld.EV_FIRE: [TROOPS, U16, U16, REAL],
	SimWorld.EV_HIT: [TROOP, U16, REAL, U16, U8],
	SimWorld.EV_DEFEATED: [TROOP, U16, PLACE, I8],
	SimWorld.EV_CAPTURED: [ALL, U8, I8, I8],
	SimWorld.EV_SUPPLY: [ALL, U8, BOOL],
	SimWorld.EV_SLOT: [ALL, U8, U8, I8],
	SimWorld.EV_LEVEL: [ALL, U8, U8, U8, U8],
	SimWorld.EV_BUILT: [SECTOR_SPOT, U8, U8, U8, U8],
	SimWorld.EV_HQ_ALARM: [ALL, U8],
	SimWorld.EV_ELIMINATED: [ALL, U8, I8],
	SimWorld.EV_OVERTIME: [ALL],
	SimWorld.EV_MATCH_END: [ALL, I8, U8],
	SimWorld.EV_CAPTURE_STARTED: [ALL, U8, I8],
	SimWorld.EV_PING: [SIDE, U8, PLACE],
	SimWorld.EV_CHARGE: [TROOP, U16],
	SimWorld.EV_THROWN_OUT: [ALL, U8, I8, U8],
	SimWorld.EV_LOB: [SPOT, U16, PLACE, PLACE, REAL],
	SimWorld.EV_IMPACT: [SPOT, PLACE, REAL, I8],
	SimWorld.EV_SITE: [SIDE, U8, U8, PLACE, U8],
	SimWorld.EV_ABILITY: [ALL, U8, U8, PLACE],
	SimWorld.EV_MENDED: [TROOP, U16, REAL],
	SimWorld.EV_SCRAPPED: [TROOP, U16],
	SimWorld.EV_SIEGE: [ALL, U8, BOOL],
}

# --- Orders: the fields of each -------------------------------------------------------

const ORDERS := {
	SimWorld.CMD_MOVE: [["ids", IDS], ["pos", PLACE], ["am", BOOL]],
	SimWorld.CMD_ATTACK: [["ids", IDS], ["target", U16]],
	SimWorld.CMD_STOP: [["ids", IDS]],
	SimWorld.CMD_SET_BUILD: [["kind", U8]],
	SimWorld.CMD_SET_SLOT: [["slot", U8], ["doctrine", I8]],
	SimWorld.CMD_SET_SPAWN: [["doctrine", U8], ["sector", I8]],
	SimWorld.CMD_SET_RALLY: [["pos", PLACE], ["on", BOOL]],
	SimWorld.CMD_PING: [["pos", PLACE]],
	SimWorld.CMD_PLACE: [["kind", U8], ["pos", PLACE]],
	SimWorld.CMD_CANCEL_SITE: [["pos", PLACE]],
	SimWorld.CMD_ABILITY: [["doctrine", U8], ["pos", PLACE]],
	SimWorld.CMD_SCRAP: [["ids", IDS]],
}
## The longest order there is: all troops of a gang.
const LONGEST_ORDER := 2 + 1 + 255 * 2 + 16


static var _fingerprint := ""


## Changes whenever one of the tables does, or one of the yards, or what is
## said about rooms. A page from before an update of the server notices by it
## that it has to be loaded again.
static func fingerprint() -> String:
	if _fingerprint == "":
		var yards: Array[String] = []
		for name in NetProtocol.yards():
			yards.append(name + FileAccess.get_sha256("res://maps/%s.res" % name))
		_fingerprint = str([NetProtocol.TALK, WORLD, BODY, SECTOR, GANG, GANG_OWN, EVENTS, ORDERS, yards]).sha256_text().left(12)
	return _fingerprint


# --- Values ------------------------------------------------------------------------------

static func put_value(out: StreamPeerBuffer, way: int, value: Variant) -> void:
	match way:
		REAL:
			out.put_float(value)
		PLACE:
			var at: Vector2 = value
			out.put_float(at.x)
			out.put_float(at.y)
		U8:
			out.put_u8(value)
		BOOL:
			out.put_u8(1 if value else 0)
		U16:
			out.put_u16(value)
		I8:
			out.put_8(value)
		I32:
			out.put_32(value)
		I8S:
			out.put_u8(value.size())
			for n: int in value:
				out.put_8(n)
		REALS:
			out.put_u8(value.size())
			for n: float in value:
				out.put_float(n)
		IDS:
			out.put_u8(value.size())
			for n: int in value:
				out.put_u16(n)
		PLACES:
			out.put_u8(value.size())
			for at: Vector2 in value:
				out.put_float(at.x)
				out.put_float(at.y)


static func get_value(from: StreamPeerBuffer, way: int) -> Variant:
	match way:
		REAL:
			return from.get_float()
		PLACE:
			var x := from.get_float()
			return Vector2(x, from.get_float())
		U8:
			return from.get_u8()
		BOOL:
			return from.get_u8() != 0
		U16:
			return from.get_u16()
		I8:
			return from.get_8()
		I32:
			return from.get_32()
		I8S:
			var small := PackedInt32Array()
			for i in from.get_u8():
				small.append(from.get_8())
			return small
		REALS:
			var reals := PackedFloat32Array()
			for i in from.get_u8():
				reals.append(from.get_float())
			return reals
		PLACES:
			var places := PackedVector2Array()
			for i in from.get_u8():
				var x := from.get_float()
				places.append(Vector2(x, from.get_float()))
			return places
	var ids := PackedInt32Array()
	for i in from.get_u8():
		ids.append(from.get_u16())
	return ids


static func put_fields(out: StreamPeerBuffer, fields: Array, of: Object) -> void:
	for f: Array in fields:
		put_value(out, f[1], of.get(f[0]))


static func get_fields(from: StreamPeerBuffer, fields: Array, into: Object) -> void:
	for f: Array in fields:
		into.set(f[0], get_value(from, f[1]))


# --- Frames --------------------------------------------------------------------------------

## The state after a step and what happened in it, as the gang may know it.
## With `gang` -1 for somebody who only watches. `known` holds the numbers of
## the troops the last frame showed; it is brought up to date. `orders` is
## how many orders of whoever gets this the step has taken into account.
static func pack_frame(world: SimWorld, gang: int, known: Dictionary, orders: int = 0) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u8(FRAME)
	put_fields(out, WORLD, world)
	out.put_u16(orders)
	out.put_u8(world.gangs.size())
	for g in world.gangs:
		put_fields(out, GANG, g)
		var own := gang < 0 or world.friends(g.id, gang)
		out.put_u8(1 if own else 0)
		if own:
			put_fields(out, GANG_OWN, g)
	for s in world.sectors:
		put_fields(out, SECTOR, s)
	var seen := {}
	var shown: Array[SimBody] = []
	for b in world.bodies:
		if sees(world, gang, b):
			shown.append(b)
			seen[b.id] = true
	out.put_u16(shown.size())
	for b in shown:
		put_fields(out, BODY, b)
	var heard: Array = []
	for e: Array in world.events:
		if hears(world, gang, e, seen, known):
			heard.append(e)
	out.put_u16(heard.size())
	for e: Array in heard:
		var ways: Array = EVENTS[e[0]]
		out.put_u8(e[0])
		for i in range(1, ways.size()):
			put_value(out, ways[i], e[i])
	known.clear()
	known.merge(seen)
	return out.data_array


## Whether a gang sees a troop.
static func sees(world: SimWorld, gang: int, b: SimBody) -> bool:
	return gang < 0 or world.sees_body(gang, b)


## Whether a gang gets to know of an event. `seen` holds the numbers of the
## troops it sees now, `known` of those it saw one step ago.
static func hears(world: SimWorld, gang: int, e: Array, seen: Dictionary, known: Dictionary) -> bool:
	if gang < 0:
		return true
	match int(EVENTS[e[0]][0]):
		SIDE:
			return world.friends(int(e[1]), gang)
		TROOP:
			return seen.has(e[1]) or known.has(e[1])
		TROOPS:
			return seen.has(e[1]) or known.has(e[1]) or seen.has(e[2]) or known.has(e[2])
		SPOT:
			for v: Variant in e.slice(1):
				if v is Vector2 and world.sees(gang, v):
					return true
			return e[1] is int and (seen.has(e[1]) or known.has(e[1]))
		SECTOR_SPOT:
			return world.friends(int(e[1]), gang) or world.sees(gang, world.sectors[int(e[-1])].spawn)
	return true


static func is_kind(data: PackedByteArray, kind: int) -> bool:
	return not data.is_empty() and data[0] == kind


## The step a frame shows.
static func tick_of(frame: PackedByteArray) -> int:
	return frame.decode_s32(1)


# --- Orders ----------------------------------------------------------------------------------

static func pack_order(cmd: Dictionary) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u8(ORDER)
	out.put_u8(cmd["t"])
	for f: Array in ORDERS[cmd["t"]]:
		put_value(out, f[1], cmd[f[0]])
	return out.data_array


## Reads an order. Whoever sends it may send anything, so it is empty unless
## every bit of it is as it should be. It does not say whose order it is.
static func unpack_order(data: PackedByteArray) -> Dictionary:
	if data.size() < 2 or data.size() > LONGEST_ORDER or data[0] != ORDER or not ORDERS.has(int(data[1])):
		return {}
	var from := StreamPeerBuffer.new()
	from.data_array = data
	from.seek(2)
	var cmd := {"t": int(data[1])}
	for f: Array in ORDERS[cmd["t"]]:
		if from.get_available_bytes() < _least(f[1]):
			return {}
		if f[1] == IDS and from.get_available_bytes() < 1 + 2 * int(data[from.get_position()]):
			return {}
		var value: Variant = get_value(from, f[1])
		if value is Vector2 and not (value as Vector2).is_finite():
			return {}
		if value is float and not is_finite(value):
			return {}
		if f[1] == IDS:
			value = _once(value)
		cmd[f[0]] = value
	return cmd if from.get_available_bytes() == 0 else {}


static func pack_seen(tick: int) -> PackedByteArray:
	var out := PackedByteArray([SEEN, 0, 0, 0, 0])
	out.encode_s32(1, tick)
	return out


## The number of the frame, or -1 when this is nothing of the kind.
static func unpack_seen(data: PackedByteArray) -> int:
	return data.decode_s32(1) if data.size() == 5 and data[0] == SEEN else -1


## Bytes a value takes at least.
static func _least(way: int) -> int:
	match way:
		PLACE:
			return 8
		REAL, I32:
			return 4
		U16:
			return 2
	return 1


## The same numbers, each only once.
static func _once(ids: PackedInt32Array) -> PackedInt32Array:
	var met := {}
	var out := PackedInt32Array()
	for id in ids:
		if not met.has(id):
			met[id] = true
			out.append(id)
	return out
