class_name Light
extends RefCounted
## The few words and guards the first screen shares with pages that compile
## later (speed round 2): naming BusinessPage or GoalsPage from Earn made the
## phone compile both, and all they name, before its first frame. Those
## classes keep their own names for these and pass the call on. Keep this
## file free of page names.

const ONCE_MS := 450   # a second tap this soon is the same tap (a fast double tap)


static func once(n: Object, ms := ONCE_MS) -> bool:
	## For a button that should act once per tap (buy the next upgrade, merge,
	## start): true for the first tap, false for another within ms, so a fast
	## double tap can't do it twice before the page has redrawn.
	var t := Time.get_ticks_msec()
	if n.has_meta("once_ms") and t - int(n.get_meta("once_ms")) < ms:
		return false
	n.set_meta("once_ms", t)
	return true


static func clk(s: float) -> String:
	## A time left or a length of time: the one computer style ("3h 59m",
	## UI.dur) on a computer, Game.clock's on phones (as it always was).
	return UI.dur(s) if Kit.desktop else Game.clock(s)


static func eta(cost: float) -> String:
	## Roughly how long until you can afford something (Game.eta's words);
	## on a computer its time in the one style ("3h", "4m of tapping"),
	## from the same plan Game.eta reads.
	if not Kit.desktop:
		return Game.eta(cost)
	var plan: Dictionary = Game.afford_plan(cost)
	var s := float(plan["s"])
	if s <= 0.0 or s == INF:
		return ""
	return ("%s of tapping" if bool(plan["tap"]) else "%s") % UI.dur(s)


static func worth_line() -> Array:
	## [caption, amount] for the always-shown net worth. A loan can be more
	## than companies are worth to sell (they count at 60% of what was paid):
	## then it says what is left of the loan, not a figure below zero.
	var nw := Game.net_worth()
	if nw < 0.0 and Game.loan_owed() > 0.0:
		return ["Loan left", Game.loan_owed()]
	return ["Net worth", nw]


static func rush_text() -> String:
	if Kit.desktop:
		return "×2 company and rent income for " + UI.dur(Data.RUSH_S)   # the one computer time style (p1 L3: dividends are not doubled)
	return "×2 company and rent income for %d min" % int(Data.RUSH_S / 60.0)
