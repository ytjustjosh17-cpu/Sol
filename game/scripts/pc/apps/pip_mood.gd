class_name PipMood
extends RefCounted
## Who Pip is, read from Game (1.11.2: out of pc_pip.gd, so the Shares page's
## small Pip link can show its face without compiling the whole Pip app at
## start). PcPip's own mood() and looks() call these.

const THINK_S := 90.0   # Pip looks busy this long after a trade


static func mood() -> String:
	## One of Data.PIP_MOODS: sleepy (no bot or no cash in), oops (the safety
	## net paused it, or the day is down 2% or more), thinking (a trade in the
	## last 90 seconds), happy (the day is up), else idle.
	if not Game.bot_owned() or Game.bot_value() < 0.01:
		return "sleepy"
	if Game.bot_paused():
		return "oops"
	var tr: Array = Game.bot_trades()
	if not tr.is_empty() and Game.now() - float((tr.back() as Dictionary).get("t", 0.0)) < THINK_S:
		return "thinking"
	var pc := Game.bot_day_pct()
	if pc <= -2.0:
		return "oops"
	if pc >= 0.1 and Game.bot_day_change() >= 0.01:
		return "happy"
	return "idle"


static func mood_word(m: String) -> String:
	return String(Data.PIP_MOODS.get(m, Data.PIP_MOODS["idle"]))


static func level_of(up: String) -> int:
	return Game.bot_tier() if up == "tier" else Game.bot_up_level(up)


static func looks() -> Array:
	## What Pip wears now, from the bot's upgrades: the best hat it has, then
	## the rest in Data.PIP_LOOKS order. Looks only.
	var out: Array = []
	var hat := ""
	for l in Data.PIP_LOOKS:
		if level_of(String(l["up"])) < int(l["lv"]):
			continue
		var id := String(l["id"])
		if Data.PIP_HATS.has(id):
			hat = id
		else:
			out.append(id)
	if hat != "":
		out.push_front(hat)
	return out
