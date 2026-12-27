class_name RebirthPage
extends Page
## Rebirth and the RBP tree. The top card says how many RBP a rebirth gives
## now; the map below is the tree: drag to move around, pinch or use + and -
## to zoom, tap a node to see what it gives and buy it.

var _rbp: Label
var _sub: Label
var _wait: Label   # what the points buy, and the forecast (C2)
var _good: Label   # C2: "Good time", when Game.rebirth_good_time() says so
var _go: Button
var _next: Button    # phones: what you can buy, one line a branch
var _btns: Control   # Spend points and Compare
var _spend: Button   # 1.10 B2: Spend points, cheapest nodes first, in one tap
var _view: TreeView
var _top_panel: Control
var _head: HBoxContainer      # RBP and facts, then (upright) Rebirth and ? on the same line
var _head_v: VBoxContainer
var _split: HBoxContainer   # wide: hero on the left, the map on the right
var _left: VBoxContainer


func _init() -> void:
	super("Rebirth", true)
	wide = true   # wide screens: the tree gets all the width beside its card
	if Kit.desktop:
		# A computer: pushed from anywhere (the first rebirth, the casino's
		# unlock), the tree gets the whole section area with its panel
		# beside it, as in Profile, not the narrow inspector (main.gd).
		# Profile hosts it as a view without a push, so this changes nothing there.
		set_meta("desk_full", true)


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # the map moves, not the page
	# One compact strip, so the map (the point of the page) gets the room:
	# RBP and two facts on the left, Rebirth and ? on the right.
	var top := card()
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	top.add_child(m)
	_head_v = VBoxContainer.new()
	_head_v.add_theme_constant_override("separation", 8)
	m.add_child(_head_v)
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 10)
	_head_v.add_child(_head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(hv)
	_rbp = UI.display("", 28)
	hv.add_child(_rbp)
	_sub = UI.label("", UI.FS_CAPTION, UI.sub())
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # wraps instead of widening the page
	_sub.custom_minimum_size.x = 96
	hv.add_child(_sub)
	_good = UI.label(GOOD, UI.FS_CAPTION, UI.TEXT, true)
	_good.name = "GoodTime"
	_good.visible = false
	hv.add_child(_good)
	_go = UI.pill("", UI.TEXT, UI.INK, 17, 14)
	_go.custom_minimum_size = Vector2(0, 48)
	_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_go.pressed.connect(_confirm)
	Kit.press_fx(_go)
	_head.add_child(_go)
	var info := UI.pill("?", UI.RAISED, UI.TEXT, 17, 16)
	info.custom_minimum_size = Vector2(48, 48)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.pressed.connect(_explain)
	Kit.press_fx(info)
	_head.add_child(info)
	_wait = UI.label("", UI.FS_CAPTION, UI.sub())
	_wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wait.visible = false
	_head_v.add_child(_wait)
	_spend = UI.pill("", UI.TEXT, UI.INK, 15, 24)
	_spend.name = "SpendPoints"
	UI.paint_outline(_spend, UI.TEXT, 24)   # Rebirth stays the card's one filled button
	_spend.custom_minimum_size = Vector2(0, 48)
	_spend.visible = false
	_spend.pressed.connect(spend_sheet)
	Kit.press_fx(_spend)
	_spend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Side by side, so the map keeps its height (a very narrow card wraps them).
	var btns := HFlowContainer.new()
	btns.add_theme_constant_override("h_separation", 8)
	btns.add_theme_constant_override("v_separation", 8)
	btns.add_child(_spend)
	_next = UI.pill("Compare", UI.RAISED, UI.TEXT, 15, 20)
	_next.name = "CompareNodes"
	_next.custom_minimum_size = Vector2(0, 48)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.size_flags_stretch_ratio = 0.02   # its own size beside Spend, the whole line when it wraps under it
	_next.visible = false
	_next.pressed.connect(next_sheet)
	Kit.press_fx(_next)
	btns.add_child(_next)
	_btns = btns
	_head_v.add_child(btns)
	_view = TreeView.new()
	_view.node_tapped.connect(_on_node)
	body.add_child(_view)
	_top_panel = top.get_parent()
	_top_panel.resized.connect(func(): Kit.layout_soon(_fit_map))   # a taller card leaves less room for the map
	_split = HBoxContainer.new()
	_split.add_theme_constant_override("separation", 16)
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 12)
	_left.custom_minimum_size.x = LEFT_MIN
	_split.add_child(_left)
	# Wide: the map's key stands in its own card under the hero (on the map
	# it sat over nodes and names on a short window, and the column was
	# empty under the card).
	var kc := card(_left)
	_key_card = kc.get_parent()
	padded(kc, 12, 0).add_child(KeyStrip.new())
	Kit.layout_changed.connect(func(_l: bool): _arrange())
	resized.connect(func(): Kit.layout_soon(_fit_map))   # a resized window gives the map its new room


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# The wide layout's columns are only in the tree when wide: free them
		# with the page when they aren't, or they stay behind (+2 per open).
		if _split != null and is_instance_valid(_split) and _split.get_parent() == null:
			_split.free()


static func _compact() -> bool:
	## A small phone (320 x 568 class): the header keeps to its short lines
	## so the map gets the room.
	return Kit.units.y < 700.0


func _head_tight() -> bool:
	## The points, Rebirth and ? don't fit on one line (a big number on a
	## 320 phone): Rebirth goes under the points.
	var w := _head_v.size.x if _head_v.size.x > 0.0 else Kit.column_width() - 48.0
	if not Kit.wide:
		w = minf(w, Kit.page_width() - 56.0)   # the card's real room: a row too wide has already stretched it
	var need := maxf(_rbp.get_minimum_size().x, _sub.custom_minimum_size.x) + _go.get_combined_minimum_size().x + 48.0 + 20.0
	return need > w


const LEFT_MIN := 250.0   # the hero column beside the map (wider on big screens)
const LEFT_MAX := 320.0


func _ready() -> void:
	super()
	if Kit.desktop:
		return
	_arrange()


var _key_card: Control   # wide: the map's key under the hero card


func _arrange() -> void:
	## One column: title, hero card, legend and the map one under another.
	## Wide: title, hero and legend in a left column; the map fills the
	## rest of the width and the height. The same nodes move, nothing is rebuilt.
	if _view == null:
		return
	var land := Kit.wide
	var nodes: Array = [_title_label, _top_panel]
	# The Rebirth button sits beside the RBP upright; under it in the narrow
	# sideways column.
	# A fold's cover (Kit.narrow) has no room beside the RBP either.
	var under := land or Kit.narrow() or _head_tight()
	var go_to: Container = _head_v if under else _head
	if _go.get_parent() != go_to:
		_go.get_parent().remove_child(_go)
		go_to.add_child(_go)
		if not under:
			_head.move_child(_go, 1)
	if land and _split.get_parent() == null:
		for n in nodes:
			if n != null and n.get_parent() != null:
				n.get_parent().remove_child(n)
				_left.add_child(n)
		_view.get_parent().remove_child(_view)
		_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_split.add_child(_view)
		body.add_child(_split)
		_left.move_child(_key_card, -1)
	elif not land and _split.get_parent() != null:
		body.remove_child(_split)
		for n in nodes:
			if n != null and n.get_parent() == _left:
				_left.remove_child(n)
				body.add_child(n)
		_split.remove_child(_view)
		body.add_child(_view)
	# A short sideways phone has no height to spare for the key's card: the
	# key stays on the map there, so the map still fits the screen.
	var key_card := land and not Kit.short
	_key_card.visible = key_card
	_view.show_legend = not key_card
	_fit_map.call_deferred()


func _fit_map() -> void:
	# The map fills what's left of the screen: down to the bottom bar, or to
	# the bottom edge when the tabs are a rail on the left.
	await get_tree().process_frame
	if not is_instance_valid(_view) or not is_inside_tree():
		return
	_left.custom_minimum_size.x = clampf(Kit.page_width() * 0.24, LEFT_MIN, LEFT_MAX)
	var used := _view.global_position.y - global_position.y + scroll.scroll_vertical
	var room := size.y - used - (24.0 if Kit.rail else 104.0)
	var floor_h := 240.0 if Kit.short or _compact() else 320.0   # a short window still shows a usable map
	var want := maxf(floor_h, room)
	if absf(_view.custom_minimum_size.y - want) > 0.5:
		_view.custom_minimum_size.y = want
	# Too short for the map under the card (a short, narrow split screen):
	# the page scrolls so the whole map and its buttons can be reached.
	# Drags on the map still move the map.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if room < floor_h - 0.5 else ScrollContainer.SCROLL_MODE_DISABLED


