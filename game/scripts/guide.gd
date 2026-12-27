class_name Guide
extends Control
## A short first-time guide: ten steps, one short line each, and a ring
## around the thing to tap. It never blocks taps: the ring and card let
## touches through (only Skip takes them). Each step moves on when the
## player does the thing. Progress lives in Game.ui.
## On Earn it is a card above the action strip, with Skip; on any other tab
## it shrinks to one slim line with room of its own (main.guide_room()): over
## a bottom tab bar rows end above it, with the side rail it stands on the top
## row, and on a computer the page gets shorter. It never covers a row.

const STEPS := [
	# key, text (some steps say the amount to tap for: see _step_text), target
	["tap", "Tap the tower to earn", "tower"],
	["level", "Level up: bigger taps", "level"],
	["company", "Open your first company", "tab1"],
	["units", "Buy units, expand when full", "tab1"],
	["invest", "Invest: property and My PC", "tab2"],
	["profile", "Profile: Bank, Rebirth, settings", "tab4"],
	# Added in the full review (a3 M5): new steps go last, the saved step is an index.
	["items", "Items: homes, collections, Casino", "tab3"],
	["goals", "Goals: rewards for playing", "goals"],
	# 1.7: the PC. Shares, crypto and mining are apps on it.
	["pc", "Buy a PC: shares and crypto live on it", "pc"],
	["app", "Open My PC and install an app", "mypc"],
]

var main: Control
var _step := 0
var _card: PanelContainer
var _text: Label
var _count: Label
var _skip: Button
var _t := 0.0
var _ring := Rect2()
var _slim := false


static func maybe_start(m: Control) -> void:
	## Starts the guide for a brand-new player (or a replay from Settings).
	if bool(Game.ui.get("guide_done", false)):
		return
	# A guide already under way (its step saved) carries on after a restart;
	# only a save that never had one is an old save.
	if not bool(Game.ui.get("guide_replay", false)) and not Game.ui.has("guide_step") and (Game.taps > 0 or not Game.biz.is_empty()):
		Game.ui["guide_done"] = true   # an old save: no guide
		return
	for c in m.get_children():
		if c is Guide:
			return
	var g := Guide.new()
	g.main = m
	m.add_child(g)


static func restart(m: Control) -> void:
	## Another game is open now: the card on screen was the last one's.
	for c in m.get_children():
		if c is Guide:
			m.remove_child(c)
			c.queue_free()
	maybe_start.call_deferred(m)


static func replay() -> void:
	## Settings > Replay guide: shows again from the first step.
	Game.ui["guide_done"] = false
	Game.ui["guide_step"] = 0
	Game.ui["guide_replay"] = true
	Game.save_game()


func _ready() -> void:
	add_to_group("guide")   # Earn holds its other prompts while the guide talks
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	_step = clampi(int(Game.ui.get("guide_step", 0)), 0, STEPS.size() - 1)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 18, 16, 10))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	# The count line; on a brand-new game's first card it also offers a cloud
	# code (1.9.x), on the same line, so the card never grows over the tower.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	_count = UI.label("", UI.FS_CAPTION, UI.SUB)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count)
	_text = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_text)
	# 1.9.x: a new phone, PC or browser can pick up a game from the cloud at once.
	_code = CodeLink.new()
	_code.text = HAVE_CODE
	_code.focus_mode = Control.FOCUS_NONE
	_code.add_theme_font_override("font", UI.SEMI)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_code.add_theme_color_override(c, UI.TEXT)
	_code.name = "HaveCode"
	_code.size_flags_horizontal = Control.SIZE_SHRINK_END
	_code.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		_code.add_theme_stylebox_override(st, StyleBoxEmpty.new())   # no padding: the line keeps its height
	_code.pressed.connect(func(): Lazy.script(Lazy.SAVES_PAGE).code_sheet(HAVE_CODE_TITLE, HAVE_CODE_LEAD))
	Kit.press_fx(_code)
	top.add_child(_code)
	_skip = UI.pill("Skip", UI.PANEL, UI.TEXT, 15, 16)
	_skip.custom_minimum_size = Vector2(72, Kit.ctrl_h())
	_skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip.pressed.connect(func():
		Kit.tick()
		finish())
	h.add_child(_skip)
	_show_step()


