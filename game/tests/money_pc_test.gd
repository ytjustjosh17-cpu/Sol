extends SceneTree
## Round 7: money, the bank, the PC and saves. Each check failed before its fix.
##   godot --headless --path game -s res://tests/money_pc_test.gd               (phone)
##   godot --headless --path game -s res://tests/money_pc_test.gd -- --desktop  (PC)

var fails := 0
var g
var kit
var main


class FakeCloud extends CloudSave:
	## The server's numbering rules, in memory (server/api/save.js; its own
	## tests are server/test/run.mjs). lose: the next answer never comes.
	static var held := {}   # code -> {data, n, id}
	var lose := false
	var gone := false
	var wait := 0.0
	var sends := 0

	func busy() -> bool:
		return _kind != ""

	func upload(data: String, code := "", base := 0, _meta := {}, force := false, id := "", sent := []) -> bool:
		_kind = "save"
		sends += 1
		var c := code if code != "" else ("MNPQRSTVWX" if held.has("ABCDEFGHJK") else "ABCDEFGHJK")
		var cur: Dictionary = held.get(c, {})
		if gone:   # 90 days unused: the server gives a new code
			c = "NEWCDEFGHJ"
			cur = {}
		if not cur.is_empty() and not force and int(cur["n"]) > base and not String(cur["id"]) in sent:
			_say(false, NEWER, {"cloud": {"n": cur["n"], "play": 1.0, "worth": 1.0, "rb": 0, "at": 0}})
			return true
		held[c] = {"data": data, "n": int(cur.get("n", 0)) + 1, "id": id}
		if lose:
			lose = false
			_say(false, "Can't reach the cloud right now. Nothing changed.", {})
		else:
			_say(true, c, {"n": held[c]["n"]})
		return true

	func download(code: String) -> bool:
		_kind = "load"
		_say(true, String(held[code]["data"]), {"meta": {"n": held[code]["n"]}})
		return true

	func _say(ok: bool, value: String, r: Dictionary) -> void:
		await get_tree().create_timer(maxf(0.02, wait)).timeout
		_kind = ""
		reply = r
		finished.emit(ok, value)


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	g.sim_time = -1.0
	g.reset_game()
	g._pc_grant(["stocks", "wallet", "camera", "editor", "tube", "studio", "mail"])
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	g.unlock_all()
	g.ui["guide_done"] = true
	await _sector_warning()
	_convert_in_the_minus()
	_typed_amounts()
	_editor_away()
	_loan_ends_away()
	_away_card_stays()
	_head_start_away()
	_managers_past_the_cap()
	_x2_never_lifts_caps()
	await _slow_double_taps()
	await _lock_row_whole()
	await _loan_words()
	await _below_zero()
	await _mail_delete_once()
	await _mail_deal_moves_on()
	await _take_card_updates()
	await _cloud()
	_hidden_tab_closed()
	if kit.desktop:
		await _homes_double_click()
		await _take_stays_one_video()
		await _close_sends_cloud()
	# Last: it switches games, which the pages above don't expect.
	await _r8_cloud()
	await _r10_cloud()
	await _r10_words()
	await _late_replies()
	await _r10_lost()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _rich() -> void:
	## Plenty of cash and company income, so no cap hides a bonus.
	g.cash = 1.0e12
	for b in Data.BUSINESSES.slice(0, 6):
		if not g.biz.has(b["id"]):
			g.open_business(b["id"], "")
	for id in g.biz.keys():
		g.biz[id]["units"] = 50
	g.recalc()


func _sector_warning() -> void:
	## A big buy of one share can push the other sectors under their minimum,
	## so every share pays less a day: the sheet says so before the buy.
	_rich()
	g.shares = {}
	var a := String(Data.STOCKS[0][0])
	var seen := {}
	for st in Data.STOCKS:
		if not seen.has(st[4]):
			seen[st[4]] = true
			g.shares[st[0]] = {"qty": 1000.0 / g.price(st[0]), "cost": 1000.0, "held": 0.0}
	g.recalc()
	var before: float = g.portfolio_bonus()
	_ok(before > 0.4, "sector warning: every sector held pays the full bonus (%.2f)" % before)
	TradeSheet.open("share", a, "buy")
	await process_frame
	var ts = kit.find_children("*", "TradeSheet", true, false).back()
	ts._on_typed("100")
	_ok(not ts._warn.visible, "sector warning: a small buy says nothing")
	var held: Dictionary = g.shares.duplicate(true)
	ts._on_typed("1000000")
	_ok(ts._warn.visible, "sector warning: a buy that drops the other sectors warns first")
	_ok(g.shares == held and is_equal_approx(g.portfolio_bonus(), before), "sector warning: looking changes nothing")
	var says: String = ts._warn_l.text
	g.buy_asset("share", a, ts._amount)
	var now_b := AssetDetail.bonus_text(g.portfolio_bonus())
	_ok(g.portfolio_bonus() < before and says.contains("bonus %s, now" % now_b), "sector warning: it names the bonus you then get (%s)" % says)
	while kit.close_top():
		await create_timer(0.3).timeout


func _convert_in_the_minus() -> void:
	## A loan payment took cash below £0: Convert sold the coins and bought none.
	g.coins = {"BTC": {"qty": 1000.0 / g.price("BTC"), "cost": 400.0}}
	g.cash = -500.0
	var profit: float = float(g.counters.get("crypto_profit", 0.0))
	var got: float = g.convert_coin("BTC", "ETH", 1.0)
	_ok(got > 0.0 and not g.coins.has("BTC") and absf(got * g.price("ETH") - 1000.0 * (1.0 - Data.SELL_SPREAD)) < 0.01, "convert: works with cash below zero (%.4f ETH)" % got)
	_ok(is_equal_approx(g.cash, -500.0), "convert: cash stays as it was (%.2f)" % g.cash)
	_ok(absf(float(g.coins["ETH"]["cost"]) - 400.0) < 0.01 and is_equal_approx(profit, float(g.counters.get("crypto_profit", 0.0))), "convert: the new coin carries the old cost, no profit booked")
	g.coins = {}
	g.cash = 1.0e6


func _typed_amounts() -> void:
	for t in [["2M", 2e6], ["£2.5k", 2500.0], ["1,250", 1250.0], ["3bn", 3e9], ["12", 12.0], ["1.5Qa", 1.5e15], ["1.2e7", 1.2e7], ["5 apples", 0.0], ["", 0.0]]:
		_ok(is_equal_approx(TradeSheet.typed_amount(t[0]), float(t[1])), "typed amount: \"%s\" is %s" % [t[0], g.money(float(t[1]))])


func _editor_away() -> void:
	## The hired editor does the same work away as in play for the same wage.
	var done: Array = []
	for away in [false, true]:
		g.videos = []
		g.recordings = []
		g.channel = g.channel_default() 
		g.channel["subs"] = 5000.0
		g.cash = 1.0e9
		for i in 4:
			g.recordings.append({"id": 900 + i, "topic": "gaming", "len": 1, "score": 70, "q": 70, "quick": false, "rt": float(g.channel.get("t", 0.0))})
		g.hire_editor(2)
		if away:
			g._accrue(8.0 * 3600.0)
		else:
			for i in 2880:
				g._accrue(10.0)
		done.append(g.videos.filter(func(v): return String(v["state"]) != "editing").size())
		g.fire_editor()
	_ok(int(done[0]) == 4 and int(done[1]) == 4, "editor: a night away edits as many recordings as a night of play (%d, %d)" % [done[1], done[0]])
	g.videos = []
	g.recordings = []