func refresh() -> void:
	if Kit.desktop:
		_refresh_desk()
		return
	if _rbp == null:
		return
	var done := tree_complete()
	_rbp.text = ("%s spare" if done else "%s point" if Game.rbp_free() == 1 else "%s points") % Game.points_short(Game.rbp_free(), 100000)
	var pend := Game.rebirth_pending()
	_sub.text = "Tree complete" if done else "To spend"   # 1.10: the big number is points to spend (the tree shows the nodes)
	# With the whole tree owned a rebirth still opens (never a dead end):
	# its points are kept as spare points for any new nodes.
	if Game.twist_picking():
		_go.text = PICK_BTN   # C4: straight after a rebirth, the run's twist
		Page.set_enabled(_go, true)
	elif pend > 0:
		_go.text = "Rebirth +%s" % Game.points_short(pend)
		Page.set_enabled(_go, true)
	else:
		_go.text = "Rebirth at %s" % Game.money_short(Game.rebirth_at())
		Page.set_enabled(_go, false)
	# What the points would buy (a6 #14), then the forecast: now against a
	# round net worth later (C2), so waiting can be weighed on the page.
	var ready := pend > 0
	var tw := twist_line()
	_wait.visible = ready or (done and not _compact()) or tw != "" or plan_missed()   # a small phone: the Mastery button says it
	if done:
		_wait.text = SPARE
	elif ready:
		_wait.text = short_line()   # the rest is behind ? and on the confirm
	else:
		_wait.text = tw if Game.twist_picking() else (plan_short() if _compact() else plan_now())
	_good.visible = Game.rebirth_good_time()
	if not Kit.wide and _go.get_parent() == _head and _head_tight():
		_arrange.call_deferred()   # a longer number no longer fits beside the button
	elif not Kit.wide and not Kit.narrow() and _go.get_parent() == _head_v and not _head_tight():
		_arrange.call_deferred()   # and back: turned sideways, it was placed by the old, narrower width
	_refresh_spend()
	if _view:
		_view.redraw_if_changed()


static func tree_complete() -> bool:
	## Every node owned.
	return Game.tree_complete()


const GOOD := "Good time"
const GOOD_HOW := "Good time: waiting won't give you more points per day."
const GOOD_YOUNG := "Good time: early rebirths start the next run quicker. Waiting would give more points."


static func good_how() -> String:
	## The sentence that matches why it is a Good time (Game.rebirth_good_time):
	## the young-tree rule for the first rebirths, else waiting has stopped paying.
	return GOOD_YOUNG if Game.rebirths() < Data.REBIRTH_BONUS.size() else GOOD_HOW


static func pts(n: int, kind := "") -> String:
	## "1 point", "47 points", and with a kind "1 spare point".
	return "%s %spoint%s" % [Game.group(n), kind, "" if n == 1 else "s"]


static func good_detail() -> String:
	## The Good time rule in full (Game.rebirth_good_time()): the first
	## rebirths (while Data.REBIRTH_BONUS pays) as soon as they open.
	return "Good time: your first %d rebirths as soon as they open (each run starts quicker), then once waiting stops adding to your points per day. It waits while a megaproject's last stage is being built." % Data.REBIRTH_BONUS.size()


static func forecast_line(unit := "pts") -> String:
	## C2, two labelled lines (1.10): "Now: 100 pts · Wait to £20B: 141 pts (+41%)" (1.11.x, one line). Both from
	## Game.rebirth_forecast() (Game.rbp_for, the number paid). Before a
	## rebirth opens: where it opens and what it gives there.
	var f := Game.rebirth_forecast()
	if int(f["now"]) <= 0:
		var least := Game.rebirth_min()
		return "Opens at %s: %s points" % [Game.money_short(Game.rebirth_at()), Game.group(Game.with_bonus(Game.with_twist(Game.rbp_for(least)), least))] + bonus_line() + ("\n" + twist_line() if twist_line() != "" else "")
	return "Now: %s %s · Wait to %s: %s %s (%+d%%)" % [Game.group(int(f["now"])), unit, Game.money_short(float(f["at"])),
		Game.group(int(f["later"])), unit, int(f["pct"])] + bonus_line() + ("\n" + twist_line() if twist_line() != "" else "")


static func short_line() -> String:
	## The page's one line once a rebirth is open: what waiting would add
	## (Game.rebirth_forecast), then the run's plan.
	var f := Game.rebirth_forecast()
	if int(f["now"]) > 0 and int(f["later"]) <= int(f["now"]):   # r8: a Race that would run out ("+-16%")
		return "Waiting to %s gives no more points%s." % [Game.money_short(float(f["at"])), " (your %s would be over)" % String(Game.run_twist()["name"]) if Game.twist_pts_on() else ""] + ("\n" + plan_short() if plan_short() != "" else "")
	return "Or wait to %s for +%d%%%s." % [Game.money_short(float(f["at"])), int(f["pct"]), wait_text(float(f["at"]))] + ("\n" + plan_short() if plan_short() != "" else "")


static func wait_text(at: float) -> String:
	## ", within 2d 4h": how long until net worth reaches `at` at today's
	## income (it grows, so usually sooner). "" when that is over 30 days.
	var inc := Game.income_per_hour
	if inc <= 0.0:
		return ""
	var s := maxf(0.0, at - Game.net_worth()) / inc * 3600.0
	return ", within %s" % UI.dur(maxf(60.0, s)) if s <= 30.0 * 86400.0 else ""


const PLAN_MISSED := Data.PLAN_MISSED


static func plan_missed() -> bool:
	## The choice closed by itself (an hour, or a 4th company): Calm was taken
	## for you. A pick, Calm too, clears counters.twist_pick.
	return Game.plan_missed()


static func choose_by_line() -> String:
	## Said before the choice closes (Game.twist_picking's two limits).
	return "Choose within %s, before your %dth company. After that it is Calm." % [
		UI.dur(maxf(0.0, Data.RUN_TWIST_PICK_S - Game.run_age())), Data.REBIRTH_GIFT + 1]


static func plan_now() -> String:
	## plan_short() and what the plan changes, before a rebirth is open.
	if plan_missed() or plan_short() == "":
		return plan_short()
	return plan_short() + "\n" + String(Game.run_twist()["line"])


static func plan_short() -> String:
	## "Plan: Race · 2d left" ("" on a Calm run you chose).
	if plan_missed():
		return PLAN_MISSED
	if twist_line() == "" or Game.twist_picking():
		return ""
	var s := "Plan: %s" % String(Game.run_twist()["name"])
	var lim := Game.twist_days(Game.run_twist_i())
	if lim > 0.0:
		var left := lim * 86400.0 - Game.run_age()
		s += " · extra points gone" if left <= 0.0 else " · %s left" % UI.dur(left)
	return s


static func bonus_line() -> String:
	## C2: while the first rebirths pay a bonus, say how much of the points
	## shown it is (Game.rebirth_bonus, the number paid). Empty after them.
	var g := maxf(Game.run_gain() + Game.claims_waiting(), Game.rebirth_min())
	var extra := Game.rebirth_bonus(Game.with_twist(Game.rbp_for(g)), g)
	if extra <= 0:
		return ""
	return "\nIncludes %s bonus points (first rebirths)." % Game.group(extra)


# ==== run twists (C4) ====================================================
const PICK_BTN := "Pick a plan"
const PICK_TITLE := "Plan this run"


static func twist_text(i: int) -> String:
	## "Small empire · +15% points" (Data's numbers).
	var t: Dictionary = Data.RUN_TWISTS[i]
	if float(t["pts"]) <= 0.0:
		return String(t["name"])
	return "%s · +%d%% points" % [String(t["name"]), roundi(Game.twist_pts(i) * 100.0)]


static func twist_line() -> String:
	## What this run's twist does, for the page: "" on a Calm run.
	var t := Game.run_twist()
	if Game.twist_picking():
		return "Pick a plan for this run. " + choose_by_line()
	if float(t.get("pts", 0.0)) <= 0.0:
		return ""
	var s := "This run: %s. %s" % [twist_text(Game.run_twist_i()), plan_line(Game.run_twist_i())]
	var lim := Game.twist_days(Game.run_twist_i())
	if lim > 0.0:
		var left := lim * 86400.0 - Game.run_age()
		s += " Extra points gone." if left <= 0.0 else " %s left." % UI.dur(left)
	return s


static func plan_line(i: int) -> String:
	## What plan i changes, in a line; Race says how long you have.
	var s := String(Data.RUN_TWISTS[i]["line"])
	var lim := Game.twist_days(i)
	return "Finish within %s for the extra points." % UI.dur(lim * 86400.0) if Data.RUN_TWISTS[i].has("race") else s


