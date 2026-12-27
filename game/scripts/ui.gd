class_name UI
extends RefCounted
## Shared colours, fonts and widget helpers for the red-sun look.

const BG := Color("#001414")
const PANEL := Color("#092225")
const RAISED := Color("#1C3A3B")
const SKY := Color("#012B2A")
const TEXT := Color("#D8E6E3")
const SUB := Color("#8FAAA6")
const DIM := Color("#4F6E6C")
const TRACK := Color("#2A4A4B")
const RED := Color("#FF1A0F")
const INK := Color("#001414")
const WINDOW := Color("#0A2526")
const SIDE := Color("#041717")
const FAR := Color("#03201F")    # distant skyline, a step darker than the sky
const HAZE := Color("#08403D")   # nearer haze layer and far windows
const FLASH := Color("#FFC2B8")
# The drop-down mark. The app's fonts lack "▾" and phones and PCs draw it
# from the system's fonts; a browser has none, so the web build (Inter only)
# uses "▼", which Inter has (1.9.3: it showed a box).
static var DROP := "▼" if OS.has_feature("web") else "▾"
# Desktop frame (1.4): the sidebar a step darker than the page, the
# inspector a step lighter, and the washes for hover and the selected row.
const DESK_SIDE := Color("#021111")
const DESK_INSPECTOR := Color("#031B1C")
const DESK_LINE := Color("#163334")      # 1 px edges between the frame's parts, table rows
const DESK_EDGE := Color("#0F2B2D")      # a panel's own edge: PANEL a hair lighter, felt more than seen
const HOVER := Color(0.847, 0.902, 0.89, 0.06)      # TEXT at 6%: a row or flat button under the mouse
const SELECTED := Color(0.847, 0.902, 0.89, 0.10)   # TEXT at 10%: the chosen row, the active section
const SHADOW := Color(0.0, 0.02, 0.02, 0.55)
# Desktop secondary text (review 1): read from 60 cm, not 30, so captions,
# table headers and helper lines step up from SUB (6.7:1 on PANEL) to
# 8.2:1; faint hints step up from DIM (3:1) to 5.3:1. Use UI.sub() and
# UI.faint(): phones keep SUB and DIM.
const SUB_DESK := Color("#A3BCB8")
const DIM_DESK := Color("#7A9794")
# Desktop progress tracks (review 2): the empty part of a bar at 3.2:1 on
# PANEL, where TRACK (1.7:1) all but vanished on a laptop screen. The TEXT
# fill still stands 4:1 above it. Read it through UI.track().
const TRACK_DESK := Color("#527472")
# A warning that is not a loss: wear getting low, a deadline near. A muted
# amber that sits with the teal; red stays the sun's, DOWN a falling price.
const WARN := Color("#E3A857")
# Accents: used sparingly for markets so each company and coin has its own look.
const UP := Color("#7FCFA6")
const DOWN := Color("#EE7A6B")
# Tonal, slightly muted accents so they sit with the teal instead of shouting.
const SECTOR_COL := {
	"Energy": Color("#D9A75E"), "Finance": Color("#D6CCB2"), "Tech": Color("#9DC3DF"),
	"Transport": Color("#82BDB2"), "Retail": Color("#E09C93"), "Food": Color("#A3C995"),
	"Industry": Color("#AEB7B8"),
}
const COIN_COL := [ # brand colours, lifted a little to read on the dark teal (same order as Data.COINS)
	Color("#A974FF"), Color("#C8D0D8"), Color("#C2A633"), Color("#F7931A"), Color("#4F7BEA"),
	Color("#FFA409"), Color("#5B86E0"), Color("#E05A6C"), Color("#8299EE"), Color("#62B23E"),
	Color("#E8625D"), Color("#E6488F"), Color("#9FB3D6")]