func _loan_ends_away() -> void:
	## Savings earn again from the loan's last payment on, away too.
	_rich()
	g.bank["loan"] = {}
	g.deposit(1.0e6)
	var full: float = g.savings_per_hour()
	g.cash = 1.0e9
	_ok(g.take_loan(1000.0, 0), "loan away: borrowed")
	var l: Dictionary = g.bank["loan"]
	l["left"] = 1
	l["next"] = g.now() - 7.0 * 3600.0
	l["at"] = float(l["next"]) - 3600.0
	var i0: float = float(g.counters.get("interest_earned", 0.0))
	g._bank_tick(8.0 * 3600.0)
	var got: float = float(g.counters.get("interest_earned", 0.0)) - i0
	_ok(g.loan().is_empty() and got > full * 6.9 and got < full * 7.2, "loan away: the 7 hours after the last payment earn interest (%.2f of %.2f an hour)" % [got, full])


func _head_start_away() -> void:
	## r8: the head start fades as a run earns, away too. One night away paid
	## the morning's rate for every hour, more than the same night watched.
	_rich()
	g.videos = []
	g.shares = {}
	for k in g.biz.keys():
		g.biz[k]["cond"] = Data.SERVICE_AT
		g.biz[k]["exp_until"] = 0.0
	var keep: float = float(g.counters.get("run_earned", 0.0))
	g.counters["run_earned"] = 2.0e5
	g.recalc()
	var flat: float = (g.income_per_hour - g.dividends_per_hour()) * 8.0
	var t: float = g.now()
	var one: float = g._away_pay(t - 8.0 * 3600.0, t)
	_ok(absf(float(g.counters["run_earned"]) - 2.0e5) < 1.0, "head start away: working out the pay leaves the run as it was")
	var many := 0.0
	for i in 960:   # the same night in half minutes, as play pays it
		var p: float = g._away_pay(t - 8.0 * 3600.0 + 30.0 * i, t - 8.0 * 3600.0 + 30.0 * (i + 1))
		many += p
		g.counters["run_earned"] = float(g.counters["run_earned"]) + p
	_ok(absf(one / many - 1.0) < 0.02 and flat > many * 1.05, "head start away: one night away pays as much as the night watched (%s, watched %s; was %s)" % [g.money(one), g.money(many), g.money(flat)])
	g.counters["run_earned"] = 1.0e13
	g.recalc()
	_ok(absf(g._away_pay(t - 8.0 * 3600.0, t) / ((g.income_per_hour - g.dividends_per_hour()) * 8.0) - 1.0) < 0.2, "head start away: past it, the usual pay")
	g.counters["run_earned"] = keep
	g.recalc()


func _x2_never_lifts_caps() -> void:
	## r8: the business x2 doubles companies, never what capped dividends or
	## mining pay (it doubled the limits they are held to).
	_rich()
	g.shares = {}
	for st in Data.STOCKS:
		g.shares[st[0]] = {"qty": 1.0e13 / g.price(st[0]), "cost": 1.0e13, "held": 0.0}
	var div := []
	var cap := []
	var biz := []
	for on in [false, true]:
		g.ibost_until = g.now() + 7200.0 if on else 0.0
		g.recalc()
		div.append(g.dividends_per_hour())
		cap.append(g._mine_cap_value())
		biz.append(g.business_per_hour())
		_ok(g.dividends_capped(), "x2 and the caps: (setup) dividends are at their limit")
	_ok(float(biz[1]) > float(biz[0]) * 1.99, "x2 and the caps: companies pay double")
	_ok(absf(float(div[1]) / float(div[0]) - 1.0) < 1e-6, "x2 and the caps: capped dividends pay the same (%s, %s)" % [g.money(div[0]), g.money(div[1])])
	_ok(absf(float(cap[1]) / float(cap[0]) - 1.0) < 1e-6 and float(cap[0]) > Data.MINE_CAP_FLOOR, "x2 and the caps: so does mining's limit (%s, %s)" % [g.money(cap[0]), g.money(cap[1])])
	g.ibost_until = 0.0
	g.shares = {}
	g.recalc()


func _away_card_stays() -> void:
	## A week away, then a 5 second look at a message: the card keeps the week.
	g.away_unseen = false
	g.apply_offline(7.0 * 86400.0)
	var earned: float = g.away_earned
	var paid: Dictionary = g.away_parts
	_ok(g.away_unseen and earned > 0.0, "away card: shows after a week (%s)" % g.money(earned))
	g.apply_offline(5.0)
	_ok(g.away_unseen and g.away_earned >= earned and g.away_seconds > 7.0 * 86400.0, "away card: still there after 5 seconds away")
	_ok(is_same(paid, g.away_parts) and absf(float(g.away_parts["cap_h"]) - g.offline_cap_h()) < 0.01, "away card: still says the hours it paid for (%.2f h)" % float(g.away_parts["cap_h"]))
	var cash0: float = g.cash
	var e0: float = g.away_earned
	g.apply_offline(3600.0)
	_ok(absf((g.away_earned - e0) - (g.cash - cash0)) < maxf(1.0, g.cash * 1e-9), "away card: another hour away is added on, to the penny")
	g.away_unseen = false
	g.apply_offline(3600.0)
	_ok(g.away_earned < e0, "away card: once claimed, the next one starts afresh")
	g.away_unseen = false


func _ask(f: Callable) -> Array:
	var box := []
	f.call(func(ok, v): box.append_array([ok, v]))
	while box.is_empty():
		await process_frame
	return box