static func hold_taps(root: Control, ms := 800) -> void:
	## D9: the twist sheet opens under the finger, so a second tap of the same
	## double tap must not pick whatever sits there: its buttons ignore touches
	## for a moment (the card still takes them, so nothing falls through).
	if root == null or not is_instance_valid(root) or Time.get_ticks_msec() - int(root.get_meta("opened_ms", 0)) > 2000:   # an older sheet returned by the dedupe is left alone
		return
	var held: Array = []
	for b in root.find_children("*", "BaseButton", true, false):
		held.append([b, (b as Control).mouse_filter])
		(b as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if held.is_empty():
		return
	root.set_meta("taps_held", true)
	var rid := root.get_instance_id()   # an id, not the sheet: it may close (and go) before the time is up
	Kit.get_tree().create_timer(float(ms) / 1000.0).timeout.connect(func():
		if is_instance_id_valid(rid):
			instance_from_id(rid).set_meta("taps_held", false)
		for h in held:
			if is_instance_valid(h[0]):
				(h[0] as Control).mouse_filter = h[1])


static func pick_twist_sheet() -> void:
	## The plans offered, each a card with what it changes and its extra
	## points. Calm is always one, so nobody has to take a plan.
	if not Game.twist_picking():
		return
	var box := VBoxContainer.new()
	box.name = "PlanCards"
	box.add_theme_constant_override("separation", 10)
	var calm: Dictionary = {}
	for i in Game.twist_offer():
		if float(Data.RUN_TWISTS[i]["pts"]) <= 0.0:
			calm = {"text": "%s: no plan" % String(Data.RUN_TWISTS[i]["name"]), "style": "plain", "call": _take_plan.bind(i)}
		else:
			box.add_child(_plan_card(i))
	var root := Kit.sheet(PICK_TITLE, "A plan lasts until your next rebirth, which then pays extra points.\n" + choose_by_line(), [calm], true, box)
	hold_taps(root)


static func _take_plan(i: int) -> void:
	if Game.pick_twist(i):
		Kit.tick()
		Kit.toast(String(Data.RUN_TWISTS[i]["name"]), true)
	elif plan_missed():
		Kit.toast(PLAN_MISSED)


static func _plan_card(i: int) -> Control:
	## One plan: its name, its points, what it changes. The whole card is the button.
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 14))
	var m := MarginContainer.new()
	for sd in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + sd, 14)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var nm := UI.label(String(Data.RUN_TWISTS[i]["name"]), UI.FS_BODY, UI.TEXT, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	top.add_child(UI.label("+%d%% points" % roundi(Game.twist_pts(i) * 100.0), UI.FS_SECONDARY, UI.TEXT, true))
	var l := UI.label(plan_line(i).replace(". ", ".\n"), UI.FS_SECONDARY, UI.sub())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var b := Button.new()
	b.name = "Plan_" + String(Data.RUN_TWISTS[i]["id"])
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = ""
	b.pressed.connect(func():
		Kit.close_top()
		_take_plan(i))
	Kit.press_fx(b)
	card.add_child(b)
	return card


func _explain() -> void:
	Kit.tick()
	# Three figures; the words behind them (bonus, plan, Good time) are under Details.
	var rows: Array = []
	for r in help_rows():
		var b := Kit.list_row(String(r[0]), String(r[1]), null, false, Kit.sheet_width() - (48.0 if Kit.desktop else 40.0))
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.append(b)
	if Kit.desktop and Game.rebirths() > 0:
		var rb := Kit.list_row("Rebirths so far", Game.group(Game.rebirths()), null, false, Kit.sheet_width() - 48.0)
		rb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.append(rb)
	var box: Control = Kit.list_block(rows)
	box.name = "HelpRows"
	if Kit.desktop:
		# A computer: how to buy, and what the map's looks and shapes mean.
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 16)
		col.add_child(box)
		var how := UI.label("Buy nodes next to yours. Ctrl+F finds one.", Kit.fs_secondary(), UI.sub())
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(how)
		var key := KeyStrip.new()
		key.custom_minimum_size.x = Kit.sheet_width() - 48.0
		col.add_child(key)
		box = col
	Kit.sheet("Rebirth", "Start again for tree points. Nodes stay forever.",
		[{"text": "Details", "style": "secondary", "call": details_sheet},
		 {"text": "Got it", "style": "primary"}], true, box)


static func help_rows() -> Array:
	## [label, figure] for the ? sheet: the numbers forecast_line() says.
	var f := Game.rebirth_forecast()
	if int(f["now"]) <= 0:
		var least := Game.rebirth_min()
		return [["Opens at", Game.money_short(Game.rebirth_at())],
			["Net worth now", Game.money_short(Game.net_worth())],
			["Pays then", pts(Game.with_bonus(Game.with_twist(Game.rbp_for(least)), least))]]
	return [["Rebirth now", pts(int(f["now"]))],
		["Wait to %s" % Game.money_short(float(f["at"])), "%s (+%d%%)" % [pts(int(f["later"])), int(f["pct"])]],
		["Good time", ("Yes: quicker next run" if Game.rebirths() < Data.REBIRTH_BONUS.size() else "Yes: waiting adds little") if Game.rebirth_good_time() else "Not yet"]]


# What a rebirth takes, as Game.do_rebirth() does it. One plain label per
# saved field, so the list can't drift: a test checks every REBIRTH_RESET and
# REBIRTH_KEEP key has one here. "" means nothing a player owns or sees.
const RESET_LABELS := {"away_card": "", "cash": "cash", "level": "level", "boost_until": "boosts", "boost_ready_at": "boosts",
	"ibost_until": "boosts", "ibost_ready_at": "boosts", "frenzy_until": "boosts", "rush_until": "boosts", "biz": "companies", "mega": "megaprojects",
	"shares": "shares", "coins": "coins (locked ones too)", "props": "property", "items": "items",
	"mergers": "mergers", "synergies": "partners", "miners": "miners", "mine_target": "miners",
	"pc": "your PC (apps and parts)", "bot": "the Bot Trader", "recordings": "recordings",
	"upgrades": "head office", "away_lv": "Away time steps", "auto_level": "auto clicker",
	"bank": "the bank (savings, terms)", "home": "your home", "deal": "the deal on offer", "history": "",
	"rewards": "", "payouts": ""}
# Reset, but paid to cash first (do_rebirth: claim_all, _pay_out, _bot_rebirth,
# _rake_rebirth), so they count in this rebirth's points.
const PAID_FIRST := ["rewards to claim", "order deals", "running jobs", "the Bot Trader's balance", "a waiting jackpot", "casino rakeback"]
const KEEP_LABELS := {"total_earned": "stats", "taps": "stats", "boosts_used": "stats", "prices": "", "price_hist": "",
	"hist_q": "", "hist_h": "", "hist_m": "", "market": "", "moods": "", "coin_shift": "", "trends": "", "fair_log": "",
	"news": "", "mine_eff": "", "achieved": "achievements", "counters": "stats", "daily": "goals", "weekly": "goals",
	"season": "goals", "calendar": "goals", "monthly": "goals", "visits": "", "deal_wait": "", "div_hour": "",
	"ui": "settings", "streak": "streak", "streak_day": "streak", "sun_wait": "", "sun_day": "", "sun_count": "",
	"vibrate": "settings", "div_reinvest": "settings", "auto_deposit": "settings", "smart_spend": "settings",
	"reduce_motion": "settings", "started_at": "", "rebirth": "the tree and points", "casino": "the casino unlock",
	"house_seed": "", "mine_autosell": "settings", "videos": "your channel", "channel": "your channel",
	"sol_version": "", "rbp_x": "", "pip": "settings", "unlocks": "pages you've opened", "lf": "Landfall progress"}

# The confirm's two short rows (a3 H3); the full list is behind Details.
const LOSE_SHORT := "Everything you own: money, companies, investments, PC and casino chips."


static func lose_short() -> String:
	## What a rebirth resets, and the megaproject it would cut short.
	var i := Game.mega_current()
	if i < 0 or (Game.mega_stage(i) <= 0 and not Game.mega_building()):
		return LOSE_SHORT + (" Megaprojects too." if Game.megas_done() > 0 else "")
	return LOSE_SHORT + " %s too: stage %d of %d, unfinished." % [String(Data.MEGAPROJECTS[i]["name"]), mini(Game.mega_stage(i) + 1, Data.MEGA_STAGES), Data.MEGA_STAGES]


const KEEP_SHORT := "The tree, points, achievements, goals and settings."


static func _labels(keys: Array, names: Dictionary) -> Array:
	## The labels for keys, in order, each once, blanks left out.
	var out: Array = []
	for k in keys:
		var l := String(names.get(k, ""))
		if l != "" and not out.has(l):
			out.append(l)
	return out


static func _and_list(parts: Array) -> String:
	## "a, b and c".
	if parts.size() < 2:
		return "".join(parts)
	return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + String(parts.back())


static func lost_text() -> String:
	return "You lose: %s. An open loan is wiped." % _and_list(_labels(Game.REBIRTH_RESET, RESET_LABELS) + _casino_lost())


