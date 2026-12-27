extends SceneTree
## Device test: every screen size in tests/devices.json (phones, foldables,
## tablets, sideways, split-screen; sizes in dp). The desktop group is left to
## tests/desktop_test.gd. For each size it opens every
## tab, the key pushed pages and a trade sheet in a rich late game, and checks:
##   - the size class, rail, columns and detail pane are sane for the window,
##   - nothing (text, buttons, scroll views) sits off the page area,
##   - no text is cut off ("..."),
##   - no tap target is under 48 units,
##   - the page area is inside the safe area,
##   - the tab bar (or rail) is there and every tab is on screen and big enough.
## Then: the size-class breakpoints (599/600, 839/840, 1199/1200) with room for
## hysteresis, and a resize sequence (upright, sideways, split, unfolded, back)
## that must keep the open page, its scroll position and an open sheet.
##   godot --headless --path game -s res://tests/devices_test.gd [-- --dp-scale=2.625] [--only=phone,tablet] [--text=1.3]
## (--text: Settings > Text size, e.g. 1.15 Large or 1.3 Extra: pages must still fit)
##
## Layout rules that only hold once screens lay out in dp (the all-screens
## work) are written as invariants, never as today's numbers. Until then the
## big-screen audits only warn: flip STRICT_ALL to true once every page is
## migrated, so a problem on any device fails the suite.

const STRICT_ALL := true
## Device groups whose layout problems fail the suite even while STRICT_ALL is off.
const STRICT_GROUPS := ["phone", "land"]
const MIN_TAP := 48.0
const MIN_COL := 320.0     # narrowest sensible column when the page shows two or three (Kit.TWO_COLS_AT)
const HYST := 48.0         # most a size class may lag behind the window (hysteresis)
const TWO_PANE_MIN_H := 480.0   # Android: no list-detail when the height is compact

var fails := 0
var warns := 0
var main
var g
var kit
var dp := 1.0
var dp_given := false
var only: Array = []
var units_are_dp := false
var text := 1.0   # --text=: Settings > Text size for the whole run
var checked := 0
var devices: Array = []
var ran := 0


func _initialize() -> void:
	create_timer(400.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _soft(c: bool, what: String, strict: bool) -> void:
	## A check that fails the suite only when `strict`; otherwise a warning.
	if c:
		print("PASS  " + what)
	elif strict:
		_ok(false, what)
	else:
		warns += 1
		print("WARN  " + what)


func news_worst(coin: bool) -> Dictionary:
	## The news item whose caption and move need the most room together (the
	## card's caption gets what the move leaves), so the layout check never
	## depends on which headline happens to be showing (1.10.5: it once failed
	## on one size only for "News · Energy · Small").
	var f: Font = main.get_theme_font("font")
	var syms: Array = []
	var items: Array = []
	if coin:
		for c in Data.COINS:
			syms.append(String(c[0]))
		for m in Data.MOODS.keys():
			items.append({"text": "x", "sym": "", "mood": m, "pct": 0.0})
		for s in syms:
			for up in [true, false]:
				items.append({"text": "x", "sym": s, "mine": up, "pct": 50.0 if up else -50.0})
	else:
		for c in Data.STOCKS:
			syms.append(String(c[0]))
		syms.append_array(Data.SECTORS)
	for s in syms:
		for pct in [7.99, -7.99, 24.99, -24.99, 99.99, -99.99, 199.99]:
			items.append({"text": "x", "sym": s, "pct": pct})
	var best := {}
	var best_w := -1.0
	for it in items:
		var cap: String = load("res://scripts/invest_page.gd").news_caption(it)
		var w := f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, kit.fs_caption()).x \
			+ f.get_string_size(load("res://scripts/news_page.gd").move_text(it), HORIZONTAL_ALIGNMENT_LEFT, -1, load("res://scripts/ui.gd").FS_SECONDARY).x
		if w > best_w:
			best_w = w
			best = it
	return best


func _worst_news(g) -> void:
	for coin in [false, true]:
		var it: Dictionary = news_worst(coin).duplicate()
		it["text"] = "Shares slide as a long headline about the market wraps onto a second line"
		it["t"] = g.now()
		g.news.append(it)


func _settle(t := 0.02) -> void:
	## Layout needs frames more than time (motion is reduced: tweens take 0.01 s).
	for i in 4:
		await process_frame
	await create_timer(t).timeout
	await process_frame


func _set_dp(w: float, h: float) -> void:
	## Sets the window to a w x h dp device (w*k by h*k pixels).
	root.size = Vector2i(roundi(w * dp), roundi(h * dp))
	await _settle()


func _view() -> Vector2:
	return root.get_visible_rect().size


