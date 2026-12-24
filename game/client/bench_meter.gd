class_name BenchMeter
extends Node
## Measures how smoothly the heaviest load runs (option `bench`): the match
## scene fills the yard with the troops of four full gangs, this node times
## every frame of their brawl and prints the result.
##
## With `split` it also says where the time of a frame goes. For that it
## calls the frame work of every script itself, in the order of the tree, and
## stops the time of each call.

signal finished

## The troops walk to the middle and meet during this time. From then on
## all of them brawl, and the load stays the same.
const WARM_UP := 20.0
## A longer wait than this between two pictures means that the game was out
## of sight, not that it was slow.
const GAP := 1.0

var seconds := 20.0
var warm_up := WARM_UP
var label := ""
var scene: MatchScene
var split := false

## Pictures a second on average, known when it has finished.
var rate := 0.0

var _t := 0.0
var _last_usec := 0
var _frames := PackedFloat32Array()
var _work := PackedFloat32Array()
var _done := false
var _started := false

## Nodes whose frame work this node calls, and what to call them in the report.
var _driven: Array[Node] = []
var _driven_names: Array[String] = []
var _waiting: Array[Node] = []
## Name -> microseconds over the measured time.
var _cost: Dictionary = {}
var _own_usec := 0
var _steps := 0
var _step_usec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()
	if split:
		_adopt_tree(get_tree().root)
		get_tree().node_added.connect(func(n: Node) -> void: _waiting.append(n))


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := float(now - _last_usec) / 1000.0
	_last_usec = now
	if ms > GAP * 1000.0:
		return
	_t += ms / 1000.0
	var counting := _started and not _done
	if split:
		_drive(delta, counting)
	if _done or _t < warm_up:
		return
	if not _started:
		_started = true
		# The browser driver times the page's own work from this line on.
		print("bench start")
		return
	_frames.append(ms)
	# What the engine needed for the last frame, without waiting for the
	# screen. The engine renews this figure about once a second.
	_work.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if _t >= warm_up + seconds:
		_done = true
		_report()
		finished.emit()


## How much of it is over, from 0 to 1.
func part() -> float:
	return clampf(_t / (warm_up + seconds), 0.0, 1.0)


# --- Where the time goes ----------------------------------------------------------

func _adopt_tree(n: Node) -> void:
	_adopt(n)
	for c in n.get_children():
		_adopt_tree(c)


func _adopt(n: Node) -> void:
	if n == self or n is PerfLabel or _driven.has(n):
		return
	var script: Script = n.get_script()
	if script == null or not n.has_method(&"_process") or not n.is_processing():
		return
	n.set_process(false)
	_driven.append(n)
	var file := script.resource_path.get_file().get_basename()
	_driven_names.append(file if file != "" else String(n.name))


func _drive(delta: float, counting: bool) -> void:
	var begin := Time.get_ticks_usec()
	if not _waiting.is_empty():
		for n in _waiting:
			if is_instance_valid(n) and n.is_inside_tree():
				_adopt(n)
		_waiting.clear()
	for i in _driven.size():
		var n := _driven[i]
		if not is_instance_valid(n) or not n.is_inside_tree() or not n.can_process():
			continue
		var tick := scene.world.tick
		var t0 := Time.get_ticks_usec()
		n.call(&"_process", delta)
		var took := Time.get_ticks_usec() - t0
		if not counting:
			continue
		if n == scene and scene.world.tick != tick:
			# A frame in which the rules took a step: count that apart.
			_steps += scene.world.tick - tick
			_step_usec += took
		else:
			_cost[_driven_names[i]] = int(_cost.get(_driven_names[i], 0)) + took
	if counting:
		_own_usec += Time.get_ticks_usec() - begin


func _report() -> void:
	var n := _frames.size()
	var total := 0.0
	for ms in _frames:
		total += ms
	rate = float(n) * 1000.0 / total
	var sorted := _frames.duplicate()
	sorted.sort()
	var work := _work.duplicate()
	work.sort()
	# Frames that took more than twice the usual time: the stutters one sees.
	var long := 0
	for ms in _frames:
		if ms > sorted[n / 2] * 2.0 + 1.0:
			long += 1
	var bodies := scene.world.bodies.size()
	var figures := 0
	for b in scene.world.bodies:
		figures += b.def.figures
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var size := get_viewport().get_visible_rect().size
	print("bench %s: %d troops, %d figures, %dx%d, %d draws, %dk tris" % [label, bodies, figures, int(size.x), int(size.y), calls, prims / 1000])
	print("bench %s: %.1f fps on average over %.0f s, frame ms: median %.1f, 95%% %.1f, 99%% %.1f, worst %.1f, %d long frames, engine work per frame %.1f ms" % [
		label, rate, total / 1000.0,
		sorted[n / 2], sorted[mini(n - 1, n * 95 / 100)], sorted[mini(n - 1, n * 99 / 100)], sorted[n - 1],
		long, work[n / 2]])
	if split:
		_report_split(n, total)
	print("bench done")


func _report_split(frames: int, total_ms: float) -> void:
	var names: Array = _cost.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return int(_cost[a]) > int(_cost[b]))
	var parts: Array[String] = []
	var scripts_ms := float(_step_usec) / 1000.0
	for name: String in names:
		var ms := float(_cost[name]) / 1000.0
		scripts_ms += ms
		if ms / float(frames) >= 0.005:
			parts.append("%s %.2f" % [name, ms / float(frames)])
	print("bench split: ms per frame by script: %s" % ", ".join(parts))
	print("bench split: a step of the rules takes %.2f ms (%d steps, %.2f ms per frame); all scripts %.2f ms per frame; drawing and the rest %.2f ms per frame" % [
		float(_step_usec) / 1000.0 / float(maxi(_steps, 1)), _steps, float(_step_usec) / 1000.0 / float(frames),
		scripts_ms / float(frames), (total_ms - float(_own_usec) / 1000.0) / float(frames)])
