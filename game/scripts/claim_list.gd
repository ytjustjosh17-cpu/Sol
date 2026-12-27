class_name ClaimList
extends VBoxContainer
## "To claim": rewards you've earned (goals, the daily gift, achievements)
## waiting for a tap. Tap a row to claim it (the whole row is the button);
## Claim all sits on top when there are several. Hidden when nothing waits.

var kinds: Array = []
var _sig := "-"
var _card: VBoxContainer
var _title: Label
var _count: Label
var _more := false   # show every row, not just the first few
var _all: Button     # desktop: Claim all sits in the panel's header
var _claim_ms := -10000   # when the last claim was taken (see _claim_ok)
const SHOWN := 3   # 1.13: lists show three, then "Show more"
const CLAIM_GAP_MS := 500   # after a claim the list moves up: a quick second tap is not a new claim


func _init(k: Array = []) -> void:
	kinds = k
	add_theme_constant_override("separation", 8)
	visible = false


func _ready() -> void:
	if Kit.desktop:
		_build_desk()
		Game.changed.connect(refresh)
		refresh()
		return
	# A turn or resize can change one column of rows to two (or back).
	Kit.layout_changed.connect(func(_l: bool):
		_sig = "-"
		refresh())
	var head := HBoxContainer.new()
	add_child(head)
	_title = UI.label("To claim", UI.FS_BODY, UI.TEXT, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_count = UI.label("", UI.FS_CAPTION, UI.SUB)
	head.add_child(_count)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16))
	add_child(pc)
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 0)
	pc.add_child(_card)
	Game.changed.connect(refresh)
	refresh()


func _build_desk() -> void:
	## A computer: one panel (as DeskPanel) with the title, the count and
	## Claim all in its header, then the rows.
	var pc := PanelContainer.new()
	var sb := UI.box(UI.PANEL, Kit.radius())
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_EDGE
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(pc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	pc.add_child(col)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 16)
	hm.add_theme_constant_override("margin_right", 12)
	hm.add_theme_constant_override("margin_top", 10)
	hm.add_theme_constant_override("margin_bottom", 6)
	col.add_child(hm)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.custom_minimum_size.y = Kit.ctrl_h()
	hm.add_child(head)
	_title = UI.label("To claim", Kit.fs_section(), UI.TEXT, true)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_title)
	_count = UI.label("", Kit.fs_caption(), UI.SUB)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_count)
	_all = DeskUI.button("Claim all", "secondary")
	_all.focus_mode = Control.FOCUS_NONE
	_all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_all.pressed.connect(_claim_all.bind(_all))
	head.add_child(_all)
	var bm := MarginContainer.new()
	bm.add_theme_constant_override("margin_left", 4)
	bm.add_theme_constant_override("margin_right", 4)
	bm.add_theme_constant_override("margin_bottom", 4)
	col.add_child(bm)
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 0)
	bm.add_child(_card)


func _claim_all(from: Control) -> void:
	if not _claim_ok():
		return
	_card.modulate.a = 0.4   # all taken: the list goes in a moment
	var got := 0.0
	var boosts := 0
	for r in _mine():
		if String(r.get("boost", "")) != "":
			boosts += 1
		got += Game.claim(String(r["key"]))
	_celebrate(got, from.get_global_rect().get_center(), boosts > 0)


static func all_text(total: float) -> String:
	## Only boosts waiting (a season's Rush and Frenzy): no "£0" (1.8).
	return "Claim all · " + Game.money_short(total) if total > 0.0 else "Claim all"


func _mine() -> Array:
	var out: Array = []
	for r in Game.rewards:
		if kinds.is_empty() or kinds.has(String(r.get("kind", ""))):
			out.append(r)
	return out


var _wait_queued := false


