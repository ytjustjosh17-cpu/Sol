class_name SunMark
extends Control
## Sol's mark, the Split sun (docs/DESIGN.md, Logo): one flat red disc cut
## once on its horizon, the top half slid left and the bottom half right,
## with a thin pale bar in the cut. No stripes, no glow, no second colour.
## Geometry in tools/logo/split_sun/geometry.txt, in units of the disc's
## radius r. Every sun mark in the game is drawn here: the PC sidebar, the
## casino signs (PC and phone) and the centre of the rebirth tree. The phone
## widget's drawable (android_src/res/drawable/sol_widget_sun.xml) is the same
## shape as a vector.

const SHIFT := 0.4324    # each half slides this far from the centre (x)
const HALF_GAP := 0.0811   # half the bar: each half's flat edge sits this far from the horizon
const REACH := 1.44      # the farthest point from the centre: fit it in a circle of REACH * r
const WIDE := 2.0 * (1.0 + SHIFT)   # the mark's width, 2.865 r
const TALL := 2.0 * (1.0 + HALF_GAP)   # its height, 2.162 r
const STEPS := 40

var radius := 8.0
var bar := true


func _init(r := 8.0, with_bar := true) -> void:
	radius = r
	bar = with_bar
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = box(r)
	size = custom_minimum_size


func _draw() -> void:
	paint(self, size * 0.5, radius, bar)


static func box(r: float) -> Vector2:
	## The mark's size for a disc of radius r (the bar at least 2 px tall).
	return Vector2(WIDE * r, 2.0 * (r + gap(r)))


static func gap(r: float) -> float:
	## Half the bar's height: 0.0811 r, never under 1 px so the bar stays 2 px.
	return maxf(HALF_GAP * r, 1.0)


static func half(c: Vector2, r: float, up: bool) -> PackedVector2Array:
	## A half disc on the line through c: the upper half (up) or the lower one.
	var pts := PackedVector2Array()
	var a0 := PI if up else 0.0
	for k in STEPS + 1:
		var a := a0 + PI * float(k) / float(STEPS)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func paint(ci, c: Vector2, r: float, with_bar := true, col: Color = UI.RED, bar_col: Color = UI.TEXT) -> void:
	## Draws the mark (on a CanvasItem or a Pen) centred on c for a disc of radius r. A light ground
	## (or a one-colour version) leaves the cut open: with_bar = false.
	var dx := SHIFT * r
	var h := gap(r)
	if with_bar:
		ci.draw_rect(Rect2(c.x - dx - r, c.y - h, 2.0 * (dx + r), 2.0 * h), bar_col)
	var top := half(c + Vector2(-dx, -h), r, true)
	var bottom := half(c + Vector2(dx, h), r, false)
	ci.draw_colored_polygon(top, col)
	ci.draw_colored_polygon(bottom, col)
	# A thin smoothed line round each curve, so a small mark has a clean edge.
	ci.draw_polyline(top, col, 1.0, true)
	ci.draw_polyline(bottom, col, 1.0, true)