func _cloud() -> void:
	var cs = CloudSync.me
	if cs == null:
		cs = CloudSync.new()
		root.add_child(cs)
	var fake := FakeCloud.new()
	FakeCloud.held = {}
	cs.add_child(fake)
	cs._net = fake
	fake.finished.connect(cs._on_finished)
	CloudSync.forget()
	g.restore_guard = true
	var r: Array = await _ask(func(cb): cs.save_now(cb))
	var code := String(r[1])
	_ok(bool(r[0]) and CloudSync.seen() == 1, "cloud: first save is number 1")
	# One device, an answer lost on the way: its own save is not "another device's".
	fake.lose = true
	await _ask(func(cb): cs.save_now(cb))
	r = await _ask(func(cb): cs.save_now(cb))
	_ok(bool(r[0]) and CloudSync.conflict().is_empty() and CloudSync.seen() == 3, "cloud: after a lost answer the next save just works (%s)" % str(r[1] if not bool(r[0]) else "ok"))
	_ok((CloudSync._sent() as Array).is_empty(), "cloud: an answer clears the waiting ids")
	# Another device plays on and saves under the code; this one has been open since.
	var other: String = g.backup_code()
	FakeCloud.held[code] = {"data": other, "n": 4, "id": "other"}
	g.test_clock_s = 3600.0
	g.save_game()
	var said := ""
	_ok(CloudSync.fetched_newer(code) == false, "cloud: nothing fetched yet, nothing newer")
	r = await _ask(func(cb): cs.restore(code, cb))
	_ok(CloudSync.fetched_newer(code), "cloud: a typed code with another device's newer play is known as newer")
	_ok(not g.restore_code(String(r[1])) and g.restore_error != "", "cloud: (as a plain code it is too old: %s)" % g.restore_error)
	kit.close_top()
	SavesPage._cloud_fetch(code)
	await create_timer(0.9).timeout
	var b := _button(kit._stack.back()["root"], "Restore") if not kit._stack.is_empty() else null
	_ok(b != null, "cloud: typing the code asks Restore?")
	# The app is switched away and back with the question open: an automatic save goes up.
	FakeCloud.held[code]["n"] = 4
	if b != null:
		b.pressed.emit()
		await create_timer(0.6).timeout
	said = g.restore_error
	_ok(said == "" and CloudSync.seen() == 4, "cloud: typing this game's code brings the other device's newer play (%s)" % said)
	r = await _ask(func(cb): cs.save_now(cb))
	_ok(bool(r[0]), "cloud: and the next save goes up without a question")
	# A save that lands between the fetch and Restore keeps its number.
	r = await _ask(func(cb): cs.restore(code, cb))
	await _ask(func(cb): cs.save_now(cb))
	CloudSync.adopt(code)
	r = await _ask(func(cb): cs.save_now(cb))
	_ok(bool(r[0]), "cloud: a save sent while Restore? was open raises no false question")
	# Enter on "Which game to keep?" replaces nothing.
	CloudSync._set_conflict({"n": 9, "play": 100.0, "worth": 50.0, "rb": 0, "at": 0})
	while kit.close_top():
		await create_timer(0.3).timeout
	SavesPage.choose_sheet()
	await create_timer(0.5).timeout
	if kit.desktop:
		var d = kit.default_button(kit._stack.back()["root"])
		_ok(d != null and d.text == "Not now", "cloud: Which game to keep? starts on Not now (%s)" % (d.text if d != null else "none"))
	while kit.close_top():
		await create_timer(0.3).timeout
	CloudSync.set_link(code, true, int(FakeCloud.held[code]["n"]))
	# r8: a bet here, and the cloud's game was last played before it.
	var old: String = g.backup_code()
	g.test_clock_s += 60.0
	g._guard_strict()
	var worth: float = g.net_worth()
	var n0 := int(FakeCloud.held[code]["n"]) + 1
	FakeCloud.held[code] = {"data": old, "n": n0, "id": "other"}
	r = await _ask(func(cb): cs.save_now(cb))
	_ok(not bool(r[0]) and not CloudSync.conflict().is_empty(), "cloud and a bet: (setup) another device saved, so Sol asks")
	SavesPage.choose_sheet()
	await create_timer(0.9).timeout
	_button(kit._stack.back()["root"], "Use the cloud's game").pressed.emit()
	await create_timer(0.9).timeout
	var both := _button(kit._stack.back()["root"], "Keep both") if not kit._stack.is_empty() else null
	_ok(both != null and g.net_worth() >= worth * 0.999 and g.restore_error != "", "cloud and a bet: the older play is refused, and the sheet offers Keep both")
	if kit.desktop and both != null:
		_ok(kit.default_button(kit._stack.back()["root"]).text == "Not now", "cloud and a bet: Enter changes nothing")
	fake.lose = true
	r = await _ask(func(cb): cs.keep_both(cb))
	_ok(not bool(r[0]) and String(CloudSync.link()["code"]) == code and not CloudSync.conflict().is_empty(), "cloud and a bet: a lost answer leaves the old code and the question")
	FakeCloud.held.erase("MNPQRSTVWX")
	if both != null:
		both.pressed.emit()
		await create_timer(0.9).timeout
	_ok(String(CloudSync.link()["code"]) == "MNPQRSTVWX" and CloudSync.conflict().is_empty() and FakeCloud.held[code]["data"] == old and int(FakeCloud.held[code]["n"]) == n0,
		"cloud and a bet: Keep both gives this game a new code and leaves the cloud's alone")
	_ok(not kit._stack.is_empty() and _has_text(kit._stack.back()["root"], CloudSave.pretty(code)) and _has_text(kit._stack.back()["root"], CloudSave.pretty("MNPQRSTVWX")), "cloud and a bet: it shows both codes")
	while kit.close_top():
		await create_timer(0.3).timeout
	# Newer play than the bet comes in as before.
	CloudSync.set_link(code, true, n0)
	g.test_clock_s += 60.0
	var newer: String = g.backup_code()
	FakeCloud.held[code] = {"data": newer, "n": n0 + 1, "id": "other"}
	r = await _ask(func(cb): cs.restore(code, cb))
	_ok(g.restore_code(String(r[1]), true), "cloud and a bet: play from after the bet is allowed (%s)" % g.restore_error)
	CloudSync.adopt(code)
	g.test_clock_s = 0.0


func _has_text(n: Node, t: String) -> bool:
	if (n is Label or n is RichTextLabel) and String(n.text).contains(t):
		return true
	for c in n.get_children():
		if _has_text(c, t):
			return true
	return false


func _r8_cloud() -> void:
	## Round 8. An answer that comes after the game changed belongs to the game
	## that was sent: it once linked the other game to this code, and that
	## game's next save replaced this one in the cloud.
	var cs = CloudSync.me
	var fake: FakeCloud = cs._net
	var code := "ABCDEFGHJK"
	fake.wait = 0.0
	g.restore_guard = true
	var first: int = g.slot
	var started: float = g.started_at
	CloudSync.set_link(code, true, int(FakeCloud.held[code]["n"]))
	fake.wait = 0.4
	cs._auto_save()
	var why: String = g.switch_slot(2)
	await create_timer(0.8).timeout
	_ok(why == "" and CloudSync.link().is_empty(), "cloud: an answer after a switch of game doesn't link the other game (%s %s)" % [why, str(CloudSync.link().get("code", ""))])
	_ok(g.switch_slot(first) == "" and g.started_at == started and CloudSync.seen() == int(FakeCloud.held[code]["n"]), "cloud: the game that was sent has the new number")
	# The same for a newer save found (409): the choice is the sent game's.
	FakeCloud.held[code]["n"] = int(FakeCloud.held[code]["n"]) + 1
	FakeCloud.held[code]["id"] = "other"
	cs._auto_save()
	g.switch_slot(2)
	await create_timer(0.8).timeout
	_ok(CloudSync.conflict().is_empty() and CloudSync.link().is_empty(), "cloud: nor does another game get its question")
	g.switch_slot(first)
	_ok(not CloudSync.conflict().is_empty(), "cloud: the question waits with the game that was sent")
	CloudSync.set_link(code, true, int(FakeCloud.held[code]["n"]))
	fake.wait = 0.0
	g.delete_slot(2)
	# A clock that was ahead once, then put right: automatic saves carry on.
	var c := ConfigFile.new()
	c.load(CloudSync.CFG)
	c.set_value(CloudSync._sec(), "at", Time.get_unix_time_from_system() + 86400.0 * 30.0)
	c.save(CloudSync.CFG)
	_ok(cs._auto_due(CloudSync.LEAVE_GAP_S), "cloud: a last save dated ahead of the clock doesn't stop automatic saves")
	CloudSync.set_link(code, true, int(FakeCloud.held[code]["n"]))
	# Move: a cloud code that starts S2 is a cloud code, not a broken backup code.
	_ok(MoveDevice.kind("S2ABC-DEFGH") == "cloud" and MoveDevice.kind("s2abcdefgh") == "cloud" and MoveDevice.kind(g.short_code()) == "backup", "cloud: a move code starting S2 is read as a cloud code")


