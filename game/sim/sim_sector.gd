class_name SimSector
extends RefCounted
## Runtime state of one sector and its flag.

var id: int = 0
## Doctrine id of the special building, or SimDefs.SECTOR_HOME.
var type: int = SimDefs.SECTOR_HOME
var flag: Vector2 = Vector2.ZERO
var spawn: Vector2 = Vector2.ZERO
var neighbors: PackedInt32Array = PackedInt32Array()
## Gang whose headquarters stands here, or SimDefs.NEUTRAL.
var home_of: int = SimDefs.NEUTRAL
var owner: int = SimDefs.NEUTRAL
## True while an unbroken chain of own sectors leads to the headquarters.
var supplied: bool = false
## Gang that is currently filling the capture bar, or SimDefs.NEUTRAL.
var cap_gang: int = SimDefs.NEUTRAL
## Seconds of capture progress collected by cap_gang.
var cap_progress: float = 0.0
## Seconds needed to take the flag.
var cap_needed: float = SimDefs.CAPTURE_SECONDS
## True while more than one gang stands in the flag area.
var contested: bool = false
