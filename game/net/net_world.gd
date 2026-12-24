class_name NetWorld
extends SimWorld
## A match that runs on the server, as far as this screen knows it: the same
## state and the same events as in SimWorld, read from the server's frames
## (see NetCodec). One step() takes in one frame. Orders go to the server and
## troops obey once a frame says so. What concerns the headquarters alone is
## carried out here as well, so that a button answers at once.

## Takes every order, packed for the server. Set it for every new line, and
## leave it empty while there is none.
var send: Callable = Callable():
	set(value):
		send = value
		_heard = false
## Frames that have arrived and are not shown yet, the oldest first.
var waiting: Array[PackedByteArray] = []
## The last step() left some steps of the server out, because they never got
## here or nobody was looking: troops may stand somewhere else altogether.
var jumped: bool = false

## Orders sent so far, as the server counts them.
var _given: int = 0
## Those the server has not dealt with yet: [number, order, when it was given].
## Every frame is the server's word; the ones of AT_ONCE are carried out on
## top of it once more.
var _ahead: Array = []
## A frame has come over this line. Until then orders wait: the frame says
## which of them the server has dealt with.
var _heard := false

## Orders that only touch what NetCodec.GANG and GANG_OWN hold (and whom a
## short circuit stops). All of that comes anew with every frame, so nothing
## is left of an order the server does not accept.
const AT_ONCE: Array[int] = [CMD_SET_BUILD, CMD_SET_SLOT, CMD_SET_RALLY, CMD_PLACE, CMD_CANCEL_SITE, CMD_ABILITY]
## The number of an order that waits for a line.
const NOT_SENT := 1 << 30
## It does not wait for longer than this, or troops would run off for a click
## from long ago. A little later the computer steps in anyway.
const KEEP_MS := 4000
## A troop that is missing from this many frames glides on over the gap.
const GLIDE_TICKS := 3


## The match as the map lays it out. The troops come with the first frame.
func setup(p_map: SimMapData, p_nav: SimNav, p_seed: int, teams: PackedInt32Array = PackedInt32Array()) -> void:
	super(p_map, p_nav, p_seed, teams)
	bodies.clear()
	events.clear()
	_by_id.clear()
	waiting.clear()
	_ahead.clear()
	_given = 0
	_heard = false


func command(cmd: Dictionary) -> void:
	_ahead.append([NOT_SENT, cmd, Time.get_ticks_msec()])
	if _heard:
		_say(_ahead.back())
	if int(cmd["t"]) in AT_ONCE:
		_carry_out(cmd)


func _say(order: Array) -> void:
	_given += 1
	order[0] = _given
	send.call(NetCodec.pack_order(order[1]))


## The first frame on a new line. Whatever the server has not dealt with was
## lost with the old one, or never sent.
func _say_again(dealt_with: int) -> void:
	_heard = true
	_given = dealt_with
	var since := Time.get_ticks_msec() - KEEP_MS
	_ahead = _ahead.filter(func(a: Array) -> bool: return a[2] > since)
	for a: Array in _ahead:
		_say(a)


## Runs an order through the rules, on what is known here. The news of it
## comes from the server, to everybody at the same time.
func _carry_out(cmd: Dictionary) -> void:
	var news := events
	events = []
	super.command(cmd)
	_apply_commands()
	if _levels_dirty:
		_recompute_levels()
	events = news


func step() -> void:
	events.clear()
	jumped = false
	if waiting.is_empty():
		return
	_take_in(waiting.pop_front())


func _take_in(frame: PackedByteArray) -> void:
	var from := StreamPeerBuffer.new()
	from.data_array = frame
	from.seek(1)
	var before := tick
	NetCodec.get_fields(from, NetCodec.WORLD, self)
	jumped = tick - before > GLIDE_TICKS
	var dealt_with := from.get_u16()
	for i in from.get_u8():
		NetCodec.get_fields(from, NetCodec.GANG, gangs[i])
		if from.get_u8() != 0:
			NetCodec.get_fields(from, NetCodec.GANG_OWN, gangs[i])
	for s in sectors:
		NetCodec.get_fields(from, NetCodec.SECTOR, s)
	var shown: Array[SimBody] = []
	var by_id := {}
	for i in from.get_u16():
		# The number comes first and says whose fields these are.
		var id := from.get_u16()
		from.seek(from.get_position() - 2)
		var b: SimBody = _by_id.get(id)
		var fresh := b == null
		if fresh:
			b = SimBody.new()
		b.prev_pos = b.pos
		NetCodec.get_fields(from, NetCodec.BODY, b)
		if fresh:
			b.def = SimDefs.unit(b.kind)
			b.side = 1 << gangs[b.gang].team
			b.half = map.link_widths[b.gate] * 0.5 if b.gate >= 0 else 0.0
		if fresh or jumped:
			b.prev_pos = b.pos
		shown.append(b)
		by_id[id] = b
	bodies = shown
	_by_id = by_id
	SimSight.refresh_mirror(self)
	for i in from.get_u16():
		var e: Array = [from.get_u8()]
		var ways: Array = NetCodec.EVENTS[e[0]]
		for k in range(1, ways.size()):
			e.append(NetCodec.get_value(from, ways[k]))
		events.append(e)
	# From here on the server's word counts for the orders it has dealt with.
	_ahead = _ahead.filter(func(a: Array) -> bool: return a[0] > dealt_with)
	if send.is_valid() and not _heard:
		_say_again(dealt_with)
	for a: Array in _ahead:
		if int(a[1]["t"]) in AT_ONCE:
			_carry_out(a[1])
