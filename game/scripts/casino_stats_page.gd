class_name CasinoStatsPage
extends Page
## Casino stats, pushed from the casino lobby: the all-time result in big
## type, the result day by day (a bar a day, last 14 days on a phone, 30 on
## a computer), the totals, then each game you've played with its rounds,
## what you bet and won there, its result and its best win (no percentages:
## the owner keeps return figures off the casino screens).

const TOTALS := [
	["rounds", "Rounds played"],
	["bet", "Bet in total"],
	["won", "Won in total"],
	["best", "Biggest win"],
	["jackpots", "Jackpots"],
	["best_jp", "Best jackpot"],
	["wheel", "Wheel spins"],
	["chips_in", "Chips bought"],
	["chips_out", "Cashed out"],
]

var _net: Label
var _grid: GridContainer
var _net_sub: Label
var _cells := {}
var _games: VBoxContainer
var _sig := ""
var _days: DayBars
var _days_l: Label   # the days' result, "▲ +£1.2M"


func _init() -> void:
	super("Stats" if Kit.desktop else "Casino stats", true)   # a computer: the crumb reads "Casino / Stats"


var _table: DeskTable   # a computer: every game in a sortable table
var _arts := {}


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	var hc := card()
	var hp := padded(hc, 16, 14)
	hp.add_child(UI.label("All-time result", UI.FS_CAPTION, UI.sub()))
	_net = UI.display("", 40, UI.TEXT)
	hp.add_child(_net)
	_net_sub = UI.label("", UI.FS_CAPTION, UI.sub())
	_net_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hp.add_child(_net_sub)
	var dc := card()
	var dp := padded(dc, 16, 8)
	dp.add_child(_days_head("Last %d days" % PHONE_DAYS, UI.FS_CAPTION))
	_days = DayBars.new(PHONE_DAYS)
	dp.add_child(_days)
	var tc := card()
	var tp := padded(tc, 16, 0)
	var grid := GridContainer.new()
	grid.columns = StatsPage.cells_across()   # wide: four across, so the totals fit one screen
	_grid = grid
	Kit.layout_changed.connect(func(_l: bool): _grid.columns = StatsPage.cells_across())
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	tp.add_child(grid)
	for s in TOTALS:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		cell.add_child(UI.label(String(s[1]), UI.FS_CAPTION, UI.sub()))
		var v := UI.label("", UI.FS_BODY, UI.TEXT, true)
		v.clip_text = true
		v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.add_child(v)
		grid.add_child(cell)
		_cells[s[0]] = v
	section("By game")
	_games = card()
	refresh()


func _build_desk() -> void:
	## A computer: the result and the totals in one panel (a grid of
	## figures), then every game played in a sortable table.
	var p := DeskPanel.new("All time")
	body.add_child(p)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	p.body.add_child(top)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 0)
	top.add_child(nv)
	nv.add_child(DeskUI.caption("Result"))
	_net = UI.display("", 32, UI.TEXT)
	nv.add_child(_net)
	_net_sub = UI.label("", Kit.fs_caption(), UI.sub())
	_net_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_net_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_net_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_net_sub)
	p.body.add_child(DeskUI.hairline())
	p.body.add_child(_days_head("Last %d days" % DESK_DAYS, Kit.fs_caption()))
	_days = DayBars.new(DESK_DAYS)
	p.body.add_child(_days)
	p.body.add_child(DeskUI.hairline())
	_grid = GridContainer.new()
	_grid.columns = 3 if Kit.inspector_width() >= 480.0 or not Kit.pane_open else 2
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 10)
	p.body.add_child(_grid)
	for st in TOTALS:
		var c := DeskPanel.Stat.new(String(st[1]))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(c)
		_cells[st[0]] = c.val
	var gp := DeskPanel.new("By game", true)
	body.add_child(gp)
	_table = DeskTable.new([
		{"key": "name", "title": "Game", "min": 96, "semibold": true},
		{"key": "rounds", "title": "Rounds", "width": 60, "align": "right"},
		{"key": "bet", "title": "Bet", "width": 72, "align": "right", "tip": "Bet in total"},
		{"key": "won", "title": "Won", "width": 72, "align": "right", "tip": "Won in total"},
		{"key": "best", "title": "Best", "width": 64, "align": "right", "tip": "Biggest win"},
		{"key": "net", "title": "Result", "width": 72, "align": "right", "tip": "Won less bet"},
	], "rounds", false)
	_table.selectable = false
	_table.set_empty_text("No games played yet.")
	gp.body.add_child(_table)
	resized.connect(_fit_table, CONNECT_DEFERRED)
	Kit.layout_changed.connect(func(_l: bool): _fit_table.call_deferred())
	tree_entered.connect(_fit_table.call_deferred)
	refresh()


