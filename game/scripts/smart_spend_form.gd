class_name SmartSpendForm
extends VBoxContainer
## The Smart spend settings: a switch for each kind of buy and how much each
## press spends. Used in Settings (live: every change saves) and in the
## sheet the first press of Spend opens (saved by the sheet's Save).

signal changed

## [settings key, icon, row title, node name]
const KINDS := [["biz", "briefcase", "Companies", "SmartBiz"], ["shares", "chart-line-up", "Shares", "SmartShares"],
	["crypto", "coins", "Crypto", "SmartCrypto"], ["bank", "bank", "Bank", "SmartBank"], ["prop", "home", "Property", "SmartProp"]]
const FRAC_WORDS := ["A quarter", "Half", "All"]
const GOAL_WORDS := {"fast": ["Faster now", "Buys what pays back quickest."],
	"big": ["Bigger later", "Saves for what adds the most income."],
	"plan": ["This plan", "Buys what this run's plan asks for."]}
const GATED := {"bank": "bank", "prop": "property"}   # C1: switch -> the unlock it waits for

var value: Dictionary          # the settings as chosen here (Game.smart_clean form)
var live := false              # true: every change saves at once (Settings)
var seg: Segmented
var goal_seg: Segmented     # what a press chases (Game.SMART_GOALS)
var goal_l: Label
var _goals: Array = []
var preview: Label             # "Next press: £1.2B for +£12.4M/h"
var _sw := {}                  # key -> [Switch, Row]


func _init(start: Dictionary, save_live := false, in_card := false) -> void:
	name = "SmartSpendForm"
	value = Game.smart_clean(start)
	live = save_live
	add_theme_constant_override("separation", 0)
	var desk := Kit.desktop
	# A wide but low window (a sideways phone, an 800x600 window): the sheet's
	# switches in two columns, so "Each press spends" shows above Save.
	_goal_rows(in_card)
	var into: Container = self
	if not in_card and not desk and Kit.sheet_width() >= 480.0 and Kit.units.y < 720.0:
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 16)
		g.add_theme_constant_override("v_separation", 0)
		add_child(g)
		into = g
	for k in KINDS:
		var key := String(k[0])
		var ln: Control = null
		if in_card and key != "biz" and not desk:
			ln = _line()
			add_child(ln)
		var r := Row.new(String(k[1]), "", false)
		r.name = String(k[3])
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if into != self and r.lead != null:
			r.lead.visible = false   # two columns: the name needs the room ("Companies" in full)
		if desk:
			r.set_meta("fixed_h", true)
			r.custom_minimum_size.y = Kit.row_h(true)
		if not in_card:
			r.custom_minimum_size.y = (48 if _low() else 52) if not desk else r.custom_minimum_size.y
		var on := bool(value[key])
		r.set_texts(String(k[2]), "", _word(on))
		var sw := Switch.new(on)
		if desk:
			sw.custom_minimum_size = Vector2(56, Kit.ctrl_h())
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# The row takes the tap (a live switch inside a live row would flip twice).
		# These rows are built before they enter the tree, and Kit's hook
		# makes every button entering the tree take taps again: so mark the
		# switch as hooked, and set it again once it is in the tree.
		sw.set_meta("kit_hooked", true)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.ready.connect(func(): sw.mouse_filter = Control.MOUSE_FILTER_IGNORE)
		r._h.add_child(sw)
		# A very narrow row (a fold's cover) shows the switch alone, so the
		# name fits (as Settings' own switch rows).
		r.resized.connect(func():
			var show: bool = Kit.desktop and Lazy.script(Lazy.SETTINGS_PAGE).switch_word_fits(r, sw)
			if r.value_l.visible != show:
				r.value_l.visible = show)
		into.add_child(r)
		_sw[key] = [sw, r, ln]
		var title := String(k[2])
		r.pressed.connect(func():
			sw.set_on(not sw.on)
			r.set_texts(title, "", _word(sw.on))
			Kit.haptic("selection")
			value[key] = sw.on
			_changed())
	# How much each press spends.
	if in_card and not desk:
		add_child(_line())
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, (12 if desk else 16) if in_card else 0)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 12 if in_card else 0)
	add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	m.add_child(col)
	col.add_child(UI.label("Each press spends", Kit.fs_caption(), UI.sub()))
	seg = Segmented.new(FRAC_WORDS)
	seg.name = "SmartAmount"
	seg.select(Game.SMART_FRACS.find(float(value["frac"])))
	seg.changed.connect(func(i: int):
		value["frac"] = float(Game.SMART_FRACS[i])
		Kit.haptic("selection")
		_changed())
	col.add_child(seg)
	# 1.11.x: what the next press would buy and add an hour (the press's own sums).
	preview = UI.label("", Kit.fs_caption(), UI.sub())
	preview.name = "SmartPreview"
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(preview)
	_gate()
	_preview()