const SHIB_FACE := Color("#FFE3B3")
# Landfall 1.12 (lf_look.gd): five more calm rival tones (rivals 8 to 12; no
# purple, nothing neon, none near the red sun) and the colours a player can
# give their own border (ids in Data.LF_LOOKS; "sun" is the default red).
const LF_RIV_TAN := Color("#B58B66")
const LF_RIV_BLUE := Color("#5E8FC0")
const LF_RIV_OLIVE := Color("#C4BA5C")
const LF_RIV_EMERALD := Color("#5FA67A")
const LF_RIV_CYAN := Color("#4FB3BF")
const LF_BORDER_SUN := RED
const LF_BORDER_EMBER := Color("#E8693A")
const LF_BORDER_GOLD := Color("#E9C46A")
const LF_BORDER_ICE := Color("#BFE3EE")
const LF_BORDER_MOSS := Color("#8DB070")
const LF_BORDER_SAND := Color("#D8C49A")
const LF_BORDER_ROSE := Color("#E8A0A8")
const LF_BORDER_STEEL := Color("#9FB0BC")
# Casino (1.1): table felt, roulette pockets, chips and slot symbols.
const FELT := Color("#0B3A33")
const FELT_LINE := Color("#3E7A6E")
const ROUL_RED := Color("#C42A20")
const ROUL_BLACK := Color("#0A1516")
const ROUL_GREEN := Color("#1E8758")
const GOLD := Color("#E9C46A")
# Chips (1.6): calmer, so the felt and the one red sun lead. One colour per
# value, still apart at a glance: ivory, oxblood, slate blue, bottle green,
# black, brass (it was purple: no purple, DESIGN). Index 0 stays the light one.
const CHIP_COL := [Color("#E9EEEC"), Color("#B23A30"), Color("#3B6796"), Color("#2C7D56"), Color("#1A1F22"), Color("#9A7A3A")]
# Casino room (1.4 PC casino): Monte Carlo tables in a dark room. Felt in
# three steps (lamp pool, centre, edge), printed felt ink, walnut rails,
# leather armrests, brass trim lit from the top left, neon only on slot
# cabinets and signs, chase bulbs, carpet, the room's vignette and the warm
# downlight. See CasinoDecor (casino_decor.gd).
const FELT_LAMP := Color("#155A51")
const FELT_MID := Color("#0E3F38")
const FELT_EDGE := Color("#072624")
const FELT_INK := Color(0.851, 0.769, 0.549, 0.65)   # #D9C48C at 65%: rules printed on the cloth
const WALNUT_DARK := Color("#1E120C")
const WALNUT := Color("#4A2F1F")
const WALNUT_GRAIN := Color("#7A5236")
const LEATHER := Color("#1A1311")
const STITCH := Color("#5C463A")
const BRASS_LO := Color("#6E5222")
const BRASS := Color("#B8913F")
const BRASS_HI := Color("#E9C46A")
const BRASS_GLINT := Color("#FFF1C8")
const NEON := Color("#FF1A0F")        # glow; the hot core is FLASH
const NEON_CORE := Color("#FFC2B8")
const NEON_TEAL := Color("#5FF2DC")   # the second neon, sparingly
const BULB_ON := Color("#FFC870")
const BULB_OFF := Color("#4A3A22")
const CARPET := Color("#06211F")
const CARPET_MOTIF := Color("#0D3632")
const CARPET_LINE := Color("#6E5222")
const VIGNETTE := Color("#000A0A")
const LAMP_WARM := Color("#FFD9A0")   # the downlight's warm pool (add blend, about 8%)
const IVORY := Color("#F3EEE2")       # dice and the roulette ball
const SLOT_COL := {
	"sun": Color("#FF1A0F"), "crown": Color("#E9C46A"), "bar": Color("#D8E6E3"), "seven": Color("#FF5D73"),
	"bell": Color("#F2B544"), "cherry": Color("#E2453C"), "lemon": Color("#E8DD5A"), "wild": Color("#7FD8C8"), "scatter": Color("#FFB8A8"),
}

# Type: Switzer for text, Tanker for big numbers and titles (both from
# Fontshare, ITF Free Font License). They can't be stored in this public repo,
# so the build downloads them into assets/fonts/ext. Inter (OFL) is the backup.
static var REG: Font = _font("Switzer-Regular", "res://assets/fonts/Inter-Regular.ttf")
static var SEMI: Font = _font("Switzer-Semibold", "res://assets/fonts/Inter-SemiBold.ttf")
static var DISPLAY: Font = _font("Tanker-Regular", "res://assets/fonts/Inter-SemiBold.ttf")


