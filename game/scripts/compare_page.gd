class_name ComparePage
extends Page
## Compare (1.12.x fun pass): the quickest-paying buys side by side, each
## with its price and how long it takes to pay for itself. The list and the
## buy come from Game (compare_options, compare_buy), the same numbers Smart
## spend uses, so what a row says is what is paid.

const HINT := "The buys that pay for themselves quickest, and how long each takes. Companies in demand earn more for a few hours; a quiet one earns less."
const N := 6

var _demand: Row
var _list: VBoxContainer
var _rows: Array = []   # Row per option, in order
var _opts: Array = []   # the options the rows show now
var _key := ""


func _init() -> void:
	super("Compare", true)


func build() -> void:
	var hint := UI.label(HINT, UI.FS_SECONDARY, UI.sub())
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	var dc := card()
	_demand = Row.new("clock", "", false)
	_demand.name = "CompareDemand"
	_demand.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # every name shows, on two lines if needed
	_demand.sub_l.clip_text = false
	_demand.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_demand.align_top()
	dc.add_child(_demand)
	section("Best buys")
	_list = card()


func refresh() -> void:
	if _list == null:
		return
	_paint_demand()
	_opts = Game.compare_options(N)
	var key := ""
	for d in _opts:
		key += "%s:%s|" % [String(d["o"][1]), String(d["o"][2])]
	if key != _key:
		_key = key
		for r in _rows:
			r.get_parent().remove_child(r)
			r.queue_free()
		for c in _list.get_children():
			_list.remove_child(c)
			c.queue_free()
		_rows.clear()
		for i in _opts.size():
			if i > 0:
				separator(_list, 16)
			var r := Row.new("", "", false)
			r.name = "CompareRow%d" % i
			if Kit.narrow():
				r.wrap_sub()   # r5: "Stage 4 · 12h 12m · In demand" wraps on a fold's cover
			var k := i
			r.pressed.connect(func(): _tap(k))
			Kit.press_fx(r)
			_list.add_child(r)
			_rows.append(r)
		if _opts.is_empty():
			var e := Row.new("", "", false)
			e.set_texts("Nothing to compare yet", "Open a company first")
			_list.add_child(e)
	var pick := -1
	for i in _opts.size():
		if bool(_opts[i]["can"]):
			pick = i
			break
	for i in _opts.size():
		var d: Dictionary = _opts[i]
		var sub := "%s · %s" % [String(d["what"]), hours_text(float(d["hours"]))]
		if String(d["tag"]) != "":
			sub += " · " + String(d["tag"])
		var r: Row = _rows[i]
		r.set_texts(String(d["name"]), sub)
		var cost := float(d["price"])
		var can := bool(d["can"])
		PriceChip.row(r, Game.money_short(cost) if can else PriceChip.wait_text(Game.money_short(cost), cost), PriceChip.state(can, i == pick))


func _paint_demand() -> void:
	var dm := Game.demand()
	if dm.is_empty():
		_demand.set_texts("Demand", "Starts with %d companies" % Data.DEMAND_MIN)
		BusinessPage.plain_value(_demand, "")
		return
	_demand.set_texts("Demand", demand_line())
	BusinessPage.plain_value(_demand, BusinessPage.clk(Game.demand_left_s()) + " left")


static func demand_line() -> String:
	## "In demand: Taxi, Gym · Quiet: Hotel" from Game.demand().
	var dm := Game.demand()
	var hot: Array = []
	var slow: Array = []
	for b in Data.BUSINESSES:
		var id := String(b["id"])
		if dm.has(id):
			var nm := String(Game.biz[id].get("name", "")) if Game.biz.has(id) else ""
			(hot if float(dm[id]) > 1.0 else slow).append(nm if nm != "" else String(b["name"]))   # the player's names, as on the cards
	var parts: Array = []
	if not hot.is_empty():
		parts.append("In demand: " + ", ".join(hot))
	if not slow.is_empty():
		parts.append("Quiet: " + ", ".join(slow))
	return " · ".join(parts)


static func hours_text(h: float) -> String:
	## A payback time: "45m", "3h 12m", "2d 5h" (one style on every screen).
	return UI.dur(h * 3600.0)


static func status_line() -> String:
	## The Business page's row: the quickest payback now.
	var opts := Game.compare_options(1)
	if opts.is_empty():
		return "Best buys side by side"
	var d: Dictionary = opts[0]
	return ("%s · %s" if Kit.narrow() and not Kit.desktop else "Best: %s · %s") % [String(d["name"]), hours_text(float(d["hours"]))]


static func buy_words(d: Dictionary) -> String:
	## What one row's buy adds and when it pays for itself. A unit near a
	## milestone and a new company pay back as a run of buys: say both.
	var adds := Game.money_short(float(d["gain"]))
	var pays := hours_text(float(d["hours"]))
	if not d.has("run_n"):
		return "%s. Adds %s an hour and pays for itself in %s." % [String(d["what"]), adds, pays]
	if String(d["o"][1]) == "open":
		return "New company. Adds %s an hour at first. With all %d units it costs %s and pays for itself in %s." % [adds, int(d["run_n"]), Game.money_short(float(d["run_price"])), pays]
	return "This unit adds %s an hour. Buy %d to reach %d for a boost: %s in all, paid back in %s." % [adds, int(d["run_n"]), int(d["run_to"]), Game.money_short(float(d["run_price"])), pays]


func _tap(i: int) -> void:
	## A row opens a card with what it buys and its payback; the buy is there
	## (one tap never spends, so a double tap can't buy twice).
	Kit.tick()
	if i >= _opts.size():
		return
	var d: Dictionary = _opts[i]
	var o: Array = d["o"]
	var cost := float(d["price"])
	var can := Game.cash >= cost
	var wait := BusinessPage.eta(cost)
	var body := buy_words(d)
	if String(d["tag"]) != "":
		body += " %s for %s more." % [String(d["tag"]), BusinessPage.clk(Game.demand_left_s())]
	Kit.sheet(String(d["name"]), body, [
		{"text": ("Buy · " + Game.money_short(cost)) if can else ("Need %s more" % Game.money_short(cost - Game.cash)) + (" · " + wait if wait != "" else ""), "style": "primary", "disabled": not can, "call": func():
			if Game.compare_buy(o):
				Kit.haptic("success")
				Kit.toast("%s · Done" % String(d["name"]), true)
				Game.flush_changes()
			elif Game.compare_price(o) > cost * (1.0 + 1e-9) and is_finite(Game.compare_price(o)):
				Kit.toast("The price is now %s" % Game.money_short(Game.compare_price(o)))
				refresh()
			else:
				Kit.toast("Can't buy that right now")},
		{"text": "Close", "style": "plain"},
	])