# ---- size class rules (from Kit's own thresholds) --------------------------
func _classify(w: float) -> int:
	var cls := 0
	var cw: Array = kit.get("CLASS_W") if kit.get("CLASS_W") != null else [600.0, 840.0, 1200.0]
	for i in cw.size():
		if w >= float(cw[i]):
			cls = i + 1
	return cls


func _class_ok(w: float) -> bool:
	## The class matches the width, allowing a lag of up to HYST either way.
	var c: int = kit.size_class
	return c == _classify(w) or c == _classify(w - HYST) or c == _classify(w + HYST)


func _kit_invariants(where: String) -> void:
	var v := _view()
	var c: int = kit.size_class
	var cols: int = kit.cols
	var content: Rect2 = main._content.get_global_rect()
	var bad: Array = []
	# Before screens lay out in dp the class follows the old design size, so
	# this one only warns until then.
	_soft(_class_ok(v.x), "%s: class %d fits %d units wide" % [where, c, int(v.x)], units_are_dp)
	if cols < 1 or cols > 3:
		bad.append("cols %d" % cols)
	if bool(kit.wide) != (cols >= 2):
		bad.append("wide %s with cols %d" % [kit.wide, cols])
	if cols >= 2 and content.size.x / cols < MIN_COL:
		bad.append("%d columns of %d units" % [cols, int(content.size.x / cols)])
	if bool(kit.detail_pane) and v.y < TWO_PANE_MIN_H:
		bad.append("two panes at %d units high" % int(v.y))
	if bool(kit.detail_pane) and c == kit.COMPACT:
		bad.append("two panes on a compact width")
	if c == kit.COMPACT and v.y > v.x and bool(kit.rail):
		bad.append("rail on an upright compact phone")
	if kit.column_width() > content.size.x + 1.0:
		bad.append("column_width %d wider than the page area %d" % [int(kit.column_width()), int(content.size.x)])
	if kit.sheet_width() > v.x + 1.0:
		bad.append("sheet_width %d wider than the screen" % int(kit.sheet_width()))
	if kit.margin() < 8.0 or kit.margin() > 64.0 or kit.gap() < 4.0 or kit.gap() > 40.0:
		bad.append("margin %d / gap %d out of range" % [int(kit.margin()), int(kit.gap())])
	var nav_v = main._nav.get("vertical")
	if nav_v != null and bool(nav_v) != bool(kit.rail):
		bad.append("nav vertical %s but Kit.rail %s" % [nav_v, kit.rail])
	_ok(bad.is_empty(), "%s: layout state sane (class %d, cols %d, rail %s, pane %s) %s" % [where, c, cols, kit.rail, kit.detail_pane, ", ".join(bad)])


func _screen_size_ok(where: String, d: Dictionary, v: Vector2) -> void:
	## The window in units follows the rule in docs/LAYOUT.md (Kit's own
	## constants): a unit is UNIT_DP x text size, shrunk only so the shorter
	## side reaches MIN_SIDE while a unit stays at least MIN_UNIT_DP, and
	## never fewer than NARROWEST units (a 280 dp fold cover is 320 units).
	var bad: Array = []
	var side := minf(v.x, v.y)
	var unit_dp: float = float(kit.px_per_unit) / float(kit._density())
	var normal: float = float(kit.UNIT_DP) * float(kit.text_scale())
	if side < float(kit.NARROWEST) - 1.0:
		bad.append("shorter side %d under %d" % [int(side), int(kit.NARROWEST)])
	if unit_dp > normal + 0.002:
		bad.append("a unit is %.3f dp, more than %.3f" % [unit_dp, normal])
	if unit_dp < normal - 0.002:
		# The visible rect is whole units, so the floor can read one under.
		var why := absf(side - float(kit.min_side(Vector2(root.size)))) <= 1.01 or absf(unit_dp - float(kit.MIN_UNIT_DP)) < 0.002 or absf(side - float(kit.NARROWEST)) < 1.0
		if not why:
			bad.append("a unit shrank to %.3f dp for no reason" % unit_dp)
		if absf(unit_dp - float(kit.MIN_UNIT_DP)) < 0.002 and side > float(kit.min_side(Vector2(root.size))) + 1.0:
			bad.append("shrank past MIN_SIDE")
	# Run without --dp-scale, one unit is one dp of the list (at Normal text)
	# unless the window is narrower than MIN_SIDE.
	if units_are_dp and minf(float(d["w"]), float(d["h"])) >= float(kit.MIN_SIDE):
		if absf(v.x - float(d["w"])) >= 2.0 or absf(v.y - float(d["h"])) >= 2.0:
			bad.append("expected %dx%d" % [int(d["w"]), int(d["h"])])
	_ok(bad.is_empty(), "%s: the screen is %dx%d units (a unit is %.3f dp) %s" % [where, int(v.x), int(v.y), unit_dp, ", ".join(bad)])