func _goal_rows(in_card: bool) -> void:
	## The goal first: Faster now, Bigger later, and This plan in a run whose
	## plan it helps. One line under it says what the choice does.
	_goals = ["fast", "big"] + (["plan"] if Game.smart_plan_on() or String(value["goal"]) == "plan" else [])
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, (12 if Kit.desktop else 16) if in_card else 0)
	m.add_theme_constant_override("margin_top", 12 if in_card else 0)
	m.add_theme_constant_override("margin_bottom", 6)
	add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	m.add_child(col)
	var words: Array = []
	for g in _goals:
		words.append(GOAL_WORDS[g][0])
	goal_seg = Segmented.new(words)
	goal_seg.name = "SmartGoal"
	goal_seg.select(maxi(0, _goals.find(String(value["goal"]))))
	goal_seg.changed.connect(func(i: int):
		value["goal"] = String(_goals[i])
		Kit.haptic("selection")
		_goal_line()
		_changed())
	col.add_child(goal_seg)
	goal_l = UI.label("", Kit.fs_caption(), UI.sub())
	goal_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(goal_l)
	_goal_line()
	goal_l.visible = in_card or not _low()


static func _low() -> bool:
	## A 568-high phone: the sheet keeps to its short lines so all of it shows.
	return not Kit.desktop and Kit.units.y < 700.0


func _goal_line() -> void:
	goal_l.text = String(GOAL_WORDS[String(value["goal"])][1])


func _preview() -> void:
	preview.text = Game.smart_preview_text(float(value["frac"]), value)


func _changed() -> void:
	if live:
		Game.set_smart_spend(value)
	_preview()
	changed.emit()


func sync(v: Dictionary) -> void:
	## Shows these settings (Settings coming back into view).
	value = Game.smart_clean(v)
	for k in KINDS:
		var key := String(k[0])
		var e: Array = _sw[key]
		if (e[0] as Switch).on != bool(value[key]):
			(e[0] as Switch).set_on(bool(value[key]))
		(e[1] as Row).set_texts(String(k[2]), "", _word(bool(value[key])))
	var gi := _goals.find(String(value["goal"]))
	if gi >= 0 and goal_seg.index != gi:
		goal_seg.select(gi)
	_goal_line()
	var i := Game.SMART_FRACS.find(float(value["frac"]))
	if i >= 0 and seg.index != i:
		seg.select(i)
	_gate()
	_preview()


func _gate() -> void:
	## C1: the Bank and Property switches show once those open.
	for key in GATED.keys():
		var e: Array = _sw[key]
		var on := Game.unlock_open(String(GATED[key]))
		(e[1] as Row).visible = on
		if e[2] != null:
			(e[2] as Control).visible = on


func switch_of(key: String) -> Switch:
	return _sw[key][0] if _sw.has(key) else null


func row_of(key: String) -> Row:
	return _sw[key][1] if _sw.has(key) else null


static func _word(on: bool) -> String:
	if not Kit.desktop:
		return ""   # a phone's switch says it by itself
	return "On" if on else "Off"


static func _line() -> Control:
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 50)
	var line := ColorRect.new()
	line.color = UI.RAISED
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lm.add_child(line)
	return lm
