class_name AwayBrief
extends RefCounted
## C6: the away card's briefing. What stopped while you were away (only
## things the game already knows) and the one best next buy. Reads Game; the
## Buy itself is Game.buy_best(), the same buy Smart spend makes.

const MAX_STOPS := 2   # two chips fit the narrowest card


static func stops() -> Array:
	## [{icon, text}] of what stands still now, most useful first, at most
	## MAX_STOPS: a company that is full and not expanding, a recording the
	## idle Video Editor could take, an edited video waiting to go up, and
	## companies that need service.
	var out: Array = []
	var full: Array = []
	for id in Game.biz.keys():
		if int(Game.biz[id]["units"]) >= Game.capacity(id) and not Game.expanding(id) and int(Game.biz[id]["stage"]) < Data.MAX_STAGE:
			full.append(String(Data.business(id)["name"]))
	if full.size() == 1:
		out.append({"icon": "briefcase", "text": "%s full" % full[0]})
	elif full.size() > 1:
		out.append({"icon": "briefcase", "text": "%d companies full" % full.size()})
	if Game.pc_owned() and Game.app_installed("editor") and Game.editing_count() == 0 and not Game.recordings.is_empty():
		out.append({"icon": "film-strip", "text": "Editor idle"})
	var ready := 0
	for v in Game.videos:
		if String(v["state"]) == "edited":
			ready += 1
	if ready > 0:
		out.append({"icon": "download", "text": "%d to upload" % ready})
	var svc := Game.needs_service().size()
	if svc > 0:
		out.append({"icon": "gear", "text": "%d to service" % svc})
	return out.slice(0, MAX_STOPS)


static func best() -> Dictionary:
	## The best company buy now: {name, what ("One more", "Expand" or "Upgrade"), price, can, wait} or {} when there is
	## nothing to buy. `can` says cash covers it (Buy shows); `wait` is the
	## game's own "when" text when it does not. Names read from Data.
	var o := Game.best_buy()
	if o.is_empty():
		return {}
	var id := String(o[2])
	var b := Data.business(id)
	var nm := String(b.get("name", id))
	if Game.biz.has(id) and String(Game.biz[id].get("name", "")) != "":
		nm = String(Game.biz[id]["name"])   # r5: your company's own name, as Business and Earn say it
	var what := "One more"
	match String(o[1]):
		"expand":
			what = "Expand"
		"step":
			what = "Upgrade"
	var price := float(o[3])
	return {"name": nm, "what": what, "kind": String(o[1]), "price": price, "can": Game.cash >= price, "wait": Game.afford_text(price)}


static func next_company() -> Dictionary:
	## The next company not yet opened, in the game's own order: {id, name,
	## price, can} or {} when every company is open. Read from Game only (the
	## shop's opening price is Data's "cost"; Game.open_business takes it).
	for b in Game.businesses():
		var id := String(b["id"])
		if Game.biz.has(id):
			continue
		var price := float(b["cost"])
		return {"id": id, "name": String(b.get("name", id)), "price": price, "can": Game.cash >= price}
	return {}


static func suggest(best_now: Dictionary) -> Dictionary:
	## R2: the company to open, when cash covers it and the best buy is not
	## already opening one (Game.best_buy weighs payback and may prefer a
	## unit; a new company is worth a word). {} when there is no such offer.
	var nc := next_company()
	if nc.is_empty() or not bool(nc["can"]):
		return {}
	if not best_now.is_empty() and String(best_now.get("kind", "")) == "open":
		return {}
	return nc


static func key(stops_now: Array, best_now: Dictionary, sug := {}) -> String:
	## A string that changes when the briefing's words do.
	var parts: Array = []
	for st in stops_now:
		parts.append(String(st["text"]))
	parts.append("-" if best_now.is_empty() else "%s|%s|%s|%s|%s" % [best_now["name"], best_now["what"], Game.money_short(float(best_now["price"])), str(best_now["can"]), "" if bool(best_now["can"]) else String(best_now.get("wait", ""))])
	parts.append("-" if sug.is_empty() else "open|%s|%s" % [sug["name"], Game.money_short(float(sug["price"]))])
	return "|".join(parts)