func _r10_put(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d) if not d.is_empty() else "{\"vers")
	f.close()


func _r10_cloud() -> void:
	## Round 10. A damaged save that opened an older copy went straight over the
	## newer cloud save; the cloud's game was refused after a sun or a spin here.
	var cs = CloudSync.me
	var fake: FakeCloud = cs._net
	var code := "ABCDEFGHJK"
	g.restore_guard = true
	g._guard = {}
	g.cash = 5.0e9
	CloudSync.set_link(code, true, int(FakeCloud.held[code]["n"]))
	g.save_game()
	var old: Dictionary = g.to_dict()   # an older copy of this game, from an hour ago
	old["cash"] = 1.0e9
	old["saved_at"] = Time.get_unix_time_from_system() - 3600.0
	old["counters"]["clock_seen"] = old["saved_at"]
	g._guard_strict()   # a bet since that copy, and before the cloud save
	OS.delay_msec(30)
	var r: Array = await _ask(func(cb): cs.save_now(cb))
	_ok(bool(r[0]), "damaged: the cloud has the newest play")
	var off := absf(float(CloudSync.link()["at"]) - Time.get_unix_time_from_system())
	_ok(off < 5.0 and CloudSync.status_line().ends_with("saved just now"), "cloud: the time of the last save is right (%.0f s out, %s)" % [off, CloudSync.status_line().get_slice("saved", 1)])
	g._guard_strict()   # and one after it
	var n0 := int(FakeCloud.held[code]["n"])
	_r10_put(g.SAVE_PATH, {})
	_r10_put(g.SAVE_BAK, old)
	g._reset_memory()
	g.load_held()
	_ok(absf(g.cash - 1.0e9) < 1.0e8, "damaged: the older copy opened (%s)" % g.money(g.cash))
	await process_frame
	await process_frame
	cs._auto_save()
	await create_timer(0.2).timeout
	_ok(int(FakeCloud.held[code]["n"]) == n0, "damaged: the older copy doesn't go over the cloud's newer save")
	_ok(not CloudSync.conflict().is_empty() and CloudSync.fell() > 0.0, "damaged: the player is asked which to keep")
	while kit.close_top():
		await create_timer(0.3).timeout
	SavesPage.choose_sheet()
	await create_timer(0.5).timeout
	var said := ""
	for l in kit.find_children("*", "Label", true, false):
		said += (l as Label).text + " "
	_ok(said.contains("was damaged"), "damaged: and told why")
	var use := _button(kit, "Use the cloud's game")
	_ok(use != null, "damaged: with the cloud's game to use")
	if use != null:
		use.pressed.emit()
	await create_timer(0.6).timeout
	_ok(absf(g.cash - 5.0e9) < 5.0e8 and CloudSync.conflict().is_empty() and CloudSync.fell() == 0.0, "damaged: using it brings the newest play back, a bet before the damage or not (%s, %s)" % [g.money(g.cash), g.restore_error])
	while kit.close_top():
		await create_timer(0.3).timeout
	# A bet made after the older copy opened still guards: no free second go.
	var cloud: String = g.backup_code()
	OS.delay_msec(30)
	var past: float = g._guard_tick()
	OS.delay_msec(30)
	g._guard_strict()
	_ok(not g.restore_code(cloud, true, past), "damaged: a bet after it still can't be undone with the cloud's game")
	g._guard = {}
	# A sound .bak a moment old is no fall behind the cloud.
	CloudSync.set_link(code, true, 7)
	g.fell = {"at": Time.get_unix_time_from_system()}
	cs._take_fall()
	_ok(CloudSync.seen() == 7 and CloudSync.fell() == 0.0, "damaged: a copy as new as the cloud's asks nothing")
	# The cloud's newer play, after a sun, a spin and a match here.
	g.casino["wheel_day"] = g._today() - 1
	g.sun_day = g._today()
	g.sun_count = 1
	g.counters["suns_today"] = 1.0
	g.counters["suns_today_day"] = float(g._today())
	g.lf["day"] = g._today()
	g.lf["plays"] = 1
	g.lf["played"] = 4
	g.cash = 7.0e9
	var newer: String = g.backup_code()
	g.casino["wheel_day"] = g._today()
	g.sun_count = 3
	g.counters["suns_today"] = 2.0
	g.lf["plays"] = 2
	g.lf["played"] = 5
	g.cash = 6.0e9
	OS.delay_msec(30)
	g._guard_soft()
	_ok(not g.restore_code(newer), "cloud after a sun: a pasted code is still too old")
	_ok(g.restore_code(newer, true) and absf(g.cash - 7.0e9) < 5.0e8, "cloud after a sun: the cloud's newer play can be used (%s)" % g.restore_error)
	_ok(int(g.casino["wheel_day"]) == g._today() and g.sun_count == 3 and g.suns_caught_today() == 2 and int(g.lf["plays"]) == 2 and int(g.lf["played"]) == 5,
		"cloud after a sun: today's spin, suns and matches stay used (%s, %d, %d, %s, %s)" % [g.casino["wheel_day"], g.sun_count, g.suns_caught_today(), g.lf["plays"], g.lf["played"]])
	# And what the other device used, this one doesn't bring back.
	g.sun_count = 4
	g.lf["plays"] = 3
	newer = g.backup_code()
	g.sun_count = 0
	g.lf["plays"] = 0
	g.restore_code(newer, true)
	_ok(g.sun_count == 4 and int(g.lf["plays"]) == 3, "cloud after a sun: nor does this device give back what the other used")
	# A code that ran out: the new one is said, not only used.
	CloudSync.set_link(code, true, 3)
	fake.gone = true
	cs._auto_save()
	await create_timer(0.2).timeout
	fake.gone = false
	_ok(String(CloudSync.link()["code"]) == "NEWCDEFGHJ" and CloudSync.renewed(), "expired code: a quiet save notes the new code")
	var pg := SavesPage.new()
	main.push(pg)
	await create_timer(0.8).timeout
	_ok(pg.find_child("CloudRenewed", true, false) != null, "expired code: Saves says so")
	SavesPage.save_sheet()
	await create_timer(0.8).timeout
	said = ""
	for l in kit.find_children("*", "Label", true, false):
		said += (l as Label).text + " "
	_ok(said.contains("old code ran out") and not CloudSync.renewed(), "expired code: the code sheet says it too, then it's done")
	while kit.close_top():
		await create_timer(0.3).timeout
	main.pop()
	await create_timer(0.5).timeout


