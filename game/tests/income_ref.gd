extends RefCounted
## Income written plainly, every factor worked out for every company, share
## and property: how Game did it before recalc() shared them (speed round 2),
## and still the reference it must match bit for bit (speed_same_test). Only
## tests use this: change an income rule in both.

var g
var _sb_live := {}
var _gm_live := -1.0
var _div_cache := {}


func _init(game) -> void:
	g = game


func biz_income(id: String, extras := true) -> float:
	## extras false: the plain income (no condition bonus, twist or x2
	## boost), used for base income, service costs and job pay.
	if not g.biz.has(id):
		return 0.0
	var b := Data.business(id)
	var s: Dictionary = g.biz[id]
	var v = g.units_eff(id) * float(b["unit_income"]) * pow(float(b["stage_mult"]), int(s["stage"]) - 1)
	v *= 1.0 + Data.BIZ_UP_STEP * float(s.get("ups", 0))
	if extras:
		v *= g.cond_factor(id) * g.twist_mult(id) * g.house_pay(id)   # 1.3: well-kept bonus and the business's twist (1.0 when ignored); the casino's edge
		v *= g.demand_mult(id)   # 1.12.x: in demand or quiet for these few hours
	v *= Data.INCOME_SCALE * g.merger_mult(id) * g.global_mult() * g.milestone_mult(id) * g.synergy_mult(id) * (1.0 + g.rb("income") + g.rb("all")) * g.early_mult()
	v *= g.run_twist_x("biz") * g.plan_stage_x(int(s["stage"])) * g.mega_x("biz")   # C4: this run's twist; C3: megaproject perks
	if extras and g.ibost_active():
		v *= 2.0
	if s.get("manager", false) and not s.get("mgr_off", false) and int(s["stage"]) < Data.MAX_STAGE:
		v *= 1.0 - g.manager_cut()  # no cut once fully expanded
	return v


func dividends_per_hour() -> float:
	# The global bonus is the same for every share: work it out once here
	# (it scans every collection), not once per share. Likewise the sector
	# count and the bonus cap's scale.
	var own := _gm_live < 0.0
	if own:
		_gm_live = g.global_mult()
	_sb_live = _share_bonus_parts()
	var v := 0.0
	for sym in g.shares.keys():
		v += float(g.shares[sym]["qty"]) * dividend_rate(sym)
	_sb_live = {}
	if own:
		_gm_live = -1.0
	return v


func dividend_rate(sym: String) -> float:
	## Pay per share per hour for one company, as it is paid to you now: the
	## base rate (_div_base) plus 1.4's holding and sector bonuses
	## (share_bonus). A share you don't hold gets the sector bonus only.
	## Pages read it many times a refresh: kept until the next change (p2 S1),
	## but worked out afresh inside dividends_per_hour (and its what-ifs).
	var live := not _sb_live.is_empty() or _gm_live >= 0.0
	var key = [g.price(sym), float(g.shares[sym].get("qty", 0.0)) if g.shares.has(sym) else 0.0,
		float(g.shares[sym].get("held", 0.0)) if g.shares.has(sym) else 0.0, g.shares.size()]
	if not live and _div_cache.has(sym) and _div_cache[sym][0] == key:
		return float(_div_cache[sym][1])
	var v: float = _div_base(sym) * (1.0 + share_bonus(sym)) * dividend_cap_scale()
	if not live:
		_div_cache[sym] = [key, v]
	return v


func share_bonus(sym: String) -> float:
	## The holding and sector bonuses this share's dividends really get now,
	## after the cap (0.5 = +50%).
	var parts := _share_bonus_parts()
	return (g.share_hold_bonus(sym) + float(parts["sector"])) * float(parts["scale"])


