class_name SizeSwitch
extends TileSwitch
## How much of the rules to play with (see RiotSize). Below each name are the
## signs of the buildings that have something to give in it.

const SIGN := 12.5
const STEP := 33.0


func _init() -> void:
	super(RiotSize.COUNT, 270.0)
	shown = RiotSize.BIG


func _title(which: int) -> String:
	return tr(RiotSize.text(which))


func _picture(part: CanvasItem, which: int, at: Vector2, ink: float) -> void:
	var signs := RiotSize.doctrines(which)
	for i in signs.size():
		var spot := at + Vector2((float(i) - float(signs.size() - 1) * 0.5) * STEP, 0.0)
		part.draw_circle(spot, SIGN, on_plate(UiKit.INK, ink), true, -1.0, true)
		UiKit.building(part, signs[i], spot, SIGN * 0.74, UiKit.PAPER)