func _r10_words() -> void:
	## Said, not silent: a lock started again, an editor who left.
	_rich()
	g._pc_grant(["wallet"])
	var sym := String(Data.COINS[0][0])
	g.coins = {}
	g.buy_asset("coin", sym, 1.0e6)
	g.stake(sym, 1.0)
	g._smart_buy([1.0, "crypto", sym, 1.0e6])
	_ok(g.smart_relock == [sym], "spend smart: a running lock it starts again is noted (%s)" % str(g.smart_relock))
	_ok(EarnPage.relock_text([sym]) == "%s lock started again: %d h" % [sym, int(Data.STAKE_LOCK_H)], "spend smart: and said (%s)" % EarnPage.relock_text([sym]))
	# The press itself: a toast says so.
	g.set_smart_spend({"biz": false, "shares": false, "crypto": true, "bank": false, "prop": false, "frac": 0.5})
	for c in Data.COINS:
		if String(c[0]) != sym and g.stake_rate(String(c[0])) > 0.0:
			g.buy_asset("coin", String(c[0]), 1000.0)
			g.stake(String(c[0]), 1.0)
	g.cash = 1.0e12
	main.show_page(0)
	await create_timer(0.8).timeout
	var ep = null
	for n in main.find_children("*", "", true, false):
		if n is EarnPage:
			ep = n
	kit._toast_q.clear()
	ep._do_spend()
	_ok(not g.smart_relock.is_empty() and _toasts().contains("started again"), "spend smart: the press says a lock started again (%s)" % _toasts())
	g.spend_smart(0.0)
	_ok(g.smart_relock.is_empty(), "spend smart: the next press starts afresh")
	g.auto_deposit = false
	g.hire_editor(0)
	var left := [0]
	g.editor_left.connect(func(): left[0] += 1)
	g.cash = 0.0
	g._editor_tick(60.0)
	_ok(g.editor_tier() == -1 and left[0] == 1 and not g.editor_gone, "editor: leaving unpaid is said once")
	_ok(_toasts().contains("Your video editor left"), "editor: in a toast (%s)" % _toasts())
	# The savings chart grows on paid time (time away counts up to the cap).
	if kit.desktop:
		main.push(BankPage.new())
		await create_timer(0.8).timeout
		var words := ""
		for l in main.find_children("*", "Label", true, false):
			words += (l as Label).text + "|"
		_ok(words.contains("7 days of paid time") and not words.contains("Next 7 days"), "bank: the savings chart says paid time")
		main.pop()
	await process_frame


func _toasts() -> String:
	## The toast showing and those waiting.
	var out := String(kit._toast.get_meta("text", "")) if kit._toast != null and is_instance_valid(kit._toast) else ""
	for q in kit._toast_q:
		out += " | " + String(q[0])
	return out


func _saves_row(n: String) -> bool:
	var pg := SavesPage.new()
	main.push(pg)
	await create_timer(0.8).timeout
	var row := pg.find_child(n, true, false) as Control
	var there := row != null and row.global_position.y < 420.0   # near the top, in sight on a small phone
	main.pop()
	await create_timer(0.5).timeout
	return there


func _r10_lost() -> void:
	## Every copy here gone: Saves offers the lost game's cloud save.
	var cs = CloudSync.me
	var code := "ABCDEFGHJK"
	var gone_all := func(text: String):
		g._wipe_dir(g.ring_dir())
		for f in g.pre_update_files(g.slot_dir):   # another suite's, from before an update: the game opens those too
			DirAccess.remove_absolute(ProjectSettings.globalize_path(String(f["path"])))
		for p in [g.SAVE_PATH, g.SAVE_BAK]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
			if text != "":
				_r10_put(p, {})
		OS.delay_msec(20)
		g._reset_memory()
		g.load_held()
		g.ui["guide_done"] = true
	for how in ["damaged", "gone"]:
		g.reset_game()
		g.ui["guide_done"] = true
		g.started_at -= 5000.0 if how == "gone" else 4000.0
		g.cash = 8.0e6
		g.save_game()
		FakeCloud.held = {code: {"data": "", "n": 1, "id": "x"}}
		CloudSync.set_link(code, true, 1)
		await _ask(func(cb): cs.save_now(cb))
		g._guard_strict()   # a bet after it: that play is lost too
		g._guard_write()
		var id: String = CloudSync._game_id()
		_ok(CloudSync.last_code() == "" and not await _saves_row("CloudLast"), "lost save, %s: nothing offered before" % how)
		gone_all.call("x" if how == "damaged" else "")
		await process_frame
		await process_frame
		_ok(CloudSync._game_id() != id and CloudSync.link().is_empty() and CloudSync.last_code() == code, "lost save, %s: the new game has no code, and the old one is kept (%s)" % [how, CloudSync.last_code()])
		_ok(kit._stack.is_empty(), "lost save, %s: nothing pops up" % how)
		_ok(await _saves_row("CloudLast"), "lost save, %s: Saves offers it" % how)
		# The new game saved to the cloud first: its own code, and still offered.
		await _ask(func(cb): cs.save_now(cb))
		_ok(CloudSync.last_code() == code and String(CloudSync.link().get("code", "")) == "MNPQRSTVWX", "lost save, %s: the new game gets a code of its own" % how)
		SavesPage._cloud_fetch(code)
		await create_timer(0.8).timeout
		_button(kit, "Restore").pressed.emit()
		await create_timer(0.8).timeout
		_ok(CloudSync._game_id() == id and absf(g.cash - 8.0e6) < 1.0e5, "lost save, %s: it comes back, a bet after it or not (%s, %s)" % [how, g.money(g.cash), g.restore_error])
		_ok(CloudSync.last_code() == "" and String(CloudSync.link().get("code", "")) == code, "lost save, %s: with its code, and no more offer" % how)
		while kit.close_top():
			await create_timer(0.3).timeout
	# Brought back another way (a backup code) and a bet made since: the lost
	# game's cloud save is no way to undo that bet.
	var held: String = g.backup_code()
	FakeCloud.held = {code: {"data": held, "n": 1, "id": "x"}}
	CloudSync.set_link(code, true, 1)
	gone_all.call("")
	await process_frame
	await process_frame
	var offered: bool = CloudSync.last_code() == code
	OS.delay_msec(30)
	_ok(offered and g.restore_code(held), "lost save: a backup code brings it back too (%s)" % g.restore_error)
	_ok(CloudSync.last_code() == "", "lost save: then nothing is offered")
	OS.delay_msec(30)
	g._guard_strict()
	g.reset_game()
	g.ui["guide_done"] = true
	g.started_at -= 7000.0
	_ok(CloudSync.last_code() == code, "lost save: from another game it is offered again")
	SavesPage._cloud_fetch(code)
	await create_timer(0.8).timeout
	_button(kit, "Restore").pressed.emit()
	await create_timer(0.8).timeout
	_ok(g.restore_error.begins_with("Older than a bet"), "lost save: a bet since the loss can't be undone with it (%s)" % g.restore_error)
	while kit.close_top():
		await create_timer(0.3).timeout
	CloudSync.set_link(code, true, 1)
	# Starting over is no loss: nothing is offered.
	g.started_at -= 6000.0
	g.save_game()
	CloudSync.set_link(code, true, 1)
	g.reset_game()
	g.ui["guide_done"] = true
	g._reset_memory()
	g.load_held()
	await process_frame
	await process_frame
	_ok(CloudSync.last_code() == "", "lost save: Start over offers nothing")


