class_name SimUnitDef
extends RefCounted
## Static description of one unit kind. Pure data, shared by all bodies of
## that kind. Values come from the game design doc; tune them there first.

var kind: int = 0
## Translation key of the display name.
var name_key: StringName = &""
## Doctrine that unlocks the unit, or SimDefs.DOCTRINE_NONE for the base troop.
var doctrine: int = -1
## Doctrine level required to build it.
var level: int = 0
var hp: float = 100.0
## World units per second. 0 makes the unit a stationary structure.
var speed: float = 6.0
## Weapon range, measured hull to hull.
var weapon_range: float = 10.0
var min_range: float = 0.0
var damage: float = 10.0
## Seconds between shots.
var cooldown: float = 1.0
## Splash radius around the impact point, 0 for single target.
var splash: float = 0.0
## So many troops a splash hits in full. If more stand there, they share
## what these would have got, so that a battery of siege weapons does not
## grow ever stronger with the crowd in front of it. 0: no limit.
var crowd: float = 0.0
## Fixed flight time in seconds for lobbed shots that land where the target
## stood when fired. 0 means the shot tracks its target.
var flight: float = 0.0
## Speed of tracking shots in units per second. 0 means an instant hit (melee).
var shot_speed: float = 0.0
## Siege weapons must stand still to fire.
var setup: bool = false
## Troop cap slots one body occupies.
var slots: float = 1.0
## Bodies produced per build cycle.
var batch: int = 1
## Flag capture speed multiplier, 0 if the unit cannot capture.
var capture: float = 1.0
var structure: bool = false
## Light bodies take extra damage from turrets and less from heavy claws.
var light: bool = false
var vs_structure: float = 1.0
var vs_light: float = 1.0
## Its shots are small and hard: they glance off a plate.
var glances: bool = false
## Part of the damage of such a shot that the front of this body shrugs
## off, 0 to 1.
var plate: float = 0.0
## Within this distance of its target the body charges, hull to hull. It
## then also goes for whoever stands in its way on a plain walk. 0: never.
var charge: float = 0.0
var charge_speed: float = 0.0
## Seconds for which a hit of this kind takes the run out of a charge.
var brakes: float = 0.0
## Runs on wheels: a hostile wall of tyres stops it, and a turbo speeds it up.
## Everybody else climbs over a wall.
var vehicle: bool = false
## Flies over everything that stands in the yard. Only shots reach it.
var flies: bool = false
## Closes the whole passage it stands in.
var wall: bool = false
## Needs current, or is a building: a short circuit puts it out of action.
var machine: bool = false
## Made for buildings: goes for them by itself, walls included.
var siege: bool = false
## Within this distance hostile troops see and shoot less far. 0: no jammer.
var jam: float = 0.0
## How far it sees.
var sight: float = 22.0
## Build cycles that one batch takes. A troop slot costs about a cycle.
var cycles: int = 1
## Collision radius of the body.
var radius: float = 1.5
## How far an idle body looks for enemies, measured hull to hull.
var acquire: float = 14.0
## Kinds of troops this one beats at equal cost. It follows from the values
## above and changes nothing in a fight: it is there to be shown.
var strong: Array[int] = []
## Kinds it makes life hard for without beating them by itself.
var hampers: Array[int] = []
## Number of figures the view shows for one body. They share one health pool.
var figures: int = 1


## Another value under its name, for tools that try values out.
func change(what: String, text: String) -> bool:
	var old: Variant = get(what)
	if old == null:
		return false
	set(what, (text == "true") if old is bool else float(text))
	return true


func is_melee() -> bool:
	return weapon_range <= 2.0
