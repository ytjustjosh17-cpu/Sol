class_name RakebackSheet
extends RefCounted
## Rakeback (1.11.x): what has built up, when it is paid in full, and the
## claim buttons. Every figure is read from Game (rake_total, rake_ready,
## rake_waiting, rake_claim_value, rake_full_in), and each button pays
## exactly the figure on it.

const TITLE := "Rakeback"


static func info_text() -> String:
	## How it works, in plain words, with the numbers from Data.
	return "Every bet gives a little back: %d%% of what the casino expects to win from it. A week's rakeback is paid in full from the Monday after. Or take it now for %d%% of it. It is paid in chips; a rebirth pays what waits into cash instead." % [int(round(Data.RAKE_SHARE * 100.0)), int(round(Data.RAKE_NOW * 100.0))]


static func short_text() -> String:
	## The one line on a game's bar and the lobby: "Rakeback £1,234".
	return "Rakeback " + Game.money(Game.rake_total())


static func when_text() -> String:
	## The lobby's second line.
	if Game.rake_total() < 0.01:
		return "A little of every bet back"
	if Game.rake_ready() >= 0.01:
		return Game.money(Game.rake_ready()) + " ready to claim"
	return "Paid in full in " + wait(Game.rake_full_in())


static func wait(s: float) -> String:
	## Days for a long wait ("3 d 4 h"; "3d 4h" on a computer), else the Next row's words.
	if s < 86400.0:
		return Game.wait_words(s)
	var h := int(ceil(s / 3600.0))
	return ("%dd %dh" if Kit.desktop else "%d d %d h") % [h / 24, h % 24]


static func claim_text() -> String:
	## The ready part, in full.
	return "Claim " + Game.money(Game.rake_claim_value())


static func now_text() -> String:
	## Everything now: the ready part in full, this week's at 90%.
	return "Claim all now · " + Game.money(Game.rake_claim_value(true))


static func can_claim() -> bool:
	return Game.casino_full() and not Game.night_active() and Game.rake_claim_value(true) >= 0.01


static func claim(early := false) -> float:
	## Claims and says so. Returns what was paid (the button's figure).
	var got := Game.rake_claim(early)
	if got > 0.0:
		Kit.toast("+%s in chips" % Game.money(got))
	return got


static func open() -> void:
	if not Game.casino_full():
		Kit.toast("No rakeback on the house's chips" if Game.night_active() else "Opens with the casino")
		return
	Kit.tick()
	var live := Live.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(live)
	box.add_child(live.keep(CasinoGame._hero(Game.money(Game.rake_total()), "Rakeback: a little of every bet back."), func(): return Game.money(Game.rake_total())))
	var facts := VBoxContainer.new()
	facts.add_theme_constant_override("separation", 6)
	facts.add_child(live.keep(CasinoGame.pay_line("Ready, paid in full", Game.money(Game.rake_ready()), Game.rake_ready() >= 0.01), func(): return Game.money(Game.rake_ready())))
	facts.add_child(live.keep(CasinoGame.pay_line("This week", Game.money(Game.rake_waiting())), func(): return Game.money(Game.rake_waiting())))
	if Game.rake_waiting() >= 0.01:
		facts.add_child(live.keep(CasinoGame.pay_line("In full in", wait(Game.rake_full_in())), func(): return wait(Game.rake_full_in())))
		facts.add_child(live.keep(CasinoGame.pay_line("Or now, at %d%%" % int(round(Data.RAKE_NOW * 100.0)), Game.money(Game.rake_waiting() * Data.RAKE_NOW)), func(): return Game.money(Game.rake_waiting() * Data.RAKE_NOW)))
	box.add_child(facts)
	box.add_child(CasinoGame.note(info_text()))
	var acts: Array = []
	if Game.rake_ready() >= 0.01:
		acts.append({"text": claim_text(), "style": "primary", "call": func(): claim()})
	if Game.rake_waiting() >= 0.01:
		acts.append({"text": now_text(), "style": "secondary" if not acts.is_empty() else "primary", "call": func(): claim(true)})
	acts.append({"text": "Close", "style": "plain"})
	live.shape = Live.shape_now()
	live.sheet = Kit.sheet(TITLE, "", acts, true, box)


class Live extends Node:
	## The open card keeps up with bets still running behind it (autospin) and
	## with Monday: a button pays the figure on it (r8).
	var sheet: Control
	var shape := ""
	var _of := []   # [label, func() -> its text]
	var _seen := []

	static func shape_now() -> String:
		return "%s %s" % [Game.rake_ready() >= 0.01, Game.rake_waiting() >= 0.01]

	func keep(row: Control, text: Callable) -> Control:
		## The label of `row` that shows this figure now follows it.
		for l in row.find_children("*", "Label", true, false):
			if (l as Label).text == String(text.call()):
				_of.append([l, text])
		return row

	func _process(_d: float) -> void:
		var now := [Game.rake_ready(), Game.rake_waiting(), int(Game.rake_full_in() / 60.0)]
		if now == _seen or sheet == null or not is_instance_valid(sheet):
			return
		_seen = now
		if shape_now() != shape:   # another button to show, or one less: the card anew
			set_process(false)
			if not Kit._stack.is_empty() and Kit._stack.back()["root"] == sheet and Kit.close_top():   # (a claim closes it itself)
				RakebackSheet.open.call_deferred()
			return
		for x in _of:
			(x[0] as Label).text = String((x[1] as Callable).call())
		for b in sheet.find_children("*", "Button", true, false):
			if (b as Button).text.begins_with("Claim all now"):
				(b as Button).text = RakebackSheet.now_text()
			elif (b as Button).text.begins_with("Claim "):
				(b as Button).text = RakebackSheet.claim_text()