func _late_replies() -> void:
	## r10: every kind of request, with its answer after the player opened
	## another game (with a code of its own) or started over. The answer is
	## for the game that asked, and no page of the other game shows it.
	var cs = CloudSync.me
	var fake: FakeCloud = cs._net
	var one := "ABCDEFGHJK"
	var two := "BCDEFGHJKM"
	var first: int = g.slot
	for how in ["save now", "automatic", "keep both", "keep both, first in the session", "newer in the cloud", "use the cloud's"]:
		for to in ["switch", "reset"]:
			var what := "cloud, late answer: %s, then %s" % [how, to]
			# The game that asks is in slot 2, the other one in slot 1.
			fake.wait = 0.0
			CloudSync.set_link(two, true, 1)
			g.switch_slot(2)
			g.ui["guide_done"] = true
			g.started_at -= 1000.0   # a game is known by the second it began: not the same as after the reset
			g.save_game()
			CloudSync.set_link(one, true, 5)
			var sent_game: String = CloudSync._game_id()
			FakeCloud.held = {one: {"data": g.backup_code(), "n": 5, "id": "x"}, two: {"data": "two", "n": 1, "id": "y"}}
			if how == "newer in the cloud":
				FakeCloud.held[one]["n"] = 6
			if how.ends_with("session"):
				cs._for_sec = ""
				cs._for_game = ""
			fake.wait = 0.3
			var told := []
			var page := func(ok, v): told.append([ok, v])
			match how:
				"save now", "newer in the cloud": cs.save_now(page)
				"automatic": cs._auto_save()
				"use the cloud's": cs.restore(one, page)
				_: cs.keep_both(page)
			if to == "switch":
				g.switch_slot(first)
			else:
				g.reset_game()
			await create_timer(0.7).timeout
			var l: Dictionary = CloudSync.link()
			var here := String(l.get("code", ""))
			_ok(here == (two if to == "switch" else "") and CloudSync.conflict().is_empty() and told.is_empty(),
				"%s: the open game keeps its own code (%s) and isn't told (%d)" % [what, here, told.size()])
			# Its next automatic save may not touch the first game's cloud save.
			var n1: int = FakeCloud.held[one]["n"]
			if not l.is_empty():
				cs._auto_save()
				await create_timer(0.5).timeout
			_ok(int(FakeCloud.held[one]["n"]) == n1, "%s: the first game's cloud save isn't replaced" % what)
			var c := ConfigFile.new()
			c.load(CloudSync.CFG)
			var want := "MNPQRSTVWX" if how.begins_with("keep both") else one
			_ok(String(c.get_value("slot2", "code", "")) == want and str(c.get_value("slot2", "game", "")) == sent_game and (String(c.get_value("slot2", "conflict", "")) != "") == (how == "newer in the cloud"),
				"%s: the game that asked has its answer (%s)" % [what, c.get_value("slot2", "code", "")])
			if g.slot != first:
				g.switch_slot(first)
			g.delete_slot(2)
	fake.wait = 0.0
	# No switch while it is on its way, but the last request was another game's.
	CloudSync.set_link(two, true, 1)
	FakeCloud.held = {one: {"data": "one", "n": 5, "id": "x"}, two: {"data": "two", "n": 1, "id": "y"}}
	await _ask(func(cb): cs.save_now(cb))
	g.switch_slot(2)
	g.started_at -= 1000.0
	g.save_game()
	CloudSync.set_link(one, true, 5)
	await _ask(func(cb): cs.keep_both(cb))
	_ok(String(CloudSync.link().get("code", "")) == "MNPQRSTVWX", "cloud: Keep both after another game's save gives this game the new code")
	g.switch_slot(first)
	_ok(String(CloudSync.link().get("code", "")) == two, "cloud: and leaves the other game its own")
	g.delete_slot(2)
	CloudSync.set_link(one, true, 1)
	FakeCloud.held = {one: {"data": "one", "n": 1, "id": "x"}}
	await _ask(func(cb): cs.keep_both(cb))
	_ok(String(CloudSync.link().get("code", "")) == "MNPQRSTVWX" and not CloudSync.renewed(), "cloud: Keep both's new code isn't called an old one that ran out")
	CloudSync.set_link(one, true, 1)
	# Restore from a code: the question says time away isn't paid.
	while kit.close_top():
		await create_timer(0.3).timeout
	FakeCloud.held = {one: {"data": g.backup_code(), "n": 5, "id": "x"}}
	SavesPage._cloud_fetch(one)
	await create_timer(0.8).timeout
	var asks = kit._stack.back()["root"] if not kit._stack.is_empty() else null
	_ok(asks != null and _has_text(asks, "Restore?") and _has_text(asks, SavesPage.NO_AWAY), "cloud: Restore? says time away isn't paid")
	while kit.close_top():
		await create_timer(0.3).timeout