func _fit_table() -> void:
	## A narrow inspector: drop Back, then Best, so the table
	## never runs past the pane's edge.
	## The room is the pane's, not the page's own size: a page laid out wider
	## once (all columns showing) can't shrink below its content, so reading
	## size.x kept the table running off the window (36b at 1366).
	if _table == null or not is_inside_tree():
		return
	var w := Kit.inspector_width() if in_inspector() else size.x
	if w < 1.0:
		return
	var sd: Vector2 = Kit.desk_sides(w, in_inspector())
	var side := sd.x + sd.y
	var room := w - side - 2.0 - 2.0 * float(_table.pad)
	var cols := 3 if room >= 360.0 else 2
	if _grid.columns != cols:
		_grid.columns = cols
	var need := 24.0 + 12.0 + 96.0 + 60.0 + 72.0 + 3.0 * 12.0   # picture, name, Rounds, Result
	# Then Best, Won and Bet, as the room allows (Bet goes first).
	var best_on := room >= need + 64.0 + 12.0
	var won_on := best_on and room >= need + 64.0 + 72.0 + 24.0
	var bet_on := won_on and room >= need + 64.0 + 144.0 + 36.0
	_table.set_column_visible("best", best_on)
	_table.set_column_visible("won", won_on)
	_table.set_column_visible("bet", bet_on)


func _desk_rows() -> void:
	var rows: Array = []
	for gm in CasinoPage.GAMES:
		var gid := String(gm[0])
		var st: Dictionary = Game.casino_game_stats(gid)
		var rounds := float(st.get("rounds", 0.0))
		if rounds <= 0.0:
			continue
		var g_net := float(st.get("won", 0.0)) - float(st.get("bet", 0.0)) + Game.casino_waiting_stake(gid)
		var g_bet := float(st.get("bet", 0.0))
		var jps := int(st.get("jackpots", 0.0))
		if not _arts.has(gid):
			var a := CasinoPage.CasinoArt.new(gid, 24.0)
			a.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # square, not stretched to the row
			_arts[gid] = a
		rows.append({"id": gid, "lead": _arts[gid],
			"tip": "Bet %s, won %s%s.%s" % [Game.money_short(float(st.get("bet", 0.0))), Game.money_short(float(st.get("won", 0.0))),
				(", %d jackpot%s" % [jps, "" if jps == 1 else "s"]) if jps > 0 else "",
				(" Last played " + DeskCasino.last_text(float(st.get("last", 0.0))).to_lower() + ".") if float(st.get("last", 0.0)) > 0.0 else ""],
			"cells": {"name": String(gm[1]), "rounds": Game.group(int(rounds)),
				"bet": Game.money_short(g_bet), "won": Game.money_short(float(st.get("won", 0.0))),
				"best": Game.money_short(float(st.get("best", 0.0))) if float(st.get("best", 0.0)) > 0.0 else "None",
				"net": Plain.signed(g_net)},
			"colors": {"net": UI.UP if g_net >= 0.0 else UI.DOWN},
			"sort": {"rounds": rounds, "bet": g_bet, "won": float(st.get("won", 0.0)), "best": float(st.get("best", 0.0)), "net": g_net}})
	_table.set_rows(rows)