func _step_text() -> String:
	## r5: off Earn on a phone a "tap" step says where the tower is (no ring
	## can point there from another tab or page).
	var t := _step_text_raw()
	# r7: on a computer Space only taps on Earn too (a side panel leaves Earn open).
	if _off_earn() and (t.begins_with("Tap ") or t.begins_with("Click ") or _step_target_raw() == "tower"):
		return "Back on Earn: " + t.left(1).to_lower() + t.substr(1)
	return t


func _off_earn() -> bool:
	## Another tab, or on a phone a page open over Earn (on a computer that
	## page opens beside it).
	return main != null and (main._current != 0 or (not Kit.desktop and not main._stack.is_empty()))


func _step_text_raw() -> String:
	## Early steps say how much to tap for, with the real price. A computer
	## has a mouse and Space, not a thumb: its words say click.
	var tap := "Click the tower" if Kit.desktop else "Tap"
	match String(STEPS[_step][0]):
		"tap":
			if Kit.desktop:
				return Game.tap_words()   # "Click the tower or press Space"
		"level":
			if _off_earn():
				return "Back on Earn: Level up for bigger taps"   # the step waits there, whatever was opened first
			if Game.level < 2 and Game.cash < Game.level_cost():
				return "%s to %s, then Level up" % [tap, Game.money_short(Game.level_cost())]
		"company":
			var first := _first_company_cost()
			if Game.biz.is_empty() and first > 0.0 and Game.cash < first:
				return "%s to %s, then open a company" % [tap, Game.money_short(first)]
		"units":
			var unit := _first_unit_cost()
			if unit > 0.0 and Game.cash < unit:
				return "%s to %s, then buy units" % [tap, Game.money_short(unit)]
		"pc":
			if not Game.pc_owned() and Game.cash < Game.pc_price():
				return "Save %s for a PC: shares and crypto live on it" % Game.money_short(Game.pc_price())
			if _step_target_raw() == "tab0":
				return "Back on Earn: buy a PC for shares and crypto"
		"goals":
			if _step_target_raw() == "tab0":
				return "Back on Earn: open Goals for rewards"
		# C1: name only what is open (the Bank and Property open later).
		# C8: a computer has Bank, Rebirth, Casino and Property as sidebar
		# sections of their own, so its words name those, not the phone's tabs.
		"invest":
			if not Game.unlock_open("property"):
				return "Invest: shares and crypto, on My PC" if not Kit.desktop else "My PC: shares and crypto"
			if Kit.desktop:
				return "Property and My PC: steady pay, shares, crypto"
		"profile":
			if Kit.desktop:
				if not Game.unlock_open("bank"):
					return "Profile: your records. Rebirth is in the sidebar"
				return "Profile: your records. Bank and Rebirth are in the sidebar"
			if not Game.unlock_open("bank"):
				return "Profile: Rebirth, records, settings"
		"items":
			if Kit.desktop:
				return "Items: homes and collections"
		"app":
			# 1.12.x: set prices. Name the cheapest paid app while it is out of
			# reach, so the step never ends where nothing can be bought.
			# 1.12.x: the step ends once App Installer is open (or an app is in), so
			# it never waits on a price. Notepad is free.
			if _in_my_pc():
				return "Open App Installer to finish (Notepad is free)"
			var cheap := _cheapest_app()
			var back := "Back on Earn: open" if not Kit.desktop and _off_earn() else "Open"   # r7: My PC opens from Earn
			if cheap != "" and Game.cash < Game.app_price(cheap):
				return back + " My PC, then App Installer: Notepad is free"
			if back != "Open":
				return back + " My PC and install an app"
	return String(STEPS[_step][1])


func _step_target() -> String:
	## r5: a "tap the tower" step seen from another tab points at Earn's tab.
	var t := _step_target_raw()
	if t == "tower" and main != null and main._current != 0:
		return "tab0"
	return t


