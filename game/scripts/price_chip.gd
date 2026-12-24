class_name PriceChip
extends RefCounted
## One look for every "pay" or "claim" chip (1.6 design system), on every
## page, phone and computer:
##   READY  a 1 px DIM edge, TEXT words: you can pay (or claim) it now.
##   PICK   a TEXT fill, INK words: the one best next buy on the screen.
##   WAIT   SUB words and how long until you can pay, no edge.
## A fill means "best next buy" and nothing else, so a screen has at most one
## PICK, and only ever one you can pay (state() makes an unaffordable pick a
## WAIT). On a phone the shape is 36 high inside a 48 high tap target; on a
## computer it is a control (Kit.ctrl_h()) with corners 8.
## A chip on a Row's value label (row()) is only a picture: the whole row
## stays the tap target, as before.

enum { READY, PICK, WAIT }

const SHAPE_H := 36.0   # the drawn pill on a phone
const TAP_H := 48.0     # the tap target around it (Android's 48 dp)
const LONG_S := 30.0 * 86400.0   # a wait longer than this isn't shown


static func state(can: bool, pick := false) -> int:
	## The chip for a price: PICK only when it is the screen's best buy and
	## you can pay; READY when you can pay; WAIT otherwise.
	if not can:
		return WAIT
	return PICK if pick else READY


static func radius() -> int:
	return 8 if Kit.desktop else int(SHAPE_H / 2.0)


static func colors(st: int) -> Array:
	## [fill, words, edge] for a state.
	match st:
		PICK:
			return [UI.TEXT, UI.INK, Color(0, 0, 0, 0)]
		WAIT:
			return [Color(0, 0, 0, 0), UI.sub(), Color(0, 0, 0, 0)]
	return [Color(0, 0, 0, 0), UI.TEXT, UI.DIM]


static func box(st: int, pad_x := -1, pad_y := 0) -> StyleBoxFlat:
	## The chip's shape as a stylebox (a Row's value label, the Claim pill).
	var c := colors(st)
	if pad_x < 0:
		pad_x = 12 if Kit.desktop else 14
	var sb := UI.box(c[0], radius(), pad_x, pad_y)
	if (c[2] as Color).a > 0.0:
		sb.set_border_width_all(1)
		sb.border_color = c[2]
	return sb


static func make(text := "") -> Button:
	## A chip button: Switzer Semibold 15 (the secondary size on a computer).
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UI.SEMI)
	b.add_theme_font_size_override("font_size", Kit.fs_secondary())
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(0, Kit.ctrl_h() if Kit.desktop else TAP_H)
	paint(b, READY, false)
	return b


static func paint(b: Button, st: int, block := true) -> void:
	## Paints a button as a chip. `block`: a WAIT chip is "not yet" (a tap
	## shakes and says why, Page.button and the pages' own handlers read the
	## "blocked" meta). Repaints only when the state changes.
	if block:
		b.disabled = false
		b.set_meta("blocked", st == WAIT)
	var key := [st, Kit.desktop, b.custom_minimum_size.y]
	if b.get_meta("chip", []) == key:
		return
	b.set_meta("chip", key)
	b.remove_meta("ui_paint")   # UI.paint must repaint if the button goes back to another look
	var c := colors(st)
	var fill: Color = c[0]
	var fg: Color = c[1]
	var edge: Color = c[2]
	var desk := Kit.desktop
	# Phone: the shape is 36 high, centred in the 48 high button.
	var inset := 0.0 if desk else maxf(0.0, (maxf(b.custom_minimum_size.y, TAP_H) - (SHAPE_H if b.custom_minimum_size.y < 60.0 else 50.0)) / 2.0)   # a two line button gets a taller shape
	for s in ["normal", "hover", "pressed", "disabled"]:
		var f := fill
		if s == "pressed":
			f = fill.lerp(Color.BLACK, 0.15) if fill.a > 0.0 else UI.RAISED
		elif s == "hover" and desk:
			f = UI.hover_of(fill)
		var sb := UI.box(f, radius(), 12 if desk else 16)
		if edge.a > 0.0:
			sb.set_border_width_all(1)
			sb.border_color = edge.lerp(UI.TEXT, 0.35) if desk and s == "hover" else edge
		sb.expand_margin_top = -inset
		sb.expand_margin_bottom = -inset
		b.add_theme_stylebox_override(s, sb)
	b.add_theme_stylebox_override("focus", UI.focus_ring(radius()) if desk else StyleBoxEmpty.new())
	if desk:
		b.set_meta("own_hover", true)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, fg)


static func row(r: Row, text: String, st: int) -> void:
	## A Row's price as a chip (the old BusinessPage.price_pill). Text is
	## set every time; the look only when the state changes.
	var l := r.value_l
	l.text = text
	var key := "chip|%d|%s" % [st, Kit.desktop]
	if l.get_meta("look", "") == key:
		return
	l.set_meta("look", key)
	if st == WAIT:
		# No shape: just the words, quieter (what you'd pay, and when).
		l.add_theme_stylebox_override("normal", UI.box(Color(0, 0, 0, 0), 0, 0, 0))
	else:
		l.add_theme_stylebox_override("normal", box(st, -1, 5 if Kit.desktop else 8))
	l.add_theme_color_override("font_color", colors(st)[1])
	l.add_theme_font_override("font", UI.SEMI)
	l.add_theme_font_size_override("font_size", Kit.fs_secondary())


static func wait_text(price: String, cost: float) -> String:
	## "£300K · in 2 h": the price and how long until you can pay it (a wait
	## to afford it, never read as a download time).
	var t := short_eta(cost)
	return price if t == "" else "%s · in %s" % [price, t]


static func short_eta(cost: float) -> String:
	## The wait in two words at most, so a chip fits a 320 wide row: "2 min",
	## "3 h", "2 d" ("45m", "3h 20m" on a computer, UI.dur). From the same
	## plan as Game.eta (taps early on, income later); "" when you can pay,
	## there is no way to say, or it is over a month away.
	var s := float(Game.afford_plan(cost)["s"])
	if s <= 0.0 or s == INF or s > LONG_S:
		return ""   # weeks away says nothing useful: the price alone
	if Kit.desktop:
		return UI.dur(s)
	if s < 3600.0:
		return "%d min" % maxi(1, int(ceil(s / 60.0)))
	if s < 48.0 * 3600.0:
		return "%d h" % int(ceil(s / 3600.0))
	return "%d d" % int(ceil(s / 86400.0))