static func _casino_lost() -> Array:
	## Chips go too: the casino itself is kept (its unlock), its chips are not.
	var casino := ["casino chips"]
	if Game.casino_waiting_stake() > 0.0:   # r13: these went without a word
		casino.append("the Tower climb you left (%s bet)" % Game.money_short(Game.casino_waiting_stake()))
	if Game.waiting_spins() > 0:
		casino.append("%d free spins waiting" % Game.waiting_spins())
	return casino


static func paid_text() -> String:
	return "Paid to cash first, so they count in your points: %s. A Casino night ends first, as if you left." % _and_list(PAID_FIRST)


static func gift_line() -> String:
	## What the new run starts with (Game._rebirth_gift), its count from Data.
	return "Your first %d companies come open again, one unit each, free." % Data.REBIRTH_GIFT


static func kept_text() -> String:
	var keep := _labels(Game.REBIRTH_KEEP, KEEP_LABELS)
	keep.erase("the tree and points")
	return "You keep: %s." % _and_list(["the tree and points"] + keep)


static func channel_line() -> String:
	## What a rebirth does to a video channel (Game._videos_rebirth), its
	## shares read from Data.
	return "Channel: keeps %d%% of its subscribers and %d%% of its editing skill. Old videos lose pay still to come; recordings, edited videos, uploads, the editor, offers and brand-deal pay go. The head start and new-channel boost come back." % [
		roundi(Data.VID_REBIRTH_SUBS * 100.0), roundi(Data.VID_REBIRTH_SKILL * 100.0)]


static func channel_short() -> String:
	return "Keeps %d%% of subscribers and %d%% of editing skill." % [
		roundi(Data.VID_REBIRTH_SUBS * 100.0), roundi(Data.VID_REBIRTH_SKILL * 100.0)]


static func has_channel() -> bool:
	return float(Game.channel.get("subs", 0.0)) > 0.0 or not Game.videos.is_empty() or not Game.recordings.is_empty()


static func full_list() -> String:
	return "\n\n".join([lost_text(), kept_text(), paid_text(), good_detail(), channel_line()])


static func details_sheet() -> void:
	Kit.tick()
	Kit.sheet("What a rebirth takes", "", [{"text": "Close", "style": "plain"}], true, details_blocks())


static func details_lists() -> Array:
	## What a rebirth takes, as short lists: [heading, items, two across].
	## The same facts as full_list(), from the same labels and Data.
	var lost := _labels(Game.REBIRTH_RESET, RESET_LABELS)
	lost.append_array(_casino_lost())
	lost.append("any loan (cleared)")
	var keep := _labels(Game.REBIRTH_KEEP, KEEP_LABELS)
	keep.erase("the tree and points")
	keep.push_front("the tree and points")
	var points: Array = []
	for ln in forecast_line("points").trim_suffix(".").split("\n"):
		for part in ln.split(" · Wait"):
			points.append(part if not part.begins_with(" to ") else "Wait" + part)
	points.append("Money paid to you first counts too")
	points.append("A plan's first go adds %d%%" % roundi(Data.PLAN_FIRST_PTS * 100.0))
	var good: Array = ["Your first %d rebirths, as soon as they open" % Data.REBIRTH_BONUS.size(),
		"Later, once waiting stops adding points per day", "Not while a megaproject's last stage is building"]
	if Game.rebirth_good_time():
		good.push_front("Now: " + good_how().trim_prefix("Good time: ").trim_suffix("."))
	var out: Array = [["You lose", lost, true], ["You keep", keep, true],
		["Paid to you first", PAID_FIRST + ["a Casino night (it ends)"], true],
		["Building again", ["Early units and expansions cost %d%% less" % roundi((1.0 - Data.BLUEPRINT_X) * 100.0),
			"They build %d%% quicker" % roundi((1.0 - Data.BLUEPRINT_T) * 100.0), "Opening a company costs the same"], false],
		["Points", points, false], ["Good time", good, false]]
	if has_channel():
		out.append(["Your channel", ["Keeps %d%% of its subscribers" % roundi(Data.VID_REBIRTH_SUBS * 100.0),
			"Keeps %d%% of its editing skill" % roundi(Data.VID_REBIRTH_SKILL * 100.0), "Loses pay still to come on old videos",
			"Loses recordings, edited videos, uploads, the editor, offers and brand-deal pay",
			"Gets the head start and new-channel boost again"], false])
	return out


static func details_blocks() -> Control:
	## details_lists() as headed lists, one thing a line: short ones two
	## across, so they are looked down, not read through.
	var box := VBoxContainer.new()
	box.name = "DetailsBlocks"
	box.set_meta("wide_sheet", true)
	box.add_theme_constant_override("separation", 20)
	for d in details_lists():
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		box.add_child(v)
		v.add_child(UI.label(String(d[0]), Kit.fs_section() if Kit.desktop else UI.FS_BODY, UI.TEXT, true))
		var g := GridContainer.new()
		g.columns = (3 if Kit.desktop else 2) if bool(d[2]) else 1
		g.add_theme_constant_override("h_separation", 12)
		g.add_theme_constant_override("v_separation", 6)
		v.add_child(g)
		for t in d[1]:
			var l := UI.label(_first_up(String(t)), Kit.fs_secondary(), UI.sub())
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			g.add_child(l)
	return box


static func _first_up(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


func _confirm() -> void:
	if Game.twist_picking():
		pick_twist_sheet()
		return
	var pend := Game.rebirth_pending()
	if pend <= 0:
		# Greyed, but a tap still says why (never a silent grey button).
		Motion.shake(_go)
		Kit.toast("Opens at %s net worth" % Game.money_short(Game.rebirth_at()))
		return
	Kit.tick()
	# One summary line (the forecast is on the page and behind ?).
	var head := buys_line(pend)
	var said := [pend]   # the points the sheet shows now (_follow keeps it true)
	var sh := Kit.sheet("Rebirth for %s?" % pts(pend), head,
		[{"text": "Rebirth · +%s" % pts(pend), "style": "primary", "call": func(): _do_rebirth(int(said[0]))},
		 {"text": "Not yet", "style": "plain"}], true, lose_keep())
	if Kit.desktop and sh != null:
		# A stray Enter must never reset the run: Enter and the focus sit on Not yet.
		for n in sh.find_children("*", "Button", true, false):
			if (n as Button).text == "Not yet":
				Kit.set_default(sh, n, true)
				break
	if sh != null:
		_follow(sh, said)


static func _follow(sh: Control, said: Array) -> void:
	## Prices move, and Race's days or a good time can end, with the sheet
	## open: its title, line and button follow the points a rebirth pays now.
	var marks := {}
	for n in sh.find_children("*", "", true, false):
		if not (n is Label or n is Button):
			continue
		var t := String(n.get("text"))
		if t == "Rebirth for %s?" % pts(said[0]):
			marks["title"] = n
		elif t == buys_line(said[0]):
			marks["body"] = n
		elif t == "Rebirth · +%s" % pts(said[0]):
			marks["go"] = n
		elif n.name == "GoodTime":
			marks["good"] = n
	var paint := func():
		var now_p := Game.rebirth_pending()
		if now_p == int(said[0]) or now_p <= 0:
			return
		said[0] = now_p
		for k in marks:
			if not is_instance_valid(marks[k]):
				return
		if marks.has("title"):
			marks["title"].text = "Rebirth for %s?" % pts(now_p)
		if marks.has("body"):
			marks["body"].text = buys_line(now_p)
		if marks.has("go"):
			marks["go"].text = "Rebirth · +%s" % pts(now_p)
		if marks.has("good"):
			marks["good"].visible = Game.rebirth_good_time()
	Game.changed.connect(paint)
	sh.tree_exiting.connect(func():
		if Game.changed.is_connected(paint):
			Game.changed.disconnect(paint))


static func blueprint_line() -> String:
	## Blueprints cover units and expansions in the early stages (up to
	## Data.BLUEPRINT_MAX); opening a company always costs full price.
	return "Early units and expansions you had before cost %d%% less, and build %d%% quicker. Opening a company costs the same." % [int(round((1.0 - Data.BLUEPRINT_X) * 100.0)), int(round((1.0 - Data.BLUEPRINT_T) * 100.0))]


static func lose_keep() -> Control:
	## Lose, Keep and Start as icon rows; the full lists (and what building
	## again costs) one tap away.
	var box := VBoxContainer.new()
	box.name = "LoseKeep"
	box.add_theme_constant_override("separation", 10)
	if Game.rebirth_good_time():
		var g := UI.label(GOOD, UI.FS_SECONDARY, UI.TEXT, true)   # its own line, never the tail of the one above
		g.name = "GoodTime"
		box.add_child(g)
	var specs: Array = [["close", "Lose", lose_short(), UI.sub()]]
	if has_channel():
		specs.append(["film-strip", "Channel", channel_short(), UI.sub()])   # 1.7: what a channel keeps and loses
	specs.append(["check", "Keep", KEEP_SHORT, UI.TEXT])
	specs.append(["rocket", "Start", gift_line(), UI.TEXT])   # r5: the new run's first companies come open
	for spec in specs:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		box.add_child(h)
		var ic := Icon.new(String(spec[0]), spec[3], 22.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UI.label(String(spec[1]), UI.FS_SECONDARY, UI.TEXT, true))
		var l := UI.label(String(spec[2]), UI.FS_SECONDARY, UI.sub())
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	var more := UI.text_btn("Details")
	more.name = "FullList"
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := more.get_theme_stylebox(st)
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).content_margin_left = 34   # lines up with the rows' text
	more.pressed.connect(details_sheet)
	Kit.press_fx(more)
	box.add_child(more)
	return box