# ---- the audit ---------------------------------------------------------------
func _visible_part(c: Control) -> Rect2:
	## The part of `c` not scrolled out of view (empty when all of it is).
	var r := c.get_global_rect()
	var p := c.get_parent()
	while p != null and p is CanvasItem:
		if p is ScrollContainer:
			r = r.intersection((p as ScrollContainer).get_global_rect())
			if r.size.x < 1.0 or r.size.y < 1.0:
				return Rect2()
		p = p.get_parent()
	return r


static func _drawn(c: Control, r: Rect2) -> Rect2:
	## A left-aligned line's words, not its whole box (a title's box is as wide as the page).
	var l := c as Label
	if l == null or l.horizontal_alignment != HORIZONTAL_ALIGNMENT_LEFT:
		return r
	var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	return Rect2(r.position, Vector2(minf(r.size.x, w), r.size.y))


func _in_scroll(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


static func _name(c: Control) -> String:
	if c is Label:
		return (c as Label).text.left(30)
	if c is Button and (c as Button).text != "":
		return (c as Button).text.left(30)
	for k in c.find_children("*", "Label", true, false):
		if (k as Label).text != "":
			return "%s '%s'" % [c.get_class(), (k as Label).text.left(24)]
	return "%s %s" % [c.get_class(), c.name]


func _roots() -> Array:
	## What is on screen now: the top sheet, or every page showing in the content area.
	var st = kit.get("_stack")
	if st != null and not (st as Array).is_empty():
		return [(st as Array).back()["root"]]
	var out: Array = []
	for ch in main._content.get_children():
		if ch is Control and (ch as Control).visible and (ch as Control).modulate.a > 0.5:
			out.append(ch)
	return out


func _audit(where: String) -> Array:
	## Problems on what is on screen now (strings).
	await _settle()
	var out: Array = []
	var v := _view()
	var sheet_open: bool = kit.has_open()
	var area: Rect2 = Rect2(Vector2.ZERO, v) if sheet_open else main._content.get_global_rect()
	# 1.13: nothing sits under the cash pill while a page is at its top (once
	# scrolled, the top strip is behind it).
	var pill := Rect2()
	if not sheet_open and main.cash_pill != null and main.cash_pill.is_visible_in_tree() and not (main._strip != null and main._strip.visible):
		pill = main.cash_pill.get_global_rect().grow(-2.0)
	for rc in _roots():
		for n in (rc as Node).find_children("*", "Control", true, false):
			var c := n as Control
			if not (c is BaseButton or c is Label or c is ScrollContainer):
				continue
			if not c.is_visible_in_tree() or c.size.x < 2.0 or c.size.y < 2.0:
				continue
			if c is Label and (c as Label).text.strip_edges() == "":
				continue
			var r := _visible_part(c)
			if r.size.x < 1.0:
				continue
			checked += 1
			if pill.size.x > 0.0 and not c is ScrollContainer and _drawn(c, r).intersects(pill):
				out.append("%s: under the cash pill '%s'" % [where, _name(c)])
			if r.position.x < area.position.x - 1.0 or r.end.x > area.end.x + 1.0:
				out.append("%s: off the page area '%s' (x %d to %d, area %d to %d)" % [where, _name(c), int(r.position.x), int(r.end.x), int(area.position.x), int(area.end.x)])
				continue
			if c is BaseButton and not _in_scroll(c) and (r.position.y < area.position.y - 1.0 or r.end.y > area.end.y + 1.0):
				out.append("%s: button off screen, no scroll to reach it '%s'" % [where, _name(c)])
				continue
			if c is BaseButton and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
				var full := c.get_global_rect()
				if minf(full.size.x, full.size.y) < MIN_TAP - 0.5:
					out.append("%s: tap target %dx%d '%s'" % [where, int(full.size.x), int(full.size.y), _name(c)])
			if c is Label:
				var l := c as Label
				if l.autowrap_mode != TextServer.AUTOWRAP_OFF or l.modulate.a < 0.05:
					continue
				var f: Font = l.get_theme_font("font")
				var w := 0.0
				for ln in l.text.split("\n"):   # a label of a few lines: its widest line
					w = maxf(w, f.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x)
				if w > l.size.x + 1.5 and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
					out.append("%s: cut off '%s'" % [where, l.text.left(30)])
	return out


func _nav_problems(where: String) -> Array:
	var out: Array = []
	var v := Rect2(Vector2.ZERO, _view())
	var nav: Control = main._nav
	if nav == null or not nav.is_visible_in_tree():
		return ["%s: no tab bar" % where]
	var nr := nav.get_global_rect()
	if not v.grow(1.0).encloses(nr):
		out.append("%s: tab bar off screen (%s)" % [where, nr])
	var btns = nav.get("_buttons")
	if btns == null or (btns as Array).size() != NavBar.TABS.size():
		out.append("%s: tab bar has no tabs" % where)
		return out
	for b in btns:
		var br := (b as Control).get_global_rect()
		if not (b as Control).is_visible_in_tree() or not v.grow(1.0).encloses(br):
			out.append("%s: a tab is off screen" % where)
		elif minf(br.size.x, br.size.y) < MIN_TAP - 0.5:
			out.append("%s: tab %dx%d under %d" % [where, int(br.size.x), int(br.size.y), int(MIN_TAP)])
	# The page area must not sit under the bar or rail.
	var cr: Rect2 = main._content.get_global_rect()
	if bool(kit.rail) and cr.position.x < nr.end.x - 1.0:
		out.append("%s: page area starts under the rail" % where)
	# Inside the safe area (insets are 0 off a phone unless faked).
	var safe := Rect2(Vector2(kit.left_inset, kit.top_inset), v.size - Vector2(kit.left_inset + kit.right_inset, kit.top_inset + kit.bottom_inset))
	if not safe.grow(1.0).encloses(cr):
		out.append("%s: page area outside the safe area" % where)
	if not safe.grow(1.0).encloses(nr):
		out.append("%s: tab bar outside the safe area" % where)
	return out


func _push(p: Control) -> void:
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	main.push(p)
	await _settle(0.05)


func _pop_all() -> void:
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.02)
	await _settle(0.04)