static func _font(name: String, backup: String) -> Font:
	## Imported font first; then the raw file the build packs as .bin (the
	## Android export once left the imported ones out); then Inter.
	var path := "res://assets/fonts/ext/%s.ttf" % name
	var f: FontFile = null
	if ResourceLoader.exists(path):
		f = load(path) as FontFile
	if f == null:
		var raw := FileAccess.get_file_as_bytes("res://assets/fonts/ext/%s.bin" % name)
		if raw.size() > 1000:
			f = FontFile.new()
			f.data = raw
	if f == null:
		return load(backup)
	# Any glyph the font lacks comes from Inter.
	f.fallbacks = [load(backup)]
	return f


static func display(text: String, size: int, color: Color = TEXT) -> Label:
	## Big numbers and page titles.
	var l := label(text, size, color)
	l.add_theme_font_override("font", caps_font(text))
	return l


static func set_display(l: Label, text: String) -> void:
	## A display label's new text, with the font caps_font() picks for it:
	## "£962Qa" in Tanker would read "£962QA" (a label made empty keeps Tanker).
	if l.text != text:
		l.text = text
	var f := caps_font(text)
	if l.get_theme_font("font") != f:
		l.add_theme_font_override("font", f)


static func caps_font(text: String) -> Font:
	## Tanker is all caps, so "£3Qi" would read "£3QI". Money with small
	## letters (suffixes Qa, Qi, Sx...) uses Switzer Semibold instead; other
	## display text (titles, game words) keeps Tanker.
	return SEMI if text.contains("£") and text != text.to_upper() else DISPLAY


static func sub() -> Color:
	## Secondary text: SUB on phones, the lighter SUB_DESK on a computer.
	return SUB_DESK if Kit.desktop else SUB


static func faint() -> Color:
	## The quietest text (key hints, "Not played"): DIM on phones, DIM_DESK
	## (still 4.5:1 or more on the page and panels) on a computer.
	return DIM_DESK if Kit.desktop else DIM


static func track() -> Color:
	## The empty part of a progress bar: TRACK on phones, the lighter
	## TRACK_DESK (3:1 or more on PANEL) on a computer.
	return TRACK_DESK if Kit.desktop else TRACK


static func per_h(v: float, plus := false) -> String:
	## Money per hour, one format: "£9K/h" on a computer, "£9K /h" on phones
	## (as they always were). `plus` puts "+" before a gain ("+£2.5K/h").
	var t := Game.money_short(v)
	return ("+" if plus and v > 0.0 and t != Game.money_short(0.0) else "") + t + per_h_unit()   # never "+£0/h"


static func per_h_unit() -> String:
	## The bare unit for texts built around other numbers ("12 SOL" + unit):
	## "/h" on a computer, " /h" on phones.
	return "/h" if Kit.desktop else " /h"


static func dur(s: float) -> String:
	## One duration style for the computer: "2d 5h", "8h", "3h 59m", "45m",
	## "30s". Two parts at most, no leading zeros, no spaces inside a part.
	## Countdowns, waits, lock times and away times all use it on a computer;
	## phones keep the wording each page always had.
	var t := int(ceil(maxf(0.0, s)))
	if t < 60:
		return "%ds" % t
	var m := int(ceil(t / 60.0))
	if m < 60:
		return "%dm" % m
	var h := m / 60
	var mm := m % 60
	if h < 24:
		return "%dh" % h if mm == 0 else "%dh %dm" % [h, mm]
	var d := h / 24
	var hh := h % 24
	return "%dd" % d if hh == 0 else "%dd %dh" % [d, hh]


# ---- shared spec (1.2 design pass): use these, don't invent new sizes ----
# Type scale: 40 (display), 28 (big value), 17 (body/title), 15 (secondary),
# 13 (captions, never smaller). Rows: 56 px, 60 px with a second line.
# Buttons: primary 52 px (one per screen), secondary 48 px, text buttons 48 px.
const ROW_H := 56
const ROW_H_SUB := 60
const BTN_PRIMARY_H := 52
const BTN_H := 48


