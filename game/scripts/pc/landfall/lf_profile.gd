class_name LfProfile
extends ScrollContainer
## Landfall's profile page (1.12, B in docs/PLAN_1.12.md): a phase inside the
## app, reached from Home, Back returns. Level and its XP bar, rank and the
## points to the next, the next three unlocks, today's and this week's
## challenges with their progress, your looks (border colour, pattern, flag,
## title; locked ones show their level) and your stats. Everything is Game's
## (through LfGame); `sample` shows a made-up record instead (tests, shots).
## Also holds Pick, the chip the home's map and mode pickers and the looks
## share, and Bar, a thin progress bar.

signal looked               # a look was picked (the map and flag may change)

const UNLOCK_NAMES := {"port": "Port", "factory": "Factory", "continent": "Continent map", "river": "River map", "team": "Team games", "bombard": "Bombard", "daily": "Daily map"}
const SLOT_NAMES := {"border": "Border colour", "pattern": "Pattern", "flag": "Flag", "title": "Title"}
const MAP_NAMES := {"island": "Island", "archipelago": "Archipelago", "continent": "Continent", "river": "River", "daily": "Daily"}

var sample := {}            # a made-up record (tests and shots); empty: Game's
var col: VBoxContainer
var _m: MarginContainer
var _local_look := {}       # picked looks while Game can't keep them yet


func _init() -> void:
	name = "Profile"
	scroll_deadzone = 10   # a finger wobbling on a tap is not a scroll
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Kit.desktop else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_m = MarginContainer.new()
	_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_m)
	col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
	_m.add_child(col)
	resized.connect(_fit)


func _fit() -> void:
	var pad := AppWindow.pad()
	var side := maxi(pad, int((size.x - PcLandfall.HOME_W) * 0.5))
	for k in ["margin_left", "margin_right"]:
		_m.add_theme_constant_override(k, side)
	_m.add_theme_constant_override("margin_top", pad)
	_m.add_theme_constant_override("margin_bottom", pad)


# ---- the record -------------------------------------------------------------------

func data() -> Dictionary:
	## Everything the page shows, from Game (or `sample`).
	if not sample.is_empty():
		return sample
	var lvl := LfGame.level()
	var prog: Dictionary = LfGame.call_g("lf_level_progress", [], {"level": lvl, "into": 0, "need": 100, "total": 0})
	var look: Dictionary = LfGame.look()
	for k in _local_look:
		look[k] = _local_look[k]
	return {
		"level": int(prog.get("level", lvl)), "into": int(prog.get("into", 0)), "need": maxi(1, int(prog.get("need", 100))),
		"rank": LfGame.call_g("lf_rank", [], {"name": "Bronze", "i": 0, "pts": 0, "floor": 0, "next": -1}),
		"unlocks": LfGame.dconst("LF_UNLOCKS", LfGame.FALLBACK_UNLOCKS),
		"challenges": LfGame.call_g("lf_challenges", [], {"daily": [], "weekly": []}),
		"looks": LfGame.looks(), "look": look,
		"stats": LfGame.call_g("lf_stats", [], {}),
	}


func next_unlocks(d: Dictionary) -> Array:
	## The next three unlocks above this level: [[id, level]].
	var lvl := int(d.get("level", 1))
	var out: Array = []
	var t: Dictionary = d.get("unlocks", {})
	for id in t:
		if int(t[id]) > lvl:
			out.append([String(id), int(t[id])])
	out.sort_custom(func(a, b): return int(a[1]) < int(b[1]))
	return out.slice(0, 3)


func refresh() -> void:
	var keep := scroll_vertical
	for c in col.get_children():
		col.remove_child(c)
		c.queue_free()
	var d := data()
	_head(d)
	_rank(d)
	_unlocks(d)
	_challenges(d)
	_looks(d)
	_stats(d)
	_fit()
	set_deferred("scroll_vertical", keep)


func _section(text: String) -> VBoxContainer:
	col.add_child(VidKit.caption(text))
	var c := VidKit.card()
	col.add_child(VidKit.wrap(c))
	return c


func _head(d: Dictionary) -> void:
	var lvl := int(d.get("level", 1))
	var hero := VBoxContainer.new()
	hero.add_theme_constant_override("separation", 2)
	col.add_child(hero)
	var t := UI.display("LEVEL %d" % lvl, Kit.fs_figure())
	t.name = "Level"
	hero.add_child(t)
	var title := LfGame.title_name(String((d.get("look", {}) as Dictionary).get("title", "none")))
	var sub := AppWindow.line(title if title != "" else "Landfall", UI.sub(), Kit.fs_caption())
	sub.name = "TitleLine"
	hero.add_child(sub)
	var into := int(d.get("into", 0))
	var need := maxi(1, int(d.get("need", 100)))
	var bar := Bar.new()
	bar.name = "XpBar"
	bar.value = clampf(float(into) / float(need), 0.0, 1.0)
	col.add_child(bar)
	var l := AppWindow.line("%s of %s XP to level %d" % [Game.group(into), Game.group(need), lvl + 1], UI.sub(), Kit.fs_caption())
	l.name = "XpLine"
	col.add_child(l)


