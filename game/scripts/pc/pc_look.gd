class_name PcLook
extends RefCounted
## Helios OS's look: a late-90s desktop made our own, in Sol's tokens only.
## Grey-teal bevelled frames (face SUB, light edge TEXT, shadow DIM and BG),
## a dark teal title bar, chunky square buttons, a sunken well for content.
## No real system's logo, colours or shapes: the mark is Sol's red sun.
##
## Sizes come from here so the phone keeps 48 unit tap targets and a computer
## gets the denser mouse sizes.

const FACE := UI.SUB          # the grey of frames, buttons and the taskbar
const HI := UI.TEXT           # the lit edge (top and left)
const LO := UI.DIM            # the inner shadow (bottom and right)
const DARK := UI.BG           # the outer shadow
const TITLE_ON := UI.HAZE     # the focused window's title bar
const TITLE_OFF := UI.DIM     # a window in the background (greyed)
const WELL := UI.PANEL        # inside a window
const DESK := UI.SKY          # the desktop under the wallpaper

const EDGE := 2.0             # a bevel's thickness (1 px light, 1 px shadow, twice)


static func accent_color(id: String) -> Color:
	## A taskbar accent (Data.PC_ACCENTS) as its colour token. No red: red is the sun's.
	match id:
		"felt":
			return UI.FELT
		"slate":
			return UI.RAISED
		"deep":
			return UI.SIDE
		"steel":
			return UI.DIM
	return TITLE_ON


static func title_h() -> float:
	return 32.0 if Kit.desktop else 52.0


static func taskbar_h() -> float:
	return 38.0 if Kit.desktop else 56.0


static func btn() -> Vector2:
	## A title bar button: the tap target (the bevel drawn inside it).
	return Vector2(30, 28) if Kit.desktop else Vector2(48, 48)


static func icon_cell() -> Vector2:
	## A desktop icon: picture and its name under it. A computer's cell holds
	## a two-line name ("Crypto Miner") clear of the icon below.
	return Vector2(84, 88) if Kit.desktop else Vector2(88, 92)


static func bevel(ci: CanvasItem, r: Rect2, raised := true, face: Color = FACE) -> void:
	## A raised (or pressed in) bevelled block: two steps of light and shadow.
	ci.draw_rect(r, face, true)
	var a := HI if raised else DARK
	var b := DARK if raised else HI
	var a2 := Color(HI, 0.45) if raised else LO
	var b2 := LO if raised else Color(HI, 0.45)
	_edges(ci, r, a, b)
	_edges(ci, r.grow(-1.0), a2, b2)


static func sunken(ci: CanvasItem, r: Rect2, fill: Color = WELL) -> void:
	## A well pressed into the frame: content sits in here.
	ci.draw_rect(r, fill, true)
	_edges(ci, r, LO, HI)
	_edges(ci, r.grow(-1.0), DARK, Color(FACE, 0.6))


static func _edges(ci: CanvasItem, r: Rect2, tl: Color, br: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1.0)), tl, true)
	ci.draw_rect(Rect2(r.position, Vector2(1.0, r.size.y)), tl, true)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1.0, r.size.x, 1.0), br, true)
	ci.draw_rect(Rect2(r.end.x - 1.0, r.position.y, 1.0, r.size.y), br, true)


static func cross(ci: CanvasItem, c: Vector2, s: float, col: Color, w := 2.5) -> void:
	## The close mark: a chunky x.
	ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), col, w, true)
	ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, w, true)


static func font_size() -> int:
	## Words on frames and the taskbar.
	return Kit.fs_secondary() if Kit.desktop else UI.FS_SECONDARY


## A chunky bevelled button (title bar, taskbar, Start). It draws its own
## face; `glyph` is drawn on top: "close", "min", or "" for text only. A
## pressed or `down` (on) button sinks in.
class BevelButton:
	extends Button
	var glyph := ""
	var down := false
	var lead: Callable   # optional: draws a picture at the left (ci, rect)
	var face_inset := Vector2.ZERO   # the face is drawn this far inside the tap target

	func _init(t := "", g := "") -> void:
		text = t
		glyph = g
		focus_mode = Control.FOCUS_NONE
		flat = true
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		add_theme_font_override("font", UI.SEMI)
		add_theme_font_size_override("font_size", PcLook.font_size())
		# The words are drawn in _draw, over the bevel (a Button's own text
		# would sit under it).
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
			add_theme_color_override(k, Color(0, 0, 0, 0))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func set_lead(c: Callable, pad := 38.0) -> void:
		## A picture at the left and the words after it.
		lead = c
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := StyleBoxEmpty.new()
			sb.content_margin_left = pad
			sb.content_margin_right = 10
			add_theme_stylebox_override(st, sb)
		queue_redraw()

	func set_down(on: bool) -> void:
		if on != down:
			down = on
			queue_redraw()

	func _draw_bare() -> void:
		## A window's close and minimise: just the Phosphor icon, no box. It
		## brightens under the pointer and dims while pressed.
		var col := UI.SUB
		if is_pressed():
			col = UI.DIM
		elif is_hovered():
			col = UI.TEXT
		var side := minf(minf(size.x, size.y) * 0.5, 18.0)
		var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
		if glyph == "min":
			# A stroke, as in icon.gd: scaled down, the picture's thin line fell
			# between two pixels at 100% and nothing was drawn.
			var my := roundf(size.y * 0.5)
			draw_rect(Rect2(roundf(box.position.x + side * 0.19), my - 1.0, roundf(side * 0.62), 2.0), col, true)
			return
		var tex := Icon.texture("x")
		if tex != null:
			draw_texture_rect(tex, box, false, col)

	func face_rect() -> Rect2:
		return Rect2(face_inset, size - face_inset * 2.0)

	func _draw() -> void:
		if glyph == "close" or glyph == "min":
			_draw_bare()
			return
		var r := face_rect()
		var pressed_in := down or is_pressed()
		var f := PcLook.FACE
		if Kit.desktop and is_hovered() and not pressed_in:
			f = f.lerp(UI.TEXT, 0.12)
		if pressed_in:
			f = f.lerp(UI.TEXT, 0.18)
		PcLook.bevel(self, r, not pressed_in, f)
		var off := Vector2(1, 1) if pressed_in else Vector2.ZERO
		var c := r.get_center() + off
		var s := minf(r.size.x, r.size.y)
		match glyph:
			"close":
				PcLook.cross(self, c, s * 0.2, UI.INK, maxf(2.0, s * 0.09))
			"min":
				draw_rect(Rect2(c.x - s * 0.22, c.y + s * 0.12, s * 0.44, maxf(2.0, s * 0.09)), UI.INK, true)
		var tx := r.position.x + 8.0
		if lead.is_valid():
			var side := minf(r.size.y - 10.0, 22.0)
			lead.call(self, Rect2(r.position + Vector2(8, (r.size.y - side) * 0.5) + off, Vector2(side, side)))
			tx = r.position.x + side + 16.0
		if text != "":
			var fnt: Font = UI.SEMI
			var fs := get_theme_font_size("font_size")
			var room := r.end.x - tx - 8.0
			var shown := text
			while shown.length() > 4 and fnt.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
				shown = shown.left(shown.length() - 4).strip_edges() + "..."
			var tw := fnt.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var x := tx if lead.is_valid() else r.get_center().x - tw * 0.5
			var y := r.get_center().y + (fnt.get_ascent(fs) - fnt.get_descent(fs)) * 0.5
			draw_string(fnt, Vector2(x, y) + off, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK if not disabled else UI.DIM)