func refresh() -> void:
	if _net == null:
		return
	var c: Dictionary = Game.counters
	var bet := float(c.get("casino_bet", 0.0))
	var won := float(c.get("casino_won", 0.0))
	var net := won - bet + Game.casino_waiting_stake()
	# The same up/down marks and colours as shares and coins.
	UI.set_display(_net, Plain.signed(net))   # colour says up or down (the display font has no arrows)
	_net.add_theme_color_override("font_color", UI.UP if net >= 0.0 else UI.DOWN)
	_net_sub.text = "Won %s of %s" % [Game.money_short(won), Game.money_short(bet)]
	var none := "None"
	var best_at := float(c.get("casino_best_at", 0.0))
	var vals := {
		"rounds": Game.group(int(c.get("casino_rounds", 0))),
		"bet": Game.money_short(bet),
		"won": Game.money_short(won),
		"best": (Game.money_short(float(c.get("casino_best", 0.0))) + (("  " + RecordsPage.when_text(best_at, "").trim_prefix("Set ")) if best_at > 0.0 else "")) if float(c.get("casino_best", 0.0)) > 0.0 else none,
		"jackpots": Game.group(int(c.get("jackpots", 0.0))),
		"best_jp": Game.money_short(float(c.get("best_jackpot", 0.0))) if float(c.get("best_jackpot", 0.0)) > 0.0 else none,
		"wheel": Game.group(int(c.get("wheel_spins", 0.0))),
		"chips_in": Game.money_short(float(c.get("chips_in", 0.0))),
		"chips_out": Game.money_short(float(c.get("chips_out", 0.0))) if float(c.get("chips_out", 0.0)) > 0.0 else none,
	}
	for k in vals.keys():
		(_cells[k] as Label).text = String(vals[k])
	_paint_days()
	if _table != null:
		_desk_rows()
		return
	_games_list()


static func rounds_text(n: int) -> String:
	## "1 round", "2 rounds", "1,204 rounds".
	return "%s round%s" % [Game.group(n), "" if n == 1 else "s"]


func _games_list() -> void:
	## One row per game played, most played first. Rebuilt only when it changes.
	var played: Array = []
	for gm in CasinoPage.GAMES:
		var st: Dictionary = Game.casino_game_stats(String(gm[0]))
		if float(st.get("rounds", 0.0)) > 0.0:
			played.append([gm, st])
	played.sort_custom(func(a, b): return float(a[1]["rounds"]) > float(b[1]["rounds"]))
	var sig := JSON.stringify(played.map(func(p): return [p[0][0], p[1]]))
	if sig == _sig:
		return
	_sig = sig
	for ch in _games.get_children():
		ch.queue_free()
	if played.is_empty():
		var m := padded(_games, 16, 0)
		var l := UI.label("No games played yet.", UI.FS_SECONDARY, UI.sub())
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.add_child(l)
		return
	for i in range(played.size()):
		var gm: Array = played[i][0]
		var st: Dictionary = played[i][1]
		if i > 0:
			separator(_games, 68)
		var rounds := float(st.get("rounds", 0.0))
		var g_bet := float(st.get("bet", 0.0))
		var g_won := float(st.get("won", 0.0))
		var g_net := g_won - g_bet + Game.casino_waiting_stake(String(gm[0]))
		var r := Row.new("", "", false)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_lead(CasinoPage.CasinoArt.new(String(gm[0]), 40.0))
		var sub := "%s · Bet %s · Won %s" % [rounds_text(int(rounds)), Game.money_short(g_bet), Game.money_short(g_won)]
		if float(st.get("jackpots", 0.0)) > 0.0:
			sub += " · %d jackpot%s" % [int(st["jackpots"]), "" if int(st["jackpots"]) == 1 else "s"]
		var best := ("Biggest win " + Game.money_short(float(st["best"]))) if float(st.get("best", 0.0)) > 0.0 else ""
		if Kit.page_width() < 360.0 and best != "":
			sub += " · " + best   # a narrow row: the right column keeps only the result
			best = ""
		r.set_texts(String(gm[1]), sub, updown(g_net), best)
		r.wrap_sub()   # Bet and Won wrap, never "..."
		r.value_l.add_theme_color_override("font_color", UI.UP if g_net >= 0.0 else UI.DOWN)
		_games.add_child(r)


const PHONE_DAYS := 14
const DESK_DAYS := 30
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


static func updown(v: float) -> String:
	## "▲ +£1.2K", "▼ -£40", "£0": never colour alone.
	var t := Plain.signed(v)
	if t == Game.money_short(0.0):
		return t
	return ("▲ " if v > 0.0 else "▼ ") + t