func _update_band(where: String) -> Array:
	## 1.10.5: a browser with the phone design shows "Update ready" across
	## the top while a new Sol waits. It fits every size: Earn and a tab
	## that scrolls lay out under it with nothing cut off or covered.
	var out: Array = []
	var up = root.get_node("Updater")
	var was_state = up.state
	var was_v: String = up.latest_version
	up.force_web = true
	up.latest_version = "999.0.0"
	up._set_state(up.State.AVAILABLE)
	await _settle(0.05)
	main.show_page(1)   # a tab that scrolls: the band shows on every size there
	await _settle(0.05)
	var band: Button = main.get_node_or_null("UpdateBand")
	if band == null or not band.is_visible_in_tree():
		out.append("%s: no Update ready band" % where)
	else:
		var br := band.get_global_rect()
		if br.position.y < -0.5 or br.size.x < _view().x - 1.0 - kit.left_inset - kit.right_inset or br.size.y < MIN_TAP - 0.5:
			out.append("%s: the update band is off screen or too small %s" % [where, br])
		for ti in [0, 1]:
			main.show_page(ti)
			await _settle(0.05)
			out.append_array(await _audit("%s update band tab %d" % [where, ti]))
			if band.visible and (main._content as Control).get_global_rect().position.y < br.end.y - 0.5:
				out.append("%s tab %d: the page starts under the update band" % [where, ti])
			if ti == 1 and main.cash_pill.get_global_rect().position.y < br.end.y - 0.5:
				out.append("%s: the cash pill is under the update band" % where)
	up.force_web = false
	up.latest_version = was_v
	up._set_state(was_state)
	await _settle(0.05)
	if band != null and band.visible:
		out.append("%s: the update band stays after the update is gone" % where)
	return out