static func buy_plan(points: int, branch := "") -> Array:
	## What `points` more would buy on the tree now: the cheapest open node,
	## again and again, with the rules buy_node() uses (linked to one you
	## own, its own cost, spent from what you have). Ids in buying order.
	## branch: only that branch's nodes.
	var owned := {}
	for n in RebirthTree.nodes():
		if Game.node_owned(String(n["id"])):
			owned[String(n["id"])] = true
	var left := Game.rbp_free() + maxi(0, points)
	var out: Array = []
	# Which nodes each one opens, then the open ones by place in the tree: a
	# buy only looks at those, so a whole tree's worth is quick (no limit).
	var all := RebirthTree.nodes()
	var opens := {}
	var ready := {}
	for i in all.size():
		var n: Dictionary = all[i]
		if owned.has(String(n["id"])) or (branch != "" and String(n["branch"]) != branch):
			continue
		for l in n.get("links", []):
			if owned.has(String(l)):
				ready[i] = int(n["cost"])
			else:
				if not opens.has(String(l)):
					opens[String(l)] = []
				(opens[String(l)] as Array).append(i)
	while not ready.is_empty():
		var best := -1
		for i in ready:
			if best < 0 or ready[i] < ready[best] or (ready[i] == ready[best] and i < best):
				best = i
		if ready[best] > left:
			break
		left -= int(ready[best])
		ready.erase(best)
		var id := String(all[best]["id"])
		owned[id] = true
		out.append(id)
		for i in opens.get(id, []):
			if not owned.has(String(all[i]["id"])):
				ready[i] = int(all[i]["cost"])
	return out


# ==== Spend points (1.10 B2) ===============================================
# Nodes stay forever, so a late run's chore was tapping 50 nodes one by one.
# One button buys the cheapest open nodes in order (buy_plan, the same rule as
# the "With N points" line), after one sheet. It shows from two nodes up.
const SPEND_MIN := 2


static func spend_text(plan: Array) -> String:
	## "Spend 2,816 points · 82 nodes" (the points the plan really costs).
	var cost := 0
	for nid in plan:
		cost += int(RebirthTree.node(String(nid))["cost"])
	return "Spend %s · %d nodes" % [pts(cost), plan.size()]


static func next_nodes() -> Array:
	## The cheapest node you can buy now in each branch, cheapest first.
	var free := Game.rbp_free()
	var by := {}
	for n in RebirthTree.nodes():
		var id := String(n["id"])
		if id == "core" or int(n["cost"]) > free or Game.node_owned(id) or not Game.node_open(id):
			continue
		var b := String(n["branch"])
		if not by.has(b) or int(n["cost"]) < int(by[b]["cost"]):
			by[b] = n
	var out: Array = by.values()
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x["cost"]) < int(y["cost"]) if int(x["cost"]) != int(y["cost"]) else String(x["id"]) < String(y["id"]))
	return out


func next_sheet() -> void:
	## What each would give and its price, so they can be compared without
	## opening them one by one. A line opens the node's own sheet: it never buys.
	Kit.tick()
	var opts: Array = []
	var idle: Array = []   # held by the game's limit today: last, never the first pick
	for n in next_nodes():
		var real := Game.rb_real(n["fx"])
		var held := (n["fx"] as Dictionary).keys().all(func(k): return real.has(String(k) + "_full"))
		(idle if held else opts).append([String(n["id"]), RebirthTree.describe(n["fx"], real), null, pts(int(n["cost"]))])
	opts.append_array(idle)
	if opts.is_empty():
		return
	Kit.pick("What you can buy", opts, null, _on_node, "The next one in each branch. %s to spend." % pts(Game.rbp_free()))


func _refresh_spend() -> void:
	_refresh_spend_btn()
	if _next == null:
		return   # a computer: the panel beside the map
	_next.visible = not tree_complete() and next_nodes().size() >= 2   # one alone: nothing to compare
	_btns.visible = _spend.visible or _next.visible
	if _next.visible and _spend.visible:
		var room := minf(Kit.column_width(), Kit.page_width()) - 56.0
		if _spend.get_combined_minimum_size().x + _next.get_combined_minimum_size().x + 8.0 > room:
			_spend.text = _spend.text.get_slice(" · ", 0)   # both on one line: the sheet says how many


func _refresh_spend_btn() -> void:
	if _spend == null:
		return
	if tree_complete():
		# 1.10 B1: the tree is done, so the same button opens Mastery.
		_spend.visible = true
		if not _d_spend_short:
			_spend.text = mastery_text()
		return
	var plan := buy_plan(0)
	_spend.visible = plan.size() >= SPEND_MIN
	if _spend.visible:
		_spend.text = spend_text(plan).get_slice(" · ", 0) if _d_spend_short else spend_text(plan)


static func mastery_text() -> String:
	return "Mastery · %s" % pts(Game.rbp_free())


func spend_sheet() -> void:
	if tree_complete():
		Kit.tick()
		push_page.emit(MasteryPage.new())
		return
	var plan := buy_plan(0)
	if plan.size() < 1:
		Motion.shake(_spend)
		Kit.toast("Not enough for a node yet")
		return
	Kit.tick()
	# Where the points go is the choice: one branch deep, or a little of each.
	var opts: Array = [["", "A bit of each", null, _nodes_word(plan.size())]]
	for b in RebirthTree.BRANCHES:
		var bp := buy_plan(0, String(b[0]))
		if not bp.is_empty():
			opts.append([String(b[0]), String(b[1]), null, branch_gain(String(b[0]), bp)])
	if opts.size() <= 2:   # one branch open: nothing to choose
		_spend_confirm("")
		return
	Kit.pick("Where do the points go?", opts, null, _spend_confirm, "%s to spend." % pts(Game.rbp_free()))


func _spend_confirm(branch) -> void:
	## The chosen branch ("": the cheapest anywhere), its price and what it adds.
	var plan := buy_plan(0, String(branch))
	if plan.is_empty():
		return
	var fx := plan_fx(plan)
	var where := "Cheapest first, all over the tree." if String(branch) == "" else "All in %s." % branch_name(String(branch))
	var sh := Kit.sheet((spend_text(plan) if Kit.desktop else spend_text(plan).get_slice(" · ", 0)) + "?", "%s\n%s.\nNodes stay forever." % [where, RebirthTree.describe(fx, Game.rb_real(fx))],
		[{"text": "Buy %s" % _nodes_word(plan.size()), "style": "primary", "call": func(): _do_spend(plan)},
		 {"text": "Not yet", "style": "plain", "default": true}])   # r6: Enter never buys nodes that stay forever
	hold_taps(sh)   # wave 4: a double tap on the branch row must not press Buy (nodes stay forever)


static func _nodes_word(n: int) -> String:
	return "%d node%s" % [n, "" if n == 1 else "s"]


static func branch_name(id: String) -> String:
	for b in RebirthTree.BRANCHES:
		if String(b[0]) == id:
			return String(b[1])
	return ""


static func plan_fx(plan: Array) -> Dictionary:
	## What the nodes of a plan add together.
	var out := {}
	for nid in plan:
		var fx: Dictionary = RebirthTree.node(String(nid)).get("fx", {})
		for k in fx.keys():
			out[k] = float(out.get(k, 0.0)) + float(fx[k])
	return out


# The one figure a branch is about, in a few words (a row is short).
const GAIN_WORDS := {"income": "income +%s", "tap": "taps +%s", "rent": "rent +%s", "div": "dividends +%s",
	"mine": "mining +%s", "rbp": "points +%s", "start": "from %s"}