func _button(n: Node, t: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if (b as Button).text == t and (b as Button).is_visible_in_tree():
			return b
	return null


func _homes_double_click() -> void:
	## Buy on the next home, and a home card's upgrade: a double click buys one.
	g.cash = 1.0e18
	g.away_unseen = false
	g.props = {}
	g.buy_property(0)
	main.show_page(main.SEC_PROPERTY)
	await create_timer(1.0).timeout
	var page = null
	for n in main.find_children("*", "", true, false):
		if n is DeskProperty:
			page = n
	_ok(page != null, "homes: the page is open")
	if page == null:
		return
	var card = null
	for n in page.find_children("*", "", true, false):
		if n.get("_btn") is Button and n.has_method("_on_up"):   # has-ok: a page's inner class
			card = n
	if card != null:
		card._on_up()
		await process_frame
		card._on_up()
		var ups := 0
		for x in g.props["0"]["imps"]:
			ups += 1 if x else 0
		_ok(ups == 1, "homes: a double click on a card's upgrade buys one (%d)" % ups)
	else:
		_ok(false, "homes: a home card is there")
	var n0: int = g.props_owned()
	page._n_i = 1
	page._on_buy_next()
	page._n_i = 2
	page._on_buy_next()
	_ok(g.props_owned() == n0 + 1, "homes: a double click on Buy buys one home (%d)" % (g.props_owned() - n0))


func _take_stays_one_video() -> void:
	## A computer: switching game with a take under way kept the take AND let
	## the open Camera window finish it: two videos of one take.
	while g.recordings.size() > 0:
		g.recordings.pop_back()
	main.open_pc("camera")
	await create_timer(1.0).timeout
	var cam = main._pages[main.SEC_PC].shell.focused.app
	cam.topic = "gaming"
	cam.length = 3
	cam._start_take()
	await create_timer(0.3).timeout
	cam._on_round(80)
	await create_timer(0.3).timeout
	_ok(cam.taking, "take: one is under way")
	g.switch_slot(2)
	await create_timer(0.3).timeout
	_ok(not is_instance_valid(cam) or not cam.taking, "take: the window stops when another game opens")
	_ok(g.recordings.is_empty(), "take: the other game gets no video of it")
	g.switch_slot(1)
	await create_timer(0.3).timeout
	_ok(g.recordings.size() == 1, "take: its own game keeps it once (%d)" % g.recordings.size())


func _close_sends_cloud() -> void:
	## Closing the window waits for the cloud save, but never long.
	var cs = CloudSync.me
	var fake: FakeCloud = cs._net
	CloudSync.set_link("ABCDEFGHJK", true, int(FakeCloud.held["ABCDEFGHJK"]["n"]))
	var c := ConfigFile.new()
	c.load(CloudSync.CFG)
	c.set_value(CloudSync._sec(), "at", 0.0)
	c.save(CloudSync.CFG)
	var quits := [0]
	main.quit_fn = func(): quits[0] += 1
	fake.wait = 0.4
	var n0 := fake.sends
	main._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_ok(fake.sends == n0 + 1 and quits[0] == 0, "closing: the cloud save goes first")
	await create_timer(0.9).timeout
	_ok(quits[0] == 1, "closing: then the game closes, once (%d)" % quits[0])
	c.load(CloudSync.CFG)
	c.set_value(CloudSync._sec(), "at", 0.0)
	c.save(CloudSync.CFG)
	fake.wait = 60.0
	main._closing = false
	main._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await create_timer(CloudSync.LEAVE_WAIT_S + 0.5).timeout
	_ok(quits[0] == 2, "closing: a cloud that never answers holds it 3 seconds at most (%d)" % quits[0])


func _press_at(t: String, ms: int) -> void:
	## Presses the open pop-up's button this long after it opened.
	await process_frame
	if kit._stack.is_empty():
		return
	var r: Control = kit._stack.back()["root"]
	while Time.get_ticks_msec() - int(r.get_meta("opened_ms", 0)) < ms:
		await process_frame
	var b := _button(r, t)
	if b != null:
		b.pressed.emit()
	await process_frame


func _slow_double_taps() -> void:
	## A slow double tap (0.4 to 0.6 s) on a running term or on Reset game must
	## not also press Break or Reset in the pop-up that opened under the finger.
	g.cash = 1.0e6
	while not g.loan().is_empty():
		g.pay_loan(g.loan_owed())
	g.open_term(int(Data.TERMS[0][0]), 1000.0)
	var n: int = g.terms().size()
	var bp = load("res://scripts/bank_page.gd").new()
	if not kit.desktop:   # a computer opens it as a section: the pop-up is the same
		main.push(bp)
		await create_timer(0.6).timeout
	bp._on_break(n - 1)
	await _press_at("Break", 420)
	_ok(n > 0 and g.terms().size() == n, "a slow double tap on a running term doesn't break it (%d)" % g.terms().size())
	await _press_at("Break", 800)
	_ok(g.terms().size() == n - 1, "a real tap on Break still does (%d)" % g.terms().size())
	while kit.close_top():
		await create_timer(0.3).timeout
	if kit.desktop:
		bp.free()
	else:
		main.pop()
	await create_timer(0.7).timeout
	var sp = load("res://scripts/settings_page.gd").new()
	if not kit.desktop:   # a computer opens it as a section: the pop-up is the same
		main.push(sp)
		await create_timer(0.6).timeout
	g.cash = 5.0e6
	sp._on_reset()
	await _press_at("Reset", 420)
	_ok(g.cash >= 5.0e6, "a slow double tap on Reset game resets nothing (%.0f)" % g.cash)
	while kit.close_top():
		await create_timer(0.3).timeout
	if kit.desktop:
		sp.free()
	else:
		main.pop()
	await create_timer(0.7).timeout


func _lock_row_whole() -> void:
	## A coin's Lock row wraps in a narrow column like the rows under it, so its
	## daily rate is never cut off.
	if kit.desktop:
		return
	var p = load("res://scripts/asset_detail.gd").new("coin", String(Data.COINS[0][0]))
	main.push(p)
	await create_timer(0.6).timeout
	_ok(p._lock_row.sub_l.autowrap_mode == p._convert.sub_l.autowrap_mode and p._lock_row.sub_l.autowrap_mode != TextServer.AUTOWRAP_OFF, "a coin's Lock row wraps (%d)" % p._lock_row.sub_l.autowrap_mode)
	# With some locked and some free, the % a day sits by "Locked", not after "Free".
	var sym := String(Data.COINS[0][0])
	g.cash = 1.0e6
	g.buy_asset("coin", sym, 2.0e4)
	g.stake(sym, 0.5)
	p.refresh()
	await process_frame
	_ok(p._lock_row.sub_l.text.contains("a day · Free "), "a locked coin's rate comes before what is free (%s)" % p._lock_row.sub_l.text)
	main.pop()
	await create_timer(0.7).timeout


func _loan_words() -> void:
	## A computer's running loan says it in whole sentences.
	if not kit.desktop:
		return
	while not g.loan().is_empty():
		g.cash = 1.0e12
		g.pay_loan(g.loan_owed())
	g.bank["terms"] = []
	g.take_loan(minf(1000.0, g.loan_limit()))
	main.show_page(main.SEC_BANK)
	await create_timer(0.6).timeout
	var p = main._pages[main.SEC_BANK]
	p.refresh()
	_ok(not g.loan().is_empty() and p._loan_line.text.contains("Paying part cuts interest too."), "the PC's loan line reads as sentences (%s)" % p._loan_line.text)
	# 1.13: the banner is the one place that says paused; Savings stays left of Loan.
	var said := 0
	for l in p.find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() and (l as Label).text.to_lower().contains("paused"):
			said += 1
	_ok(said == 1 and p._pause_card.is_visible_in_tree(), "the PC's Bank says paused once while a loan runs (%d times)" % said)
	# The rules, in figures, are behind the header's button.
	(p.find_child("HowItWorks", true, false) as Button).pressed.emit()
	await create_timer(0.5).timeout
	var rules: Array = root.find_children("BankRules", "", true, false)
	var rt := ""
	if not rules.is_empty():
		for l in rules.back().find_children("*", "Label", true, false):
			rt += (l as Label).text + "|"
	_ok(rt.begins_with("Borrow or save|Never both|") and rt.contains("|Up to %s over " % Plain.money(g.loan_limit())) and rt.split("|").size() >= 18, "How the bank works opens with the bank's own figures (%s)" % rt)
	kit.close_top()
	await create_timer(0.4).timeout
	_ok(p._dk_split.vertical or p._loan_wrap.get_index() == p._dk_split.get_child_count() - 1, "the loan stays on the right while it runs")
	g.cash = 1.0e12
	g.pay_loan(g.loan_owed())
	main.show_page(0)
	await create_timer(0.7).timeout


func _app(id: String):
	## Opens an app on the PC, phone or computer, and gives its page.
	main.open_pc(id)
	await create_timer(1.0).timeout
	for n in main.find_children("*", "", true, false):
		if n is AppWindow and n.is_visible_in_tree() and String((n.get_script() as Script).resource_path).ends_with("pc_%s.gd" % id):
			return n
	return null


func _mail_deal_moves_on() -> void:
	## "Delete this email?" open on a deal under way, and its video meets it
	## meanwhile: Delete once threw the money away without a word.
	var app = await _app("mail")
	g.channel["sponsors"] = [{"id": 71, "state": "deal", "got": 0.0, "from": "A sponsor", "pay": 500.0, "accepted": true, "topic": "tech", "ends": 1.0e12, "len": 1, "q": 0, "vid": 0}]
	app._delete(71)
	await create_timer(0.6).timeout
	var sp: Dictionary = g._sponsor(71)
	sp["state"] = "ready"
	sp["got"] = 500.0
	_button(kit, "Delete").pressed.emit()
	await create_timer(0.8).timeout
	_ok(not g._sponsor(71).is_empty(), "mail: a deal that became claimable while the question was open isn't deleted")
	var said := ""
	for l in kit.find_children("*", "Label", true, false):
		said += (l as Label).text + " "
	_ok(said.contains("claimed"), "mail: it asks again, about the money")
	var del := _button(kit, "Delete")
	if del != null:
		del.pressed.emit()
		await create_timer(0.5).timeout
	_ok(g._sponsor(71).is_empty(), "mail: and a second Delete does")
	while kit.close_top():
		await create_timer(0.3).timeout


func _mail_delete_once() -> void:
	## The next email moves up under the finger: a double tap deletes one.
	g.channel["subs"] = 20000.0
	g.channel["uploaded"] = 3
	g.channel["sponsors"] = []
	for i in 4:
		g._new_sponsor()
	var mail = await _app("mail")
	_ok(mail != null, "mail: open")
	if mail == null:
		return
	var n: int = g.sponsors().size()
	for i in 2:
		var b: Button = null
		for d in mail.find_children("Delete", "Button", true, false):
			if b == null and not d.is_queued_for_deletion() and d.is_visible_in_tree():
				b = d
		if b != null:
			b.pressed.emit()
		await process_frame
		await process_frame
	_ok(n > 2 and g.sponsors().size() == n - 1, "mail: a double tap on Delete deletes one email (%d to %d)" % [n, g.sponsors().size()])


func _take_card_updates() -> void:
	## The card after a take follows the editor: busy, then Edit now.
	g.recordings = []
	g.videos = []
	g.channel["editor"] = 0
	g.record_video("cars", 1, 80)
	g.edit_video(int(g.recordings[-1]["id"]))
	var cam = await _app("camera")
	_ok(cam != null, "camera: open")
	if cam == null:
		return
	g.record_video("gaming", 1, 80)
	cam._show_result("Score 80", 80)
	var busy: String = cam.result_sub.text
	g._run_videos(7200.0)
	cam.refresh_app()
	_ok(busy.contains("busy") and cam.edit_b.visible, "camera: the take's card offers Edit once the editor is free (%s, then %s)" % [busy, cam.result_sub.text])
	g.recordings = []
	g.videos = []
	cam.result_box.visible = false


func _below_zero() -> void:
	## Cash in the minus: free apps still install, and a phone's Bank says why
	## nothing can be bought at the top, with Pay back still answering a tap.
	g.cash = -2000.0
	_ok(g.app_price("notes") == 0.0 and g.buy_app("notes"), "below zero: a free app still installs")
	var recs: Array = g.recordings
	g.recordings = []
	while g.rec_room() > 0:
		g.videos.append({"id": 5000 + g.videos.size(), "state": "edited"})
	var had: bool = g.pc["apps"].erase("tube") if g.pc["apps"] is Dictionary else false
	if had:
		_ok(String(g.record_block_reason()).contains("VidTube"), "storage full of edited videos without VidTube names it (%s)" % g.record_block_reason())
		g._pc_grant(["tube"])
	g.videos = []
	g.recordings = recs
	if not kit.desktop:
		g.cash = 1.0e6
		if g.loan().is_empty():
			g.take_loan(1000.0)
		g.cash = -2000.0
		var bp = load("res://scripts/bank_page.gd").new()
		main.push(bp)
		await create_timer(0.7).timeout
		bp.refresh()
		await process_frame
		await process_frame
		_ok(bp._minus.is_visible_in_tree() and bp._minus.global_position.y < bp._sav_wrap.global_position.y and bp._minus.global_position.y < bp._loan_wrap.global_position.y, "below zero: Bank says so above its cards (y %.0f)" % bp._minus.global_position.y)
		_ok(not g.loan().is_empty() and not bp._loan_btn.disabled, "below zero: Pay back still answers a tap")
		main.pop()
		await create_timer(0.7).timeout
	g.cash = 1.0e9
	if not g.loan().is_empty():
		g.pay_loan(g.loan_owed())


func _hidden_tab_closed() -> void:
	## A browser tab hidden, then closed hours later without coming back: the
	## save keeps the time it was hidden, so the hours are paid as time away.
	main._hid = []
	main._web_hide_save()
	var at0: float = float(JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))["saved_at"])
	g.test_clock_s += 7200.0
	g._last_save_ms -= 60000   # (two equal saves within a second are one: these are hours apart)
	main._web_hide_save()   # pagehide, with nothing changed since
	var at1: float = float(JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))["saved_at"])
	_ok(at0 > 0.0 and at1 == at0, "a hidden tab closed later keeps the time it was hidden (+%.0f s)" % (at1 - at0))
	g.taps += 1
	main._web_hide_save()
	var d2 = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	_ok(int(d2["taps"]) == g.taps and (kit.desktop or float(d2["saved_at"]) > at0 + 7000.0), "but anything played since is saved")
	g.test_clock_s -= 7200.0


