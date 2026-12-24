class_name NetFeed
extends RefCounted
## Decides when a frame from the server is shown. The server makes one every
## tenth of a second, but the line delivers them now early, now late. So a
## frame rests here for a moment before its turn, just long enough that the
## next one is nearly always there in time. When frames rest longer than
## they need to, time runs a little faster until they do not, and the other
## way round.

## How long the shortest rest of the last few seconds should be. It grows
## when a frame came too late and shrinks again while none does.
const LEAST_REST := 0.03
const MOST_REST := 0.3
const LATE := 0.05
## Without a frame for so long it was no hiccup of the line: the match had
## not begun, or the line was gone.
const PAUSE := 1.5
const EASE_PER_SECOND := 0.008
## Frames the shortest rest is taken from: three seconds.
const WINDOW := 30
## How much faster or slower than usual time may run.
const SLOWEST := 0.94
const FASTEST := 1.12
## With more frames waiting than this there is no point in showing them all,
## as after a while in another tab.
const TOO_MANY := 12

var world: NetWorld = null
## Seconds without a new frame that have been waited through, just now and in
## all.
var starved: float = 0.0
var stood_still: float = 0.0
## The step of the last frame that arrived.
var newest: int = -1

var _arrivals: Array[float] = []
var _rests: Array[float] = []
var _rest := 0.06
var _acc := 0.0
var _clock := 0.0


func _init(p_world: NetWorld) -> void:
	world = p_world


func arrived(frame: PackedByteArray) -> void:
	newest = NetCodec.tick_of(frame)
	world.waiting.append(frame)
	_arrivals.append(_clock)


## Lets time pass. Returns how many frames are due now: call world.step()
## that often.
func advance(delta: float) -> int:
	_clock += delta
	_acc += delta * _pace()
	_rest = maxf(LEAST_REST, _rest - EASE_PER_SECOND * delta)
	var due := 0
	while _acc >= SimDefs.TICK and due < _arrivals.size():
		_acc -= SimDefs.TICK
		_rests.append(_clock - _arrivals[due])
		due += 1
	_arrivals = _arrivals.slice(due)
	if _rests.size() > WINDOW:
		_rests = _rests.slice(_rests.size() - WINDOW)
	if due > 0:
		if starved > 0.0:
			# This one came too late. Rests from before say nothing any more.
			if starved < PAUSE:
				_rest = minf(MOST_REST, _rest + minf(LATE, starved))
				stood_still += starved
			_rests.clear()
		starved = 0.0
	if _acc >= SimDefs.TICK:
		# Its turn, but not here yet: everything stands still until it is.
		starved += _acc - SimDefs.TICK
		_acc = SimDefs.TICK
	return due


## Part of the running step that has passed, 0 to 1.
func alpha() -> float:
	return clampf(_acc / SimDefs.TICK, 0.0, 1.0)


## Whether so much has piled up that it is better left out.
func far_behind() -> bool:
	return world.waiting.size() > TOO_MANY


## Forgets what has been measured, after a jump or at the start.
func start_over() -> void:
	_arrivals.clear()
	for i in world.waiting.size():
		_arrivals.append(_clock)
	_rests.clear()
	_acc = 0.0
	starved = 0.0


func _pace() -> float:
	if _rests.size() < 5:
		return 1.0
	var shortest: float = _rests.min()
	return clampf(1.0 + (shortest - _rest) * 1.5, SLOWEST, FASTEST)
