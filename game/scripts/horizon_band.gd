class_name HorizonBand
extends Control
## The horizon band (computer only, Kit.desktop): a calm strip behind a
## section page's header. The title (40, Tanker) stands over a low, flat
## skyline, and the one red sun rises behind the roofs as Game.completion()
## grows. No motion: the sun moves only when the game does. Profile's band is
## a little taller and says how much of the game is done in words; the other
## pages leave it to the sun (1.13). Phones never make one.
##   func build() -> void:
##       ...
##       HorizonBand.attach(self)   # does nothing on a phone, hosted or in the inspector
##       HorizonBand.attach(self, true)   # with the line (Profile)

const H := 72.0          # the band's height: the header row and the roofs (120 until 1.13)
const H_LINE := 88.0     # ... with the "game done" line under the title
const ROW_TOP := 2.0     # the header row starts here
const LINE_Y := 50.0     # the "game done" line
const ROOF := 14.0       # the tallest roof, clear of the title and of the line
const FLOOR_GAP := 8.0   # under the horizon line, before the first panel
const TITLE_SIZE := 40   # the PC title size with the band (Kit.fs_title() is 28)
const SUN_R := 20.0

var page: Page
var line: Label   # "9% of the game done" (null: this page doesn't say it)
var h := H        # this band's height
var done := -1.0  # the completion drawn now (0..1)
var _checked_ms := -100000
const CHECK_MS := 1000


static func attach(p: Page, with_line := false) -> HorizonBand:
	## Puts the band behind `p`'s header and moves the page down under it.
	## Returns null where there is none: a phone, a page hosted inside
	## another (Profile's views) or a page without a header.
	if not Kit.desktop or p == null or p.header == null or p.has_meta("hosted"):
		return null
	var b := HorizonBand.new(with_line)
	b.name = "HorizonBand"
	b.page = p
	p.add_child(b)
	p.move_child(b, 0)   # behind the scroll and the header
	p.header.offset_top = ROW_TOP
	p.header.offset_bottom = ROW_TOP + Page.HEADER_H
	if p.scroll != null:
		p.scroll.offset_top = b.h
	if p._title_label != null:
		p._title_label.add_theme_font_size_override("font_size", TITLE_SIZE)
	return b


func _init(with_line := false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	anchor_right = 1.0
	if with_line:
		h = H_LINE
		line = UI.label("", Kit.fs_caption(), UI.sub())
		line.name = "DoneLine"
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(line)
	offset_bottom = h


func _ready() -> void:
	if page != null:
		page.header.resized.connect(_place)
		page.header.item_rect_changed.connect(_place)
		page.header_right.item_rect_changed.connect(queue_redraw)
	resized.connect(_place)
	Game.changed.connect(_sync)
	visibility_changed.connect(func():
		_checked_ms = -100000   # shown again: check now
		_sync())
	_sync()
	_place()


func _sync() -> void:
	## Redraws only when the share of the game done really moved.
	if not is_visible_in_tree():
		return
	var t := Time.get_ticks_msec()
	if done >= 0.0 and t - _checked_ms < CHECK_MS:
		return   # at most once a second: the game done share moves slowly
	_checked_ms = t
	var c := clampf(Game.completion(), 0.0, 1.0)
	if absf(c - done) < 0.0005:
		return
	done = c
	if line != null:
		line.text = "%d%% of the game done" % int(floor(c * 100.0))
	queue_redraw()


func _place() -> void:
	if page == null:
		return
	if line != null:
		line.position = Vector2(page.header.position.x, LINE_Y)
		line.size = Vector2(maxf(0.0, page.header.size.x * 0.5), line.get_minimum_size().y)
	queue_redraw()


func strip() -> Rect2:
	## Where the skyline runs: along the band's foot, edge to edge of the
	## content. Its height sets the tallest roof (Art.horizon_roof: 0.6 of it).
	var x := page.header.position.x if page != null else 0.0
	var w := page.header.size.x if page != null else size.x
	var tall := ROOF / 0.6
	return Rect2(x, h - FLOOR_GAP - tall, w, tall)


func sun_x() -> float:
	## About two thirds along, clear of the line on the left and of the
	## header's own actions on the right.
	var r := strip()
	var x := r.position.x + r.size.x * 0.66
	if page != null and page.header_right != null and page.header_right.get_combined_minimum_size().x > 0.0:
		x = minf(x, page.header.position.x + page.header_right.position.x - SUN_R - 32.0)
	return maxf(x, r.position.x + 380.0)


func _draw() -> void:
	if page == null:
		return
	Art.horizon(self, strip(), sun_x(), maxf(done, 0.0), SUN_R)