func _step_target_raw() -> String:
	## While the step says "tap until you have ...", the ring is on the tower.
	## On Business the ring moves to "+ New" (open a company) or the first
	## company (buy units); on a company page, to its buy button.
	var key := String(STEPS[_step][0])
	if key == "company":
		var first := _first_company_cost()
		if Game.biz.is_empty() and first > 0.0 and Game.cash < first:
			return "tower"
		if main != null and main._current == 1 and main._stack.is_empty():
			return "new"
		if main != null and main._current == 1 and Lazy.is_a(main._stack.back(), Lazy.START_BUSINESS_PAGE):
			return "pick"
	if key == "units":
		# Not yet a unit's price: tap for it first, as the words say.
		var unit := _first_unit_cost()
		if unit > 0.0 and Game.cash < unit:
			return "tower" if main != null and main._current == 0 else "tab0"
	if key == "units" and main != null and main._current == 1:
		if not main._stack.is_empty() and Lazy.is_a(main._stack.back(), Lazy.BUSINESS_DETAIL):
			return "buy"
		if main._stack.is_empty():
			return "first_biz"
	if key == "level" and Game.level < 2 and Game.cash < Game.level_cost() and main != null and main._current == 0 and main._stack.is_empty():
		return "tower"   # r8: "Tap to £1K" rings the tower, not a button you can't pay for yet
	if key == "level" and _off_earn():
		return "tab0"   # wandered off Earn first (opened a company): point back to it
	if key == "goals" and _off_earn() and not Kit.desktop:
		return "tab0"   # a computer has Goals in the sidebar wherever you are
	if key == "pc" and not Kit.desktop and _off_earn() and not _in_my_pc():
		return "tab0"   # C8: the Buy a PC card is on Earn (a computer has My PC in the sidebar)
	if key == "app" and not Kit.desktop and _off_earn() and not _in_my_pc():
		return "tab0"   # r7: My PC opens from Earn on a phone (there was no ring at all)
	if key == "app" and _installer_open():
		return ""   # C8: the installer is open: nothing left to point at but its own list
	return String(STEPS[_step][2])


static func _cheapest_app() -> String:
	## The cheapest paid app App Installer offers now ("" with none).
	var best := ""
	for a in Data.PC_APPS:
		var id := String(a["id"])
		var p := Game.app_price(id)
		if p > 0.0 and Game.app_block_reason(id) == "" and (best == "" or p < Game.app_price(best)):
			best = id
	return best


func _my_pc_top() -> Control:
	if main == null:
		return null
	return main._stack.back() if not main._stack.is_empty() else main._pages[main._current]


func _in_my_pc() -> bool:
	var top := _my_pc_top()
	return Lazy.is_a(top, Lazy.PC_APP_PAGE) or (top != null and Lazy.is_a(top, Lazy.PC_DESKTOP))


func _installer_open() -> bool:
	## App Installer is open (a pushed page on a phone, a window on a computer).
	var top := _my_pc_top()
	if top == null:
		return false
	if Lazy.is_a(top, Lazy.PC_APP_PAGE):   # Lazy: naming the class would compile the PC at start
		return str(top.get("app_id")) == "installer"
	if Lazy.is_a(top, Lazy.PC_DESKTOP) and top.get("shell") != null:
		return top.get("shell").window_of("installer") != null
	return false


static func _first_unit_cost() -> float:
	## The cheapest next unit among the companies you own (0 with none).
	var best := 0.0
	for id in Game.biz.keys():
		var p: float = Game.unit_price(String(id))
		if p > 0.0 and (best <= 0.0 or p < best):
			best = p
	return best


static func _cheapest_pick() -> String:
	## The cheapest company you can open now (what the pick list offers).
	var best := ""
	var cost := -1.0
	for b in Game.businesses():
		if Game.biz.has(b["id"]) or b in Data.FRONTIER:
			continue
		var c := float(b["cost"])
		if c <= Game.cash and (cost < 0.0 or c < cost):
			cost = c
			best = String(b["id"])
	return best


static func _first_company_cost() -> float:
	## The price of the first company you can open (what open_business takes).
	var best := -1.0
	for b in Game.businesses():
		if Game.biz.has(b["id"]) or b in Data.FRONTIER:
			continue
		if best < 0.0 or float(b["cost"]) < best:
			best = float(b["cost"])
	return best


class CodeLink extends Button:
	## A quiet link on the card's first line. It draws one line high, so the
	## card stays off the tower, and takes a tap 48 high (1.13).
	const TAP_H := 48.0

	func tap_rect() -> Rect2:
		var up := maxf(0.0, (TAP_H - size.y) * 0.5)
		return Rect2(-8.0, -up, size.x + 16.0, size.y + up * 2.0)

	func _has_point(p: Vector2) -> bool:
		return tap_rect().has_point(p)


const HAVE_CODE := "Cloud code?"
const HAVE_CODE_TITLE := "Continue your game"  # the sheet: a cloud code from another device
const HAVE_CODE_LEAD := "The cloud code from your other phone, PC or browser."
var _code: Button


