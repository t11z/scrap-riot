class_name SimBody
extends RefCounted
## One body on the field. A troop is one body; the view may draw it as
## several figures that share its health.

var id: int = 0
var kind: int = 0
var gang: int = 0
## The bit of its team, as in `seen`.
var side: int = 1
var def: SimUnitDef = null

## Position on the ground plane (x, z). The view reads the height from the map.
var pos: Vector2 = Vector2.ZERO
## Position before the current step, for interpolation in the view.
var prev_pos: Vector2 = Vector2.ZERO
## Heading in radians, 0 looks along +x, positive turns towards +z.
var facing: float = 0.0

var hp: float = 100.0
var dead: bool = false

var order: int = 0
var order_pos: Vector2 = Vector2.ZERO
var order_target: int = 0
## Place an idle body guards and returns to after a chase.
var anchor: Vector2 = Vector2.ZERO

var path: PackedVector3Array = PackedVector3Array()
var path_i: int = 0
## True while the current path follows an enemy instead of an order.
var chasing: bool = false
var chase_goal: Vector2 = Vector2.ZERO
var repath_tick: int = 0
## Tick until which the body ignores new targets, set after a leash break.
var ignore_until: int = 0

## On the last metres before its target, at full tilt (see SimUnitDef.charge).
var charging: bool = false
## A hit has taken its run away until this step (see SimUnitDef.brakes).
var braked_until: int = 0

var target_id: int = 0
## Steps until the weapon is ready again.
var reload: int = 0

## Half the length of a wall, across the passage it closes. A wall looks
## through its passage. 0 for everybody else.
var half: float = 0.0
## The passage a wall closes, as an index into the gates of the map, or -1.
var gate: int = -1

## Teams that see this body right now, one bit each (see SimSight).
var seen: int = 0
## Whom its shots have given it away to, one bit for each team, and until when.
var shown_to: int = 0
var shown_until: int = 0
## Within reach of a hostile jammer.
var jammed: bool = false
## A short circuit keeps it from doing anything until this step.
var stunned_until: int = 0
## The hostile wall that stopped it in the last step, or 0.
var blocked_by: int = 0

## Animation hints for the view.
var moving: bool = false
var attack_tick: int = -1000
var hit_tick: int = -1000

var stuck: int = 0
var repaths: int = 0
