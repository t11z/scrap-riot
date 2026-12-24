class_name SimGang
extends RefCounted
## Runtime state of one gang: doctrine slots and production.

var id: int = 0
## Gangs of the same team are on one side (see SimWorld.friends). Without
## teams every gang has a number of its own.
var team: int = 0
var alive: bool = true
var home_sector: int = 0
## Doctrine per headquarters slot, SimDefs.DOCTRINE_NONE when empty.
var slots: PackedInt32Array = PackedInt32Array([-1, -1])
## Seconds until a freshly switched slot delivers again.
var slot_lock: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
## Current level per doctrine, 0 when not slotted, locked or without sectors.
var levels: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0])
## Unit kind the headquarters builds next. The choice repeats until changed.
var build_kind: int = SimDefs.UNIT_RABAUKEN
## Seconds of the running build cycle. Holds at full while the troop cap is hit.
var build_progress: float = 0.0
## Troop cap slots in use.
var used_slots: float = 0.0
## Chosen spawn sector per doctrine, -1 for the headquarters.
var spawn_sector: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1, -1])
## Buildings that are planned, the next one first: their kinds and places. The
## headquarters builds them before it goes on with troops.
var site_kinds: PackedInt32Array = PackedInt32Array()
var site_places: PackedVector2Array = PackedVector2Array()
## Seconds until the ability of each doctrine is ready again.
var ability_wait: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
## Seconds for which the turbo still runs.
var turbo_left: float = 0.0
## Sector that is marked and lies open to the gang, or -1, and for how long.
var mark_sector: int = -1
var mark_left: float = 0.0
var has_rally: bool = false
var rally: Vector2 = Vector2.ZERO
## Sectors held and supplied. Decides a match that runs out of time.
var supplied_count: int = 0
var owned_count: int = 0
## Lives its headquarters has lost, by being overrun or by a siege (see
## SimDefs.HQ_LIVES).
var falls: int = 0
## Has held more than its headquarters at some time, or overrun another one.
var been_out: bool = false
## Seconds until a siege costs a life, or 0 while there is none.
var siege_left: float = 0.0
## Tick of the last headquarters alarm, to keep the alarm from repeating.
var last_alarm_tick: int = -1000
## Ticks of the last places pointed at, the oldest at `ping_next`.
var ping_ticks: PackedInt32Array = PackedInt32Array()
var ping_next: int = 0


func _init() -> void:
	ping_ticks.resize(SimDefs.PINGS_AT_ONCE)
	ping_ticks.fill(-1000)