static func offers_code() -> bool:
	## The first card offers a cloud code only on a brand-new game.
	return CloudSave.on() and Game.taps == 0 and Game.biz.is_empty() and CloudSync.link().is_empty()


func _show_step() -> void:
	if _code != null:
		_code.visible = _step == 0 and offers_code() and not _slim
	# Goals open with the third company: until then that step is passed by, and not counted.
	var shut := 0 if Game.unlock_open("goals") else 1
	_count.text = "Guide · %d/%d" % [_step + 1 - (shut if String(STEPS[_step][0]) in ["pc", "app"] else 0), STEPS.size() - shut]
	_text.text = _step_text()
	Game.ui["guide_step"] = _step
	if not Motion.reduced():
		_card.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_card, "modulate:a", 1.0, Motion.d(0.25))


func _done(key: String) -> bool:
	match key:
		"tap": return Game.taps >= 5
		"level": return Game.level >= 2
		"company": return not Game.biz.is_empty()
		"units":
			for id in Game.biz.keys():
				if int(Game.biz[id]["units"]) >= 2 or int(Game.biz[id]["stage"]) >= 2:
					return true
			return false
		"invest": return main != null and main._current in [2, 8, 9, 10]
		"profile": return main != null and main._current == 4
		"items": return main != null and main._current in [3, 6]
		"pc": return Game.pc_owned()
		"app":
			if _installer_open():
				return true   # App Installer open: the step is done (Notepad is free; paid apps can wait)
			for a in Data.PC_APPS:
				if not bool(a["builtin"]) and (Game.app_installed(String(a["id"])) or Game.app_installing(String(a["id"])) >= 0.0):
					return true
			return false
		"goals":
			if not Game.unlock_open("goals"):
				return true   # C1: Goals open later and say so then (the New line)
			if main == null:
				return false
			if main._current == 5:
				return true   # a computer: Goals is a section
			for p in main._stack:
				if Lazy.is_a(p, Lazy.GOALS_PAGE):
					return true
			return false
	return true


func _earn_in_front() -> bool:
	## Earn is what you see: no page pushed over it (on a computer a page
	## opens beside it, so Earn still shows).
	return Kit.desktop or main._stack.is_empty()