func _managers_past_the_cap() -> void:
	## r9: a build a manager starts while you're away runs for the paid time
	## only, as one you start yourself. It ran for the whole absence, so four
	## days away (or a clock moved on) finished a two-day build.
	_rich()
	for k in g.biz.keys():
		if g.has_manager(k):
			g.biz[k]["manager"] = false
	var id := "gym"   # its last builds take longer than the cap
	if not g.biz.has(id):
		g.cash = 1.0e30
		g.open_business(id, "Sam's Gym")
	var cap_s: float = g.offline_cap_h() * 3600.0
	for h in [6.0, 30.0, 100.0]:
		g.biz[id]["stage"] = 7
		g.biz[id]["units"] = g.capacity(id)
		g.biz[id]["cond"] = Data.SERVICE_AT
		g.biz[id]["exp_until"] = 0.0
		g.biz[id]["manager"] = true
		g.biz[id].erase("mgr_off")
		g.cash = 1.0e30
		g.recalc()
		var whole: float = g.expansion_seconds(id)
		var paid := minf(h * 3600.0, cap_s)
		g.apply_offline(h * 3600.0)
		_ok(whole > cap_s and int(g.biz[id]["stage"]) == 7 and absf(whole - g.expansion_left(id) - paid) < 5.0,
			"%d h away: a manager's build runs for the %.1f paid hours (%.1f h left of %.1f)" % [int(h), paid / 3600.0, g.expansion_left(id) / 3600.0, whole / 3600.0])
	g.biz[id]["manager"] = false
	g.biz[id]["exp_until"] = 0.0
