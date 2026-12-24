class_name LineupSwitch
extends TileSwitch
## Who plays against whom (see Lineup). Below each name stand the signs of
## the gangs, and a bar holds partners together.

const SIGN := 10.0
const STEP := 31.0
## More room between those who play against each other than between partners.
const APART := 7.0

## The gangs in the order they are drawn, the own one first (see Animals).
var animals := Animals.from(Animals.RACCOON):
	set(v):
		animals = v
		_names.queue_redraw()


func _init() -> void:
	super(Lineup.COUNT, 156.0)


func _title(which: int) -> String:
	return tr(Lineup.text(which))


func _picture(part: CanvasItem, which: int, at: Vector2, ink: float) -> void:
	var sides := Lineup.sides(which)
	var spots := PackedFloat32Array()
	var x := 0.0
	for i in sides.size():
		if i > 0:
			x += STEP + (APART if sides[i] != sides[i - 1] else -APART * 0.5)
		spots.append(x)
	for i in range(1, sides.size()):
		if sides[i] == sides[i - 1]:
			part.draw_line(at + Vector2(spots[i - 1] - x * 0.5, 0.0), at + Vector2(spots[i] - x * 0.5, 0.0), on_plate(UiKit.INK, ink), 9.0)
	for i in sides.size():
		var spot := at + Vector2(spots[i] - x * 0.5, 0.0)
		UiKit.shape(part, animals[i], spot, SIGN + 3.5, on_plate(UiKit.INK, ink))
		UiKit.shape(part, animals[i], spot, SIGN, on_plate(Palette.GANGS[animals[i]], ink))
