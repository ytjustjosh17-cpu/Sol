class_name MegaPage
extends Page
## Megaprojects (1.9 C3): five huge builds, one at a time, once you own every
## company. Each stage is paid, then builds for some hours; buying it you pick
## one of two perks, paid once it is built. Numbers from Game and Data.

const HINT := "Huge builds once you own every company. Each stage gives a perk you choose. Lasts until you rebirth."

var _now: Row
var _time: Label         # the building still to do, against how long your runs last
var _perks: Array = []   # [Row, stat]
var _perk_card: Control
var _list: Array = []    # Row per project


func _init() -> void:
	super("Megaprojects", true)


func build() -> void:
	var hint := UI.label(HINT, UI.FS_SECONDARY, UI.sub())
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	var c := card()
	_now = Row.new("business", "", false)
	_now.name = "MegaNow"
	c.add_child(_now)
	_now.wrap_sub()   # "Own every company to start (4 of 17)" wraps, never "..."
	_time = UI.label("", UI.FS_SECONDARY, UI.sub())
	_time.name = "MegaTime"
	_time.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tm := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		tm.add_theme_constant_override("margin_" + side, 16)
	tm.add_child(_time)
	c.add_child(tm)
	var pc := card()
	_perk_card = pc.get_parent()
	for k in 2:
		if k > 0:
			separator(pc, 50)
		var r := Row.new("plus", "", false)
		r.name = "MegaPerk%d" % k
		var kk := k
		r.pressed.connect(func(): _buy(kk))
		Kit.press_fx(r)
		pc.add_child(r)
		_perks.append([r, ""])
	section("All projects")
	var lc := card()
	for i in Data.MEGAPROJECTS.size():
		if i > 0:
			separator(lc, 50)
		var r := Row.new("star", "", false)
		r.wrap_sub()   # D5: "Perks: A or B" wraps at 320 wide (and the row grows)
		lc.add_child(r)
		_list.append(r)


static func perk_text(stat: String) -> String:
	## "Companies +3%" (Data.MEGA_PERKS).
	return "%s +%d%%" % [String(Data.MEGA_PERKS[stat][0]), roundi(float(Data.MEGA_PERKS[stat][1]) * 100.0)]


static func building_text(id: String) -> String:
	## r7: the perk picked for the stage being built, then the ones it has.
	var have := perks_sum(id)
	return "Building: %s%s" % [perk_text(String((Game.mega[id] as Dictionary).get("next", "biz"))), "" if have == "" else " · " + have]


static func time_line() -> String:
	## "3d 12h of building left in all. Your runs last about 6 days. This is day 4.":
	## will it be done before you would rebirth (which clears it)? "" while
	## shut or all built.
	if not Game.mega_shown() or Game.mega_current() < 0:
		return ""
	var out := "%s of building left in all." % UI.dur(Game.mega_project_left())
	var days: Array = []
	for r in Game.past_runs().slice(-3):
		days.append(float(r["days"]))
	if days.is_empty():
		return out
	days.sort()
	var usual := maxi(1, roundi(float(days[days.size() / 2])))
	return out + " Your runs last about %d day%s. This is day %d." % [usual, "" if usual == 1 else "s", int(Game.run_age() / 86400.0) + 1]


static func status_line(named := true) -> String:
	## One line for the Business page's card and (unnamed) the page's top row.
	if not Game.mega_shown():
		var have := 0
		for b in Data.BUSINESSES:
			if Game.owns(String(b["id"])):
				have += 1
		return "Own every company to start (%d of %d)" % [have, Data.BUSINESSES.size()]
	var i := Game.mega_current()
	if i < 0:
		return "All %d built" % Data.MEGAPROJECTS.size()
	var st := Game.mega_stage(i)
	if named:   # short: it fits the Business card on the smallest phones
		var nm := String(Data.MEGAPROJECTS[i]["name"])
		if Game.mega_building():
			return "%s · %s left" % [nm, UI.dur(Game.mega_left())]
		return "%s · stage %d ready" % [nm, st + 1]
	if Game.mega_building():
		return "Stage %d of %d · %s left" % [st + 1, Data.MEGA_STAGES, UI.dur(Game.mega_left())]
	return "Stage %d of %d ready to build" % [st + 1, Data.MEGA_STAGES]


func refresh() -> void:
	if _now == null:
		return
	var i := Game.mega_current()
	_now.set_texts(String(Data.MEGAPROJECTS[i]["name"]) if i >= 0 and Game.mega_shown() else "Megaprojects", status_line(false))
	_time.text = time_line()
	(_time.get_parent() as Control).visible = _time.text != ""
	var nx := Game.mega_next()
	_perk_card.visible = not nx.is_empty()
	if not nx.is_empty():
		var cost := float(nx["cost"])
		for k in 2:
			var stat := String((nx["perks"] as Array)[k])
			var r: Row = _perks[k][0]
			_perks[k][1] = stat
			r.set_texts(perk_text(stat), "Builds in %s" % UI.dur(float(nx["hours"]) * 3600.0))
			PriceChip.row(r, Game.money_short(cost), PriceChip.state(Game.cash >= cost))   # two equal choices: none is filled
	for j in _list.size():
		var p: Dictionary = Data.MEGAPROJECTS[j]
		var st := Game.mega_stage(j)
		var r: Row = _list[j]
		var sub := perks_sum(String(p["id"]))
		var val := ""
		if st >= Data.MEGA_STAGES:
			val = "Built"
		elif j == i:
			val = "%d of %d" % [st, Data.MEGA_STAGES]
			if sub == "":
				sub = "Perks: %s or %s" % [perk_text(String(p["perks"][0])), perk_text(String(p["perks"][1]))]
			if Game.mega_building():
				sub = building_text(String(p["id"]))
		else:
			val = "Later"
			sub = "Perks: %s or %s" % [perk_text(String(p["perks"][0])), perk_text(String(p["perks"][1]))]
		r.set_texts(String(p["name"]), sub)
		BusinessPage.plain_value(r, val, UI.TEXT if st >= Data.MEGA_STAGES else UI.sub())


static func perks_sum(id: String) -> String:
	## A project's built perks added up: "Companies +6%, Mining +20%".
	var tot := {}
	for s in (Game.mega.get(id, {}) as Dictionary).get("perks", []):
		tot[str(s)] = float(tot.get(str(s), 0.0)) + float(Data.MEGA_PERKS[str(s)][1])
	var words: Array = []
	for k in tot.keys():
		words.append("%s +%d%%" % [String(Data.MEGA_PERKS[k][0]), roundi(float(tot[k]) * 100.0)])
	return ", ".join(words)


func _buy(k: int) -> void:
	var nx := Game.mega_next()
	if nx.is_empty():
		return
	var stat := String((nx["perks"] as Array)[k])
	var r: Row = _perks[k][0]
	if Game.mega_buy(stat):
		Kit.tick(30)
		Kit.toast("Building · %s" % perk_text(stat), true)
	else:
		Motion.shake(r)
		Kit.toast("Need %s more" % Game.money_short(float(nx["cost"]) - Game.cash))
	refresh()
