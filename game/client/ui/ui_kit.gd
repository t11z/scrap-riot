class_name UiKit
extends RefCounted
## The look of the interface: a sheet of stickers. Cream paper, thick dark
## outlines, hard drop shadows and the colours of the gangs. Everything the
## interface draws by hand goes through here, so it stays of one piece.

const INK := Color("2b2118")
const PAPER := Color("fff4dc")
const PAPER_SHADE := Color("ead9b4")
const RED := Color("e8493a")
const YELLOW := Color("ffcf3a")
const GREEN := Color("67c24a")
const STEEL := Color("9aa3ad")
const SHADOW := Color(0.11, 0.08, 0.05, 0.42)

## The display font (see assets/fonts/README.md). Without the file the
## engine's own font steps in.
const FONT_PATH := "res://assets/fonts/display.ttf"
## Its weight, from 300 (light) to 700 (bold).
const FONT_WEIGHT := 600

## The signs in a row, white: see building().
const BUILDINGS_PATH := "res://assets/ui/buildings.svg"
## Names for these signs, by type of sector, for `icon`.
const BUILDING_SIGNS: Array[StringName] = [&"press", &"garage", &"workshop", &"dish", &"fort", &"market", &"boards"]

static var _font: Font = null
static var _buildings: Texture2D = null
static var _theme: Theme = null
## Called with the name of a sound whenever a control wants to be heard:
## &"click", &"hover", &"deny", &"pick" (something to build), &"open" (a
## screen comes up). Set by whoever plays the sounds.
static var sound_hook: Callable = Callable()


static func sound(kind: StringName) -> void:
	if sound_hook.is_valid():
		sound_hook.call(kind)


static func font() -> Font:
	if _font == null:
		var face := FontVariation.new()
		if ResourceLoader.exists(FONT_PATH):
			face.base_font = load(FONT_PATH)
			face.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): FONT_WEIGHT}
		else:
			face.base_font = ThemeDB.fallback_font
			face.variation_embolden = 0.9
			face.spacing_glyph = 1
		_font = face
	return _font


## A rounded plate with an outline and a hard shadow below it.
static func sticker(bg: Color = PAPER, radius: int = 18, border: int = 4, shadow: int = 6) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	box.set_border_width_all(border)
	box.border_color = INK
	box.shadow_color = SHADOW
	box.shadow_size = 1 if shadow > 0 else 0
	box.shadow_offset = Vector2(0, shadow)
	box.anti_aliasing = true
	box.set_content_margin_all(14)
	return box


## The four faces of a text button in a colour: resting, under the
## pointer, pressed and switched off.
static func button_boxes(fill: Color) -> Array[StyleBoxFlat]:
	var normal := sticker(fill, 22, 4, 6)
	normal.content_margin_left = 30
	normal.content_margin_right = 30
	normal.content_margin_top = 12
	normal.content_margin_bottom = 14
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.35)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.12)
	pressed.shadow_offset = Vector2(0, 2)
	pressed.content_margin_top = 16
	pressed.content_margin_bottom = 10
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = PAPER_SHADE
	return [normal, hover, pressed, disabled]


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 24
	t.set_color(&"font_color", &"Label", INK)
	t.set_stylebox(&"panel", &"PanelContainer", sticker())

	var boxes := button_boxes(YELLOW)
	t.set_stylebox(&"normal", &"Button", boxes[0])
	t.set_stylebox(&"hover", &"Button", boxes[1])
	t.set_stylebox(&"pressed", &"Button", boxes[2])
	t.set_stylebox(&"disabled", &"Button", boxes[3])
	t.set_stylebox(&"focus", &"Button", StyleBoxEmpty.new())
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		t.set_color(state, &"Button", INK)
	t.set_color(&"font_disabled_color", &"Button", Color(INK, 0.45))
	t.set_font_size(&"font_size", &"Button", 30)

	var tip := sticker(PAPER, 12, 3, 4)
	tip.set_content_margin_all(10)
	t.set_stylebox(&"panel", &"TooltipPanel", tip)
	t.set_color(&"font_color", &"TooltipLabel", INK)
	t.set_font_size(&"font_size", &"TooltipLabel", 20)
	_theme = t
	return t