func _rank(d: Dictionary) -> void:
	var c := _section("Rank")
	var rk: Dictionary = d.get("rank", {})
	var pts := int(rk.get("pts", 0))
	var nxt := int(rk.get("next", -1))
	var names: Array = LfGame.dconst("LF_RANKS", ["Bronze", "Silver", "Gold", "Platinum", "Diamond", "Champion"])
	var i := int(rk.get("i", 0))
	var pr := VidKit.pair(String(rk.get("name", "Bronze")), "%s points" % Game.group(pts))
	pr.name = "RankLine"
	c.add_child(pr)
	var bar := Bar.new()
	bar.name = "RankBar"
	if nxt > 0:
		var fl := int(rk.get("floor", 0))
		bar.value = clampf(float(pts - fl) / float(maxi(1, nxt - fl)), 0.0, 1.0)
	else:
		bar.value = 1.0
	c.add_child(bar)
	var to := ""
	if nxt > 0 and i + 1 < names.size():
		to = "%s points to %s" % [Game.group(maxi(0, nxt - pts)), String(names[i + 1])]
	else:
		to = "You are at the top rank"
	var l := AppWindow.line(to, UI.sub(), Kit.fs_caption())
	l.name = "RankNext"
	c.add_child(l)


func _unlocks(d: Dictionary) -> void:
	var c := _section("Coming next")
	var nx := next_unlocks(d)
	if nx.is_empty():
		c.add_child(AppWindow.line("Everything is unlocked.", UI.sub(), Kit.fs_caption()))
		return
	for e in nx:
		var p := VidKit.pair(String(UNLOCK_NAMES.get(String(e[0]), String(e[0]).capitalize())), "Level %d" % int(e[1]))
		p.name = "Unlock_" + String(e[0])
		c.add_child(p)


func _challenges(d: Dictionary) -> void:
	var ch: Dictionary = d.get("challenges", {})
	for kind in ["daily", "weekly"]:
		var c := _section("Today's challenges" if kind == "daily" else "This week's challenges")
		var list: Array = ch.get(kind, [])
		if list.is_empty():
			c.add_child(AppWindow.line("None yet.", UI.sub(), Kit.fs_caption()))
		for e in list:
			var row := VBoxContainer.new()
			row.name = "Ch_%s" % String(e.get("id", ""))
			row.add_theme_constant_override("separation", 3)
			c.add_child(row)
			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 8)
			row.add_child(top)
			var done := bool(e.get("done", false))
			var t := AppWindow.line(String(e.get("text", "")), UI.TEXT if not done else UI.sub(), Kit.fs_secondary())
			top.add_child(t)
			var right := UI.label("Done" if done else "+%d XP" % int(e.get("xp", 0)), Kit.fs_caption(), UI.UP if done else UI.sub(), true)
			right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			top.add_child(right)
			var need := maxi(1, int(e.get("need", 1)))
			var have := mini(need, int(e.get("have", 0)))
			var bar := Bar.new()
			bar.value = float(have) / float(need)
			row.add_child(bar)
			row.add_child(AppWindow.line("%s of %s" % [Game.group(have), Game.group(need)], UI.sub(), Kit.fs_caption()))


func _looks(d: Dictionary) -> void:
	var look: Dictionary = d.get("look", {})
	var lvl := int(d.get("level", 1))
	var all: Dictionary = d.get("looks", {})
	for slot in ["border", "pattern", "flag", "title"]:
		var c := _section(String(SLOT_NAMES[slot]))
		var fl := HFlowContainer.new()
		fl.name = "Looks_" + slot
		fl.add_theme_constant_override("h_separation", 6)
		fl.add_theme_constant_override("v_separation", 6)
		c.add_child(fl)
		for e in all.get(slot, []):
			var id := String(e.get("id", ""))
			var need := int(e.get("lvl", 1))
			var locked := lvl < need
			var sw := LfLook.border(id) if slot == "border" else Color(0, 0, 0, 0)
			var p := Pick.new(String(e.get("name", id)), "Level %d" % need if locked else "", sw)
			p.name = "Look_%s_%s" % [slot, id]
			p.selected = String(look.get(slot, "")) == id
			p.locked = locked
			p.pressed.connect(_on_look.bind(p, slot, id, need, String(e.get("name", id))))
			fl.add_child(p)


func _on_look(p: Pick, slot: String, id: String, need: int, nm: String) -> void:
	if int(data().get("level", 1)) < need:
		AppWindow.no(p, "%s unlocks at level %d" % [nm, need])
		return
	if not sample.is_empty():
		(sample["look"] as Dictionary)[slot] = id
	elif LfGame.has("lf_set_look"):
		if not bool(LfGame.call_g("lf_set_look", [slot, id], false)):
			AppWindow.no(p, "Can't use that yet")
			return
	else:
		_local_look[slot] = id
	Kit.tick()
	refresh()
	looked.emit()


