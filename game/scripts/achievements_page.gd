class_name AchievementsPage
extends Page
## Achievements as medals: one per kind, climbing a tier at a time, with a filter.

const FILTERS := [["all", "All"], ["taps", "Taps"], ["worth", "Net worth"], ["biz", "Companies"], ["invest", "Investing"], ["other", "Other"]]
const GROUP := {
	"taps": "taps", "boosts": "taps", "level": "taps",
	"worth": "worth", "home": "worth",
	"biz": "biz", "expansions": "biz", "managers": "biz", "synergies": "biz", "full50": "biz", "upgrades": "biz", "mergers": "biz", "deals": "biz", "rivals": "biz",
	"props": "invest", "shares": "invest", "crypto_profit": "invest", "dividends": "invest", "stake_earned": "invest",
}
const KIND_ICON := {"taps": "earn", "boosts": "bolt", "level": "level", "worth": "pie", "home": "home",
	"biz": "business", "expansions": "level", "managers": "profile", "mergers": "check", "deals": "coins",
	"rivals": "goal", "props": "home", "shares": "invest", "crypto_profit": "coins", "dividends": "coins",
	"stake_earned": "lock", "collections": "diamond", "suns": "star", "goals": "list", "synergies": "sparkle",
	"full50": "business", "upgrades": "gear", "secrets": "unlock"}
const MONEY := ["worth", "shares", "crypto_profit", "dividends", "stake_earned"]
## How to earn a medal whose name doesn't say it, short enough for a medal
## row beside its "0 / 10". Profile's "Next" line reads Game.medal_how first.
const HOW_SHORT := {
	"crypto_profit": "Sell a coin for profit",
	"dividends": "Own dividend shares",
	"stake_earned": "Lock coins to earn",
	"collections": "Finish an Items set",
	"mergers": "Merge two companies",
	"synergies": "Buy a synergy",
	"managers": "Hire a manager",
	"upgrades": "Buy in Head office",
	"deals": "Take a deal",
}
## Medals that need a company before they can move.
const NEEDS_BIZ := ["expansions", "managers", "synergies", "full50", "mergers"]

static var _filter := "all"
var _pill: Button
var _bonus: Label
var _list: VBoxContainer   # holds the medal card (phone) or the medal grid (wide)
var _sig := ""
var _rows: Array = []
var _sec_box: VBoxContainer   # 1.11.2: every secret as its own row
var _sec_count: Label
var _sec_sig := "-"
var _sec_hide: Array = []      # what the filter hides with it (the heading and the card or panel)


func _init() -> void:
	super("Achievements", true)
	compact_title_land = true
	wide = true   # wide screens: medals in two columns


func build() -> void:
	visibility_changed.connect(_medals_now)   # back in view: fresh medals (before Page's refresh)
	if Kit.desktop:
		_build_desk()
		return
	_pill = InvestPage.filled(Kit.drop_pill("All"))   # the one drop-down look (a3 L17)
	_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pill.pressed.connect(func():
		Kit.tick()
		Kit.pick("Show", FILTERS, _filter, func(v):
			_filter = v
			_sig = ""
			refresh()))
	Kit.press_fx(_pill)
	var claims := ClaimList.new(["ach"])   # earned achievements wait here for a tap
	claims.two_across = true   # a tablet: two across, like the medals under it
	body.add_child(claims)
	# What medals pay, with the filter on the same line (it floated alone).
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	body.add_child(head)
	_bonus = UI.label("", UI.FS_CAPTION, UI.SUB)
	_bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bonus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bonus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_bonus)
	head.add_child(_pill)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 0)
	body.add_child(_list)
	_sec_count = section("Secrets")
	_sec_box = card()
	_sec_hide = [_sec_count.get_parent(), _sec_box.get_parent()]
	# One card of rows on a phone, a grid of medal cards when wide: the rows
	# are rebuilt (they only show the game's own numbers), nothing is lost.
	Kit.layout_changed.connect(func(_l: bool):
		_sig = ""
		refresh())


static func _label(v: String) -> String:
	for f in FILTERS:
		if f[0] == v:
			return f[1]
	return "All"