## A veil over the yard behind a screen: it leaves the middle visible and
## sinks into the dark at the rim.
static func shade(middle: float, rim: float) -> TextureRect:
	var fall := Gradient.new()
	fall.set_color(0, Color(0.09, 0.065, 0.045, middle))
	fall.set_color(1, Color(0.09, 0.065, 0.045, rim))
	var tex := GradientTexture2D.new()
	tex.gradient = fall
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.45)
	tex.fill_to = Vector2(1.05, 1.0)
	tex.width = 256
	tex.height = 144
	var veil := TextureRect.new()
	veil.texture = tex
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return veil


# --- Drawing --------------------------------------------------------------------

## A part of a control that is drawn on its own, by `painter`, which gets
## the part to draw on. What stands still is then not built anew just
## because something next to it moves: a part is moved, scaled or redrawn
## alone. Moving or scaling it costs no redraw, and it is not snapped to
## whole pixels as controls are, so it moves smoothly.
static func layer(parent: CanvasItem, painter: Callable) -> Node2D:
	var part := Node2D.new()
	part.draw.connect(painter.bind(part))
	parent.add_child(part)
	return part


## Text with an outline around a point. `align` says which point of the
## text lies on `at`: its left end, its middle or its right end. The text is
## centred on `at` from top to bottom.
static func text(ci: CanvasItem, at: Vector2, s: String, size: int, color: Color, outline: int = 6,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, outline_color: Color = INK) -> void:
	var f := font()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	var y := at.y + (f.get_ascent(size) - f.get_descent(size)) * 0.5
	if outline > 0:
		ci.draw_string_outline(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, outline_color)
	ci.draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func text_width(s: String, size: int) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## A filled circle with an outline and a hard shadow.
static func disc(ci: CanvasItem, at: Vector2, r: float, fill: Color, line: float = 4.0, shadow: float = 5.0) -> void:
	if shadow > 0.0:
		ci.draw_circle(at + Vector2(0, shadow), r + line * 0.5, SHADOW)
	ci.draw_circle(at, r + line * 0.5, INK)
	ci.draw_circle(at, r - line * 0.5, fill)


## A star with five points and an outline.
static func star(ci: CanvasItem, at: Vector2, r: float, turn: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 11:
		points.append(at + Vector2.from_angle(turn + TAU * float(i % 10) / 10.0) * (r if i % 2 == 0 else r * 0.48))
	ci.draw_polyline(points, INK, r * 0.42, true)
	points.remove_at(10)
	ci.draw_colored_polygon(points, color)


## Outline of a heart. `side` -1 or 1 gives only its left or its right half.
static func heart(at: Vector2, r: float, side: int = 0) -> PackedVector2Array:
	var points := PackedVector2Array()
	const STEPS := 28
	for i in STEPS + 1:
		var t := TAU * float(i) / float(STEPS)
		var p := Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) - 2.0) / 15.0
		if side == 0 and i == STEPS:
			break
		if side == 0 or (side > 0 and i <= STEPS / 2) or (side < 0 and i >= STEPS / 2):
			points.append(at + p * r)
	return points


## The shape that stands for a gang of the match, the same as on its flags.
static func symbol(ci: CanvasItem, gang: int, at: Vector2, r: float, color: Color) -> void:
	shape(ci, Animals.of(gang), at, r, color)


## The shape that belongs to an animal.
static func shape(ci: CanvasItem, animal: int, at: Vector2, r: float, color: Color) -> void:
	match animal:
		1:
			var d := r * 1.2
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0)]), color)
		2:
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r * 1.15), at + Vector2(r * 1.1, r * 0.8), at + Vector2(-r * 1.1, r * 0.8)]), color)
		3:
			ci.draw_rect(Rect2(at - Vector2(r, r) * 0.86, Vector2(r, r) * 1.72), color)
		_:
			ci.draw_circle(at, r, color)