func _target_rect(t: String) -> Rect2:
	## The thing to tap, in this control's coordinates (empty if not on screen).
	if main == null:
		return Rect2()
	var c: Control = null
	match t:
		"tower":
			var e = main._pages[0]
			if main._current == 0 and _earn_in_front() and e.get("_card") != null:
				var r: Rect2 = (e._card as Control).get_global_rect()
				# A small ring on the middle of the tower, where a thumb would tap.
				var mid := Vector2(r.position.x + r.size.x * 0.6, r.get_center().y)   # the tower stands at 60% across
				return Rect2(mid - Vector2(44, 44) - global_position, Vector2(88, 88))
		"level":
			var e2 = main._pages[0]
			if main._current == 0 and _earn_in_front() and e2.get("_level_btn") != null:
				c = e2._level_btn
		"goals":
			var e3 = main._pages[0]
			if Kit.desktop and main.has_method("nav_button"):
				c = main.nav_button(5)   # Earn's own Goals panel can be hidden; the sidebar never is
			elif main._current == 0 and main._stack.is_empty() and e3.get("_tasks") != null:
				c = e3._tasks
		"new":
			# "Open a company" while you have none, then "+ New".
			var bp = main._pages[1]
			if Kit.desktop and bp.get("_d_first_btn") != null:
				var empty: Control = bp.get("_d_empty")
				c = bp._d_first_btn if empty != null and empty.is_visible_in_tree() else bp.get("_d_new")
			elif bp.get("_empty") != null and (bp._empty as Control).is_visible_in_tree():
				c = bp._empty
			elif bp.get("_actions") != null and (bp._actions as Control).get_child_count() > 0:
				c = (bp._actions as Control).get_child(0)
		"first_biz":
			var bp2 = main._pages[1]
			if Kit.desktop and bp2.get("_d_table") != null and not Game.biz.is_empty():
				c = bp2._d_table.row_button(Game.biz.keys()[0])
			elif bp2.get("_cards") != null and not (bp2._cards as Dictionary).is_empty():
				c = (bp2._cards as Dictionary).values()[0]
		"pick":
			var sp = main._stack.back()
			var id := _cheapest_pick()
			if id != "":
				if Kit.desktop and sp.get("_d_table") != null:
					c = sp._d_table.row_button(id)
				elif sp.get("_tiles") != null and (sp._tiles as Dictionary).has(id):
					c = sp._tiles[id][0]
		"buy":
			var bd = main._stack.back()
			if bd.get("_buy") != null and (bd._buy as Control).is_visible_in_tree():
				c = bd._buy
			elif bd.get("_exp_btn") != null:
				c = bd._exp_btn
		"pc":
			# Earn's Buy a PC card (the sidebar's My PC on a computer, off Earn).
			var e4 = main._pages[0]
			var pd = main._stack.back() if not main._stack.is_empty() else main._pages[main._current]
			if Lazy.is_a(pd, Lazy.PC_DESKTOP) and pd.get("buy_b") != null and is_instance_valid(pd.buy_b) and (pd.buy_b as Control).is_visible_in_tree():
				c = pd.buy_b   # r8: already on My PC: its Buy button, not the section you are on
			elif main._current == 0 and main._stack.is_empty() and e4.get("_pc_card") != null and (e4._pc_card as Control).is_visible_in_tree():
				c = e4._pc_card.chip
			elif Kit.desktop and main.has_method("nav_button"):
				c = main.nav_button(8)
			elif main._current == 0 and main._stack.is_empty() and e4.get("_pc_btn") != null:
				c = e4._pc_btn   # a small phone with no room for the card: the My PC glyph
		"mypc":
			# My PC (Earn's glyph, or the sidebar), then App Installer on its desktop.
			var top = main._stack.back() if not main._stack.is_empty() else main._pages[main._current]
			if Lazy.is_a(top, Lazy.PC_DESKTOP) and top.get("shell") != null:
				c = top.get("shell").icon("installer")
			elif Kit.desktop and main.has_method("nav_button"):
				c = main.nav_button(8)
			elif main._current == 0 and main._stack.is_empty() and main._pages[0].get("_pc_btn") != null:
				c = main._pages[0]._pc_btn
		"tab0", "tab1", "tab2", "tab3", "tab4":
			var i := int(t.substr(3))
			if main._current == i and (Kit.desktop or main._stack.is_empty()):
				return Rect2()   # already there: no ring on the tab you're on (it does close a page open over it)
			if Kit.desktop and main.has_method("nav_button"):
				c = main.nav_button(i)   # the sidebar
				if i == 2 and (c == null or not c.is_visible_in_tree()):
					c = main.nav_button(8)   # r8: Property still shut: the step is about My PC
			elif main._nav != null and i < main._nav._buttons.size():
				c = main._nav._buttons[i]
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	if t == "buy" or t == "first_biz":
		_bring_into_view(c)
	var g := c.get_global_rect()
	var r := Rect2(g.position - global_position, g.size)
	# C8: a ring whose thing is not on the screen (a desktop icon scrolled or laid out beyond it) is no ring
	if not Rect2(Vector2.ZERO, size).has_point(r.get_center()):
		return Rect2()
	return r


var _seen_id := 0
var _seen_t0 := 0.0