func refresh() -> void:
	if Kit.desktop:
		_refresh_desk()
		return
	if _list == null:
		return
	_pill.text = "Show: " + _label(_filter) + "  " + UI.DROP
	_bonus.text = "Medals pay +%.1f%% income, up to %d%%" % [Game.ach_bonus() * 100.0, int(Data.ACH_BONUS_CAP * 100.0)]
	if not _medals_due() and _sig != "":
		return   # nothing won or claimed, and the bars moved under a second ago
	# One medal per kind of achievement. Waiting rewards first, then the ones
	# under way (closest first), finished medals last.
	var gs: Array = []
	for grp in _groups:
		if _filter != "all" and String(GROUP.get(grp["metric"], "other")) != _filter:
			continue
		gs.append(grp)
	gs.sort_custom(func(x, y):
		return _rank(x) > _rank(y))
	var sig := _filter
	for grp in gs:
		sig += "|%s:%d:%d" % [grp["metric"], int(grp["level"]), _waiting(grp)]
	if sig != _sig:
		_sig = sig
		_rows.clear()
		for ch in _list.get_children():
			_list.remove_child(ch)
			ch.queue_free()
		var grid: AdaptiveCols = AdaptiveCols.new(2) if Kit.wide else null
		var one: VBoxContainer = null if Kit.wide else card(_list)
		if grid != null:
			_list.add_child(grid)
		for i in range(gs.size()):
			if one != null and i > 0:
				separator(one, 68)
			var grp: Dictionary = gs[i]
			var r := MedalRow.new(grp, KIND_ICON.get(String(grp["metric"]), "trophy"))
			var box := one
			if box == null:
				box = card(grid)
				box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(r)
			_rows.append(r)
	else:
		# Same medals in the same order: just update their progress.
		for i in range(mini(_rows.size(), gs.size())):
			(_rows[i] as MedalRow).set_group(gs[i])
	_refresh_secrets()


# Game.medal_groups() costs about 0.7 ms and pages refresh 4 times a second:
# the medals are worked out again once a second (their bars), and at once
# when a medal is won or claimed or the page comes back into view.
const MEDALS_MS := 1000
var _groups: Array = []
var _groups_ms := -100000
var _groups_key := ""


func _medals_due() -> bool:
	## True when _groups was just worked out again.
	var key := "%d:%d" % [Game.achieved.size(), Game.unclaimed("ach")]
	var t := Time.get_ticks_msec()
	if key == _groups_key and t - _groups_ms < MEDALS_MS and not _groups.is_empty():
		return false
	_groups_key = key
	_groups_ms = t
	_groups = Game.medal_groups()
	return true


func _medals_now() -> void:
	_groups_ms = -100000


static func secret_rows() -> Array:
	## Every secret in list order: {"title", "sub", "value", "found"}. Unfound:
	## "Secret #N" and "?????" (never a hint); found: its name and what it
	## paid (read from the game; "Found" for a find from before 1.11.2).
	var out: Array = []
	var found := Game.secrets_found()
	for i in range(Data.SECRETS.size()):
		var id := String(Data.SECRETS[i][0])
		if not found.has(id):
			out.append({"id": id, "title": "Secret #%d" % (i + 1), "sub": "", "value": "?????", "found": false})
			continue
		var paid := Game.secret_paid(id)
		out.append({"id": id, "title": String(Data.SECRETS[i][1]), "sub": "A gift each run" if id == "logo" else "",
			"value": ("+" + Game.money_short(paid)) if paid > 0.0 else "Found", "found": true})
	return out


func _refresh_secrets() -> void:
	## The Secrets list under the medals (All and Other only). Rebuilt only
	## when a secret or what it paid changes.
	var show := _filter == "all" or _filter == "other"
	for c in _sec_hide:
		(c as Control).visible = show
	if not show:
		return
	var rows := secret_rows()
	var sig := JSON.stringify(rows)
	if sig == _sec_sig:
		return
	_sec_sig = sig
	var n := 0
	for ch in _sec_box.get_children():
		_sec_box.remove_child(ch)
		ch.queue_free()
	for i in range(rows.size()):
		var d: Dictionary = rows[i]
		if i > 0 and not Kit.desktop:
			separator(_sec_box, 52)
		var on := bool(d["found"])
		n += 1 if on else 0
		var r := Row.new("", "", false)
		r.set_lead(Icon.new("unlock" if on else "lock", UI.TEXT if on else UI.sub(), 18.0 if Kit.desktop else 22.0))
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE   # a list, not buttons (a scroll still drags)
		r.set_texts(String(d["title"]), String(d["sub"]), String(d["value"]))
		if not on:
			r.title_l.add_theme_color_override("font_color", UI.sub())
			r.value_l.add_theme_color_override("font_color", UI.sub())
		_sec_box.add_child(r)
	if _sec_count != null:
		_sec_count.text = "%d of %d found" % [n, rows.size()]


static func _waiting(grp: Dictionary) -> int:
	var n := 0
	for t in grp["tiers"]:
		if t["done"] and not t["claimed"]:
			n += 1
	return n