func _device(d: Dictionary) -> void:
	var where := "%s %dx%d" % [d["name"], int(d["w"]), int(d["h"])]
	var strict: bool = STRICT_ALL or STRICT_GROUPS.has(d["group"])
	var t0 := Time.get_ticks_msec()
	while kit.close_top():
		await _settle(0.05)
	await _pop_all()
	await _set_dp(float(d["w"]), float(d["h"]))
	var v := _view()
	_screen_size_ok(where, d, v)
	_kit_invariants(where)
	var probs: Array = []
	probs.append_array(_nav_problems(where))
	for ti in NavBar.TABS.size():
		main.show_page(ti)
		probs.append_array(await _audit("%s tab %d" % [where, ti]))
	probs.append_array(await _update_band(where))
	# 1.7: Earn with its PC card: no PC yet (Buy a PC), and the old miners'
	# refund note.
	# (With the away card showing, the PC card waits: pc_test checks that.)
	# "away": the away card with the refund and videos among its notes.
	var kept_rw: Array = g.rewards
	# (Not "away" in a split window: there an away card has long squeezed the
	# tray; listed for later.)
	for st in (["buy", "refund"] if d["group"] == "split" else ["buy", "refund", "away"]):
		g.pc["owned"] = st != "buy"
		if st != "buy":
			g.pc["refund"] = 48250.0
			g.pc["refund_seen"] = false
		g.away_unseen = st == "away"
		if st == "away":
			g.away_parts = {"videos": 2.5e6, "dividends": 1.2e6, "mined": 3.4e5, "interest": 9.9e4}
			kept_rw = g.rewards
			g.rewards = []   # nothing to claim: the card's own lines (a long claim list trims by design)
		main.show_page(0)
		main._pages[0].refresh()
		await _settle(0.1)
		probs.append_array(await _audit("%s earn %s" % [where, st]))
		# Every size has a way in: the card where it fits, else the My PC
		# glyph; the refund note in the away card (always given room).
		var ep = main._pages[0]
		if st == "buy" and not ((ep._pc_card as Control).is_visible_in_tree() or (ep._pc_btn as Control).is_visible_in_tree()):
			probs.append("%s earn: no way to buy a PC (no card, no My PC glyph)" % where)
		var tiny: bool = ep.size.y < ep.TINY_H and not ep.side   # a split window: the note waits for room
		if st == "refund" and not tiny and not ((ep._away as Control).is_visible_in_tree() and String(ep._away_body.text).contains(g.money_short(48250.0))):
			probs.append("%s earn: the refund note has no place" % where)
	g.pc["owned"] = true
	g.pc["refund_seen"] = true
	g.away_unseen = false
	g.away_parts = {}
	g.rewards = kept_rw
	main._pages[0].refresh()
	main.show_page(1)
	await _settle(0.05)
	_worst_news(g)   # 1.10.5: the news cards show their longest caption, never a random one
	# 1.8: a Bot Trader with money in and a few trades, for its card and page.
	g.buy_bot()
	g.buy_bot_up("strat")
	g.bot_deposit(g.bot_cap())
	g._bot_tick(7.0 * 3600.0)
	for mk in [func(): return BusinessDetail.new("shop"), func(): return BusinessDetail.new("gaming"), func(): return AssetDetail.new("coin", "SHIB"),
			func(): return load("res://scripts/settings_page.gd").new(), func(): return load("res://scripts/goals_page.gd").new(),
			func(): return load("res://scripts/casino_page.gd").new(),
			func(): return load("res://scripts/rebirth_page.gd").new(),   # its map stands beside the title when wide
			# 1.7: the PC (Helios OS): its desktop and an app page each.
			func(): return load("res://scripts/pc/pc_desktop_page.gd").new(),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("installer"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("computer"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("speed"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("personalise"),   # 1.8 part 6
			# 1.7: Shares and Crypto hosted in the Stocks and Coin Wallet windows, and the Miner.
			func(): return load("res://scripts/pc/pc_app_page.gd").new("stocks"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("wallet"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("miner"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("pip"),   # 1.9: Pip, the Bot Trader's app
			# 1.7 step 2: the video apps, with a channel part way along (_video_state).
			func(): return load("res://scripts/pc/pc_app_page.gd").new("camera"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("editor"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("tube"),
			func(): return load("res://scripts/pc/pc_app_page.gd").new("studio"),   # 1.8: VidTube Studio's Overview
			func(): return load("res://scripts/pc/pc_app_page.gd").new("mail"),
			func(): return load("res://scripts/saves_page.gd").new()]:
		var pg: Control = mk.call()
		await _push(pg)
		probs.append_array(await _audit("%s %s" % [where, main._screen_name(pg)]))
		probs.append_array(_nav_problems("%s %s" % [where, main._screen_name(pg)]))
		await _pop_all()
	# 1.7: Camera at its tightest (storage full, its reason and Quick record
	# beside Record in the bar) and App Installer with the slow-download card.
	var keep_r: Array = g.recordings.duplicate(true)
	var keep_c: Dictionary = g.channel.duplicate(true)
	var keep_pc: Dictionary = g.pc.duplicate(true)
	_tight_pc()
	for id in ["camera", "installer"]:
		var pg: Control = load("res://scripts/pc/pc_app_page.gd").new(id)
		await _push(pg)
		probs.append_array(await _audit("%s %s (tight)" % [where, id]))
		await _pop_all()
	g.recordings = keep_r
	g.channel = keep_c
	g.pc = keep_pc
	TradeSheet.open("coin", "SHIB", "buy")
	probs.append_array(await _audit("%s sheet" % where))
	kit.close_top()
	await _settle(0.05)
	for p in probs:
		print("  ", p)
	_soft(probs.is_empty(), "%s: nothing off screen, cut off or too small (%d problems, %.1f s)" % [where, probs.size(), (Time.get_ticks_msec() - t0) / 1000.0], strict)


# ---- breakpoints ------------------------------------------------------------
func _class_at(w: float, h := 1400.0) -> int:
	await _set_dp(w, h)
	return kit.size_class


func _breakpoints() -> void:
	if not units_are_dp:
		print("SKIP  breakpoints at exact widths: the screen is not laid out in dp yet (all-screens core work)")
		# Today the class follows the old design size; only check it is valid.
		for w in [360.0, 599.0, 600.0, 839.0, 840.0, 1199.0, 1200.0, 1400.0]:
			await _set_dp(w, 1400.0)
			_ok(kit.size_class >= 0 and kit.size_class <= kit.LARGE, "window %d dp: class %d (%d units wide)" % [int(w), kit.size_class, int(_view().x)])
		return
	var C: int = kit.COMPACT
	var M: int = kit.MEDIUM
	var E: int = kit.EXPANDED
	var L: int = kit.LARGE
	# Far from any edge: the Android class, whichever way you came.
	for pair in [[400.0, C], [720.0, M], [1000.0, E], [1400.0, L], [720.0, M], [400.0, C]]:
		_ok((await _class_at(pair[0])) == pair[1], "%d dp wide is class %d" % [int(pair[0]), pair[1]])
	# Approached from the safe side, each edge width gives the exact class.
	await _class_at(360.0)
	_ok((await _class_at(599.0)) == C, "growing to 599 stays compact")
	await _class_at(700.0)
	_ok((await _class_at(839.0)) == M, "growing to 839 stays medium")
	await _class_at(1000.0)
	_ok((await _class_at(1199.0)) == E, "growing to 1199 stays expanded")
	await _class_at(1400.0)
	_ok((await _class_at(1200.0)) == L, "shrinking to 1200 stays large")
	await _class_at(1000.0)
	_ok((await _class_at(840.0)) == E, "shrinking to 840 stays expanded")
	await _class_at(720.0)
	_ok((await _class_at(600.0)) == M, "shrinking to 600 stays medium")
	# The other side of each edge: one of its two neighbours (hysteresis may lag).
	for e in [[600.0, 599.0, C, M], [840.0, 839.0, M, E], [1200.0, 1199.0, E, L]]:
		var up: int = await _class_at(e[0])
		var dn: int = await _class_at(e[1])
		_ok(up in [e[2], e[3]] and dn in [e[2], e[3]], "around %d dp the class is %d or %d (%d, %d)" % [int(e[0]), e[2], e[3], up, dn])
	# Monotone sweeps.
	var last := -1
	var mono := true
	for w in [320.0, 599.0, 600.0, 700.0, 839.0, 840.0, 1000.0, 1199.0, 1200.0, 1600.0]:
		var c: int = await _class_at(w)
		mono = mono and c >= last
		last = c
	for w in [1600.0, 1200.0, 1199.0, 1000.0, 840.0, 839.0, 700.0, 600.0, 599.0, 320.0]:
		var c: int = await _class_at(w)
		mono = mono and c <= last
		last = c
	_ok(mono, "sweeping up never drops a class, sweeping down never gains one")
	# A window wobbling on an edge must not flap.
	await _class_at(560.0)
	var changes := [0]
	var count := func(_l: bool): changes[0] += 1
	kit.layout_changed.connect(count)
	var flips := 0
	var prev: int = kit.size_class
	for i in 4:
		for w in [600.0, 599.0]:
			var c: int = await _class_at(w)
			if c != prev:
				flips += 1
			prev = c
	kit.layout_changed.disconnect(count)
	_ok(flips <= 8 and changes[0] <= 8, "a window wobbling at 599/600 dp settles (%d class changes, %d layout signals)" % [flips, changes[0]])
	_soft(flips <= 1, "hysteresis: 599/600 wobbling changes the class at most once (%d)" % flips, STRICT_ALL)
	# Two panes never on a short window, whatever its width.
	for sz in [Vector2(1400, 470), Vector2(1000, 420), Vector2(915, 412)]:
		await _set_dp(sz.x, sz.y)
		_ok(not bool(kit.detail_pane), "no two panes at %dx%d dp (height under %d)" % [int(sz.x), int(sz.y), int(TWO_PANE_MIN_H)])


# ---- resize sequence ----------------------------------------------------------
func _dev(name: String) -> Dictionary:
	for d in devices:
		if d["name"] == name:
			return d
	return {}


func _resize_sequence() -> void:
	while kit.close_top():
		await _settle(0.05)
	await _pop_all()
	var start := _dev("phone-412")
	await _set_dp(start["w"], start["h"])
	main.show_page(4)
	await _settle()
	var pg: Control = load("res://scripts/settings_page.gd").new()
	await _push(pg)
	var sc: ScrollContainer = pg.get("scroll")
	_ok(sc != null, "the settings page has a scroll view")
	if sc == null:
		return
	await _settle(0.2)
	var want := minf(240.0, sc.get_v_scroll_bar().max_value - sc.size.y)
	sc.scroll_vertical = int(want)
	await _settle()
	var at := float(sc.scroll_vertical)
	_ok(at > 40.0, "scrolled the page down (%d)" % int(at))
	TradeSheet.open("bank", "", "bank_in")
	await _settle(0.3)
	var ts: TradeSheet = null
	var st = kit.get("_stack")
	if st != null and not (st as Array).is_empty():
		var f: Array = (st as Array).back()["root"].find_children("*", "TradeSheet", true, false)
		if not f.is_empty():
			ts = f[0]
	_ok(ts != null, "a bank sheet is open")
	if ts == null:
		return
	ts.frac = 0.4
	ts._slider.set_value(0.4)
	ts._update()
	var amount: float = ts._amount
	for name in ["land-412", "split-412", "fold-big", "split-tall", "phone-412"]:
		var d := _dev(name)
		await _set_dp(d["w"], d["h"])
		await _settle(0.2)
		var where := "after %s %dx%d" % [name, int(d["w"]), int(d["h"])]
		_ok(is_instance_valid(pg) and not main._stack.is_empty() and main._stack.back() == pg, "%s: the same page is open" % where)
		_ok(is_instance_valid(ts) and ts.is_visible_in_tree() and kit.has_open(), "%s: the same sheet is open" % where)
		# Scrolled, or the whole page fits here (then it must come back later).
		var room := sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page if is_instance_valid(sc) else 0.0
		_ok(is_instance_valid(sc) and (sc.scroll_vertical > 0 or room < 1.0), "%s: the page is still scrolled (%d, room %d)" % [where, sc.scroll_vertical if is_instance_valid(sc) else -1, int(room)])
		if is_instance_valid(ts):
			_kit_invariants(where)
	_ok(is_instance_valid(sc) and absf(sc.scroll_vertical - at) <= 80.0, "back upright: scroll position kept (%d vs %d)" % [sc.scroll_vertical if is_instance_valid(sc) else -1, int(at)])
	_ok(is_instance_valid(ts) and absf(ts._amount - amount) <= maxf(1.0, amount * 0.02), "back upright: the sheet amount kept (%.0f vs %.0f)" % [ts._amount if is_instance_valid(ts) else -1.0, amount])
	kit.close_top()
	await _pop_all()


# ---- self-checks: the audit must catch what it claims to ------------------------
func _self_checks() -> void:
	while kit.close_top():
		await _settle(0.05)
	await _pop_all()
	var d := _dev("phone-412")
	await _set_dp(d["w"], d["h"])
	main.show_page(0)
	await _settle()
	var page: Control = main._pages[0]
	var v := _view()
	var small := Button.new()
	small.text = "x"
	small.position = Vector2(100, 200)
	small.size = Vector2(40, 40)
	page.add_child(small)
	var off := Button.new()
	off.text = "Far away"
	off.position = Vector2(v.x + 40.0, 260)
	off.custom_minimum_size = Vector2(120, 56)
	page.add_child(off)
	var cut := UI.label("This line is far too long to ever fit on a phone screen at this size", 17, UI.TEXT)
	cut.clip_text = true
	cut.position = Vector2(100, 320)
	cut.custom_minimum_size = Vector2(120, 0)
	page.add_child(cut)
	var probs: Array = await _audit("probe")
	var joined := "\n".join(probs)
	_ok(joined.contains("tap target 40x40"), "the audit catches a 40 unit button")
	_ok(joined.contains("off the page area 'Far away'"), "the audit catches a button off the screen")
	_ok(joined.contains("cut off 'This line"), "the audit catches a cut-off line")
	for n in [small, off, cut]:
		n.queue_free()
	await _settle()


func _load_devices() -> void:
	var f := FileAccess.open("res://tests/devices.json", FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f != null else null
	devices = data["devices"] if data is Dictionary else []
	# The desktop group is window pixels for the Windows build: desktop_test.gd
	# checks it with --desktop. The phone layout here never sees it.
	devices = devices.filter(func(d): return String(d.get("group", "")) != "desktop")
	_ok(devices.size() >= 20, "the device list loads (%d sizes)" % devices.size())


func _text_steps() -> void:
	## Settings > Text size: each step makes text truly bigger on an upright
	## phone, a 360 dp one included (a3 H1: Large and Extra once did nothing
	## there). The 280 dp fold cover is already at NARROWEST and cannot grow.
	var keep = g.ui.get("text_size", 1.0)
	for w in [360.0, 412.0]:
		var dens: float = float(kit._density())
		var units: Array = []
		var last := 0.0
		var grows := true
		for t in [0.9, 1.0, 1.15, 1.3]:
			g.ui["text_size"] = t
			var k: float = float(kit._scale_for(Vector2(w, 800.0) * dens)) / dens
			units.append("%s %.3f dp (%d units)" % [t, k, int(round(w / k))])
			if k <= last + 0.02 and t > 1.0:
				grows = false
			last = k
		_ok(grows, "Text size grows at every step on a %d dp phone: %s" % [int(w), ", ".join(units)])
	g.ui["text_size"] = keep


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Engine.max_fps = 0   # the game caps at 60; layout checks only need frames, not time
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dp-scale="):
			dp = maxf(0.5, float(a.get_slice("=", 1)))
			dp_given = true
		elif a.begins_with("--only="):
			only = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--text="):
			text = clampf(float(a.get_slice("=", 1)), 0.9, 1.3)
	_load_devices()
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(roundi(412 * dp), roundi(915 * dp))
	g.reset_game(true)
	g.unlock_all()   # C1: everything open, as in a game past each unlock
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	g.ui["guide_done"] = true
	g.ui["text_size"] = text
	g.reduce_motion = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	load("res://scripts/pc/pc_boot.gd").shown = true   # the PC's start-up screen would cover its desktop
	await _settle(0.8)
	# A rich, late game: long names and big numbers everywhere (like fit_test).
	g.cash = 4.56789e15
	for b in Data.BUSINESSES:
		g.open_business(b["id"], Data.business(b["id"])["names"][0])
		g.biz[b["id"]]["units"] = g.capacity(b["id"]) - 3
		g.biz[b["id"]]["stage"] = 6
	g.hire_manager("shop")
	for s in Data.STOCKS:
		g.buy_asset("share", s[0], 3.3e11)
	for c in Data.COINS:
		g.buy_asset("coin", c[0], 3.3e11)
	for i in Data.PROPERTIES.size():
		g.buy_property(i)
	for nid in ["u_casino", "u_tables", "u_frontier", "u_isles", "u_relics"]:
		g.grant_node(nid)
	g.open_business("gaming", Data.GAMING["names"][1])   # the Casino company (the Sol Casino node opens it)
	g.biz["gaming"]["stage"] = 6
	g.biz["gaming"]["units"] = g.capacity("gaming") - 3
	g.cash = 4.56789e15
	g.buy_chips(9.87654e12)
	g.deposit(1.23456e13)
	g.buy_miner()
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	_video_state()   # after the rich set-up: big pay and sponsor figures
	while kit.close_top():
		await _settle(0.1)
	# Do the screens lay out in dp yet? (They do once the all-screens core lands.)
	await _set_dp(600.0, 960.0)
	var v := _view()
	units_are_dp = absf(v.x - 600.0) < 2.0 and absf(v.y - 960.0) < 2.0
	# With --dp-scale the game uses a real density: a unit is UNIT_DP dp, so
	# the list's sizes are not units (the screen-size check still holds).
	_soft(units_are_dp or not is_equal_approx(text, 1.0), "screens are laid out in dp (else the breakpoint checks are skipped)", STRICT_ALL and not dp_given)
	print("NOTE  screens are laid out in %s (600x960 dp shows %dx%d units)" % ["dp" if units_are_dp else "the old fixed design size", int(v.x), int(v.y)])
	await _self_checks()
	_text_steps()
	for d in devices:
		if not only.is_empty() and not only.has(d["group"]) and not only.has(d["name"]):
			continue
		await _device(d)
		ran += 1
	if only.is_empty():
		await _breakpoints()
		await _resize_sequence()
	_ok(checked > 200 * maxi(1, ran), "the audit looked at enough text and buttons (%d on %d sizes)" % [checked, ran])
	print("Warnings: %d (big-screen layout; they fail once STRICT_ALL is on)" % warns)
	print("Time: %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _tight_pc() -> void:
	## Camera full with Quick record open; a slow download on Dial-up.
	g.channel["mg_n"] = Data.VID_QUICK_AFTER
	g.channel["mg_sum"] = 70.0 * float(Data.VID_QUICK_AFTER)
	while g.rec_room() > 0:
		g.record_video("vlogs", 1, 50)
	g.pc["net"] = 0
	g.pc["apps"].erase("notes")
	g.pc["installs"] = [{"id": "notes", "mb": 4.0, "left": 3.0}]


func _video_state() -> void:
	## The video apps with something in every list: a live video, one ready to
	## upload, an edit running, a recording, a sponsor offer and a deal taken
	## (all through the game's own calls).
	g._pc_grant(["camera", "editor", "tube", "studio", "mail"])
	g.pc["parts"]["storage"] = 2
	g.channel["name"] = "A long channel name here"
	g.channel["subs"] = 250000.0
	var ids: Array = []
	for t in [["tech", 3, 88], ["gaming", 2, 82], ["cars", 2, 74], ["cooking", 1, 61]]:
		g.record_video(String(t[0]), int(t[1]), int(t[2]))
		ids.append(int(g.recordings[-1]["id"]))
	g.edit_video(ids[0])
	g._tick_videos(g.edit_left_s(ids[0]) + 1.0)
	g.upload_video(ids[0], 1, 2)
	g._tick_videos(g.upload_left_s(ids[0]) + 30.0 * 3600.0)
	g.edit_video(ids[1])
	g._tick_videos(g.edit_left_s(ids[1]) + 1.0)
	g.edit_video(ids[2])
	g._tick_videos(g.edit_left_s(ids[2]) * 0.4)
	g.channel["sponsors"] = []
	g._new_sponsor()
	g._new_sponsor()
	if g.sponsors().size() > 1:
		g.accept_sponsor(int(g.sponsors()[1]["id"]))