func current_look() -> Dictionary:
	return data().get("look", {})


func _stats(d: Dictionary) -> void:
	var c := _section("Stats")
	var st: Dictionary = d.get("stats", {})
	var w: Dictionary = st.get("wins", {})
	var rows := [
		["Played", Game.group(int(st.get("played", 0)))],
		["Wins", "Easy %d · Normal %d · Hard %d" % [int(w.get("easy", 0)), int(w.get("normal", 0)), int(w.get("hard", 0))]],
		["Knockouts", Game.group(int(st.get("kos", 0)))],
		["Land taken", Game.group(int(st.get("taken", 0)))],
	]
	for r in rows:
		var p := VidKit.pair(String(r[0]), String(r[1]))
		p.name = "Stat_" + String(r[0]).replace(" ", "")
		c.add_child(p)
	var best: Dictionary = st.get("best", {})
	var played: Dictionary = st.get("by_map", {})
	var parts: Array = []
	for m in MAP_NAMES:
		if int(played.get(m, 0)) > 0 and best.has(m):
			parts.append("%s %s" % [MAP_NAMES[m], PcLandfall.ordinal(int(best[m]))])
	var l := AppWindow.line("Best place: " + (" · ".join(parts) if not parts.is_empty() else "none yet"), UI.sub(), Kit.fs_caption())
	l.name = "BestPlaces"
	c.add_child(l)


## A thin progress bar: a dim track and a fill (your colour).
class Bar:
	extends Control
	var value := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 8)

	func _draw() -> void:
		var tr := Rect2(Vector2(0, size.y * 0.5 - 3.0), Vector2(size.x, 6.0))
		draw_colored_polygon(UI.rounded_rect_poly(tr, 3.0), UI.track())
		if value > 0.0:
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(tr.position, Vector2(maxf(6.0, tr.size.x * clampf(value, 0.0, 1.0)), tr.size.y)), 3.0), LfLook.color(1))


## A choice chip: its name, a line under it (a level, minutes), a swatch
## when it is a colour. Chosen: a bright edge. Locked: dim, and its level.
## 52 tall on a phone (a thumb), 40 on a computer. Drawn in code.
class Pick:
	extends Button
	var swatch := Color(0, 0, 0, 0)
	var sub := ""
	var selected := false:
		set(v):
			selected = v
			queue_redraw()
	var locked := false:
		set(v):
			locked = v
			queue_redraw()

	func _init(t := "", s := "", sw := Color(0, 0, 0, 0)) -> void:
		focus_mode = Control.FOCUS_NONE
		flat = true
		swatch = sw
		sub = s
		text = t
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		add_theme_font_override("font", UI.SEMI)
		add_theme_font_size_override("font_size", Kit.fs_secondary())
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, UI.box(Color(0, 0, 0, 0), 0, 14, 0))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			add_theme_color_override(k, Color(0, 0, 0, 0))   # the words are drawn in _draw
		custom_minimum_size.y = 52.0 if not Kit.desktop else 40.0
		var tw := UI.SEMI.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_secondary()).x
		var sw_w := UI.REG.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_caption()).x
		custom_minimum_size.x = maxf(maxf(tw, sw_w) + 28.0 + (22.0 if sw.a > 0.0 else 0.0), 48.0)

	func _draw() -> void:
		var rad := 6.0 if Kit.desktop else 10.0
		var poly := UI.rounded_rect_poly(Rect2(Vector2.ZERO, size).grow(-1.0), rad)
		if selected:
			draw_colored_polygon(poly, UI.SELECTED)
		elif is_hovered() and not locked:
			draw_colored_polygon(poly, UI.HOVER)
		var ring := poly.duplicate()
		ring.append(poly[0])
		draw_polyline(ring, UI.TEXT if selected else UI.DIM, 1.5 if selected else 1.0, true)
		var fs := Kit.fs_secondary()
		var cs := Kit.fs_caption()
		var tc: Color = UI.sub() if locked else UI.TEXT
		var tw := UI.SEMI.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sw_w := 22.0 if swatch.a > 0.0 else 0.0
		var x0 := (size.x - tw - sw_w) * 0.5
		var two := sub != ""
		var y := size.y * 0.5 + float(fs) * 0.36 - (float(cs) * 0.55 if two else 0.0)
		if sw_w > 0.0:
			var cc := Vector2(x0 + 8.0, size.y * 0.5 - (float(cs) * 0.55 if two else 0.0))
			draw_circle(cc, 8.0, Color(UI.BG, 0.9))
			draw_circle(cc, 6.5, Color(swatch, 0.45 if locked else 1.0))
		draw_string(UI.SEMI, Vector2(x0 + sw_w, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
		if two:
			var sw2 := UI.REG.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
			draw_string(UI.REG, Vector2((size.x - sw2) * 0.5, y + float(cs) * 1.25), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, UI.sub() if locked or not selected else UI.TEXT)