func refresh() -> void:
	if _card == null:
		return
	# Just claimed: the rows stay put a moment (the claimed one faded), so a
	# quick second tap lands on them, not on whatever would move up into
	# their place (a goal row that opens a tab, say).
	var since := Time.get_ticks_msec() - _claim_ms
	if since < CLAIM_GAP_MS:
		if not _wait_queued and is_inside_tree():
			_wait_queued = true
			get_tree().create_timer(float(CLAIM_GAP_MS - since) / 1000.0 + 0.02).timeout.connect(_after_wait)
		return
	var list := _rows()
	# Wide (a tablet): the rows stand two across, like the medals below, so
	# a Claim pill isn't hundreds of units from its title. A computer has
	# its own panel.
	var two := _two()
	var sig := str(_more) + str(two) + ":"
	for r in list:
		sig += "%s%d," % [String(r["key"]), (r.get("keys", []) as Array).size()]
	if sig == _sig:
		return
	_sig = sig
	visible = not list.is_empty()
	_card.modulate.a = 1.0
	for ch in _card.get_children():
		ch.queue_free()
	if list.is_empty():
		return
	var total := 0.0
	for r in list:
		total += float(r.get("amount", 0.0))
	_count.text = str(_mine().size())
	if _all != null:
		_all.visible = list.size() > 1
		_all.text = all_text(total)
		_all.tooltip_text = ("Claims all %d: %s in cash%s." % [_mine().size(), Game.money_short(total),
			" and the boosts" if list.any(func(r): return String(r.get("boost", "")) != "") else ""]) if total > 0.0 else "Claims all %d boosts." % list.size()
	if list.size() > 1 and _all == null:
		# Claim all first, so a long list never pushes it out of reach.
		var top := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]:
			top.add_theme_constant_override("margin_" + side, 12)
		var all := UI.pill(all_text(total), UI.TEXT, UI.INK, 17, 24)
		all.custom_minimum_size = Vector2(0, 48)
		all.pressed.connect(_claim_all.bind(all))
		Kit.press_fx(all)
		top.add_child(all)
		_card.add_child(top)
	var n := list.size() if _more else mini(list.size(), SHOWN + 1 if two else SHOWN)   # two across: two full lines
	if two:
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 0)
		g.add_theme_constant_override("v_separation", 0)
		_card.add_child(g)
		for i in range(n):
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 0)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if i >= 2:
				cell.add_child(_sep())
			cell.add_child(_row(list[i]))
			g.add_child(cell)
	else:
		for i in range(n):
			if i > 0:
				_card.add_child(_sep())
			_card.add_child(_row(list[i]))
	if list.size() > n:
		_card.add_child(_sep())
		var more := Row.new("", "", false)   # opens nothing (the list grows in place): no chevron
		more.set_texts("Show %d more" % (list.size() - n))
		more.title_l.add_theme_color_override("font_color", UI.SUB)
		more.pressed.connect(func():
			Kit.tick()
			_more = true
			refresh())
		_card.add_child(more)


## Opt-in (a page whose list spans the page, Achievements): rows two
## across on a wide screen. Lists in a page's column (Goals) keep one: a
## two-across list there would widen its column and squeeze the other.
var two_across := false
const TWO_MIN := 600.0   # each row keeps about 300


func _two() -> bool:
	return two_across and Kit.wide and not Kit.desktop and Kit.column_width() >= TWO_MIN


func _after_wait() -> void:
	_wait_queued = false
	refresh()


static func claim_pill_box() -> StyleBoxFlat:
	## The one "Claim" pill look, on every list: the PriceChip "ready" look
	## (a 1 px DIM edge, no fill), so a row of Claims never reads as a row
	## of bright fills. Goals and the medal rows use it too.
	return PriceChip.box(PriceChip.READY, 0)


func _sep() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = UI.DESK_LINE if Kit.desktop else UI.RAISED
	sep.custom_minimum_size = Vector2(0, 1)
	return sep