static func primary_btn(text: String) -> Button:
	## The one main action on a screen: TEXT fill, INK label, 52 px (desktop 40).
	if Kit.desktop:
		var d := pill(text, TEXT, INK, Kit.fs_body(), 8)
		d.custom_minimum_size = Vector2(0, Kit.primary_h())
		return d
	var b := pill(text, TEXT, INK, 17, 26)
	b.custom_minimum_size = Vector2(0, BTN_PRIMARY_H)
	return b


static func secondary_btn(text: String) -> Button:
	## A second action: no fill, a 1 px RAISED edge, TEXT label, 48 px. Only the
	## primary is a solid shape, so a pair never reads as two equal pills.
	if Kit.desktop:
		var d := pill(text, Color(0, 0, 0, 0), TEXT, Kit.fs_body(), 8)
		paint_outline(d, TEXT, 8)
		d.custom_minimum_size = Vector2(0, Kit.ctrl_h())
		return d
	var b := pill(text, Color(0, 0, 0, 0), TEXT, 17, 24)
	paint_outline(b, TEXT, 24)
	b.custom_minimum_size = Vector2(0, BTN_H)
	return b


static func paint_outline(b: Button, fg: Color = TEXT, radius := 24) -> void:
	## The secondary look for any button: no fill, a 1 px DIM edge (RAISED
	## vanished on cards), and a RAISED wash while pressed. Every page's second
	## action uses this one look (Plain.outline, BusinessPage.outline call it).
	paint(b, Color(0, 0, 0, 0), fg, radius, DIM)


static func paint_off(b: Button, radius := 24) -> void:
	## Not available yet: the fill steps back, the label stays readable (SUB at
	## full strength), so the button still says what it would do.
	paint(b, Color(RAISED, 0.5), sub(), radius)


static func text_btn(text: String, color: Color = SUB) -> Button:
	## A quiet action (Close, Not now, Sell company): no fill, 15 px, 48 px tall.
	if Kit.desktop:
		var d := pill(text, Color(0, 0, 0, 0), color, Kit.fs_secondary(), 8)
		d.custom_minimum_size = Vector2(0, Kit.ctrl_h())
		return d
	var b := pill(text, Color(0, 0, 0, 0), color, 15, 24)
	b.custom_minimum_size = Vector2(0, BTN_H)
	return b


const DESK_TEXT_MIN := 14   # desktop: no text under 14 px (12 at first, 13 from 1.9, 14 from 1.13)
# The phone's type scale (DESIGN.md Type), the same numbers Kit.fs_*() gives a
# phone. A UI.FS_* size stays the same on a computer (UI.label raises it to 14
# at least); Kit.fs_*() takes the computer's denser scale. Rule R19.
const FS_TITLE := 40       # page titles, the display size
const FS_FIGURE := 28      # a big value
const FS_BODY := 17        # titles and body text
const FS_SECONDARY := 15   # secondary text, values beside a title
const FS_CAPTION := 13     # captions, the smallest a phone shows
const FS_SHEET_TITLE := 22 # a pop-up card's title (off the scale, kept as it was)


static func label(text: String, size: int, color: Color = TEXT, semibold := false) -> Label:
	var l := Label.new()
	l.text = text
	if Kit.desktop:
		size = maxi(size, DESK_TEXT_MIN)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", SEMI if semibold else REG)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func box(color: Color, radius: int, pad_x := 0, pad_y := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


static func panel(color: Color, radius: int) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


static func place(c: Control, x: float, y: float, w := -1.0, h := -1.0) -> Control:
	c.position = Vector2(x, y)
	if w >= 0.0 and h >= 0.0:
		c.size = Vector2(w, h)
	return c


static func pill(text: String, bg: Color, fg: Color, size := 17, radius := 24) -> Button:
	## Every pill is h/2 (24 for the 48 px button): pass the radius for other heights.
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", SEMI)
	b.add_theme_font_size_override("font_size", maxi(size, DESK_TEXT_MIN) if Kit.desktop else size)
	paint(b, bg, fg, radius)
	return b