static func branch_gain(id: String, plan: Array) -> String:
	## "Income +84%": what the plan really adds to its branch's main figure, on
	## top of what you own (Game.rb_real); the confirm says how many nodes. A
	## branch with nothing to say yet shows its nodes.
	var out := ""
	for b in RebirthTree.BRANCHES:
		if String(b[0]) != id:
			continue
		var k := String((b[3] as Dictionary).keys()[0])
		var fx := plan_fx(plan)
		var v := float(fx.get(k, 0.0))
		if v > 0.0 and GAIN_WORDS.has(k):
			var all_real := Game.rb_real(fx)
			var real := float(all_real[k])
			# One thing at a time: a gain that pays nothing today isn't shown as one (each node says its own).
			out = _first_up(String(RebirthTree.HELD[k][0]) if RebirthTree.held(all_real, k) else String(GAIN_WORDS[k]) % (Game.money_short(real) if k == "start" else RebirthTree.pct(real)))
		elif v > 0.0 and k == "away":
			out = "+%s h away" % str(snappedf(v, 0.25))
	return out if out != "" else _nodes_word(plan.size())


func _do_spend(plan: Array) -> void:
	var got := Game.buy_nodes(plan)
	if got <= 0:
		return
	Kit.haptic("success")
	Kit.toast("Bought %d nodes" % got, true)
	refresh()


# The whole tree owned: what a rebirth gives then (a6 #2).
const SPARE := "New points buy Mastery ranks."


static func buys_line(points: int) -> String:
	## "With 24 points: 3 nodes, including Sol Casino": what you could buy after a rebirth.
	if tree_complete():
		return SPARE
	var plan := buy_plan(points)
	if plan.is_empty():
		return "Not enough for a node yet"
	var pick := String(plan[0])
	for nid in plan:
		if String(RebirthTree.node(String(nid))["kind"]) != "small":
			pick = String(nid)   # a big step or an unlock says more than a small one
			break
	var nm := String(RebirthTree.node(pick)["name"])
	# The points you would have then (these plus the ones not spent yet),
	# so it never reads as what the new points alone buy.
	var free := Game.rbp_free()
	var total := free + maxi(0, points)
	# D9: the confirm says "Rebirth for 47 points", so show the unspent one apart: "47 + 1 unspent".
	var who := ("With %s" % pts(total)) if free <= 0 or points <= 0 else "With %s + %s unspent" % [Game.group(points), Game.group(free)]
	return "%s: %s, %s%s" % [who, _nodes_word(plan.size()), "" if plan.size() == 1 else "including ", nm.replace(" ", "\u00a0")]   # the name stays on one line


func _do_rebirth(said := 0) -> void:
	var worth := Game.rebirth_pending()
	if worth < said:   # fewer than the button said (it changed this very moment): ask again
		Kit.toast("Now %s. Nothing was reset." % pts(worth))
		return
	var got := Game.do_rebirth()
	if got <= 0:
		return
	Kit.haptic("success")
	Kit.sound("fanfare")
	Kit.drop_run_notes()
	Kit.toast("Reborn · +%s" % pts(got), true)
	if not Motion.reduced():
		var c := Confetti.new(Vector2(get_viewport_rect().size.x * 0.5, 200.0), 80)
		get_tree().root.get_node("Kit").add_child(c)
	refresh()
	pick_twist_sheet()   # C4: the new run's twist, straight away (it follows the tap)


func _on_node(id: String) -> void:
	var n := RebirthTree.node(id)
	if n.is_empty():
		return
	Kit.tick()
	if Kit.desktop:
		_desk_select(id)   # a computer: the panel beside the map shows it
		return
	if id == "core":
		Kit.sheet("Sol", "The centre of your tree.", [{"text": "Close", "style": "plain"}])
		return
	var cost := int(n["cost"])
	var kinds := {"small": "", "notable": "Big · ", "key": "Huge · ", "unlock": "Unlock · "}
	var body := String(kinds.get(n["kind"], "")) + RebirthTree.describe(n["fx"], Game.rb_real(n["fx"], Game.node_owned(id)), Game.node_owned(id))
	var actions: Array = []
	if Game.node_owned(id):
		body += "\nOwned"
	elif not Game.node_open(id):
		body += "\n%d points · Buy a linked node first" % cost
	else:
		body += "\n%d points · You have %s" % [cost, Game.group(Game.rbp_free())]
	# Where it leads: the next nodes along that you don't own yet.
	var ahead: Array = []
	for l in n["links"]:
		var ln := RebirthTree.node(String(l))
		if not ln.is_empty() and String(l) != "core" and not Game.node_owned(String(l)):
			ahead.append(String(ln["name"]))
	if not ahead.is_empty():
		body += "\nLeads to: " + ", ".join(ahead.slice(0, 2))
	if not Game.node_owned(id) and Game.node_open(id) and Game.rbp_free() >= cost:
		actions.append({"text": "Buy · %d points" % cost, "style": "primary", "call": func():
			if Game.buy_node(id):
				Kit.haptic("success")
				Kit.sound("buy")
				Kit.toast(String(n["name"]) + " bought", true)
				_view.flash(id)
				refresh()})
	elif not Game.node_owned(id) and Game.node_open(id):
		# Can't afford it yet: say how many more, on a greyed Buy (never a missing button).
		actions.append({"text": "Need %s more" % pts(cost - Game.rbp_free()), "style": "primary", "disabled": true})
	actions.append({"text": "Close", "style": "plain"})
	Kit.sheet(String(n["name"]), body, actions)


# The map itself lives in rebirth_map.gd (built for 600+ nodes).
const TreeView = preload("res://scripts/rebirth_map.gd")
const Legend = TreeView.Legend


class KeyBar extends Control:
	## Desktop: the node states in one line under the map (the shapes are
	## behind the info button).
	func _init() -> void:
		custom_minimum_size = Vector2(0, 32)
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Legend.paint(self, Vector2(8.0, size.y * 0.5))


