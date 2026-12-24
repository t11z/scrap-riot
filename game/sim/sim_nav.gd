class_name SimNav
extends RefCounted
## Pathfinding for the simulation. Wraps a private NavigationServer3D map
## that holds the baked navigation mesh of the level. Queries are synchronous
## and need no scene tree, so the same code runs in the browser, on the
## headless server and in tests.
##
## The simulation is flat: positions are (x, z) and the mesh lies at height
## zero.

var _map: RID
var _region: RID
var _ready: bool = false


func setup(navmesh: NavigationMesh) -> void:
	free_rids()
	_map = NavigationServer3D.map_create()
	# The simulation queries its map in the same step it was set up in, and
	# must give the same answer on every run. So this private map and its
	# region synchronise on the calling thread instead of in the background.
	NavigationServer3D.map_set_use_async_iterations(_map, false)
	NavigationServer3D.map_set_up(_map, Vector3.UP)
	NavigationServer3D.map_set_cell_size(_map, navmesh.cell_size)
	NavigationServer3D.map_set_cell_height(_map, navmesh.cell_height)
	NavigationServer3D.map_set_active(_map, true)
	_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(_region, false)
	NavigationServer3D.region_set_transform(_region, Transform3D())
	NavigationServer3D.region_set_map(_region, _map)
	NavigationServer3D.region_set_navigation_mesh(_region, navmesh)
	NavigationServer3D.map_force_update(_map)
	_ready = NavigationServer3D.map_get_iteration_id(_map) > 0
	if not _ready:
		push_error("SimNav: navigation map did not synchronise")


func free_rids() -> void:
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
		_region = RID()
	if _map.is_valid():
		NavigationServer3D.free_rid(_map)
		_map = RID()
	_ready = false


func is_ready() -> bool:
	return _ready


## Corner points of the shortest walkable path, as (x, 0, z). The first
## point is the start. Empty when no path exists.
func find_path(from: Vector2, to: Vector2) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_map, Vector3(from.x, 0.0, from.y), Vector3(to.x, 0.0, to.y), true)


## Closest walkable point.
func snap(p: Vector2) -> Vector2:
	var s := NavigationServer3D.map_get_closest_point(_map, Vector3(p.x, 0.0, p.y))
	return Vector2(s.x, s.z)


## A flat rectangular navigation mesh, for tests and tools.
static func make_flat(size: Vector2) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.5
	nm.cell_height = 0.5
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	nm.vertices = PackedVector3Array([
		Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz),
	])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	return nm