static func paint(b: Button, bg: Color, fg: Color, radius := 24, edge := Color(0, 0, 0, 0)) -> void:
	## `edge` draws a 1 px border (the outline look, see paint_outline).
	# Repainting the same look makes 5 styleboxes and re-measures the
	# button: skip it when nothing changed (pages repaint often).
	var key := [bg, fg, radius, edge]
	if b.get_meta("ui_paint", []) == key:
		return
	b.set_meta("ui_paint", key)
	b.remove_meta("chip")   # a PriceChip look must repaint if it comes back
	var down := bg.lerp(Color.BLACK, 0.15) if bg.a > 0.0 or edge.a == 0.0 else RAISED
	var desk := Kit.desktop
	for st in ["normal", "hover", "pressed", "disabled"]:
		var fill := down if st == "pressed" else bg
		if desk and st == "hover":
			fill = hover_of(bg)
		var sb := box(fill, radius, 12 if desk else 16)
		if edge.a > 0.0:
			sb.set_border_width_all(1)
			sb.border_color = edge.lerp(TEXT, 0.35) if desk and st == "hover" else edge
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", focus_ring(radius) if desk else StyleBoxEmpty.new())
	if desk:
		b.set_meta("own_hover", true)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, fg)


static func hover_of(bg: Color) -> Color:
	## Desktop hover: a filled shape lifts a little toward TEXT (a light fill
	## darkens a touch instead); no fill gets the faint HOVER wash.
	if bg.a <= 0.0:
		return HOVER
	if bg.get_luminance() > 0.6:
		return bg.lerp(SUB, 0.18)
	return bg.lerp(TEXT, 0.08)


static func focus_ring(radius := 8) -> StyleBoxFlat:
	## Desktop keyboard focus: a 2 px TEXT ring just outside the control
	## (1.13; 1 px was easy to miss).
	var s := box(Color(0, 0, 0, 0), radius + 3)
	s.set_border_width_all(2)
	s.border_color = TEXT
	s.expand_margin_left = 3
	s.expand_margin_right = 3
	s.expand_margin_top = 3
	s.expand_margin_bottom = 3
	s.draw_center = false
	return s


static func flat_button() -> Button:
	## Invisible button used as a tappable row; children draw the content.
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	var press := box(Color(1, 1, 1, 0.05), 0)
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", box(HOVER, 0) if Kit.desktop else StyleBoxEmpty.new())
	if Kit.desktop:
		b.set_meta("own_hover", true)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


static func rounded_rect_poly(r: Rect2, radius: float, seg := 6) -> PackedVector2Array:
	## A radius over half the short side would cross itself (a polygon that
	## can't be filled, "triangulation failed"), so it is held to a pill.
	## r20: a side under a pixel is drawn as nothing (zero): such a sliver,
	## far from the corner of the screen, rounds its corner points into a
	## crossed shape (about 1 in 400 random slivers did), which logs the
	## same error. Nothing under a pixel gets thicker; zero stays zero.
	r = r.abs()
	if r.size.x < 1.0:
		r.size.x = 0.0
	if r.size.y < 1.0:
		r.size.y = 0.0
	radius = clampf(radius, 0.0, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [
		[r.position + Vector2(r.size.x - radius, radius), -PI / 2.0],
		[r.position + Vector2(r.size.x - radius, r.size.y - radius), 0.0],
		[r.position + Vector2(radius, r.size.y - radius), PI / 2.0],
		[r.position + Vector2(radius, radius), PI],
	]
	for c in corners:
		for i in range(seg + 1):
			var a: float = c[1] + (PI / 2.0) * float(i) / float(seg)
			pts.append(c[0] + Vector2(cos(a), sin(a)) * radius)
	return pts   # always 4 x (seg + 1) points (brass rims pair them up)


static func circle_poly(center: Vector2, radius: float, seg := 64) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(seg):
		var a := TAU * float(i) / float(seg)
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	return pts


static func rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func asset_color(sym: String) -> Color:
	for st in Data.STOCKS:
		if st[0] == sym:
			return SECTOR_COL.get(st[4], TEXT)
	for i in range(Data.COINS.size()):
		if Data.COINS[i][0] == sym:
			return COIN_COL[i % COIN_COL.size()]
	return SECTOR_COL.get(sym, TEXT)


static func change_color(pct: float) -> Color:
	return UP if pct >= 0.0 else DOWN