class KeyStrip extends Control:
	## Desktop: the map's key, drawn as on the map, in a grid that fits the
	## panel: every state the map draws (Legend.ITEMS), then the four shapes.
	const SHAPES := [["Node", "small"], ["Big", "notable"], ["Huge", "key"], ["Unlock", "unlock"]]
	const ROW := 26.0
	const COL_W := 80.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, ROW * 4.0)
		resized.connect(_fit)

	func _cols() -> int:
		## As many columns as fit the longest word ("Can't afford") whole.
		var need := COL_W
		for it in Legend.ITEMS + SHAPES:
			need = maxf(need, 7.0 + 13.0 + UI.REG.get_string_size(String(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, Legend.fs()).x + 12.0)
		var c := clampi(int(size.x / need), 1, 4)
		return 2 if Kit.desktop and c == 3 else c   # fours in threes leave one alone

	func _fit() -> void:
		## The states fill the first row(s), the shapes start a new one.
		var c := _cols()
		var rows := int(ceil(float(Legend.ITEMS.size()) / float(c))) + int(ceil(float(SHAPES.size()) / float(c)))
		custom_minimum_size.y = ROW * float(rows)
		queue_redraw()

	func _draw() -> void:
		var f: Font = UI.REG
		var c := _cols()
		var cw := size.x / float(c)
		var ns: int = Legend.ITEMS.size()
		for i in range(ns + SHAPES.size()):
			var it: Array = Legend.ITEMS[i] if i < ns else SHAPES[i - ns]
			var k := i if i < ns else i - ns
			var row := k / c + (0 if i < ns else int(ceil(float(ns) / float(c))))
			var x := float(k % c) * cw + 7.0
			var cy := float(row) * ROW + ROW * 0.5
			var mark := Vector2(x, cy)
			if i < ns:
				TreeView.swatch(self, mark, int(it[1]))
			else:
				var pts := TreeView._shape(String(it[1]), mark, 5.0 if String(it[1]) == "notable" else 6.5)
				var closed := pts.duplicate()
				closed.append(pts[0])
				draw_polyline(closed, UI.sub(), 1.5, true)
			draw_string(f, Vector2(x + 13.0, cy + 5.0), String(it[0]), HORIZONTAL_ALIGNMENT_LEFT, cw - 22.0, Legend.fs(), UI.sub())


# ---- desktop (Kit.desktop) ----------------------------------------------------
# The tree fills the page: the wheel zooms at the pointer, a drag moves it,
# +, - and Fit sit in the header with the points. A click picks a node and
# the card beside the map (under it when narrow) shows what it gives and
# buys it; with nothing picked it is the Rebirth card. Below it, one more
# card: the branches (1.13: two cards, five before).

const DESK_SIDE_W := 320.0
var _d_root: BoxContainer
var _d_side: VBoxContainer
var _d_pts: Label
var _d_nodes: Label
var _d_pts_box: VBoxContainer
var _d_sel := ""
var _d_info: Button
var _d_fit: Button
var _d_spend_short := false   # the header is tight: the Spend and Mastery buttons take their short words
var _d_sep: Control
var _d_title: Label
var _d_fx: Label
var _d_state: Label
var _d_leads: Label
var _d_buy: Button
var _d_rp: DeskPanel     # the Rebirth card (nothing picked)
var _d_np: DeskPanel     # the picked node, in its place
var _d_how: Button       # the info button's job, when the header has no room for it
var _d_have: Label       # the points and nodes, when the header has no room for them
var _d_branches: DeskTable
var _d_hosted := false   # inside Profile, under its header (no gutters of its own)
var _d_sm: MarginContainer   # the side panel's margins
var _d_pad: MarginContainer  # inside its scroll: keeps the cards off the right edge
var _d_bar: VScrollBar
var _d_right := 16.0         # the cards' distance from the page's (or host's) right edge


func _build_desk() -> void:
	scroll.visible = false   # the map moves, not the page
	# Header: points, zoom, and the one main action.
	_d_pts_box = VBoxContainer.new()
	_d_pts_box.add_theme_constant_override("separation", 0)
	_d_pts_box.alignment = BoxContainer.ALIGNMENT_CENTER
	DeskUI.tip(_d_pts_box, "Points to spend on nodes")
	header_right.add_child(_d_pts_box)
	_d_pts = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_d_pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_d_pts_box.add_child(_d_pts)
	_d_nodes = UI.label("", Kit.fs_caption(), UI.sub())
	_d_nodes.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_d_pts_box.add_child(_d_nodes)
	var sep := DeskUI.hairline(true)
	sep.custom_minimum_size.y = 24
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_right.add_child(sep)
	_d_sep = sep
	var zo := DeskUI.icon_button("minus", "Zoom out")
	zo.pressed.connect(func(): _view.zoom_step(0.8))
	header_right.add_child(zo)
	var zi := DeskUI.icon_button("plus", "Zoom in")
	zi.pressed.connect(func(): _view.zoom_step(1.25))
	header_right.add_child(zi)
	var fit := DeskUI.button("Fit", "plain", "Show the whole tree")
	fit.pressed.connect(func(): _view.fit())
	_d_fit = fit
	header_right.add_child(fit)
	var info := DeskUI.icon_button("info", "How rebirth works")
	_d_info = info
	info.pressed.connect(_explain)
	header_right.add_child(info)
	_spend = DeskUI.button("", "secondary", "Buy the cheapest open nodes, in order")   # 1.10 B2
	_spend.name = "SpendPoints"
	_spend.visible = false
	_spend.pressed.connect(spend_sheet)
	header_right.add_child(_spend)
	_go = DeskUI.button("", "primary")
	_go.pressed.connect(_confirm)
	header_right.add_child(_go)
	# The map and its panel.
	_d_root = BoxContainer.new()
	_d_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_d_root.offset_top = HEADER_H
	_d_root.add_theme_constant_override("separation", 0)
	add_child(_d_root)
	_view = TreeView.new(true)
	_view.custom_minimum_size = Vector2(0, 240)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.node_tapped.connect(_on_node)
	var mc := VBoxContainer.new()
	mc.add_theme_constant_override("separation", 0)
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mc.add_child(_view)
	mc.add_child(KeyBar.new())
	_d_root.add_child(mc)
	_d_root.add_child(DeskUI.hairline(true))
	# The panel's scroll bar sits out in the page's right gutter (as on every
	# other page), so the cards end on the same line as the header's button.
	var sm := MarginContainer.new()
	for side in ["left", "top", "bottom"]:
		sm.add_theme_constant_override("margin_" + side, 16)
	_d_sm = sm
	_d_root.add_child(sm)
	var ss := ScrollContainer.new()
	ss.scroll_deadzone = 10   # (rule R2)
	ss.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sm.add_child(ss)
	_d_bar = ss.get_v_scroll_bar()
	_d_bar.visibility_changed.connect(_desk_pad)
	_d_pad = MarginContainer.new()
	_d_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.add_child(_d_pad)
	_d_side = VBoxContainer.new()
	_d_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_side.add_theme_constant_override("separation", 16)
	_d_pad.add_child(_d_side)
	# The next rebirth (the picked node takes its place).
	var pp := DeskPanel.new("Rebirth")
	_d_rp = pp
	_d_side.add_child(pp)
	_good = UI.label(GOOD, Kit.fs_body(), UI.TEXT, true)
	_good.name = "GoodTime"
	_good.visible = false
	pp.body.add_child(_good)
	_d_have = UI.label("", Kit.fs_body(), UI.TEXT)
	_d_have.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pp.body.add_child(_d_have)
	_wait = UI.label("", Kit.fs_body(), UI.sub())
	_wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pp.body.add_child(_wait)
	_d_how = DeskUI.button("How it works", "secondary")
	_d_how.visible = false
	_d_how.pressed.connect(_explain)
	pp.body.add_child(_d_how)
	# The eight branches: how far along each is; a click shows it on the map.
	var bp := DeskPanel.new("Branches", true)
	_d_side.add_child(bp)
	_d_branches = DeskTable.new([
		{"key": "name", "title": "Branch", "min": 104, "semibold": true},
		{"key": "own", "title": "Owned", "width": 88, "align": "right", "tip": "Owned of all"},
	], "", true)
	_d_branches.set_header_visible(false)
	_d_branches.row_height = 40
	_d_branches.selectable = false
	_d_branches.row_clicked.connect(func(id):
		Kit.tick()
		var target := String(id)
		_view.centre_on(target if not RebirthTree.node(target).is_empty() else "%s_t3" % target))
	bp.body.add_child(_d_branches)
	# The picked node.
	var np := DeskPanel.new("Node")
	_d_np = np
	_d_side.add_child(np)
	var node_v := np.body
	_d_title = np.title_l
	var shut := DeskUI.icon_button("close", "Close", 28.0)
	shut.pressed.connect(func(): _desk_select(""))
	np.header_right.add_child(shut)
	_d_fx = UI.label("", Kit.fs_body(), UI.TEXT)
	_d_fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node_v.add_child(_d_fx)
	_d_state = UI.label("", Kit.fs_secondary(), UI.sub())
	_d_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node_v.add_child(_d_state)
	_d_leads = UI.label("", Kit.fs_caption(), UI.sub())
	_d_leads.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node_v.add_child(_d_leads)
	_d_buy = DeskUI.button("", "primary")
	_d_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_buy.pressed.connect(_desk_buy)
	node_v.add_child(_d_buy)
	_d_side.move_child(np, 0)
	resized.connect(_desk_fit)
	_desk_fit()


func desk_hosted() -> void:
	## Profile shows this page beside its list, under its own header.
	_d_hosted = true
	if _d_root != null:
		_d_root.offset_top = 0.0
		_d_root.offset_left = 0.0
		_d_root.offset_right = 0.0
		_desk_fit()


func _desk_fit() -> void:
	## The panel beside the map, or under it when the page is narrow (the
	## inspector), where the points move out of the header too.
	if _d_root == null:
		return
	var narrow := size.x > 0.0 and size.x < 820.0
	var reach := 0.0   # how far the panel's scroll reaches past _d_root, into the gutter
	if not _d_hosted and size.x > 0.0:
		# Its own section: the map starts at the shared gutter like every other page.
		var sides: Vector2 = Kit.desk_sides(size.x, in_inspector())
		_d_root.offset_left = sides.x
		_d_root.offset_right = -sides.y
		reach = sides.y
		_d_right = sides.y
	else:
		_d_right = 16.0
	_d_sm.add_theme_constant_override("margin_right", -int(reach))
	_desk_pad()
	_d_root.vertical = narrow
	var sm := _d_sm
	sm.custom_minimum_size = Vector2(0.0, minf(300.0, size.y * 0.42)) if narrow else Vector2(DESK_SIDE_W, 0.0)
	(_d_root.get_child(1) as Control).custom_minimum_size = Vector2(0, 1) if narrow else Vector2(1, 0)
	_d_pts_box.visible = size.x >= 640.0
	_d_info.visible = size.x >= 560.0
	if is_inside_tree():
		refresh()
	(_d_pts_box.get_parent().get_child(_d_pts_box.get_index() + 1) as Control).visible = _d_pts_box.visible


func _desk_head_fit(go_full: String, go_short: String) -> void:
	## The header keeps its title whole: when its row runs out of room (the
	## inspector open beside the page at 1366), the buttons take their short
	## words ("Mastery", "Rebirth +18,485"), then the points go (the side
	## panel has them), then Fit and the info button.
	var pts_on := size.x >= 640.0
	var info_on := size.x >= 560.0
	var sp_full := mastery_text() if tree_complete() else (spend_text(buy_plan(0)) if _spend.visible else _spend.text)
	var sp_short := sp_full.get_slice(" · ", 0)   # "Mastery", or "Spend 172 points"
	var level := 0
	if not _d_hosted and _title_label != null and size.x > 0.0:
		var room := size.x - header.offset_left + header.offset_right
		var font := _title_label.get_theme_font("font")
		var title_w := font.get_string_size(_title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_label.get_theme_font_size("font_size")).x + 16.0
		var gap := float(header.get_theme_constant("separation"))
		var gap_r := float(header_right.get_theme_constant("separation"))
		var others := 0.0   # the back button and the crumb, when shown
		for c in header.get_children():
			if c is Control and (c as Control).visible and c != header_right and c != _title_label:
				others += (c as Control).get_combined_minimum_size().x + gap
		var avail := room - title_w - gap - others
		level = 3
		for lv in 3:
			var w := 0.0
			var n := 0
			for c in header_right.get_children():
				var cc := c as Control
				var on := cc.visible
				if cc == _d_pts_box or cc == _d_sep:
					on = pts_on and lv < 2
				elif cc == _d_info:
					on = info_on
				elif cc == _d_fit:
					on = true   # hidden last time or not: uncounted, it came back every other refresh and cut the title
				if not on:
					continue
				n += 1
				if cc == _go:
					w += _btn_w(_go, go_full if lv == 0 else go_short)
				elif cc == _spend:
					w += _btn_w(_spend, sp_full if lv == 0 else sp_short)
				else:
					w += cc.get_combined_minimum_size().x
			if w + gap_r * float(maxi(0, n - 1)) <= avail:
				level = lv
				break
	_go.text = go_short if level >= 1 else go_full
	_d_spend_short = level >= 1
	_spend.text = sp_short if level >= 1 else sp_full   # (_refresh_spend keeps it short while _d_spend_short)
	_spend.tooltip_text = ("Mastery: %s to spend on ranks" % pts(Game.rbp_free(), "spare ")) if tree_complete() else "Buy the cheapest open nodes, in order"
	_d_pts_box.visible = pts_on and level < 2
	_d_sep.visible = _d_pts_box.visible
	_d_info.visible = info_on and level < 3
	_d_fit.visible = level < 3


func _btn_w(b: Button, t: String) -> float:
	## A text button's width with these words, without setting them.
	var sb := b.get_theme_stylebox("normal")
	var m := sb.get_minimum_size().x if sb != null else 0.0
	var tw := b.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
	return maxf(b.custom_minimum_size.x, ceilf(tw + m))


func _desk_pad() -> void:
	## The cards end _d_right in from the edge whether or not the scroll bar
	## shows (it takes its width out of the gutter, not the cards).
	if _d_pad == null:
		return
	var bw := _d_bar.get_combined_minimum_size().x if _d_bar.visible else 0.0
	_d_pad.add_theme_constant_override("margin_right", maxi(0, int(round(_d_right - bw))))


func _refresh_desk() -> void:
	if _d_root == null:
		return
	var free := Game.rbp_free()
	var owned := Game.tree_owned_count()
	var total := RebirthTree.nodes().size() - 1
	var done := tree_complete()
	_d_pts.text = pts(free, "spare ") if done else pts(free)
	_d_nodes.text = "Tree complete" if done else "%d of %d nodes" % [owned, total]
	var pend := Game.rebirth_pending()
	var go_full := PICK_BTN
	var go_short := PICK_BTN
	if Game.twist_picking():
		Page.set_enabled(_go, true)
	elif pend > 0:   # the whole tree owned still opens it: points kept as spare points
		go_full = ("Rebirth +%s" if size.x < 560.0 else "Rebirth · +%s points") % Game.group(pend)
		go_short = "Rebirth +%s" % Game.group(pend)
		Page.set_enabled(_go, true)
	else:
		go_full = "Rebirth" if size.x < 560.0 else "Rebirth at %s" % Game.money_short(Game.rebirth_at())
		go_short = "Rebirth"
		Page.set_enabled(_go, false)
	_go.tooltip_text = ("You keep: tree, points, achievements, settings" if pend > 0 else "Opens at %s net worth" % Game.money_short(Game.rebirth_at()))
	_refresh_spend()
	_desk_head_fit(go_full, go_short)
	_d_how.visible = not _d_info.visible
	_d_have.visible = not _d_pts_box.visible
	_d_have.text = _d_pts.text + "\n" + _d_nodes.text
	if done:
		_wait.text = SPARE
	elif pend > 0:
		_wait.text = short_line()
	else:
		_wait.text = "Opens at %s net worth" % Game.money_short(Game.rebirth_at())
		var plan_text := twist_line() if Game.twist_picking() else plan_now()
		if plan_text != "":
			_wait.text += "\n" + plan_text
	_wait.visible = true
	_good.visible = Game.rebirth_good_time()
	var rows: Array = []
	for br in RebirthTree.BRANCHES:
		var have := 0
		var all := 0
		for n in RebirthTree.nodes():
			if String(n["branch"]) == String(br[0]):
				all += 1
				if Game.node_owned(String(n["id"])):
					have += 1
		rows.append({"id": String(br[0]), "dim": have == 0, "tip": "Show %s on the map" % String(br[1]),
			"cells": {"name": String(br[1]), "own": "%d / %d" % [have, all]}})
	rows.append_array(link_rows())
	_d_branches.set_rows(rows)
	_desk_node_panel()
	_view.redraw_if_changed()


static func link_rows() -> Array:
	## The nodes outside the eight branches, so the rows add up to the
	## total: the crossroads and side roads between branches, and the unlocks.
	var out: Array = []
	for spec in [["bridge", "Links between", "bridge_0", "crossroads and side roads"], ["unlock", "Unlocks", "u_casino", "unlocks"]]:
		var have := 0
		var all := 0
		for n in RebirthTree.nodes():
			if String(n["branch"]) == String(spec[0]):
				all += 1
				if Game.node_owned(String(n["id"])):
					have += 1
		out.append({"id": String(spec[2]), "dim": have == 0, "tip": "Show the %s on the map" % String(spec[3]),
			"cells": {"name": String(spec[1]), "own": "%d / %d" % [have, all]}})
	return out


func _desk_select(id: String) -> void:
	_d_sel = id
	_view.selected = id
	_desk_node_panel()
	_view.queue_redraw()


func _desk_node_panel() -> void:
	var n := RebirthTree.node(_d_sel) if _d_sel != "" else {}
	var on := not n.is_empty()
	_d_np.visible = on
	_d_rp.visible = not on
	if not on:
		return
	var id := _d_sel
	_d_title.text = String(n["name"])
	_d_fx.visible = id != "core"
	if id == "core":
		_d_state.text = "The centre of your tree."
		_d_state.visible = true
		_d_leads.visible = false
		_d_buy.visible = false
		return
	var kinds := {"small": "Node", "notable": "Big", "key": "Huge", "unlock": "Unlock"}
	var br := ""
	for b in RebirthTree.BRANCHES:
		if String(b[0]) == String(n["branch"]):
			br = String(b[1])
	_d_fx.text = RebirthTree.describe(n["fx"], Game.rb_real(n["fx"], Game.node_owned(id)), Game.node_owned(id))
	var cost := int(n["cost"])
	var buy := false
	if Game.node_owned(id):
		_d_state.text = "Owned"
		_d_state.add_theme_color_override("font_color", UI.TEXT)
	elif not Game.node_open(id):
		_d_state.text = "%d points · Buy a linked node first" % cost
		_d_state.add_theme_color_override("font_color", UI.sub())
	else:
		buy = true
		# The button says the price; short of it, how many more.
		_d_state.text = "" if Game.rbp_free() >= cost else "Needs %s more" % pts(cost - Game.rbp_free())
		_d_state.add_theme_color_override("font_color", UI.sub())
	_d_state.visible = _d_state.text != ""
	var ahead: Array = []
	for l in n["links"]:
		var ln := RebirthTree.node(String(l))
		if not ln.is_empty() and String(l) != "core" and not Game.node_owned(String(l)):
			ahead.append(String(ln["name"]))
	# Small print, one line each: what kind it is, and where it leads.
	_d_leads.text = String(kinds.get(n["kind"], "Node")) + ((" · " + br) if br != "" else "")
	if not ahead.is_empty():
		_d_leads.text += "\nLeads to: " + ", ".join(ahead.slice(0, 3))
	_d_leads.visible = true
	_d_buy.visible = buy
	if buy:
		_d_buy.text = "Buy · %d points" % cost
		Page.set_enabled(_d_buy, Game.rbp_free() >= cost)
		_d_buy.tooltip_text = "" if Game.rbp_free() >= cost else "Needs %s more" % pts(cost - Game.rbp_free())


func _desk_buy() -> void:
	var id := _d_sel
	var n := RebirthTree.node(id)
	if n.is_empty() or Game.node_owned(id) or not Game.node_open(id):
		return
	if Game.rbp_free() < int(n["cost"]):
		Motion.shake(_d_buy)
		Kit.toast("Needs %s more" % pts(int(n["cost"]) - Game.rbp_free()))
		return
	if Game.buy_node(id):
		Kit.sound("buy")
		Kit.toast(String(n["name"]) + " bought", true)
		_view.flash(id)
		refresh()