static func boost_text(boost: String) -> String:
	## A Rush or Frenzy reward's line, read from Data (a Rush adds one more
	## income, so x2): "×2 companies, rent · 10 min" on a phone, "· 10m" on a
	## computer. A Rush doubles companies and rent, not dividends (as Earn's chip says).
	var rush := boost == "rush"
	var s := Data.RUSH_S if rush else Data.FRENZY_S
	var t := UI.dur(s) if Kit.desktop else ("%d s" % roundi(s) if s < 60.0 else "%d min" % roundi(s / 60.0))
	return ("×2 companies, rent · " if rush else "×%d taps · " % int(Data.FRENZY_MULT)) + t


func _row(r: Dictionary) -> Control:
	var kind := String(r.get("kind", ""))
	var row := Row.new({"ach": "trophy", "goal": "goal", "streak": "star", "season": "sparkle", "days": "clock", "term": "lock", "job": "business"}.get(kind, "star"), "", false)
	(row.lead as Icon).set_style(UI.TEXT, true)
	row.title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Kit.desktop:
		row.title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.title_l.clip_text = true
	else:
		# A long name wraps and the row grows with it (Extra text on a small phone), never "...".
		row.title_l.clip_text = false
		row.title_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		row.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.grow_to_fit()
	var boost := String(r.get("boost", ""))
	var val := "+" + Game.money_short(float(r.get("amount", 0.0)))
	if boost != "":
		val = boost_text(boost)
	# The amount sits under the title and the Claim pill on its own at the
	# right, so the edge isn't crammed with a stacked amount and button.
	row.set_texts(Data.act_words(String(r.get("title", ""))), val)
	# A visible "Claim" pill; the whole row is still the button.
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", claim_pill_box())
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pl := UI.label("Claim", Kit.fs_caption(), UI.TEXT, true)
	pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pl.custom_minimum_size = Vector2(0, 30 if Kit.desktop else PriceChip.SHAPE_H)   # the chip shape (the edge adds no height)
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_left", 12)
	pm.add_theme_constant_override("margin_right", 12)
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pm.add_child(pl)
	pill.add_child(pm)
	row._h.add_child(pill)
	var key := String(r["key"])
	if Kit.desktop:
		row.flat = false   # a flat Button never draws its hover box; Row's normal box is empty anyway
		row.tooltip_text = "Click to claim %s" % (val if boost == "" else "it: " + val)
	row.pressed.connect(func():
		if not _claim_ok() or Game.reward_for(String((r.get("keys", [key]) as Array)[0])).is_empty():
			return   # a second tap, or already claimed: no second fanfare
		row.modulate.a = 0.4   # taken: it goes when the list closes up
		_celebrate(_take(r), row.get_global_rect().get_center(), boost != ""))
	Kit.press_fx(row)
	return row


func _rows() -> Array:
	## What the list shows: one row a reward. A page may fold many into one
	## ("keys": the rewards behind it), see GoalsPage.GoalsClaims.
	return _mine()


static func _take(r: Dictionary) -> float:
	## Claims a row: its reward, or every one folded into it.
	var got := 0.0
	for k in r.get("keys", [r["key"]]):
		got += Game.claim(String(k))
	return got


func _claim_ok() -> bool:
	## One claim per tap: the rows rebuild after a claim, so the next reward
	## slides under the finger. A second tap that quick is ignored.
	var t := Time.get_ticks_msec()
	if t - _claim_ms < CLAIM_GAP_MS:
		return false
	_claim_ms = t
	return true


func _celebrate(v: float, from := Vector2.ZERO, boosted := false) -> void:
	if v <= 0.0 and not boosted:
		return
	Kit.haptic("success")
	Kit.sound("fanfare")
	if v > 0.0:
		Kit.toast("+" + Game.money_short(v), true)
		Kit.fly_money(from, v)   # the money flies to the cash readout
	else:
		Kit.toast("Boost on", true)
	if not Motion.reduced():
		var c := Confetti.new(global_position - get_viewport_rect().position + Vector2(size.x * 0.5, 40), 60)
		get_tree().root.get_node("Kit").add_child(c)
	Game.flush_changes()