static func day_text(day: int) -> String:
	## A local day number as "14 Dec".
	var d := Time.get_date_dict_from_unix_time(day * 86400)
	return "%d %s" % [int(d["day"]), MONTHS[clampi(int(d["month"]) - 1, 0, 11)]]


func _days_head(text: String, fs: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := UI.label(text, fs, UI.sub())
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	_days_l = UI.label("", fs, UI.TEXT, true)
	h.add_child(_days_l)
	return h


func _paint_days() -> void:
	if _days == null:
		return
	var list: Array = Game.casino_days(_days.n)
	var net := 0.0
	for e in list:
		net += float(e[2]) - float(e[1])
	_days_l.text = updown(net)
	_days_l.add_theme_color_override("font_color", UI.sub() if Plain.signed(net) == Game.money_short(0.0) else (UI.UP if net > 0.0 else UI.DOWN))
	_days.set_days(list)


class DayBars extends Control:
	## The casino's result a day at a time: a bar up (UP) for a day that came
	## out ahead, down (DOWN) for one behind, nothing on a day with no play,
	## about a zero line, with round figures at the right and the first day
	## and Today under it. Draws once per change of the numbers.
	var n := 14
	var _list: Array = []
	var _sig := ""

	func _init(days: int) -> void:
		n = days
		custom_minimum_size = Vector2(0, 132 if not Kit.desktop else 150)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func set_days(list: Array) -> void:
		var sig := str(list)
		if sig == _sig:
			return
		_sig = sig
		_list = list
		queue_redraw()

	func _draw() -> void:
		if size.x < 60.0 or _list.is_empty():
			return
		var fs := Kit.fs_caption()
		var foot := float(fs) + 8.0
		var nets: Array = []
		var lo := 0.0
		var hi := 0.0
		var any := false
		for e in _list:
			var played := float(e[1]) > 0.0 or float(e[2]) > 0.0
			var v := float(e[2]) - float(e[1])
			nets.append(v if played else NAN)
			if played:
				any = true
				lo = minf(lo, v)
				hi = maxf(hi, v)
		var plot := Rect2(Vector2(0, 6), Vector2(size.x, size.y - foot - 6.0))
		if not any:
			ChartKit.empty(self, plot, "No casino play in these days")
		else:
			var sp := ChartKit.span(lo, hi, 0.08)
			lo = minf(sp.x, 0.0) if lo < 0.0 else 0.0
			hi = maxf(sp.y, 0.0) if hi > 0.0 else 0.0
			if hi - lo <= 0.0:
				hi = 1.0
			var tk := ChartKit.ticks(lo, hi, 4)   # 3 often gave only the zero line
			var fmt := func(v: float) -> String: return Plain.signed(v)
			var lw := ChartKit.label_w(tk, fmt, fs) + 8.0
			plot.size.x -= lw
			ChartKit.grid(self, plot, tk, lo, hi, fmt, fs, plot.end.x + 8.0)
			var zy := ChartKit.y_of(0.0, lo, hi, plot)
			draw_line(Vector2(plot.position.x, zy), Vector2(plot.end.x, zy), Color(UI.TEXT, 0.22), 1.0)
			var step := plot.size.x / float(nets.size())
			var bw := maxf(2.0, step * 0.62)
			for i in nets.size():
				var v: float = nets[i]
				if is_nan(v):
					continue
				var x := plot.position.x + step * (float(i) + 0.5) - bw * 0.5
				var y := ChartKit.y_of(v, lo, hi, plot)
				var h := maxf(absf(y - zy), 2.0)
				var r := Rect2(Vector2(x, minf(y, zy) if absf(y - zy) >= 2.0 else zy - 1.0), Vector2(bw, h))
				draw_rect(r, UI.UP if v >= 0.0 else UI.DOWN)
		var col: Color = Plain.sub_col() if Kit.desktop else UI.SUB
		var by := size.y - 4.0
		draw_string(UI.REG, Vector2(0, by), CasinoStatsPage.day_text(int(_list[0][0])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_string(UI.REG, Vector2(0, by), "Today", HORIZONTAL_ALIGNMENT_RIGHT, plot.size.x, fs, col)