## The sign of what stands in a sector: a house for a headquarters, jaws for
## a scrap press, a car, a spanner, a dish, a tower or a star. The same sign hangs
## over the building, lies on the small map and stands wherever else that
## building is meant.
static func building(ci: CanvasItem, type: int, at: Vector2, r: float, color: Color) -> void:
	if _buildings == null:
		_buildings = load(BUILDINGS_PATH)
	var cell := float(_buildings.get_height())
	ci.draw_texture_rect_region(_buildings, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0),
			Rect2(float(type + 1) * cell, 0.0, cell, cell), color)


## The same sign by a name, for whatever shows one of the signs of `icon`.
static func building_sign(type: int) -> StringName:
	return BUILDING_SIGNS[type]


## The sign of a building on a ground that says whose it is: the colour and
## the shape of the gang, or a dark disc as long as nobody holds it. All
## shapes leave as much room for the sign as a disc of radius `r`.
static func badge(ci: CanvasItem, type: int, gang: int, at: Vector2, r: float, color: Color) -> void:
	if gang < 0:
		ci.draw_circle(at, r, INK, true, -1.0, true)
		building(ci, type, at, r * 0.74, PAPER)
		return
	var line := maxf(2.0, roundf(r * 0.2))
	match Animals.of(gang):
		1:
			ci.draw_set_transform(at, PI * 0.25)
			ci.draw_style_box(_ground(color, r * 0.22, line), Rect2(-r * 0.92, -r * 0.92, r * 1.84, r * 1.84))
			ci.draw_set_transform(Vector2.ZERO)
		2:
			var tip := at + Vector2(0, -r * 1.62)
			var right := at + Vector2(r * 1.55, r * 0.92)
			var left := at + Vector2(-r * 1.55, r * 0.92)
			ci.draw_colored_polygon(PackedVector2Array([tip, right, left]), color)
			ci.draw_polyline(PackedVector2Array([tip, right, left, tip, right]), INK, line, true)
		3:
			ci.draw_style_box(_ground(color, r * 0.3, line), Rect2(at - Vector2(r, r) * 0.96, Vector2(r, r) * 1.92))
		_:
			ci.draw_circle(at, r, INK, true, -1.0, true)
			ci.draw_circle(at, r - line, color, true, -1.0, true)
	building(ci, type, at, r * 0.68, INK)