func _bring_into_view(c: Control) -> void:
	## The slim line sits over the foot of a page, and a company page is taller
	## than a small screen: scroll the thing to tap above the line. It acts
	## for the first moments after the control shows (the page slides in and
	## settles); after that the player is free to scroll away.
	var id := c.get_instance_id()
	if id != _seen_id:
		_seen_id = id
		_seen_t0 = _t
	if _t - _seen_t0 > 2.5:
		return
	var sc: Node = c.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc == null:
		return
	var limit := size.y - 100.0   # above the tab bar and the line
	if _slim and not Kit.desktop:
		# Where _place_slim will put the line (its position may not be set yet).
		var foot := size.y - 92.0
		if main != null and main._nav != null and not Kit.rail:
			foot = (main._nav as Control).get_global_rect().position.y - global_position.y - 6.0
		limit = foot - maxf(_card.size.y, 31.0) - 8.0
	var over := c.get_global_rect().end.y - global_position.y - limit
	if over > 0.0:
		(sc as ScrollContainer).scroll_vertical += int(ceil(over))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	var saved := clampi(int(Game.ui.get("guide_step", 0)), 0, STEPS.size() - 1)
	if saved != _step:   # r8: a reset or Replay guide while it was open: start from the saved step
		_step = saved
		_show_step()
	if _done(String(STEPS[_step][0])):
		if _step >= STEPS.size() - 1:
			finish()
			return
		_step += 1
		Kit.haptic("selection")
		_show_step()
	# Stay out of the way of open pop-ups. On a pushed page it stays, as a
	# slim line, so "buy units" still shows on the company page (a3 M5).
	var busy: bool = Kit.has_open()
	# The tower and Level up live on Earn: under a page pushed over it, their
	# card would point at nothing, so it waits until the page closes.
	var hidden_target: bool = main != null and not Kit.desktop and not main._stack.is_empty() and _step_target() in ["tower", "level"]
	# r8: never over the away card: on a small phone Skip covered its Claim.
	var away: bool = main != null and not Kit.desktop and main._current == 0 and main._stack.is_empty() and main._pages[0].get("_away") != null and (main._pages[0]._away as Control).is_visible_in_tree()
	# 1.13: a casino game's buttons stand where the line would: it waits there.
	var in_game: bool = main != null and not Kit.desktop and not main._stack.is_empty() and Lazy.is_a(main._stack.back(), Lazy.CASINO_GAME)
	_card.visible = not busy and not hidden_target and not away and not in_game
	var target := _step_target()
	_ring = Rect2() if busy or away or in_game else _target_rect(target)
	_ring_near = target.begins_with("tab") or (Kit.desktop and target in ["goals", "pc", "mypc"])
	var tx := _step_text()
	if tx != _text.text:
		_text.text = tx
	_set_slim(main != null and (main._current != 0 or not main._stack.is_empty()))
	if _slim:
		_place_slim()
	else:
		_place_card()
	# A pop-up only covers the line for a moment: its room stays, so nothing moves.
	if main != null:
		main.guide_room(_card.size.y if _slim and not hidden_target and not in_game else 0.0)
	# The ring's pulse is 3 px: 20 redraws a second look the same as 60 on a
	# phone, and each one redraws the whole screen. A moved ring draws at once.
	_redraw_acc += delta
	if _ring != _drawn_ring or _redraw_acc >= Kit.redraw_step(REDRAW_S):
		_redraw_acc = 0.0
		_drawn_ring = _ring
		queue_redraw()


func _exit_tree() -> void:
	if is_instance_valid(main):
		main.guide_room(0.0)


var _ring_near := false   # a tab or a sidebar item: the ring hugs it, clear of its neighbours
const REDRAW_S := 0.05
var _redraw_acc := 0.0
var _drawn_ring := Rect2()


func _set_slim(on: bool) -> void:
	## Off Earn the card shrinks to one slim line (no Skip, no count).
	if on == _slim:
		return
	_slim = on
	_count.visible = not on
	_skip.visible = not on
	_code.visible = not on and _step == 0 and offers_code()   # r5: "Have a code?" stays on Earn's card
	_one_line(on and Kit.rail)
	_text.add_theme_font_size_override("font_size", (Kit.fs_secondary() if on else Kit.fs_body()) if Kit.desktop else (UI.FS_SECONDARY if on else UI.FS_BODY))
	_card.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 14 if on else 18, 14 if on else 16, 6 if on else 10))


func _one_line(one: bool) -> void:
	## r7: the slim line wraps where it needs to (its last words were cut on
	## phones). Only a side rail's top row has no room for a second line.
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF if one else TextServer.AUTOWRAP_WORD_SMART
	_text.clip_text = one
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if one else TextServer.OVERRUN_NO_TRIMMING