func _share_bonus_parts() -> Dictionary:
	## {sector: the sector bonus, scale: what the bonus cap leaves of every
	## bonus (0..1), total: what the dividend cap leaves of all dividends (0..1)}.
	if not _sb_live.is_empty():
		return _sb_live
	var sec = g.share_sector_bonus()
	var raw := 0.0
	var base := 0.0
	for sym in g.shares.keys():
		var bq = float(g.shares[sym]["qty"]) * _div_base(sym)
		base += bq
		raw += bq * (g.share_hold_bonus(sym) + sec)
	var biz_h = float(g._income_parts.get("biz", 0.0)) / (2.0 if g.ibost_active() else 1.0)   # r8: the limits never see the x2
	var cap: float = Data.DIV_BONUS_CAP * biz_h
	var scale := minf(1.0, cap / raw) if raw > 0.0 else 1.0
	# 1.4 taper: all dividends together pay at most DIV_CAP of company income
	# (never under DIV_CAP_FLOOR), so reinvesting can't snowball past it.
	var all_div: float = base + raw * scale
	var top: float = maxf(Data.DIV_CAP_FLOOR, Data.DIV_CAP * biz_h)
	var total := minf(1.0, top / all_div) if all_div > 0.0 else 1.0
	return {"sector": sec, "scale": scale, "total": total if is_finite(total) else 0.0}


func _div_base(sym: String) -> float:
	## Each company has its own rate, worked on its base price, or on the live
	## price when that is lower: a share bought in a dip pays its usual yield
	## on what you paid, never double (1.3.x). Global and tree bonuses apply.
	var s = g._stock(sym)
	if s.is_empty():
		return 0.0
	var on = minf(float(s[2]), g.price(sym)) if g.price(sym) > 0.0 else float(s[2])
	return on * Data.div_yield_day(float(s[3])) / 24.0 * g.global_mult() * (1.0 + g.rb("div") + g.rb("all"))


func prop_rent(i: int) -> float:
	if not g.prop_owned(i):
		return 0.0
	var extra := 0.0
	var imps: Array = g.props[str(i)]["imps"]
	for k in range(imps.size()):
		if imps[k]:
			extra += float(Data.IMPROVEMENTS[k][2])
	return g.prop_price(i) * Data.rent_rate(i) * (1.0 + extra) * (1.0 + g.property_rent_growth(i)) * g.global_mult() * (1.0 + g.rb("rent") + g.rb("all")) * g.run_twist_x("rent") * g.mega_x("rent") + g.prop_lease()


func rent_per_hour() -> float:
	var v := 0.0
	for k in g.props.keys():
		v += prop_rent(int(k))
	return v


func dividend_cap_scale() -> float:
	## What the dividend cap (DIV_CAP of company income) leaves of every
	## dividend now: 1.0 = paid in full.
	return float(_share_bonus_parts()["total"])


func wear(dt: float) -> void:
	## Game._wear() and the days shares and properties count in _accrue().
	for id in g.biz.keys():
		var c = g.condition(id)
		g.biz[id]["cond"] = maxf(0.0, c - g.wear_per_day(id) * dt / 86400.0)
	for sym in g.shares.keys():
		g.shares[sym]["held"] = minf(Data.SHARE_HOLD_DAYS * 86400.0, g._held_s(g.shares[sym], Data.SHARE_HOLD_DAYS) + dt)
	for k in g.props.keys():
		g.props[k]["held"] = minf(Data.PROP_GROW_DAYS * 86400.0, g._held_s(g.props[k], Data.PROP_GROW_DAYS) + dt)


func prop_value(i: int) -> float:
	if not g.prop_owned(i):
		return 0.0
	var v = g.prop_price(i)
	var imps: Array = g.props[str(i)]["imps"]
	for k in range(imps.size()):
		if imps[k]:
			v += g.prop_price(i) * float(Data.IMPROVEMENTS[k][1])
	return v * (1.0 + g.property_value_growth(i))


func smart_prop_opts(i: int, limit: float) -> Array:
	var out: Array = []
	if not g.prop_owned(i):
		var r = g.rent_quote(i)
		if g.prop_price(i) <= limit and r > 0.0:
			out.append([g.prop_price(i) / r, "prop", str(i), g.prop_price(i)])
		return out
	var imps: Array = g.props[str(i)]["imps"]
	var base := prop_rent(i)
	for k in range(imps.size()):
		var c = g.prop_price(i) * float(Data.IMPROVEMENTS[k][1])
		if imps[k] or c > limit:
			continue
		imps[k] = true
		var gain := prop_rent(i) - base
		imps[k] = false
		if gain > 0.0:
			out.append([c / gain, "imp", "%d:%d" % [i, k], c])
	return out