static func _ground(color: Color, round_by: float, line: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = INK
	box.set_border_width_all(int(line))
	box.set_corner_radius_all(int(round_by))
	box.anti_aliasing = true
	return box


## Only the line around a rectangle with round corners.
static func _frame(color: Color, round_by: float, line: float) -> StyleBoxFlat:
	var box := _ground(Color.TRANSPARENT, round_by, line)
	box.draw_center = false
	box.border_color = color
	return box


## A small drawn sign for a button, fitted into a circle of radius `r`.
static func icon(ci: CanvasItem, sign: StringName, at: Vector2, r: float, color: Color) -> void:
	var w := maxf(2.0, r * 0.2)
	if BUILDING_SIGNS.has(sign):
		building(ci, BUILDING_SIGNS.find(sign), at, r * 1.25, color)
		return
	match sign:
		&"attack":
			# A target: where to go and fight.
			ci.draw_arc(at, r * 0.62, 0.0, TAU, 28, color, w, true)
			ci.draw_circle(at, r * 0.2, color)
			for i in 4:
				var dir := Vector2.from_angle(float(i) * PI * 0.5)
				ci.draw_line(at + dir * r * 0.45, at + dir * r, color, w, true)
		&"stop":
			ci.draw_rect(Rect2(at - Vector2(r, r) * 0.6, Vector2(r, r) * 1.2), color)
		&"rally":
			ci.draw_line(at + Vector2(-r * 0.45, -r * 0.9), at + Vector2(-r * 0.45, r * 0.9), color, w, true)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-r * 0.4, -r * 0.9), at + Vector2(r * 0.8, -r * 0.45), at + Vector2(-r * 0.4, 0.0)]), color)
			ci.draw_line(at + Vector2(-r * 0.85, r * 0.9), at + Vector2(0.0, r * 0.9), color, w, true)
		&"all":
			# Three troops inside the corners of a frame.
			var e := r * 0.95
			var arm := r * 0.42
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var corner := at + Vector2(sx * e, sy * e)
					ci.draw_polyline(PackedVector2Array([corner - Vector2(sx * arm, 0), corner, corner - Vector2(0, sy * arm)]), color, w, true)
			for p: Vector2 in [Vector2(-0.38, 0.32), Vector2(0.38, 0.32), Vector2(0.0, -0.34)]:
				ci.draw_circle(at + p * r, r * 0.23, color)
		&"ping":
			# Hey, look here!
			text(ci, at + Vector2(0, -r * 0.05), "!", int(r * 2.1), color, 0)
			for side: float in [0.0, PI]:
				ci.draw_arc(at, r * 0.62, side - 0.7, side + 0.7, 10, color, w * 0.9, true)
				ci.draw_arc(at, r * 1.02, side - 0.6, side + 0.6, 12, color, w * 0.9, true)
		&"map":
			# A sheet with two folds.
			var sheet := PackedVector2Array()
			for p: Vector2 in [Vector2(-0.95, -0.55), Vector2(-0.32, -0.85), Vector2(0.32, -0.55), Vector2(0.95, -0.85),
					Vector2(0.95, 0.55), Vector2(0.32, 0.85), Vector2(-0.32, 0.55), Vector2(-0.95, 0.85), Vector2(-0.95, -0.55)]:
				sheet.append(at + p * r)
			ci.draw_polyline(sheet, color, w * 0.9, true)
			ci.draw_line(sheet[1], sheet[6], color, w * 0.8, true)
			ci.draw_line(sheet[2], sheet[5], color, w * 0.8, true)
		&"pause":
			ci.draw_rect(Rect2(at + Vector2(-r * 0.6, -r * 0.65), Vector2(r * 0.42, r * 1.3)), color)
			ci.draw_rect(Rect2(at + Vector2(r * 0.18, -r * 0.65), Vector2(r * 0.42, r * 1.3)), color)
		&"hourglass":
			for side: float in [-1.0, 1.0]:
				ci.draw_line(at + Vector2(-r * 0.72, side * r * 0.88), at + Vector2(r * 0.72, side * r * 0.88), color, w * 1.3, true)
				ci.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-r * 0.58, side * r * 0.82), at + Vector2(r * 0.58, side * r * 0.82)]), color)
		&"play":
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-r * 0.5, -r * 0.75), at + Vector2(r * 0.8, 0.0), at + Vector2(-r * 0.5, r * 0.75)]), color)
		&"sound", &"mute":
			ci.draw_colored_polygon(PackedVector2Array([
				at + Vector2(-r * 0.85, -r * 0.3), at + Vector2(-r * 0.4, -r * 0.3), at + Vector2(0.05 * r, -r * 0.75),
				at + Vector2(0.05 * r, r * 0.75), at + Vector2(-r * 0.4, r * 0.3), at + Vector2(-r * 0.85, r * 0.3)]), color)
			if sign == &"sound":
				ci.draw_arc(at + Vector2(r * 0.1, 0), r * 0.45, -0.9, 0.9, 10, color, w * 0.8, true)
				ci.draw_arc(at + Vector2(r * 0.1, 0), r * 0.8, -0.9, 0.9, 12, color, w * 0.8, true)
			else:
				ci.draw_line(at + Vector2(r * 0.3, -r * 0.4), at + Vector2(r * 0.95, r * 0.4), color, w, true)
				ci.draw_line(at + Vector2(r * 0.95, -r * 0.4), at + Vector2(r * 0.3, r * 0.4), color, w, true)
		&"note", &"note_off":
			# Two notes under one beam.
			var tops := PackedVector2Array()
			for foot: Vector2 in [Vector2(-0.52, 0.66), Vector2(0.52, 0.44)]:
				for side: float in [-0.10, 0.0, 0.10]:
					ci.draw_circle(at + (foot + Vector2(side, -side * 0.4)) * r, r * 0.27, color, true, -1.0, true)
				var top := foot + Vector2(0.28, -1.38)
				ci.draw_line(at + (foot + Vector2(0.28, -0.08)) * r, at + top * r, color, w * 0.85, true)
				tops.append(at + top * r)
			ci.draw_line(tops[0] + Vector2(-w * 0.42, r * 0.11), tops[1] + Vector2(w * 0.42, r * 0.11), color, r * 0.38, true)
			if sign == &"note_off":
				ci.draw_line(at + Vector2(-r, -r * 0.8), at + Vector2(r, r * 0.95), color, w, true)
		&"lock":
			ci.draw_arc(at + Vector2(0, -r * 0.2), r * 0.42, PI, TAU, 12, color, w, true)
			ci.draw_line(at + Vector2(-r * 0.42, -r * 0.2), at + Vector2(-r * 0.42, 0.1 * r), color, w)
			ci.draw_line(at + Vector2(r * 0.42, -r * 0.2), at + Vector2(r * 0.42, 0.1 * r), color, w)
			ci.draw_rect(Rect2(at + Vector2(-r * 0.7, -r * 0.05), Vector2(r * 1.4, r * 0.95)), color)
		&"crown":
			ci.draw_colored_polygon(PackedVector2Array([
				at + Vector2(-r, r * 0.6), at + Vector2(-r, -r * 0.5), at + Vector2(-r * 0.45, 0.0), at + Vector2(0, -r * 0.8),
				at + Vector2(r * 0.45, 0.0), at + Vector2(r, -r * 0.5), at + Vector2(r, r * 0.6)]), color)
		&"heart":
			ci.draw_colored_polygon(heart(at, r), color)
		&"nut", &"nut_empty":
			# A nut of a screw, with its hole left open.
			var corners := PackedVector2Array()
			for i in 7:
				corners.append(at + Vector2.from_angle(PI / 6.0 + TAU * float(i % 6) / 6.0) * r)
			if sign == &"nut":
				ci.draw_arc(at, r * 0.68, 0.0, TAU, 24, color, r * 0.44, true)
				ci.draw_polyline(corners, color, w * 1.3, true)
			else:
				ci.draw_polyline(corners, Color(color, color.a * 0.45), maxf(2.0, r * 0.16), true)
				ci.draw_arc(at, r * 0.42, 0.0, TAU, 20, Color(color, color.a * 0.45), maxf(1.5, r * 0.14), true)
		&"help":
			text(ci, at + Vector2(0, -r * 0.05), "?", int(r * 1.9), color, 0)
		&"restart":
			ci.draw_arc(at, r * 0.65, -PI * 0.35, PI * 1.25, 20, color, w, true)
			var tip := at + Vector2.from_angle(-PI * 0.35) * r * 0.65
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.45, -r * 0.1), tip + Vector2(r * 0.25, -r * 0.4), tip + Vector2(r * 0.1, r * 0.35)]), color)
		&"home":
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-r, 0.0), at + Vector2(0, -r * 0.9), at + Vector2(r, 0.0)]), color)
			ci.draw_rect(Rect2(at + Vector2(-r * 0.65, 0.0), Vector2(r * 1.3, r * 0.8)), color)
		&"mouse_left", &"mouse_right":
			# A mouse seen from above, with one of its buttons filled.
			var half := r * 0.72
			var top := -r * 1.05
			var body := Rect2(at + Vector2(-half, top), Vector2(half * 2.0, r * 2.1))
			var key := StyleBoxFlat.new()
			key.bg_color = color
			key.anti_aliasing = true
			if sign == &"mouse_left":
				key.corner_radius_top_left = int(half)
				ci.draw_style_box(key, Rect2(at + Vector2(-half, top), Vector2(half, r * 0.95)))
			else:
				key.corner_radius_top_right = int(half)
				ci.draw_style_box(key, Rect2(at + Vector2(0.0, top), Vector2(half, r * 0.95)))
			var shape := StyleBoxFlat.new()
			shape.bg_color = Color(0, 0, 0, 0)
			shape.set_border_width_all(int(w))
			shape.border_color = color
			shape.set_corner_radius_all(int(half))
			shape.anti_aliasing = true
			ci.draw_style_box(shape, body)
			ci.draw_line(at + Vector2(-half, top + r * 0.95), at + Vector2(half, top + r * 0.95), color, w * 0.8)
			ci.draw_line(at + Vector2(0, top), at + Vector2(0, top + r * 0.95), color, w * 0.8)
		&"link":
			# Two links of a chain.
			ci.draw_arc(at + Vector2(-r * 0.36, 0), r * 0.42, 0.0, TAU, 20, color, w, true)
			ci.draw_arc(at + Vector2(r * 0.36, 0), r * 0.42, 0.0, TAU, 20, color, w, true)
		&"build":
			# A hammer: the handle runs up to the right, the head sits across it.
			ci.draw_line(at + Vector2(-r * 0.75, r * 0.85), at + Vector2(r * 0.3, -r * 0.2), color, w * 1.2, true)
			ci.draw_set_transform(at + Vector2(r * 0.3, -r * 0.3), PI * 0.25, Vector2.ONE)
			ci.draw_rect(Rect2(Vector2(-r * 0.75, -r * 0.34), Vector2(r * 1.5, r * 0.68)), color)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		&"camera":
			# Four arrows: the view moves.
			for i in 4:
				var dir := Vector2.from_angle(float(i) * PI * 0.5)
				var side_dir := dir.orthogonal()
				ci.draw_line(at + dir * r * 0.15, at + dir * r * 0.65, color, w, true)
				ci.draw_colored_polygon(PackedVector2Array([at + dir * r, at + dir * r * 0.55 + side_dir * r * 0.32, at + dir * r * 0.55 - side_dir * r * 0.32]), color)
		&"keys":
			# A key of the keyboard.
			var cap := StyleBoxFlat.new()
			cap.bg_color = Color(0, 0, 0, 0)
			cap.set_border_width_all(int(w))
			cap.border_color = color
			cap.set_corner_radius_all(int(r * 0.3))
			cap.anti_aliasing = true
			ci.draw_style_box(cap, Rect2(at - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6))
			ci.draw_line(at + Vector2(-r * 0.35, r * 0.3), at + Vector2(r * 0.35, r * 0.3), color, w * 0.8, true)
		&"cross":
			ci.draw_line(at + Vector2(-r, -r) * 0.62, at + Vector2(r, r) * 0.62, color, w * 1.5, true)
			ci.draw_line(at + Vector2(-r, r) * 0.62, at + Vector2(r, -r) * 0.62, color, w * 1.5, true)
		&"dice":
			# A die that lies askew, with five eyes.
			var rim := PackedVector2Array()
			for i in 4:
				var turn := float(i) * PI * 0.5
				for k in 5:
					rim.append(at + (Vector2(0.52, 0.52).rotated(turn) + Vector2.from_angle(turn + PI * 0.125 * float(k)) * 0.36).rotated(-0.22) * r)
			rim.append(rim[0])
			ci.draw_polyline(rim, color, w, true)
			for p: Vector2 in [Vector2(-0.42, -0.42), Vector2(0.42, -0.42), Vector2.ZERO, Vector2(-0.42, 0.42), Vector2(0.42, 0.42)]:
				ci.draw_circle(at + p.rotated(-0.22) * r, r * 0.16, color, true, -1.0, true)
		&"sit":
			# A chair, seen from the side.
			ci.draw_line(at + Vector2(-r * 0.5, -r * 0.95), at + Vector2(-r * 0.5, r * 0.9), color, w * 1.2, true)
			ci.draw_line(at + Vector2(-r * 0.5, r * 0.1), at + Vector2(r * 0.6, r * 0.1), color, w * 1.5, true)
			ci.draw_line(at + Vector2(r * 0.52, r * 0.1), at + Vector2(r * 0.52, r * 0.9), color, w * 1.2, true)
		&"face":
			# Somebody who grins.
			ci.draw_arc(at, r * 0.92, 0.0, TAU, 32, color, w, true)
			for side: float in [-1.0, 1.0]:
				ci.draw_circle(at + Vector2(side * r * 0.34, -r * 0.24), r * 0.14, color, true, -1.0, true)
			ci.draw_arc(at + Vector2(0, -r * 0.02), r * 0.52, 0.25, PI - 0.25, 16, color, w, true)
		&"menu":
			for row: float in [-0.55, 0.0, 0.55]:
				ci.draw_line(at + Vector2(-r * 0.75, r * row), at + Vector2(r * 0.75, r * row), color, w * 1.3, true)
		&"copy":
			# Two sheets, one behind the other.
			ci.draw_style_box(_frame(color, r * 0.2, w), Rect2(at + Vector2(-r * 0.25, -r * 0.95), Vector2(r * 1.1, r * 1.3)))
			var sheet_line := _frame(color, r * 0.2, w)
			ci.draw_style_box(sheet_line, Rect2(at + Vector2(-r * 0.85, -r * 0.4), Vector2(r * 1.1, r * 1.3)))
		&"cable":
			# A plug that is out of its socket.
			for side: float in [-1.0, 1.0]:
				ci.draw_line(at + Vector2(side * r * 1.05, 0), at + Vector2(side * r * 0.72, 0), color, w, true)
				ci.draw_rect(Rect2(at + Vector2(side * r * 0.52 - r * 0.24, -r * 0.42), Vector2(r * 0.48, r * 0.84)), color)
			for y: float in [-0.2, 0.2]:
				ci.draw_line(at + Vector2(-r * 0.3, r * y), at + Vector2(-r * 0.06, r * y), color, w * 0.8, true)
		&"plus":
			ci.draw_line(at + Vector2(-r * 0.85, 0), at + Vector2(r * 0.85, 0), color, w * 2.0, true)
			ci.draw_line(at + Vector2(0, -r * 0.85), at + Vector2(0, r * 0.85), color, w * 2.0, true)
		&"double":
			text(ci, at + Vector2(0, -r * 0.05), "×2", int(r * 1.65), color, 0)
		&"turbo":
			# Two arrow heads one after the other, and the wind behind them.
			for k in 2:
				var x := -r * 0.18 + r * 0.62 * float(k)
				ci.draw_polyline(PackedVector2Array([at + Vector2(x - r * 0.36, -r * 0.7), at + Vector2(x + r * 0.34, 0), at + Vector2(x - r * 0.36, r * 0.7)]), color, w * 1.7, true)
			for y: float in [-0.42, 0.0, 0.42]:
				ci.draw_line(at + Vector2(-r * (1.0 if y == 0.0 else 0.95), r * y), at + Vector2(-r * (0.45 if y == 0.0 else 0.72), r * y), color, w * 0.9, true)
		&"bolt":
			ci.draw_colored_polygon(PackedVector2Array([
				at + Vector2(r * 0.34, -r), at + Vector2(-r * 0.62, r * 0.16), at + Vector2(-r * 0.06, r * 0.16),
				at + Vector2(-r * 0.34, r), at + Vector2(r * 0.62, -r * 0.24), at + Vector2(r * 0.08, -r * 0.24)]), color)
		&"eye":
			var lids := PackedVector2Array()
			for k in 25:
				var turn := TAU * float(k) / 24.0
				lids.append(at + Vector2(cos(turn) * r, sin(turn) * r * (0.62 - 0.26 * absf(cos(turn)))))
			ci.draw_polyline(lids, color, w * 1.1, true)
			ci.draw_circle(at, r * 0.32, color, true, -1.0, true)
		&"patch":
			# Two strips of plaster, one across the other.
			for turn: float in [PI * 0.25, -PI * 0.25]:
				ci.draw_set_transform(at, turn)
				var strip := StyleBoxFlat.new()
				strip.bg_color = color
				strip.set_corner_radius_all(int(r * 0.34))
				strip.anti_aliasing = true
				ci.draw_style_box(strip, Rect2(-r * 1.05, -r * 0.34, r * 2.1, r * 0.68))
			ci.draw_set_transform(at, PI * 0.25)
			for p: Vector2 in [Vector2(-0.14, -0.14), Vector2(0.14, -0.14), Vector2(-0.14, 0.14), Vector2(0.14, 0.14)]:
				ci.draw_circle(p * r, r * 0.085, PAPER, true, -1.0, true)
			ci.draw_set_transform(Vector2.ZERO)
		&"swap":
			# Two arrows that chase each other round.
			for k in 2:
				var from := PI * float(k) - 0.35
				ci.draw_arc(at, r * 0.68, from, from + PI * 0.72, 14, color, w * 1.1, true)
				var tip := at + Vector2.from_angle(from + PI * 0.80) * r * 0.68
				var ahead := Vector2.from_angle(from + PI * 0.80 + PI * 0.5)
				ci.draw_colored_polygon(PackedVector2Array([tip + ahead * r * 0.42, tip - ahead * r * 0.12 + ahead.orthogonal() * r * 0.36, tip - ahead * r * 0.12 - ahead.orthogonal() * r * 0.36]), color)
		&"scrap":
			# A bin.
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-r * 0.62, -r * 0.38), at + Vector2(r * 0.62, -r * 0.38), at + Vector2(r * 0.46, r * 0.95), at + Vector2(-r * 0.46, r * 0.95)]), color)
			ci.draw_line(at + Vector2(-r * 0.85, -r * 0.62), at + Vector2(r * 0.85, -r * 0.62), color, w * 1.2, true)
			ci.draw_arc(at + Vector2(0, -r * 0.66), r * 0.26, PI, TAU, 8, color, w, true)
			for x: float in [-0.2, 0.2]:
				ci.draw_line(at + Vector2(r * x, -r * 0.12), at + Vector2(r * x * 0.85, r * 0.7), PAPER, w * 0.6, true)
		&"up", &"down":
			var way := -1.0 if sign == &"up" else 1.0
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, r * 0.85 * way), at + Vector2(-r * 0.8, -r * 0.5 * way), at + Vector2(r * 0.8, -r * 0.5 * way)]), color)
		&"goal":
			# A cup for the winner.
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-r * 0.6, -r * 0.8), at + Vector2(r * 0.6, -r * 0.8), at + Vector2(r * 0.32, r * 0.1), at + Vector2(-r * 0.32, r * 0.1)]), color)
			ci.draw_arc(at + Vector2(-r * 0.62, -r * 0.45), r * 0.3, PI * 0.5, PI * 1.5, 10, color, w * 0.8, true)
			ci.draw_arc(at + Vector2(r * 0.62, -r * 0.45), r * 0.3, -PI * 0.5, PI * 0.5, 10, color, w * 0.8, true)
			ci.draw_line(at + Vector2(0, 0.1 * r), at + Vector2(0, r * 0.6), color, w, true)
			ci.draw_line(at + Vector2(-r * 0.45, r * 0.75), at + Vector2(r * 0.45, r * 0.75), color, w * 1.2, true)