func _place_slim() -> void:
	## Bottom tab bar: just above it (main.guide_room() keeps that space
	## clear), as wide as the page column and centred. Side rail (Kit.rail):
	## on the top row, left of the cash pill, above the page title (a short
	## screen has no spare room at the foot).
	var w := minf(size.x - 32.0, Kit.column_width())
	var x := (size.x - w) * 0.5
	var foot := size.y - 92.0
	if _text.clip_text != Kit.rail:
		_one_line(Kit.rail)   # the phone was turned
	if Kit.desktop:
		# A computer: a slim line under the section page (which ends above it), beside the sidebar.
		x = Kit.nav_space() + 24.0
		w = clampf(Kit.main_width() - 48.0, 200.0, 520.0)
		_card.size = Vector2(w, 0)
		_card.size = Vector2(w, _card.get_combined_minimum_size().y)
		var y := size.y - 12.0 - _card.size.y
		_card.position = Vector2(x, y)
		return
	if main != null and main._nav != null:
		var nr: Rect2 = main._nav.get_global_rect()
		if Kit.rail:
			x = nr.end.x - global_position.x + 16.0
			var right := size.x - 16.0
			if main.cash_pill != null and main.cash_pill.visible:
				right = main.cash_pill.get_global_rect().position.x - global_position.x - 12.0
			w = clampf(right - x, 120.0, 420.0)
			x = right - w
			_card.size = Vector2(w, 0)
			_card.size = Vector2(w, _card.get_combined_minimum_size().y)
			var pill_mid: float = main.cash_pill.get_global_rect().get_center().y - global_position.y if main.cash_pill != null else 26.0
			_card.position = Vector2(x, pill_mid - _card.size.y * 0.5)
			return
		foot = nr.position.y - global_position.y - 6.0
	_card.size = Vector2(w, 0)
	_card.size = Vector2(w, _card.get_combined_minimum_size().y)
	_card.position = Vector2(x, foot - _card.size.y)


func _place_card() -> void:
	# The card floats at the foot of the tower art, just above the action
	# strip (near the thumb, clear of the roof lights), or above the ring
	# when the ring would sit under it.
	var x := 16.0
	var w := size.x - 32.0
	var strip: Control = null
	if main != null and main._pages[0].get("_strip") != null:
		strip = main._pages[0]._strip
	var art: Control = null
	if main != null and main._pages[0].get("_card") != null:
		art = main._pages[0]._card
	# Earn's wide layout puts the actions beside the art, not under it.
	var beside: bool = art != null and main._pages[0].get("side") == true
	if beside:
		# The card floats at the foot of the tower art (as in portrait),
		# clear of the cash, the actions column and the rail.
		var ar := art.get_global_rect()
		x = ar.position.x - global_position.x + 12.0
		w = ar.size.x - 24.0
	elif strip != null:
		# One column: as wide as the strip (centred on big portrait screens).
		var sr := strip.get_global_rect()
		x = sr.position.x - global_position.x
		w = sr.size.x
	_card.size = Vector2(w, 0)
	_card.size = Vector2(w, _card.get_combined_minimum_size().y)
	var foot := size.y - (16.0 if Kit.rail else 92.0) - float(EarnPage.STRIP_H) - 12.0   # EarnPage _bottom(), the tray, gap
	if beside:
		foot = art.get_global_rect().end.y - global_position.y
	elif strip != null:
		foot = strip.get_global_rect().position.y - global_position.y - 12.0
	var y := foot - 12.0 - _card.size.y
	if _ring.size != Vector2.ZERO and Rect2(x, y, w, _card.size.y).grow(8.0).intersects(_ring):
		y = _ring.position.y - 16.0 - _card.size.y   # never cover what it points at
	x = maxf(4.0, minf(x, size.x - 12.0 - _card.size.x))   # its words can need more than the art's width
	_card.position = Vector2(x, maxf(4.0, y))


func _draw() -> void:
	## A ring that hugs the target: round for the tower and tab icons, a
	## rounded box for a wide tile. One thin pulsing line, not a big halo.
	if _ring.size == Vector2.ZERO:
		return
	var pulse := 0.0 if Motion.reduced() else 0.5 + 0.5 * sin(_t * 4.0)
	var grow := pulse * 2.0 if _ring_near else 4.0 + pulse * 3.0
	var r := _ring.grow(grow)
	if _ring_near:
		r = r.intersection(Rect2(Vector2.ZERO, size).grow(-2.0))   # whole at the screen's edge
	if absf(r.size.x - r.size.y) <= 8.0:
		draw_arc(r.get_center(), maxf(r.size.x, r.size.y) * 0.5, 0.0, TAU, 64, Color(UI.RED, 0.9), 3.0, true)
		return
	var poly := UI.rounded_rect_poly(r, minf(20.0, r.size.y * 0.5), 8)
	poly.append(poly[0])
	draw_polyline(poly, Color(UI.RED, 0.9), 3.0, true)


var _finishing := false


func finish() -> void:
	if _finishing:
		return   # a second tap on Skip while it fades
	_finishing = true
	if _skip != null:
		_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the tap goes to what's behind, not a fading button
	Game.ui["guide_done"] = true
	Game.ui["guide_replay"] = false
	Game.save_game()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, Motion.d(0.2))
	tw.tween_callback(queue_free)
