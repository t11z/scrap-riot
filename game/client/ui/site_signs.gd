class_name SiteSigns
extends Control
## A hammer over every building that is only planned, with a ring that fills
## around the one that is being built. Under the mouse it turns into a cross
## while a place is looked for: a click takes that building off the plan.

const R := 19.0
const HIGH := 4.6

var scene: MatchScene


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(_delta: float) -> void:
	var on := scene.local_gang >= 0 and not scene.world.gangs[scene.local_gang].site_kinds.is_empty()
	if on or visible:
		visible = on
		queue_redraw()


func _draw() -> void:
	if scene.local_gang < 0:
		return
	var w := scene.world
	var g := w.gangs[scene.local_gang]
	var camera := scene.cam.camera
	for i in g.site_places.size():
		var p := g.site_places[i]
		var at3 := Vector3(p.x, scene.map.height_at(p.x, p.y) + HIGH, p.y)
		if camera.is_position_behind(at3):
			continue
		var at := camera.unproject_position(at3)
		var off := scene.sites.planned == i
		UiKit.disc(self, at, R, UiKit.RED if off else UiKit.PAPER, 3.5, 3.0)
		if i == 0 and not off:
			var part := clampf(g.build_progress / maxf(w.build_time(g), 0.01), 0.0, 1.0)
			draw_arc(at, R - 4.5, -PI * 0.5, -PI * 0.5 + TAU * part, 32, UiKit.YELLOW.darkened(0.08), 5.0, true)
		UiKit.icon(self, &"cross" if off else &"build", at, 9.5, Color.WHITE if off else UiKit.INK)
