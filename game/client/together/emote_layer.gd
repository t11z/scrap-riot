class_name EmoteLayer
extends Control
## The stickers that were sent, each in a bubble at the place of who sent
## it. Lies over everything else, so that they are seen at the end of a
## match as well.

const LIFE := 2.8
const SIDE := 148.0


class Bubble:
	extends Node2D

	var seat := 0
	## The gang that is played there, one of Animals.
	var animal := 0
	var id := 0
	## How far the bubble hangs to the side of its tip.
	var lean := 0.0
	var age := 0.0

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _process(delta: float) -> void:
		age += delta
		if age >= LIFE:
			queue_free()
			return
		var come := clampf(age / 0.24, 0.0, 1.0)
		var go := clampf((LIFE - age) / 0.22, 0.0, 1.0)
		scale = Vector2.ONE * maxf((0.4 + 0.6 * come + 0.35 * sin(come * PI)) * go, 0.001)
		rotation = 0.09 * sin(age * 7.5) * clampf(1.9 - age, 0.0, 1.0)

	func _draw() -> void:
		var middle := Vector2(lean, SIDE * 0.5 + 16.0)
		var foot := Vector2(lean * 0.55, 0.0)
		var color := Palette.GANGS[animal]
		draw_colored_polygon(PackedVector2Array([Vector2(0, -4), foot + Vector2(-24, 38), foot + Vector2(24, 38)]), UiKit.INK)
		UiKit.disc(self, middle, SIDE * 0.5, color.lightened(0.25), 5.0, 6.0)
		draw_colored_polygon(PackedVector2Array([Vector2(signf(lean) * 2.0, 5), foot + Vector2(-16, 37), foot + Vector2(16, 37)]), color.lightened(0.25))
		EmoteArt.draw(self, animal, id, middle + Vector2(0, -1), SIDE * 1.04)
		var word := tr(EmoteArt.key(id))
		UiKit.text(self, middle + Vector2(0, SIDE * 0.5 + 8.0), word, 30, Color.WHITE, 10)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The screen has changed: nobody sits where the stickers point to.
func clear() -> void:
	for old in get_children():
		old.queue_free()


## `at` is where the tip of the bubble points to; it hangs below that, and
## `lean` to the side.
func show_emote(seat: int, animal: int, id: int, at: Vector2, lean: float = 0.0) -> void:
	for old in get_children():
		if (old as Bubble).seat == seat:
			old.queue_free()
	var b := Bubble.new()
	b.seat = seat
	b.animal = animal
	b.id = id
	b.lean = lean
	b.position = Vector2(clampf(at.x, SIDE * 0.6, size.x - SIDE * 0.6), at.y)
	b.scale = Vector2.ONE * 0.001
	add_child(b)
