class_name LoadClock
## Says how long each part of getting a match on screen took, and how much of
## the graphics card's memory pictures and shapes take up after it
## (--load-times).

static var on := false
static var _last := 0


## Starts counting anew.
static func begin() -> void:
	_last = Time.get_ticks_usec()


## Prints the time since the last mark under the name `what`.
static func mark(what: String) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	print("load: %s %.0f ms (%.0f and %.0f MB)" % [what, float(now - _last) / 1000.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1e6])
	_last = now
