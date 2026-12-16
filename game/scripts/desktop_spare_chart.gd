class_name SpareChart
extends DeskPanel
## PC only: a chart panel at the foot of a page that takes the spare height
## of a tall window (a4 #7: Business and Records left a third of a 1080 high
## screen empty). It shows only when at least MIN_H is left for the chart, so
## smaller windows and the phone never see it. The chart is Stats' own
## (StatsChart, figures from Game.history).
##   var sc := SpareChart.new(page, 2, "Income · past 7 days", 7.0 * 86400.0)
##   column.add_child(sc)

const MIN_H := 180.0

var chart: Control   # a StatsChart once first shown (start-up: Stats compiles then)
var _field := 0
var _span := 0.0
var _page: Page


func _init(page: Page, field: int, title: String, span := 0.0) -> void:
	super(title, false)
	name = "SpareChart"
	_page = page
	_field = field
	_span = span
	chart = Control.new()
	chart.custom_minimum_size.y = MIN_H
	body.add_child(chart)
	visible = false
	var t := Timer.new()   # the line ends at now: keep it current while shown
	t.wait_time = 2.0
	t.autostart = true
	t.timeout.connect(func():
		if is_visible_in_tree():
			chart.queue_redraw())
	add_child(t)
	page.resized.connect(fit, CONNECT_DEFERRED)
	page.body.resized.connect(fit, CONNECT_DEFERRED)


func fit() -> void:
	## Takes what the page's scroll leaves below the rest of its content.
	if not Kit.desktop or _page == null or _page.scroll == null or not is_inside_tree() or get_parent() == null:
		return
	var sep := float((get_parent() as Control).get_theme_constant("separation"))
	var own := get_combined_minimum_size().y
	var rest := _page.body.get_combined_minimum_size().y - ((own + sep) if visible else 0.0)
	var marg := 0.0
	if _page._margin != null:
		marg = float(_page._margin.get_theme_constant("margin_top") + _page._margin.get_theme_constant("margin_bottom"))
	var room := _page.scroll.size.y - marg - rest - sep - (own - chart.custom_minimum_size.y)
	var show := room >= MIN_H and _page.scroll.size.y > 0.0
	if show and not Lazy.is_a(chart, Lazy.STATS_CHART):
		var real: Control = Lazy.script(Lazy.STATS_CHART).new(_field)
		real.set("span", _span)
		real.custom_minimum_size.y = chart.custom_minimum_size.y
		chart.replace_by(real)
		chart.free()
		chart = real
	if show:
		var h := floorf(room) - 2.0
		if absf(chart.custom_minimum_size.y - h) > 1.0:
			chart.custom_minimum_size.y = h
		chart.queue_redraw()
	if visible != show:
		visible = show