static func _rank(grp: Dictionary) -> float:
	if _waiting(grp) > 0:
		return 3.0
	if int(grp["next"]) < 0:
		return 0.0   # every tier done
	return 1.0 + float(grp["progress"])


static func _desk_rank(grp: Dictionary, got: float) -> float:
	## The Reward column's sort: rewards waiting first and, among them, the
	## biggest first (3 to 4 by amount), then the closest tier, then done.
	if _waiting(grp) > 0:
		return 4.0 - 1.0 / (1.0 + log(1.0 + maxf(0.0, got)))
	return _rank(grp)


static func _progress(a: Dictionary) -> String:
	var have := minf(Game.metric(a["m"]), float(a["goal"]))
	if a["m"] in MONEY:
		return "%s / %s" % [Game.money_short(have), Game.money_short(a["goal"])]
	return "%s / %s" % [Game.group(int(have)), Game.group(int(a["goal"]))]


static func how(metric: String) -> String:
	## One plain line on how to earn this kind of medal ("" when its name says it).
	var s := Game.medal_how(metric)
	return s if s != "" else String(HOW_SHORT.get(metric, ""))


static func suns_today() -> int:
	## Golden suns caught today (r8: it counted the ones that only came).
	return Game.suns_caught_today()


static func why(grp: Dictionary) -> String:
	## A short line in place of "next: ..." on a medal row: why it can't move
	## yet, or how to start it. "" when the next tier's name says enough.
	if int(grp["next"]) < 0:
		return ""
	var m := String(grp["metric"])
	if m == "suns":
		var cap := Game.sun_per_day()
		var n := mini(suns_today(), cap)   # the daily cap, in sight
		if Kit.desktop:
			# In words, so today's count never reads like the medal's own
			# count beside it ("0/4" next to "23 / 25").
			if n >= cap:
				return "Today: all %d caught" % cap
			return "Today: %d of %d caught" % [n, cap]
		return "%d/%d today" % [n, cap]
	if m in NEEDS_BIZ and Game.biz.is_empty():
		return "Start a company first"
	if Game.metric(m) > 0.0:
		return ""
	match m:
		"crypto_profit", "stake_earned":
			if Game.book_value(Game.coins) <= 0.0:
				return "Buy a coin first"
		"dividends":
			if Game.book_value(Game.shares) <= 0.0:
				return "Buy shares first"
	return String(HOW_SHORT.get(m, ""))



# ---- desktop (Kit.desktop) ----------------------------------------------------
# A table of medals: one row per kind, sortable, with the tier, the next goal,
# a progress bar and what waits to be claimed. A click on a row with a reward
# waiting claims it (as the phone's row does); Claim all sits in the header.
# The tooltip on each row says how to earn it and lists its tiers.

const NARROW_W := 1000.0   # under this (small windows, the inspector) the Next column folds into the tooltip
static var desk_sort := ["act", false]

var _dt: DeskTable
var _dt_narrow := false
var _dt_tiny := false
var _desk_box: VBoxContainer
var _filter_b: Button
var _all_b: Button
var _s_tiers: DeskPanel.Stat
var _s_bonus: DeskPanel.Stat
var _s_wait: DeskPanel.Stat
var _badges := {}    # metric -> MedalRow.Badge
var _meters := {}    # metric -> ProfilePage.Meter
var _acts := {}      # metric -> [PanelContainer, Label]
var _claim_ms := -100000


