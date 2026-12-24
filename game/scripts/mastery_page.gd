class_name MasteryPage
extends Page
## Mastery (1.10 B1): once the whole tree is owned, spare points buy ranks in
## five tracks, forever. Each rank adds a little to one stat; the next costs
## more. Numbers from Data.MASTERY and Game (mastery_rank, mastery_cost).

const HINT := "Your tree is complete. Spare points now buy ranks. Each rank adds a little, for good."

var _pts: Row
var _rows: Array = []   # [Row, track id]
var _tap_ms := -100000   # one rank per tap: a fast double tap buys once


func _init() -> void:
	super("Mastery", true)
	reading_max = 560.0   # a tablet: five short rows, not 720 wide


func build() -> void:
	var hint := UI.label(HINT, UI.FS_SECONDARY, UI.sub())
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	var c := card()
	_pts = Row.new("sparkle", "", false)
	_pts.name = "MasteryPoints"
	c.add_child(_pts)
	section("Tracks")
	var lc := card()
	for i in Data.MASTERY.size():
		if i > 0:
			separator(lc, 50)
		var id := String(Data.MASTERY[i][0])
		var r := Row.new("plus", "", false)
		r.name = "Mastery_" + id
		r.pressed.connect(func(): buy(id))
		Kit.press_fx(r)
		lc.add_child(r)
		r.wrap_sub()   # r8: "+10% companies, rent and dividends" wraps on a phone, never "..."
		_rows.append([r, id])
	var foot := UI.label(FOOT % Data.MASTERY_GROW, UI.FS_CAPTION, UI.sub())
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(foot)


const FOOT := "Ranks stay through every rebirth. Each rank costs %.1f times the last."


static func track(id: String) -> Array:
	for tr in Data.MASTERY:
		if String(tr[0]) == id:
			return tr
	return []


static func effect_text(id: String, rank: int) -> String:
	## "+6% income" (the Companies track) for `rank` ranks: exactly what
	## Game.mastery_x multiplies by.
	var tr := track(id)
	var words := {"income": "company income" if Kit.desktop else "income", "tap": "tap pay", "rent": "rent", "div": "dividends", "all": "companies, rent and dividends"}   # r8: mining, videos and taps get none of it
	return "+%d%% %s" % [roundi(float(tr[3]) * 100.0 * rank), String(words.get(String(tr[2]), String(tr[2])))]


static func row_sub(id: String) -> String:
	var r := Game.mastery_rank(id)
	if r == 0:
		return "Next: %s%s" % [effect_text(id, 1), held(id)]
	return "Rank %d · %s%s" % [r, effect_text(id, r), held(id)]


static func held(id: String) -> String:
	## Dividends at the game's limit: a rank pays only once companies earn more.
	return " · at its limit now" if id == "div" and Game.dividends_capped() else ""


func refresh() -> void:
	if _pts == null:
		return
	_pts.set_texts("%s points" % Game.group(Game.rbp_free()), "Ranks bought: %d" % ranks_total())
	for it in _rows:
		var r: Row = it[0]
		var id: String = it[1]
		var cost := Game.mastery_cost(Game.mastery_rank(id))
		r.set_texts(String(track(id)[1]), row_sub(id))
		BusinessPage.price_pill(r, "%s pts" % Game.group(cost), Game.mastery_open() and Game.rbp_free() >= cost)


static func ranks_total() -> int:
	var t := 0
	for tr in Data.MASTERY:
		t += Game.mastery_rank(String(tr[0]))
	return t


func buy(id: String) -> void:
	if Time.get_ticks_msec() - _tap_ms < 300:
		return
	_tap_ms = Time.get_ticks_msec()
	var row: Control = null
	for it in _rows:
		if it[1] == id:
			row = it[0]
	var cost := Game.mastery_cost(Game.mastery_rank(id))
	if Game.buy_mastery(id):
		Kit.tick(30)
		Kit.toast("%s · %s" % [String(track(id)[1]), effect_text(id, Game.mastery_rank(id))], true)
	else:
		if row != null:
			Motion.shake(row)
		Kit.toast("Need %s more point%s" % [Game.group(maxi(0, cost - Game.rbp_free())), "" if cost - Game.rbp_free() == 1 else "s"] if Game.mastery_open() else "Opens when the whole tree is bought")
	refresh()