func _build_desk() -> void:
	_filter_b = DeskUI.button("", "secondary")
	_filter_b.pressed.connect(func():
		Kit.tick()
		Kit.pick("Show", FILTERS, _filter, func(v):
			_filter = v
			refresh()))
	header_right.add_child(_filter_b)
	_all_b = DeskUI.button("", "primary")
	_all_b.pressed.connect(_desk_claim_all)
	header_right.add_child(_all_b)
	# Three figures over the table.
	var sp := DeskPanel.new()
	body.add_child(sp)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 24)
	sp.body.add_child(sh)
	_s_tiers = DeskPanel.Stat.new("Tiers done")
	_s_bonus = DeskPanel.Stat.new("Income bonus", "Each tier adds a little, up to %d%%" % int(Data.ACH_BONUS_CAP * 100.0))
	_s_wait = DeskPanel.Stat.new("To claim", "Waiting never pays more")
	for st in [_s_tiers, _s_bonus, _s_wait]:
		(st as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh.add_child(st)
	var tp := DeskPanel.new("", true)
	body.add_child(tp)
	_desk_box = tp.body
	var sp2 := DeskPanel.new("Secrets", true)
	body.add_child(sp2)
	_sec_box = sp2.body
	_sec_box.add_theme_constant_override("separation", 0)
	_sec_count = UI.label("", Kit.fs_caption(), UI.sub())
	sp2.header_right.add_child(_sec_count)
	_sec_hide = [sp2]
	resized.connect(_desk_fit)
	_desk_fit()


func _fit_column() -> void:
	super()
	if Kit.desktop and has_meta("hosted"):
		ProfilePage.desk_fit(self)   # under Profile's header; as a section (1.4) the one content rule


func _desk_fit() -> void:
	## Builds the table for this width: all columns, or a slimmer set in the
	## inspector. The same rows refill it.
	var narrow := size.x > 0.0 and size.x < NARROW_W
	var tiny := size.x > 0.0 and size.x < 560.0   # the inspector on a small window
	_s_wait.visible = not tiny
	if _dt != null and narrow == _dt_narrow and tiny == _dt_tiny:
		return
	_dt_narrow = narrow
	_dt_tiny = tiny
	if _dt != null:
		# Keep the reused cells: take them out before the old table goes.
		for d in [_badges, _meters]:
			for c in (d as Dictionary).values():
				if (c as Control).get_parent() != null:
					(c as Control).get_parent().remove_child(c)
		for a in _acts.values():
			if (a[0] as Control).get_parent() != null:
				(a[0] as Control).get_parent().remove_child(a[0])
		desk_sort = [_dt.sort_key, _dt.sort_asc]
		_dt.queue_free()
	var cols: Array = [{"key": "name", "title": "Medal", "min": 110 if tiny else 138, "semibold": true}]
	if not tiny:
		cols.append({"key": "tier", "title": "Tier", "width": 64, "align": "center", "tip": "Tiers done"})
	if not narrow:
		cols.append({"key": "next", "title": "Next", "ratio": 1.4, "tip": "The next tier"})
	cols.append({"key": "prog", "title": "Progress", "width": 126 if tiny else (194 if narrow else 252), "tip": "To the next tier"})
	cols.append({"key": "act", "title": "Reward", "width": 84 if tiny else 142, "align": "right", "tip": "Click a row to claim"})
	_dt = DeskTable.new(cols, String(desk_sort[0]), bool(desk_sort[1]))
	_dt.row_height = 52
	_dt.selectable = false
	_dt.set_empty_text("No medals of this kind")
	_dt.row_clicked.connect(_desk_claim)
	_dt.sort_changed.connect(func(k: String, asc: bool): desk_sort = [k, asc])
	_desk_box.add_child(_dt)
	if is_inside_tree():
		refresh()


func _refresh_desk() -> void:
	if _dt == null:
		return
	_filter_b.text = ("%s  " if _dt_tiny else "Show: %s  ") % _label(_filter) + UI.DROP
	var total := 0.0
	var n := 0
	for r in Game.rewards:
		if String(r.get("kind", "")) == "ach":
			total += float(r.get("amount", 0.0))
			n += 1
	_all_b.visible = n > 0
	_all_b.text = "Claim all" if _dt_tiny else "Claim all · %s" % Game.money_short(total)
	_medals_due()
	var tiers := 0
	for grp in _groups:
		tiers += (grp["tiers"] as Array).size()
	_s_tiers.set_value("%d of %d" % [Game.achieved.size(), tiers])
	_s_bonus.set_value("+%.1f%%" % (Game.ach_bonus() * 100.0))
	_s_bonus.tooltip_text = "+%.1f%% on all income (max %d%%)" % [Game.ach_bonus() * 100.0, int(Data.ACH_BONUS_CAP * 100.0)]
	_s_wait.set_value(("%d · %s" % [n, Game.money_short(total)]) if n > 0 else "None", UI.TEXT if n > 0 else UI.SUB)
	var rows: Array = []
	for grp in _groups:
		var m := String(grp["metric"])
		if _filter != "all" and String(GROUP.get(m, "other")) != _filter:
			continue
		rows.append(_desk_row(grp))
	_dt.set_rows(rows)
	_refresh_secrets()


func _desk_row(grp: Dictionary) -> Dictionary:
	var m := String(grp["metric"])
	var tiers: Array = grp["tiers"]
	var lvl := int(grp["level"])
	var nxt := int(grp["next"])
	var wait := _waiting(grp)
	var got := 0.0
	for t in tiers:
		if t["done"] and not t["claimed"]:
			got += float(Game.reward_for("ach:" + String(t["id"])).get("amount", 0.0))
	if not _badges.has(m):
		_badges[m] = MedalRow.Badge.new(String(KIND_ICON.get(m, "trophy")))
		(_badges[m] as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER   # beside its name, not above it
		var mt := ProfilePage.Meter.new()
		mt.custom_minimum_size = Vector2(0, 20)
		mt.thick = 6.0   # a bar you can read at a glance, not a hairline
		_meters[m] = mt
		# The claim looks like the button it is (the whole row claims): 36 tall.
		var pill := PanelContainer.new()
		pill.custom_minimum_size = Vector2(0, 36)
		pill.add_theme_stylebox_override("panel", PriceChip.box(PriceChip.READY, 12, 4))   # the one Claim look
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pl := UI.label("", Kit.fs_secondary(), UI.TEXT, true)
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.add_child(pl)
		_acts[m] = [pill, pl]
	var badge: MedalRow.Badge = _badges[m]
	badge.set_tiers(lvl, tiers.size())
	var why := why(grp)
	var next_txt := "Every tier done" if nxt < 0 else (why if why != "" else String(tiers[nxt]["title"]))
	var meter: ProfilePage.Meter = _meters[m]
	if nxt < 0:
		meter.set_value(1.0, "Done", UI.TEXT)   # done is TEXT (gold is the casino's)
	else:
		var goal := float(tiers[nxt]["goal"])
		var have := minf(Game.metric(m), goal)
		var txt := ("%s / %s" % [Game.money_short(have), Game.money_short(goal)]) if m in MONEY else ("%s / %s" % [Game.group(int(have)), Game.group(int(goal))])
		meter.set_value(float(grp["progress"]), "" if _dt_tiny else txt)
	var act: Array = _acts[m]
	(act[0] as Control).visible = wait > 0
	(act[1] as Label).text = "Claim" if _dt_tiny else "Claim %s" % Game.money_short(got)
	# The tooltip: how to earn it, then every tier.
	var tip := String(grp["title"]) + ("" if nxt < 0 else "\nNext: %s" % String(tiers[nxt]["title"]))
	var h := how(m)
	if h != "":
		tip += "\n" + h
	for t in tiers:
		tip += "\n%s  %s" % ["✓" if t["done"] else "·", String(t["title"])]
	if wait > 0:
		tip += "\nClick to claim %s" % Game.money_short(got)
	return {"id": m, "lead": badge, "dim": lvl == 0 and wait == 0, "tip": tip,
		"cells": {"name": String(grp["title"]), "tier": "%d / %d" % [lvl, tiers.size()], "next": next_txt, "prog": meter, "act": act[0]},
		"sort": {"tier": float(lvl) / float(maxi(1, tiers.size())), "prog": float(grp["progress"]) if nxt >= 0 else 2.0, "act": _desk_rank(grp, got)},
		"colors": {"next": UI.SUB}}


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	## Cells a filter left out of the table have no parent: free them too.
	for d in [_badges, _meters]:
		for c in (d as Dictionary).values():
			if is_instance_valid(c) and (c as Node).get_parent() == null:
				(c as Node).queue_free()
	for a in _acts.values():
		if is_instance_valid(a[0]) and (a[0] as Node).get_parent() == null:
			(a[0] as Node).queue_free()


func _desk_claim(metric) -> void:
	## A click on a row claims what it has waiting (nothing otherwise).
	for grp in Game.medal_groups():
		if String(grp["metric"]) != String(metric):
			continue
		var ids: Array = []
		for t in grp["tiers"]:
			if t["done"] and not t["claimed"]:
				ids.append(String(t["id"]))
		if ids.is_empty() or Time.get_ticks_msec() - _claim_ms < ClaimList.CLAIM_GAP_MS:
			return
		_claim_ms = Time.get_ticks_msec()
		var got := 0.0
		for id in ids:
			got += Game.claim("ach:" + id)
		var b := _dt.row_button(metric)
		_desk_paid(got, b.get_global_rect().get_center() if b != null else get_global_rect().get_center())
		return


func _desk_claim_all() -> void:
	if Time.get_ticks_msec() - _claim_ms < ClaimList.CLAIM_GAP_MS:
		return
	_claim_ms = Time.get_ticks_msec()
	_desk_paid(Game.claim_all("ach"), _all_b.get_global_rect().get_center())


func _desk_paid(got: float, from: Vector2) -> void:
	if got <= 0.0:
		return
	Kit.sound("fanfare")
	Kit.toast("+" + Game.money_short(got), true)
	Kit.fly_money(from, got)
	Game.flush_changes()
	refresh()
