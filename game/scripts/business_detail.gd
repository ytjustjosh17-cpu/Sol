class_name BusinessDetail
extends Page
## One company. Under the picture, straight on the page: the income in big
## type, the stage, and condition as one bar with Service. Then two cards:
## units with the expansion, and a list of the upgrade, the company's extra
## and the manager. Partners and Sell come last.
## Wide screens: two columns (picture, status, partners and sell on the left;
## units and the list on the right). The same nodes move between the layouts,
## nothing is rebuilt.

var id := ""
var _scene: Art.Scene
# Summary strip.
var _income: CountLabel
var _stage_l: Label
var _stage_bar: ProgressBar
var _stage_cap: Label
var _badge: CompanyBadge
var _boost_note: Label
# Units.
var _units_title: Label
var _units_card: VBoxContainer
var _units_value: Label
var _slots: GridContainer
var _unit_note: Label
var _model_row: HBoxContainer
var _model_pill: Button
var _buy_row: HBoxContainer
var _buy: Button
var _qty: Button
const INCOME_FS := 36   # the company's income, the page's hero figure (off the scale, named: R19)
const MULTS := [1, 10, 100, 0]   # 0 = Max
const MULT_TEXT := ["×1", "×10", "×100", "Max"]
const MULT_TEXT_PHONE := ["Buy ×1", "Buy ×10", "Buy ×100", "Buy max"]   # a bare "×1" said nothing (a3 H2)
var _mult_i := 0
var _mult := 1
var _hold: Timer
var _held := 0
# Expansion.
var _exp_title: Label
var _exp_body: Label
var _exp_bar: ProgressBar
var _exp_btn: Button
var _exp_eta: Label
# Condition.
var _cond_val: Label
var _cond_cap: Label
var _cond_bar: ProgressBar
var _cond_note: Label
var _service_btn: Button
var _list: VBoxContainer   # the card with the upgrade, the extra and the manager
# Upgrade.
var _up_title: Label
var _up_name: Label
var _up_line: Label
var _up_change: Label
var _up_btn: Button
var _up_note: Label
# Extras (the first six companies).
var _tw_pill: Button
var _tw_note: Label
var _tw_btn: Button
var _night: Switch
var _job_box: VBoxContainer
var _job_sig := ""
var _job_bar: ProgressBar
# The Casino company's house edge: - and + step a draft, Set makes it live.
var _edge_l: Label
var _edge_set: Button
var _edge_draft := -1
# The rest.
var _mgr: Row
var _mgr_sep: Control
var _syn_rows := {}
var _sell_b: Button   # Sell company (phone build)
# Layout: every block in portrait order, and which column it takes sideways.
var _blocks: Array = []        # [node, "left" | "right"]
var _split: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer


func _init(biz_id := "") -> void:
	id = biz_id
	wide = true   # wide screens: two columns across the full width
	super(Game.biz[id]["name"] if Game.biz.has(id) else "Company", true)


func _ready() -> void:
	super()
	Kit.layout_changed.connect(func(_l: bool): _arrange())
	resized.connect(_fit_art)   # the pane or window changed width
	_arrange()


func build() -> void:
	if Kit.desktop:
		_d_build()
		return
	var b := Data.business(id)
	if _title_label != null:
		_blocks.append([_title_label, "left"])
	_scene = Art.Scene.new(b["kind"], 16.0)
	_scene.seed_id = id
	_scene.custom_minimum_size = Vector2(0, 180)
	_add(_scene, "left")
	_build_summary()
	_gap(4, "left")   # 28 px between the status and the cards (sideways it ends the left column)
	_build_units(b)
	_list = _card("right")
	_build_upgrade()
	_build_extras()
	_build_manager()
	_build_rest()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(func():
		if is_visible_in_tree():
			refresh())
	add_child(t)


func _add(n: Control, side: String) -> void:
	body.add_child(n)
	_blocks.append([n, side])


func _card(side: String) -> VBoxContainer:
	var v := card()
	var pc: Control = v.get_parent()
	_blocks.append([pc, side])
	return v


func _arrange() -> void:
	## One column in order, or (wide) left and right columns.
	if _blocks.is_empty():
		return
	var land := Kit.wide
	# A short window (a phone held sideways) gets a lower picture, and the
	# picture never grows wider than Kit.art_max() (centred in spare room).
	var short := Kit.short
	_fit_art()
	if land:
		if _split == null:
			_split = HBoxContainer.new()
			_split.add_theme_constant_override("separation", 16)
			_left = VBoxContainer.new()
			_left.add_theme_constant_override("separation", 12)
			_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_left.size_flags_stretch_ratio = 0.85
			_right = VBoxContainer.new()
			_right.add_theme_constant_override("separation", 12)
			_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_split.add_child(_left)
			_split.add_child(_right)
		if _split.get_parent() == null:
			body.add_child(_split)
		for bl in _blocks:
			var n: Control = bl[0]
			var col: VBoxContainer = _left if bl[1] == "left" else _right
			if n.get_parent() != col:
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				col.add_child(n)
		_scene.custom_minimum_size.y = 150 if short else 180
		if _sell_b != null:
			UI.paint_outline(_sell_b, UI.SUB)   # two columns: a real button, not text floating in the left column
	else:
		for bl in _blocks:
			var n: Control = bl[0]
			if n.get_parent() != body:
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				body.add_child(n)
			body.move_child(n, -1)
		if _split != null and _split.get_parent() != null:
			body.remove_child(_split)
		if _sell_b != null:
			UI.paint(_sell_b, Color(0, 0, 0, 0), UI.SUB)   # one column: the quiet text button (UI.text_btn)
		# A 320 wide phone gets the lower picture too, so the cards start higher.
		_scene.custom_minimum_size.y = 150 if short or Kit.narrow() else 180


func _fit_art() -> void:
	## One column on a wide upright screen: the picture stops at
	## Kit.art_max() and sits in the middle. Two columns: it fills its column.
	if _desk:
		return   # desktop: a banner across the inspector
	var cap := not Kit.wide and Kit.column_width() > Kit.art_max() + 1.0
	_scene.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if cap else Control.SIZE_FILL
	_scene.custom_minimum_size.x = Kit.art_max() if cap else 0.0


# ---- status: income, stage and condition, on the page itself -------------

func _thin_bar(maxv: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = maxv
	bar.step = 0.001
	bar.custom_minimum_size = Vector2(0, 4)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UI.box(UI.TRACK, 2))
	bar.add_theme_stylebox_override("fill", UI.box(UI.TEXT, 2))
	return bar


func _gap(h: int, side: String) -> void:
	## A wider gap between groups (the page puts 12 px between everything).
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, h)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add(g, side)


func _build_summary() -> void:
	## No card: the income in big type with the stage beside it, then
	## condition as one bar with Service at its end.
	var g := VBoxContainer.new()
	g.add_theme_constant_override("separation", 8)
	_add(g, "left")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	g.add_child(h)
	var ir := HBoxContainer.new()
	ir.add_theme_constant_override("separation", 6)
	ir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ir)
	_income = CountLabel.new(Game.money_short)
	_income.add_theme_font_size_override("font_size", INCOME_FS)
	_income.add_theme_font_override("font", UI.DISPLAY)
	_income.caps_money = true   # r6: "£1.34Qa", never "£1.34QA"
	_income.add_theme_color_override("font_color", UI.TEXT)
	ir.add_child(_income)
	var ph := UI.label("/h", UI.FS_BODY, UI.sub())
	ph.size_flags_vertical = Control.SIZE_SHRINK_END
	ir.add_child(ph)
	# Stage, quieter, at the right: "Stage 3 of 10", its bar, the next medal.
	var st := VBoxContainer.new()
	st.add_theme_constant_override("separation", 4)
	st.custom_minimum_size = Vector2(128, 0)
	st.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(st)
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 6)
	st.add_child(sr)
	_stage_l = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	sr.add_child(_stage_l)
	_badge = CompanyBadge.new(18.0)
	_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sr.add_child(_badge)
	_stage_bar = _thin_bar(Data.MAX_STAGE)
	st.add_child(_stage_bar)
	_stage_cap = UI.label("", UI.FS_CAPTION, UI.sub())
	st.add_child(_stage_cap)
	_boost_note = UI.label("", UI.FS_CAPTION, UI.sub())
	g.add_child(_boost_note)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	g.add_child(gap)
	# Condition: one bar, a short line under it, Service at the end.
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 16)
	g.add_child(cr)
	var cl := VBoxContainer.new()
	cl.add_theme_constant_override("separation", 6)
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ca := _tap_area(cl, _condition_info, "ConditionInfo")
	ca.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ca.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cr.add_child(ca)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(ch)
	_cond_val = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	ch.add_child(_cond_val)
	_cond_cap = UI.label("", UI.FS_SECONDARY, UI.sub())
	_cond_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # D3: wraps beside the Service button instead of widening the page
	_cond_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(_cond_cap)
	ch.add_child(_chev())
	_cond_bar = _thin_bar(1.0)
	cl.add_child(_cond_bar)
	_cond_note = UI.label("", UI.FS_CAPTION, UI.sub())
	_cond_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.add_child(_cond_note)
	_service_btn = UI.pill("Service", UI.BG, UI.TEXT, 15, 24)
	_service_btn.custom_minimum_size = Vector2(0, 48)
	_service_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_service_btn.pressed.connect(func():
		if _service_btn.get_meta("blocked", false):
			Motion.shake(_service_btn)
			Kit.toast("Need %s more" % Game.money_short(Game.service_cost(id) - Game.cash))
			return
		var before := Game.condition(id)
		if Game.service(id):
			Kit.haptic("success")
			Kit.toast("Serviced: back to 100%% (was %d%%)" % int(before * 100.0))
			Game.flush_changes()
			refresh())
	Kit.press_fx(_service_btn)
	cr.add_child(_service_btn)


# ---- one fact per block, the rest behind a tap (a3 H2) ------------------------

func _tap_area(content: Control, on_tap: Callable, name_s: String) -> PanelContainer:
	## Wraps a block's text so a tap on it opens a sheet with the details.
	## The block shows one fact; the sheet says the rest. At least 48 tall.
	var w := PanelContainer.new()
	w.name = name_s
	w.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	w.custom_minimum_size.y = 48
	w.add_child(content)
	var b := UI.flat_button()
	b.name = "Tap"
	b.pressed.connect(func():
		Kit.tick()
		on_tap.call())
	w.add_child(b)
	return w


static func _chev() -> Icon:
	## The mark that says "tap for more" (DESIGN: tappable things carry one).
	var c := Icon.new("chevron", UI.sub(), 16.0)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _units_info() -> void:
	if _gone():
		return
	var s: Dictionary = Game.biz[id]
	var units := int(s["units"])
	var cap := Game.capacity(id)
	var inc := Game.biz_income(id)
	var lines: Array = ["%d of %d places filled." % [units, cap]]
	if units < cap:
		var one := BusinessPage.unit_gain(id, 1) - inc
		lines.append("One more adds +%s /h." % Game.money_short(one))
		var n := maxi(_buy_n(), 1)
		if n > 1:
			lines.append("Buying %d: %s" % [n, BusinessPage.change_text(inc, BusinessPage.unit_gain(id, n))])
	var nm := Game.next_milestone(id)
	if not nm.is_empty():
		lines.append("At %d units all of them pay ×%s." % [int(nm[0]), str(nm[1])])
	if Game.blueprint_text(id) != "":
		lines.append(Game.blueprint_text(id))
	Kit.sheet(_units_title.text, "\n".join(lines), [{"text": "Close", "style": "plain"}])


func _expand_info() -> void:
	if _gone():
		return
	if int(Game.biz[id]["stage"]) >= Data.MAX_STAGE:
		Kit.sheet("Fully expanded", "Every stage is built.", [{"text": "Close", "style": "plain"}])
		return
	var lines: Array = ["Adds %d places for units." % Data.UNITS_PER_STAGE]
	if Game.expanding(id):
		lines.append("%s left." % BusinessPage.clk(Game.expansion_left(id)))
	else:
		lines.append("Builds in %s." % _span(Game.expansion_seconds(id)))
		lines.append("+%s /h as soon as it is built." % Game.money_short(_exp_gain.x))
		lines.append("+%s /h once the new places are full." % Game.money_short(_exp_gain.y))
	if Game.blueprint_next(id):
		lines.append(Game.blueprint_text(id))
	Kit.sheet("Stage %d" % (int(Game.biz[id]["stage"]) + 1), "\n".join(lines), [{"text": "Close", "style": "plain"}])


func _upgrade_info() -> void:
	if _gone():
		return
	var nx: Dictionary = Game.biz_up_next(id)
	if nx.is_empty():
		Kit.sheet("Upgrades", "All %d upgrades done." % Data.biz_ups(id).size(), [{"text": "Close", "style": "plain"}])
		return
	var lines: Array = ["Upgrade %d of %d." % [int(nx["index"]) + 1, Data.biz_ups(id).size()]]
	if String(nx["line"]) != "":
		lines.append(String(nx["line"]))
	var inc := Game.biz_income(id)
	if inc > 0.0:
		lines.append(BusinessPage.change_text(inc, Game.biz_income_after_up(id)))
	if not bool(nx["ready"]):
		lines.append("Opens at stage %d." % int(nx["need_stage"]))
	Kit.sheet(String(nx["name"]), "\n".join(lines), [{"text": "Close", "style": "plain"}])


func _condition_info() -> void:
	if _gone():
		return
	var lines: Array = ["Wears %d%% a day." % int(round(Game.wear_per_day(id) * 100.0)),
		"Service resets it to 100%.",
		"Well kept: +%d%% pay after a service, fading to nothing at %d%%." % [int(round(Data.WELL_KEPT * 100.0)), int(round(Data.SERVICE_AT * 100.0))]]
	Kit.sheet("Condition", "\n".join(lines), [{"text": "Close", "style": "plain"}])


# ---- units ------------------------------------------------------------------

func _build_units(b: Dictionary) -> void:
	var uc := _card("right")
	var up := padded(uc, 16, 10)
	_units_card = uc
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 6)
	_units_title = UI.label("Units", UI.FS_BODY, UI.TEXT, true)   # one word everywhere, as goals and buttons say (a3 M14)
	_units_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uh.add_child(_units_title)
	_units_value = UI.label("", UI.FS_BODY)
	uh.add_child(_units_value)
	_slots = GridContainer.new()
	_slots.columns = 10
	_slots.add_theme_constant_override("h_separation", 4)
	_slots.add_theme_constant_override("v_separation", 4)
	# The title and the places are one tap target; its sheet has the numbers.
	uh.add_child(_chev())
	var uv := VBoxContainer.new()
	uv.add_theme_constant_override("separation", 8)
	uv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uv.add_child(uh)
	uv.add_child(_slots)
	up.add_child(_tap_area(uv, _units_info, "UnitsInfo"))
	for i in range(Data.MAX_STAGE * Data.UNITS_PER_STAGE):
		var sq := ColorRect.new()
		sq.custom_minimum_size = Vector2(22, 8)
		sq.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # a full row spans the card, like the bars under it
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slots.add_child(sq)
	_unit_note = UI.label("", UI.FS_CAPTION, UI.sub())
	_unit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	up.add_child(_unit_note)
	# Which model new units are: one drop-down, its sheet shows the numbers.
	_model_row = HBoxContainer.new()
	_model_row.add_theme_constant_override("separation", 8)
	up.add_child(_model_row)
	var ml := UI.label("New units are", UI.FS_SECONDARY, UI.sub())
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_model_row.add_child(ml)
	_model_pill = Kit.drop_pill("Standard")
	UI.paint(_model_pill, UI.RAISED, UI.TEXT, 24)   # on a card: raised, so it reads as a control
	_model_pill.pressed.connect(_on_model)
	Kit.press_fx(_model_pill)
	_model_row.add_child(_model_pill)
	# Buy, with how many beside it (one tap steps ×1 → ×10 → ×100 → Max).
	_buy_row = HBoxContainer.new()
	_buy_row.add_theme_constant_override("separation", 8)
	up.add_child(_buy_row)
	_buy = button("+1", true, _on_buy)
	_buy.set_meta("why", func(): return buy_why_not(id, _buy_n()))
	_buy.custom_minimum_size.y = UI.BTN_PRIMARY_H
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.timeout.connect(_on_hold)
	add_child(_hold)
	_buy.button_down.connect(func():
		_held = 0
		# Holding keeps buying, but only on ×1, and only after a clear hold.
		if _mult == 1:
			_hold.start(0.7))
	_buy.button_up.connect(func(): _hold.stop())
	_buy_row.add_child(_buy)
	_qty = UI.pill(MULT_TEXT_PHONE[0], UI.RAISED, UI.TEXT, 15, 24)
	_qty.custom_minimum_size = Vector2(92, UI.BTN_PRIMARY_H)
	_qty.tooltip_text = "How many to buy"
	_qty.pressed.connect(func():
		Kit.tick()
		_mult_i = (_mult_i + 1) % MULTS.size()
		_mult = MULTS[_mult_i]
		_qty.text = MULT_TEXT_PHONE[_mult_i]
		refresh())
	Kit.press_fx(_qty)
	_buy_row.add_child(_qty)
	_build_expand()


func _on_model() -> void:
	if _gone():
		return
	Kit.tick()
	var cur := Game.model_of(id)
	var std_price := Game.unit_price(id) / float(Data.MODELS[cur][0])
	var opts: Array = []
	var lines: Array = []
	for m in 3:
		var mm: Array = Data.MODELS[m]
		opts.append([m, "%s · %s" % [Game.model_name(id, m), Game.money_short(std_price * float(mm[0]))]])
		lines.append("%s: cost ×%s, pay ×%s, wear %d%% a day" % [Data.MODEL_KEYS[m], _num(float(mm[0])), _num(float(mm[1])), int(round(float(mm[2]) * 100.0))])
	Kit.pick("New units", opts, cur, func(v):
		Game.set_model(id, int(v))
		Game.flush_changes()
		refresh(), "\n".join(lines))


# ---- expansion --------------------------------------------------------------

func _build_expand() -> void:
	## In the units card: filling the units and expanding are one job.
	separator(_units_card)
	var ep := padded(_units_card, 16, 10)
	_exp_title = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_exp_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_exp_body = UI.label("", UI.FS_SECONDARY, UI.sub())
	_exp_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var eh := HBoxContainer.new()
	eh.add_theme_constant_override("separation", 6)
	eh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eh.add_child(_exp_title)
	eh.add_child(_chev())
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 4)
	ev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ev.add_child(eh)
	ev.add_child(_exp_body)
	ep.add_child(_tap_area(ev, _expand_info, "ExpandInfo"))
	_exp_bar = _thin_bar(1.0)
	_exp_bar.custom_minimum_size.y = 6
	ep.add_child(_exp_bar)
	_exp_btn = button("Expand", false, _on_expand)
	_exp_btn.set_meta("why", _expand_why)
	BusinessPage.outline(_exp_btn, UI.TEXT)
	ep.add_child(_exp_btn)
	_exp_eta = UI.label("", UI.FS_CAPTION, UI.sub())
	_exp_eta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ep.add_child(_exp_eta)


# ---- upgrade ----------------------------------------------------------------

func _build_upgrade() -> void:
	## The next named step: name, what it does, and its price at the end.
	var upp := padded(_list, 16, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	upp.add_child(h)
	var tx := VBoxContainer.new()
	tx.add_theme_constant_override("separation", 2)
	tx.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ta := _tap_area(tx, _upgrade_info, "UpgradeInfo")
	ta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ta)
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 6)
	nh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tx.add_child(nh)
	_up_name = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_up_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_up_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(_up_name)
	_up_title = UI.label("", UI.FS_CAPTION, UI.sub())
	_up_title.visible = false   # "Upgrade 1 of 5" is in the sheet: one fact per block
	tx.add_child(_up_title)
	_up_line = UI.label("", UI.FS_CAPTION, UI.sub())
	_up_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.add_child(_up_line)
	_up_change = UI.label("", UI.FS_SECONDARY, UI.TEXT)
	_up_change.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.add_child(_up_change)
	_up_note = UI.label("", UI.FS_CAPTION, UI.sub())
	tx.add_child(_up_note)
	_up_btn = button("", false, _on_upgrade)
	_up_btn.set_meta("why", _upgrade_why)
	_up_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_up_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_up_btn.custom_minimum_size = Vector2(104, 48)
	h.add_child(_up_btn)
	# The chevron at the row's right edge, after the price, as on the Manager
	# row below (beside the name it floated mid-row). A mark only: the name and
	# its lines are the 48 px tap that opens the sheet.
	h.add_child(_chev())


# ---- extras: each early company's own twist ---------------------------------

const RESTOCK_FULL_S := 43200.0   # more than 12 h of bonus left: no restock yet
const EXTRA_TITLE := {"shop": "Product focus", "food": "Where to trade", "factory": "Product",
	"taxi": "Night cars", "shipping": "Contracts", "construction": "Projects", "gaming": "House edge"}


func _build_extras() -> void:
	if not EXTRA_TITLE.has(id):
		return
	var tc := _list
	separator(tc)
	var tp := padded(tc, 16, 6)
	# One shape for every extra: a title on the left, its control on the right,
	# one line under it, and an action or list when there is one.
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	tp.add_child(th)
	var tl := UI.label(String(EXTRA_TITLE[id]), UI.FS_BODY, UI.TEXT, true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(tl)
	if Data.TWISTS.has(id):
		_tw_pill = Kit.drop_pill("Normal")
		UI.paint(_tw_pill, UI.RAISED, UI.TEXT, 24)
		_tw_pill.pressed.connect(_on_twist)
		Kit.press_fx(_tw_pill)
		th.add_child(_tw_pill)
	elif id == Game.GAMING_ID:
		th.add_child(_edge_stepper())
	elif id == "taxi":
		_night = Switch.new(Game.night_on(id))
		_night.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_night.toggled_on.connect(func(on: bool):
			Kit.tick()
			if not Game.set_night(id, on):
				_night.set_on(Game.night_on(id))
				Kit.toast("You can change this again in %s" % BusinessPage.clk(Game.twist_lock_left(id)))
			refresh())
		th.add_child(_night)
	_tw_note = UI.label("", UI.FS_CAPTION, UI.sub())
	_tw_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tp.add_child(_tw_note)
	if id == "shop":
		_tw_btn = button("Restock", false, func():
			var left := Game.restock_left(id)
			if left > RESTOCK_FULL_S:
				Kit.toast("Still stocked for %s" % BusinessPage.clk(left))
				return
			if not Game.restock(id):
				Kit.haptic("error")
				Kit.toast("Need %s to restock" % Game.money_short(Game.restock_cost(id)) if Game.cash < Game.restock_cost(id) else "Can't restock yet")
				return
			Kit.haptic("success")
			Game.flush_changes()
			refresh())
		tp.add_child(_tw_btn)
	if id == Game.GAMING_ID:
		_edge_set = button("Set", false, _on_edge_set)
		tp.add_child(_edge_set)
	if Data.JOBS.has(id):
		_job_box = VBoxContainer.new()
		_job_box.add_theme_constant_override("separation", 0)
		tc.add_child(_job_box)   # in the card, not its padding: rows line up with its text


func _on_twist() -> void:
	if _gone():
		return
	Kit.tick()
	var opts: Array = []
	var lines: Array = []
	for t in Data.TWISTS[id]:
		opts.append([String(t[0]), String(t[1])])
		lines.append("%s: %s." % [String(t[1]), String(t[2])])
	var lock := Game.twist_lock_left(id)
	var head := (("Change once every %s.\n" % (UI.dur(Data.TWIST_LOCK_S) if Kit.desktop else "%d h" % int(Data.TWIST_LOCK_S / 3600.0))) if lock <= 0.0 else "Change again in %s.\n" % BusinessPage.clk(lock))
	Kit.pick(String(EXTRA_TITLE[id]), opts, Game.twist_mode(id), func(v):
		var key := String(v)
		if key == Game.twist_mode(id):
			return
		if not Game.set_twist(id, key):
			Kit.toast("You can change this again in %s" % BusinessPage.clk(Game.twist_lock_left(id)))
		else:
			Kit.haptic("success")
			Game.flush_changes()
		refresh(), head + "\n".join(lines))


func _edge_stepper() -> HBoxContainer:
	## "- 12% +": steps a draft edge by 1%; Set makes it live.
	var h := HBoxContainer.new()
	h.name = "EdgeStepper"
	h.add_theme_constant_override("separation", 4)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var down := Plain.icon_quiet("minus", func(): _edge_step(-1))
	down.name = "EdgeDown"
	h.add_child(down)
	_edge_l = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_edge_l.custom_minimum_size = Vector2(44, 0)   # fits "12%"; a 320 unit page has no room for more
	_edge_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edge_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_edge_l)
	var up := Plain.icon_quiet("plus", func(): _edge_step(1))
	up.name = "EdgeUp"
	h.add_child(up)
	if Kit.desktop:
		for b in [down, up]:
			b.custom_minimum_size = Vector2(32, 32)
	return h


func _edge_step(d: int) -> void:
	if _gone():
		return
	var l := Game.edge_lock_left()
	if l > 0.0:
		Kit.toast("Change again in %s" % BusinessPage.clk(l))
		return
	Kit.tick()
	_edge_draft = clampi((_edge_draft if _edge_draft > 0 else Game.house_edge()) + d, Data.EDGE_MIN, Data.EDGE_MAX)
	refresh()


func _on_edge_set() -> void:
	if _gone():
		return
	if _edge_draft <= 0 or _edge_draft == Game.house_edge():
		return
	if not Game.set_edge(_edge_draft):
		Kit.toast("Change again in %s" % BusinessPage.clk(Game.edge_lock_left()))
		_edge_draft = Game.house_edge()
	else:
		Kit.haptic("success")
		Kit.toast("House edge %d%%" % Game.house_edge())
		Game.flush_changes()
	refresh()


const EDGE_WORDS := "Your share of every bet. A higher share keeps more, but fewer people play."


func _refresh_edge() -> void:
	## The edge, visitors an hour, and the lock. Never a hint of the best edge.
	var cur := Game.house_edge()
	var l := Game.edge_lock_left()
	if _edge_draft <= 0 or l > 0.0:
		_edge_draft = cur
	_edge_l.text = "%d%%" % _edge_draft
	var pending := _edge_draft != cur
	_edge_set.visible = pending
	_edge_set.text = "Set %d%%" % _edge_draft
	var lines: Array = ["%s visitors an hour" % Game.group(int(round(Game.house_visitors())))]
	if pending:
		lines = ["Now %d%%" % cur]
	elif l > 0.0:
		lines.append("Change again in %s" % BusinessPage.clk(l))
	elif Game.house_level() < Game.house_target() - 0.005:
		lines.append("More coming back")
	# What it is, in plain words (testers couldn't tell), then the figures.
	_tw_note.text = EDGE_WORDS + "\n" + " · ".join(lines)
	# How the last edit went, once the game can say (W2): "12% earned more".
	var hc := Game.house_compare()
	if bool(hc["ready"]):
		_tw_note.text += "\n%d%% earned %s" % [int(hc["edge"]), String(hc["word"])]
	_tw_note.visible = true


# ---- manager, partners, sell ------------------------------------------------

func _build_manager() -> void:
	## Manager: expands for you when full, for a cut of the income.
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	_list.add_child(m)
	var line := ColorRect.new()
	line.color = UI.RAISED
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(line)
	_mgr_sep = m
	_mgr = Row.new("profile")
	HeadOfficePage.wrap_row(_mgr)   # "Expands for you · Takes 10%" wraps, never "..."
	_mgr.pressed.connect(_on_hire)
	_list.add_child(_mgr)


func _build_rest() -> void:
	# Partners: another company you own can boost this one.
	var syns := Game.synergies_for(id)
	if not syns.is_empty():
		_gap(4, "right")   # portrait: 28 px before Partners; sideways it ends the right column
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		_add(box, "left")
		box.add_child(UI.label("Partners", UI.FS_BODY, UI.TEXT, true))   # a tap explains: the sheet says "until you rebirth"
		var sc := card(box)
		for i in range(syns.size()):
			if i > 0:
				separator(sc, 50)
			var sy: Array = syns[i]
			var r := Row.new("", String(Data.business(sy[2])["kind"]), false)   # the partner company's picture
			(r.lead as Art.Scene).muted = true
			# "Needs stage 3 · Port Ellis Freight" takes a second line rather than "...".
			r.sub_l.clip_text = false
			r.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			r.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			(r.lead as Art.Scene).seed_id = String(sy[2])
			var sid: String = sy[0]
			r.pressed.connect(func(): _on_synergy(sid, r))
			sc.add_child(r)
			_syn_rows[sid] = r
	# Sell the whole company: a quiet text button at the very bottom (it asks first).
	var sell := UI.text_btn("Sell company")
	sell.pressed.connect(_on_sell)
	Kit.press_fx(sell)
	_add(sell, "left")
	_sell_b = sell


# ---- refresh ----------------------------------------------------------------

func _gone() -> bool:
	## The company was sold, or an older game without it put back, while this
	## page was open: nothing here can be read or pressed, so the page closes.
	## (A press on it stopped with a script error, 1.12.18.)
	if Game.biz.has(id):
		return false
	if is_inside_tree() and not is_queued_for_deletion():
		pop_page.emit.call_deferred()   # (only the page on top closes)
	return true


func refresh() -> void:
	if _stage_l == null or _gone():
		return
	var b := Data.business(id)
	var s: Dictionary = Game.biz[id]
	var stage := int(s["stage"])
	var units := int(s["units"])
	var cap := Game.capacity(id)
	var full := units >= cap
	_pick = _pick_kind()
	# Summary.
	_income.set_value(Game.biz_income(id))
	_stage_l.text = "Stage %d of %d" % [stage, Data.MAX_STAGE]
	_badge.set_stage(stage)
	_stage_bar.value = stage
	var nt := CompanyBadge.tier_for(stage) + 1
	if nt < CompanyBadge.STAGES.size():
		_stage_cap.text = "Badge at stage %d" % int(CompanyBadge.STAGES[nt])   # the next medal on the picture
	else:
		_stage_cap.text = "Gold badge"
	_scene.lit = 1 + stage / 4
	var notes: Array = []
	if Game.merger_mult(id) > 1.0:
		notes.append("Merger ×%.1f" % Game.merger_mult(id))
	if Game.ibost_active():
		notes.append("×2 income on")
	var po := Game.next_payout(id)   # p1 M2: an order deal waiting to pay
	if not po.is_empty():
		notes.append("Order pays %s in %s" % [Game.money_short(float(po["amount"])), UI.dur(maxf(60.0, float(po["left"])))])
	_boost_note.text = " · ".join(notes)
	_boost_note.visible = not notes.is_empty()
	_refresh_units(b, units, cap, full)
	_refresh_expand(b, stage, units, cap, full)
	_refresh_condition()
	if _desk:
		_d_refresh_upgrade()
	else:
		_refresh_upgrade()
	_refresh_extras()
	_refresh_manager(stage)
	_refresh_synergies()
	if _desk:
		_d_refresh_stats()


func _refresh_units(_b: Dictionary, units: int, cap: int, full: bool) -> void:
	_units_value.text = ("%d / %d · Full" % [units, cap]) if full else ("%d / %d" % [units, cap])
	for i in range(_slots.get_child_count() if _slots != null else 0):
		var sq: ColorRect = _slots.get_child(i)
		# The first row always keeps its ten places, so a square is the same
		# width at every stage (the unused ones are just empty).
		sq.visible = i < maxi(cap, _slots.columns)
		sq.color = (UI.TEXT if i < units else UI.TRACK) if i < cap else Color(UI.TRACK, 0.0)   # red stays for the sun
	if _d_units_bar != null:
		_d_units_bar.set_units(units, cap)
	var nm := Game.next_milestone(id)
	var mile_txt := "" if nm.is_empty() else "×%s at %d" % [str(nm[1]), int(nm[0])]
	_model_pill.text = Game.model_name(id, Game.model_of(id)) + "  " + UI.DROP
	_model_row.visible = not full
	_buy_row.visible = not full
	if full:
		# Full is the wall early on: say the way past it.
		var can_grow := int(Game.biz[id]["stage"]) < Data.MAX_STAGE and not Game.expanding(id)
		# The expansion sits right under it, so a full company says nothing more.
		_unit_note.visible = not can_grow and mile_txt != ""
		_unit_note.text = "Income " + mile_txt
		return
	_unit_note.visible = true
	var n := _buy_n()
	var shown := maxi(n, 1)
	# What this buy does to the company's income (milestones included).
	var inc_before := Game.biz_income(id)
	if not _desk:
		# Phone: one fact, what this buy adds; the sheet behind the title has the rest.
		var gain := BusinessPage.unit_gain(id, shown) - inc_before
		var bc := Game.bulk_cost(id, shown)
		_unit_note.text = "Adds +%s /h" % Game.money_short(gain) + (BusinessPage.unit_back_text(id) if shown == 1 else BusinessPage.back_text(bc, gain))
		if Game.cash < bc:
			# A greyed +1 says why (a3 M16): when you can afford it.
			# The wait sits inside the price ("+1 · £1.73M · in 3 h"); no wait to give: say what is missing.
			if PriceChip.short_eta(bc) == "":
				_unit_note.text += " · need %s more" % Game.money_short(bc - Game.cash)
	elif inc_before > 0.0:
		_unit_note.text = BusinessPage.change_text(inc_before, BusinessPage.unit_gain(id, shown)) + ("" if mile_txt == "" else " · " + mile_txt)
	else:
		_unit_note.text = ("+%s/h each" if _desk else "+%s /h each") % Game.money_short(Game.biz_income(id) / float(maxi(1, units))) + ("" if mile_txt == "" else " · " + mile_txt)
	var cost := Game.bulk_cost(id, shown)
	_buy.text = "+%d · %s" % [shown, Game.money_short(cost)]
	if not _desk and Game.cash < cost:
		_buy.text = "+%d · %s" % [shown, PriceChip.wait_text(Game.money_short(cost), cost)]
		if Kit.column_width() < 300.0:
			# A narrow column (Extra text on a 320 phone): the wait takes a second
			# line, or the buy row grew the card wider than the screen.
			_buy.text = _buy.text.replace(" · in ", "\nin ")
	if _desk:
		PriceChip.paint(_buy, PriceChip.state(n > 0 and Game.cash >= cost))   # the summary holds the pale one
	else:
		# The phone's main button keeps its 52 px shape; it is filled only
		# while a unit is this company's best buy (PriceChip: a fill means
		# "best next buy"), outlined when something else is.
		Page.set_enabled(_buy, n > 0 and Game.cash >= cost, _pick == "unit" or _pick == "")


func _pick_kind() -> String:
	## PriceChip (1.6): the one filled control on a company page is its best
	## buy you can pay for now, by payback, from the game's own Smart spend
	## options ("unit", "expand" or "step"); "" when none is in reach. A
	## computer keeps its pale button in the summary, so it has no pick here.
	if _desk:
		return ""
	var best: Array = []
	for o in Game.smart_biz_opts(id, Game.cash):
		if best.is_empty() or float(o[0]) < float(best[0]):
			best = o
	return "" if best.is_empty() else String(best[1])


func _refresh_expand(_b: Dictionary, stage: int, _units: int, _cap: int, full: bool) -> void:
	if stage >= Data.MAX_STAGE:
		_exp_title.text = "Fully expanded"
		for n in [_exp_body, _exp_bar, _exp_btn, _exp_eta]:
			n.visible = false
		return
	if Game.expanding(id):
		var total := Game.expansion_total(id)
		var left := Game.expansion_left(id)
		_exp_title.text = "Expanding to stage %d" % (stage + 1)
		_exp_body.visible = true
		_exp_body.text = BusinessPage.clk(left) + " left"
		_exp_bar.visible = true
		_exp_bar.max_value = total
		_exp_bar.value = total - left
		_exp_btn.visible = false
		_exp_eta.visible = false
		return
	_exp_title.text = "Stage %d · Builds in %s" % [stage + 1, _span(Game.expansion_seconds(id))]
	_exp_body.visible = true
	# What it is worth: the stage lift now, and with the new units filled too.
	var now_gain := Game.expand_gain(id)
	var full_gain := Game.expand_gain(id, true)
	_exp_gain = Vector2(now_gain, full_gain)
	_exp_body.text = ("+%s/h now · +%s/h when full" % [Game.money_short(now_gain), Game.money_short(full_gain)]) if _desk else ("Adds +%s /h" % Game.money_short(now_gain) + BusinessPage.back_text(Game.expansion_cost(id), now_gain))   # phone: "when full" is in the sheet
	if Game.blueprint_next(id):
		_exp_body.text += " · %d%% off" % int(round((1.0 - Data.BLUEPRINT_X) * 100.0))   # built in an earlier run (the sheet says so)
	_exp_bar.visible = false
	_exp_btn.visible = true
	var cost := Game.expansion_cost(id)
	_exp_btn.text = "Expand · " + Game.money_short(cost)
	var wait := BusinessPage.eta(cost)
	_exp_eta.visible = _desk and Game.cash < cost and wait != ""   # the phone puts the wait inside the price
	_exp_eta.text = "Afford in " + wait
	if not _desk and Game.cash < cost:
		_exp_btn.text = "Expand · " + PriceChip.wait_text(Game.money_short(cost), cost)
	# The main action only while units are full; otherwise +1 is the main one.
	_exp_btn.custom_minimum_size.y = UI.BTN_PRIMARY_H if full else UI.BTN_H
	if _desk:
		_exp_btn.custom_minimum_size.y = Kit.ctrl_h()   # the summary's next step is the main one
		# When that next step is this Expand, it is the one button for it
		# (a4 #14: not the summary, this card and the table row all at once).
		if _d_main != null and String(BusinessPage.next_buy(id)["what"]) == "expand":
			_exp_btn.visible = false
	if full and not _desk:
		Page.set_enabled(_exp_btn, Game.can_expand(id), _pick == "expand" or _pick == "")
	else:
		PriceChip.paint(_exp_btn, PriceChip.state(Game.can_expand(id)))


func _refresh_condition() -> void:
	var c := Game.condition(id)
	var bonus := int(round(Data.WELL_KEPT * Game.well_kept(id) * 100.0))
	_cond_val.text = "%d%%" % int(round(c * 100.0))
	if _desk:   # the same look as Business's Condition column: amber once no bonus is left
		_cond_val.add_theme_color_override("font_color", UI.WARN if BusinessPage.cond_worn(c) else UI.TEXT)
	_cond_bar.value = c
	# Bright while it earns a bonus, quiet when it doesn't (never red).
	_cond_bar.add_theme_stylebox_override("fill", UI.box(UI.TEXT if bonus > 0 else UI.sub(), 2))
	_cond_cap.text = ("condition · Well kept +%d%%" % bonus) if bonus > 0 else "condition"
	var line1 := "Wears %d%% a day" % int(round(Game.wear_per_day(id) * 100.0))
	if bonus <= 0 and _desk:
		line1 += " · Service: Well kept +%d%%" % int(round(Data.WELL_KEPT * 100.0))   # phone: in the sheet behind it
	_cond_note.text = line1
	var cost := Game.service_cost(id)
	_service_btn.visible = c < 0.995
	# A narrow column (Extra text on a 320 phone): two short lines, so the row
	# never grows wider than the page.
	_service_btn.text = "Service" + ("\n" if not _desk and Kit.column_width() < 300.0 else " · ") + Game.money_short(cost)
	if not _desk:
		_service_btn.custom_minimum_size.y = 60 if "\n" in _service_btn.text else 48
	PriceChip.paint(_service_btn, PriceChip.state(Game.cash >= cost))


func _refresh_upgrade() -> void:
	## The next named step: what it does to income, its price, or when it opens.
	var steps := Data.biz_ups(id).size()
	var nx: Dictionary = Game.biz_up_next(id)
	if nx.is_empty():
		_up_title.text = "Upgrades"
		_up_name.text = "All %d upgrades done" % steps
		for n in [_up_title, _up_line, _up_change, _up_btn, _up_note]:
			n.visible = false
		return
	_up_title.text = "Upgrade %d of %d" % [int(nx["index"]) + 1, steps]
	_up_name.text = String(nx["name"])
	_up_line.text = String(nx["line"])
	_up_line.visible = false   # flavour only: the income change below says what it does
	var inc := Game.biz_income(id)
	_up_change.visible = inc > 0.0
	var cost := float(nx["cost"])
	var up_gain := Game.biz_income_after_up(id) - inc
	var back := BusinessPage.back_text(cost, up_gain)
	if not _desk:
		back = back.replace(" · ", "\n")   # its own line: beside the price it left a lone "d" on the next
	_up_change.text = "+%s /h" % Game.money_short(up_gain) + back   # before and after are in its sheet
	_up_btn.visible = true
	_up_btn.text = Game.money_short(cost)
	var ready := bool(nx["ready"])
	# Only say something when it can't be bought yet (say less); the wait
	# for the money sits in the chip itself ("£64.8K · 2 h").
	_up_note.text = "" if ready else "Opens at stage %d" % int(nx["need_stage"])
	_up_note.visible = _up_note.text != ""
	if ready and Game.cash < cost:
		# The wait goes on the line under the name, so the chip stays short
		# and the name keeps one line on a phone ("Route planner").
		var eta := PriceChip.short_eta(cost)
		if eta != "":
			_up_note.text = "Can buy in " + eta
			_up_note.visible = true
	PriceChip.paint(_up_btn, PriceChip.state(ready and Game.cash >= cost, _pick == "step"))


func _refresh_extras() -> void:
	if _tw_note == null:
		return
	if _edge_l != null:
		_refresh_edge()
	if _tw_pill != null:
		var mode := Game.twist_mode(id)
		for t in Data.TWISTS[id]:
			if String(t[0]) == mode:
				_tw_pill.text = String(t[1]) + "  " + UI.DROP
				# Normal needs no note ("Normal pay." only repeated the pill); the lock wait still shows.
				_tw_note.text = (String(t[2]) + "." + _lock_text()) if mode != "auto" else _lock_text().strip_edges()
				_tw_note.visible = _tw_note.text != ""
	if _night != null:
		if _night.on != Game.night_on(id):
			_night.set_on(Game.night_on(id))
		var np := int(round((Data.NIGHT_MULT - 1.0) * Data.TWIST_BOOST * 100.0))
		_tw_note.text = ("+%d%% %s to %s. Wears faster, expands slower." % [np, _clock_word(Data.NIGHT_FROM), _clock_word(Data.NIGHT_TO)]) + _lock_text()
	if _tw_btn != null:
		var gadgets := Game.twist_mode(id) == "gadgets"
		_tw_btn.visible = gadgets
		var left := Game.restock_left(id)
		var stocked := left > RESTOCK_FULL_S
		# Price on the button whenever a tap would buy; quiet while still stocked.
		_tw_btn.text = ("Stocked for %s" % BusinessPage.clk(left)) if stocked else ("Restock · " + Game.money_short(Game.restock_cost(id)))
		PriceChip.paint(_tw_btn, PriceChip.state(not stocked and Game.cash >= Game.restock_cost(id)), false)   # a tap explains why not
		if gadgets:
			if left > 0.0 and not stocked:   # stocked: the button already says how long
				_tw_note.text = "Bonus %s left." % BusinessPage.clk(left) + _lock_text()
			# else: the gadgets line from Data (set above) says what a restock pays
	if _job_box != null:
		_refresh_jobs()


func _refresh_manager(stage: int) -> void:
	var cut := int(round(Game.manager_cut() * 100.0))
	# A fully expanded company has nothing left for a manager to do.
	_mgr.visible = stage < Data.MAX_STAGE
	_mgr_sep.visible = _mgr.visible
	if Game.has_manager(id):
		# A computer's panel is already called Manager: its row says the state.
		_mgr.set_texts("Hired" if _desk else "Manager", ("Expands for you · Takes %d%%" % cut) if Game.manager_on(id) else "", "On" if Game.manager_on(id) else "Off")
		if not _mgr.has_meta("hired"):
			_mgr.set_meta("hired", true)
			_mgr.set_lead(Icon.new("check", UI.TEXT, 22.0))
	else:
		var sub := ("Expands for you · Takes %d%%" % cut) if cut > 0 else "Expands for you, free"
		_mgr.set_texts("Hire a manager" if _desk else "Manager", sub, Game.money_short(Game.manager_cost(id)))
		_mgr.value_l.add_theme_color_override("font_color", UI.TEXT)


func _lock_text() -> String:
	if not _desk:
		return ""   # phone: one fact; the pick sheet and a tap say when it can change
	var l := Game.twist_lock_left(id)
	return (" Change again in %s." % BusinessPage.clk(l)) if l > 0.0 else ""


static func _clock_word(h: float) -> String:
	## An hour of the day as players say it: 20.0 -> "8pm", 6.0 -> "6am", 12.0 -> "12pm".
	var hh := int(h) % 24
	var twelve := 12 if hh % 12 == 0 else hh % 12
	return "%d%s" % [twelve, "am" if hh < 12 else "pm"]


static func _num(v: float) -> String:
	return str(snappedf(v, 0.01)).trim_suffix(".0")


func _refresh_jobs() -> void:
	var j := Game.job(id)
	var offers: Array = Game.job_offers(id)
	_tw_note.text = ""   # the rows say it all; the confirm says where the pay goes
	_tw_note.visible = false
	if not j.is_empty() and _job_bar != null and is_instance_valid(_job_bar):
		var tot := maxf(1.0, float(j["ends"]) - float(j["start"]))
		_job_bar.value = clampf(1.0 - Game.job_left(id) / tot, 0.0, 1.0)
	var sig := str(j.get("n", -1)) + ":" + JSON.stringify(offers)
	if not j.is_empty():
		sig = "job:" + str(j.get("n", 0)) + ":" + str(int(Game.job_left(id) / 30.0))
	if sig == _job_sig:
		if j.is_empty():   # r7: the pay moves as you buy: the rows show what a start pays now
			for i in mini(offers.size(), _job_box.get_child_count()):
				var jr := _job_box.get_child(i) as Row
				if jr != null and jr.value_l != null:
					jr.value_l.text = "+" + Game.money_short(Game.job_pay(id, offers[i]))
		return
	_job_sig = sig
	for ch in _job_box.get_children():
		ch.queue_free()
	_job_bar = null
	if not j.is_empty():
		var r := Row.new("", "", false)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var parts := String(j["name"]).split(" · ")
		r.set_texts(parts[0], (parts[1] + " · " if parts.size() > 1 else "") + "%s left" % BusinessPage.clk(Game.job_left(id)), "+" + Game.money_short(float(j["pay"])))
		_job_box.add_child(r)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 16)
		m.add_theme_constant_override("margin_bottom", 14)
		_job_box.add_child(m)
		_job_bar = _thin_bar(1.0)
		var tot2 := maxf(1.0, float(j["ends"]) - float(j["start"]))
		_job_bar.value = clampf(1.0 - Game.job_left(id) / tot2, 0.0, 1.0)
		m.add_child(_job_bar)
		return
	for i in range(offers.size()):
		var o: Dictionary = offers[i]
		var r2 := Row.new("", "", true)
		var nparts := String(o["name"]).split(" · ")
		var what := (nparts[1] + " · ") if nparts.size() > 1 else ""
		r2.set_texts(nparts[0], ("%s%s" % [what, UI.dur(float(o["h"]) * 3600.0)]) if Kit.desktop else ("%s%d h" % [what, int(o["h"])]), "+" + Game.money_short(Game.job_pay(id, o)))
		r2.value_l.add_theme_color_override("font_color", UI.TEXT)
		r2.value_l.add_theme_font_override("font", UI.SEMI)
		var idx := i
		r2.pressed.connect(func(): _on_job(idx))
		_job_box.add_child(r2)


func _on_job(idx: int) -> void:
	if _gone():
		return
	## The row's chevron opens a short confirm: a job holds the company for
	## hours, so a stray tap (or a double tap) can't start the wrong one.
	Kit.tick()
	var offers: Array = Game.job_offers(id)
	if not Game.job(id).is_empty() or idx >= offers.size():
		return
	var o: Dictionary = offers[idx]
	var nparts := String(o["name"]).split(" · ")
	var what := (nparts[1] + " · ") if nparts.size() > 1 else ""
	Kit.sheet("Start %s?" % nparts[0], "%s%s · +%s\nPay goes to To claim." % [what, UI.dur(float(o["h"]) * 3600.0) if Kit.desktop else "%d h" % int(o["h"]), Game.money_short(Game.job_pay(id, o))], [
		{"text": "Start", "style": "primary", "call": func():
			var now_offers: Array = Game.job_offers(id)
			if idx >= now_offers.size() or now_offers[idx] != o:
				# The offers changed while the card was open (r11: the same cargo
				# can come again at another pay, so the name alone won't do).
				Kit.haptic("error")
				Kit.toast("Those jobs have changed. Nothing was started.")
				return
			if Game.start_job(id, idx):
				Kit.haptic("success")
				_job_sig = ""
				Game.flush_changes()
				refresh()},
		{"text": "Not now", "style": "plain"},
	])


# ---- actions ----------------------------------------------------------------

func _expand_why() -> String:
	if Game.expanding(id) or int(Game.biz[id]["stage"]) >= Data.MAX_STAGE:
		return "Already expanding" if Game.expanding(id) else "Fully expanded"
	var cost := Game.expansion_cost(id)
	return ("Need %s more" % Game.money_short(cost - Game.cash)) if Game.cash < cost else "Can't expand right now"


func _upgrade_why() -> String:
	var nx: Dictionary = Game.biz_up_next(id)
	if nx.is_empty():
		return "Every upgrade bought"
	if not bool(nx["ready"]):
		return "Opens at stage %d" % int(nx["need_stage"])
	return "Need %s more" % Game.money_short(maxf(0.0, float(nx["cost"]) - Game.cash))


func _on_upgrade() -> void:
	if _gone():
		return
	var nx: Dictionary = Game.biz_up_next(id)
	if nx.is_empty():
		return
	# A fast double tap buys this upgrade only, not the next one unseen.
	if not BusinessPage.once(_up_btn):
		return
	if not bool(nx["ready"]):
		Kit.toast("Opens at stage %d" % int(nx["need_stage"]))
		return
	if Game.buy_biz_up(id):
		Kit.haptic("success")
		Motion.pop(_up_name, 1.06)
		Kit.toast("%s · Upgrade %d of %d" % [String(nx["name"]), Game.biz_up_level(id), Data.biz_ups(id).size()], true)
		Game.flush_changes()
		refresh()   # the next step and its price show at once
	else:
		Motion.shake(_up_btn)
		Kit.toast("Need %s more" % Game.money_short(float(nx["cost"]) - Game.cash))


static func _span(sec: float) -> String:
	## Short length of time: "4 h", "45 min", "2 h 30 min" (a computer: UI.dur).
	if Kit.desktop:
		return UI.dur(sec)
	var m := int(round(sec / 60.0))
	if m < 60:
		return "%d min" % m
	if m % 60 == 0:
		return "%d h" % (m / 60)
	return "%d h %d min" % [m / 60, m % 60]


func _manager_text() -> String:
	var cut := int(round(Game.manager_cut() * 100.0))
	var t := "Expands for you, even while away."
	# A phone's sheet keeps each line to one line at 320 ("of income" is clear from the row).
	var take := "\nTakes %d%% of income until fully expanded." if Kit.desktop else "\nTakes %d%% until fully expanded."
	t += (take % cut) if cut > 0 else "\nFree (Loyal staff)."
	return t


func _on_sell() -> void:
	if _gone():
		return
	Kit.tick()
	if Game.expanding(id):
		Kit.toast("Wait for the expansion to finish")
		return
	var p := Game.sell_price(id)
	var jp := Game.sell_job_pay(id)
	var more := "" if Game.job(id).is_empty() else "\nThe job stops and pays %s for the time done." % Game.money_short(jp)
	for sy in Game.synergies_from(id):
		more += "\n%s stops boosting %s." % [String(sy[0]), String(sy[1])]
	Kit.sheet("Sell %s?" % String(Game.biz[id]["name"]), "You get back %d%% of what you put in. Units, stage and manager go.%s" % [int(round(p / maxf(1.0, float(Game.biz[id]["invested"])) * 100.0)), more], [
		{"text": "Not now", "style": "plain"},
		{"text": "Sell · " + Game.money_short(p + jp), "style": "secondary", "call": func():
			var got := Game.sell_business(id)
			if got > 0.0:
				Kit.haptic("success")
				Kit.toast("Sold · +" + Game.money_short(got), true)
				Game.flush_changes()
				pop_page.emit()
			elif Game.expanding(id):
				Kit.toast("Wait for the expansion to finish")},   # a manager started one while this was open
	])


func _on_hire() -> void:
	if _gone():
		return
	Kit.tick()
	if Game.has_manager(id):
		var on := Game.manager_on(id)
		Kit.sheet("Manager", _manager_text() + ("" if on else "\nOff now."), [
			{"text": "Switch off" if on else "Switch on", "style": "primary", "call": func():
				Game.set_manager_on(id, not on)
				Kit.toast("Manager " + ("off" if on else "on"))
				Game.flush_changes()
				refresh()},
			{"text": "Close", "style": "plain"},
		])
		return
	var mc := Game.manager_cost(id)
	Kit.sheet("Hire a manager?", _manager_text(), [
		{"text": "Hire · " + Game.money_short(mc), "style": "primary", "call": func(): _hire_now(mc)},
		{"text": "Not now", "style": "plain"},
	])


func _hire_now(said: float) -> void:
	if _gone():
		return
	var mc := Game.manager_cost(id)
	if not Game.has_manager(id) and mc > said * 1.001:   # an expansion finished with the sheet open
		Kit.toast("The company grew: a manager is now %s" % Game.money_short(mc))
		return
	if Game.hire_manager(id):
		Kit.haptic("success")
		Kit.toast("Manager hired", true)
		Game.flush_changes()
	else:
		Kit.toast("Need %s more" % Game.money_short(Game.manager_cost(id) - Game.cash))
		Motion.shake(_mgr)


func _refresh_synergies() -> void:
	for sid in _syn_rows.keys():
		var sy := Data.synergy(sid)
		var r: Row = _syn_rows[sid]
		var src_name: String = Game.biz[sy[2]]["name"] if Game.owns(sy[2]) else String(Data.business(sy[2])["name"])
		var pct := "+%d%% income" % int(round((float(sy[5]) - 1.0) * 100.0))
		var price := Game.money_short(float(sy[6]))
		if Game.synergies.has(sid):
			var off := not Game.owns(sy[2])   # r8: its company was sold: it waits for it
			r.set_texts(sy[1], pct if not off else "Needs %s" % src_name)
			BusinessPage.plain_value(r, "Owned" if not off else "Off")
		elif not Game.synergy_ready(sid):
			# The stage first; a narrow row wraps the name to a second line.
			r.set_texts(sy[1], "Needs stage %d · %s" % [int(sy[3]), src_name])
			BusinessPage.plain_value(r, price)
		else:
			r.set_texts(sy[1], pct)
			PriceChip.row(r, price, PriceChip.state(Game.cash >= float(sy[6])))
		# The row is a button that doesn't grow with its text: room for a
		# second line under the name when the line wraps (a narrow column).
		var more := maxi(0, r.sub_l.get_line_count() - 1) * r.sub_l.get_line_height()
		if r.custom_minimum_size.y != 60.0 + float(more):
			r.custom_minimum_size.y = 60.0 + float(more)


func _on_synergy(sid: String, r: Row) -> void:
	if _gone():
		return
	## Tapping opens a short confirm, so a scroll that lands on a row can't spend.
	Kit.tick()
	if Game.synergies.has(sid):
		return
	var sy := Data.synergy(sid)
	var src_name: String = Game.biz[sy[2]]["name"] if Game.owns(sy[2]) else String(Data.business(sy[2])["name"])
	var pct := int(round((float(sy[5]) - 1.0) * 100.0))
	if not Game.synergy_ready(sid):
		Kit.sheet(sy[1], "Needs %s at stage %d.\n%s income +%d%%." % [src_name, int(sy[3]), Game.biz[id]["name"], pct], [{"text": "OK", "style": "plain"}])
		return
	var cost := float(sy[6])
	var can := Game.cash >= cost
	Kit.sheet(sy[1], "%s income +%d%% until you rebirth." % [Game.biz[id]["name"], pct], [
		{"text": ("Buy · " + Game.money_short(cost)) if can else "Need %s more" % Game.money_short(cost - Game.cash), "style": "primary", "disabled": not can, "call": func():
			if Game.buy_synergy(sid):
				Kit.haptic("success")
				Motion.pop(r, 1.04)
				Kit.toast("%s income +%d%%" % [Game.biz[id]["name"], pct], true)
				Game.flush_changes()},
		{"text": "Close", "style": "plain"},
	])


func _milestone_check(before: float) -> void:
	## A milestone just reached: a burst, a sound and a short note.
	if Game.milestone_mult(id) <= before + 0.0001:
		return
	var b := Data.business(id)
	Kit.sound("fanfare")
	Kit.haptic("success")
	Kit.toast("%d %s! Income ×%s" % [int(Game.biz[id]["units"]), b.get("units", "units"), str(snappedf(Game.milestone_mult(id) / before, 0.01))], true)
	if not Motion.reduced():
		var at: Control = _d_main if _desk and not _units_value.is_visible_in_tree() else _units_value   # the Grow tab may be hidden
		add_child(Confetti.new(at.global_position - global_position + Vector2(20, 0), 50))


func _buy_n() -> int:
	## Units the buy button gets right now, for the chosen ×1/×10/×100/Max.
	return Game.bulk_count(id, _mult)


func _on_hold() -> void:
	if _gone():
		return
	if not _buy.is_pressed() or Kit.dragged:
		return
	var hm0 := Game.milestone_mult(id)
	if Game.buy_units(id, _buy_n()) > 0:
		BusinessPage.unit_bought(id)
		_milestone_check(hm0)
		_held += 1
		Kit.haptic("selection")
		Motion.pop(_units_value, 1.08)
		Game.flush_changes()
		_hold.start(maxf(0.06, 0.18 - 0.012 * _held))


func _on_buy() -> void:
	if _gone():
		return
	if _held > 0:
		_held = 0  # the hold already bought; releasing shouldn't buy one more
		return
	var want := _buy_n()
	var m0 := Game.milestone_mult(id)
	var got := Game.buy_units(id, want)
	if got > 0:
		BusinessPage.unit_bought(id)
		if Game.milestone_mult(id) <= m0 + 0.0001:
			Kit.sound("buy")   # a milestone plays its fanfare instead
		_milestone_check(m0)
		Kit.haptic("light" if got == 1 else "success")
		Motion.pop(_units_value, 1.15)
		if got > 1:
			Kit.toast("Bought %d" % got, true)
		Game.flush_changes()
	else:
		# Never just a shake: with Less motion, sound and Buzz off it said nothing (a3 M16).
		Motion.shake(_buy)
		Kit.toast(buy_why_not(id, want))


static func buy_why_not(bid: String, want: int) -> String:
	## Why +N bought nothing, in a few words.
	var s: Dictionary = Game.biz[bid]
	if int(s["units"]) >= Game.capacity(bid):
		return "Full: expand for more room"
	var n := maxi(1, mini(want if want > 0 else 1, Game.capacity(bid) - int(s["units"])))
	var cost := Game.bulk_cost(bid, n)
	if Game.cash < cost:
		return "Need %s more" % Game.money_short(cost - Game.cash)
	return "Can't buy right now"


func _on_expand() -> void:
	if _gone():
		return
	if BusinessPage.unit_just_bought(id):
		return   # r7: a double tap on the last unit's Buy: Expand has just moved there
	if Game.start_expansion(id):
		Kit.haptic("success")
		Motion.pop(_exp_title, 1.06)
		Game.flush_changes()
		refresh()   # the button goes at once, so a second tap finds nothing
	else:
		Motion.shake(_exp_btn)
		Kit.toast(_expand_why())   # never a silent tap (1.12.x)


# ---- desktop (Kit.desktop) ----------------------------------------------------
# The company in the inspector, calm: the picture, then one summary (income
# an hour, the stage track and the single best next step as the one pale
# button), then the groups one under another, each under its own heading
# with where it stands: Grow (units and the expansion), Improve (upgrades,
# condition and the manager) and Extras (the company's own twist and
# partners, when it has any). 1.9: they were tabs, one at a time, which left
# the lower half of the inspector empty; now the upgrades fill it and the
# page scrolls when it runs long. Sell sits quietly at the foot. Every group is built once and only shown or hidden,
# so refresh() fills the same fields as on a phone; tooltips carry the maths.
# Wide (opened over the whole section, from Bank): the summary stands beside
# the groups.

const D_GROUPS := ["Grow", "Improve", "Extras"]
const D_SPLIT_AT := 900.0   # page width from which the summary stands beside the groups

var _desk := false
var _pick := ""   # this page's one best buy (see _pick_kind)
var _d_into: VBoxContainer          # where the _d_build_* helpers add their panels
var _d_qty: Array = []              # the ×1 / ×10 / ×100 / Max buttons
var _d_up_panel: DeskPanel
var _d_up_table: DeskTable
var _d_extra_panel: DeskPanel
var _d_mgr_panel: DeskPanel
var _d_exp_flow: HFlowContainer
var _exp_gain := Vector2.ZERO       # the expansion's gain now (x) and when full (y), per hour
var _d_split: BoxContainer          # the summary column and the groups column
var _d_top: VBoxContainer
var _d_rest: VBoxContainer
var _d_inc: DeskPanel.Stat
var _d_inc_note: Label
var _d_stage_t: Label
var _d_stage_track: HBoxContainer
var _d_main: Button                 # the best next step: the page's one pale button
var _d_main_pay: Label              # how fast it pays back, beside its caption
var _d_main_sub: Label              # what it adds, or what is missing
var _d_main_bar: ProgressBar        # an expansion's build
var _d_main_what := ""              # the best next step's kind, once per refresh
var _d_ban: Control
var _d_up_all: Button               # beside the table: shows or hides the upgrade steps while the next is still closed
var _d_up_open := false
var _d_heads: Array = []            # each group's heading ("Grow  15/15")
var _d_groups: Array = []           # the three group columns
var _d_has_extras := false
var _d_units_bar: UnitBar           # the units filled, in one row


func _d_build() -> void:
	_desk = true
	var b := Data.business(id)
	_d_split = BoxContainer.new()
	_d_split.vertical = true
	_d_split.add_theme_constant_override("separation", 16)
	body.add_child(_d_split)
	_d_top = VBoxContainer.new()
	_d_top.add_theme_constant_override("separation", 12)
	_d_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_split.add_child(_d_top)
	_d_rest = VBoxContainer.new()
	_d_rest.add_theme_constant_override("separation", 12)
	_d_rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_split.add_child(_d_rest)
	resized.connect(_d_fit, CONNECT_DEFERRED)
	# Picture banner with the medal in its corner.
	var ban := Control.new()
	ban.custom_minimum_size.y = 140
	_d_ban = ban
	ban.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_d_top.add_child(ban)
	_scene = Art.Scene.new(b["kind"], float(Kit.radius()))
	_scene.seed_id = id
	_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ban.add_child(_scene)
	_badge = CompanyBadge.new(22.0)
	_badge.anchor_left = 1.0
	_badge.anchor_right = 1.0
	_badge.anchor_top = 1.0
	_badge.anchor_bottom = 1.0
	_badge.offset_left = -34
	_badge.offset_right = -12
	_badge.offset_top = -34
	_badge.offset_bottom = -12
	ban.add_child(_badge)
	_d_build_summary()
	# The groups, one under another, each with its heading.
	_d_has_extras = EXTRA_TITLE.has(id) or not Game.synergies_for(id).is_empty()
	for i in D_GROUPS.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 12)
		col.visible = i < 2 or _d_has_extras
		_d_rest.add_child(col)
		_d_groups.append(col)
		var head := UI.label(String(D_GROUPS[i]), Kit.fs_section(), UI.TEXT, true)
		head.custom_minimum_size.y = 28
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		col.add_child(head)
		_d_heads.append(head)
	# Grow: units and the expansion.
	_d_into = _d_groups[0]
	_d_build_units(b)
	# Improve: the upgrade steps, condition with Service, the manager.
	_d_into = _d_groups[1]
	_d_build_upgrades()
	_d_build_condition()
	_d_mgr_panel = DeskPanel.new("Manager", true)
	_d_into.add_child(_d_mgr_panel)
	_mgr_sep = Control.new()
	_d_mgr_panel.body.add_child(_mgr_sep)
	_mgr = Row.new("profile")
	_mgr.pressed.connect(_on_hire)
	_d_mgr_panel.body.add_child(_mgr)
	# Extras: the company's own twist, and partners.
	_d_into = _d_groups[2]
	_d_build_extras()
	_d_build_partners()
	# Sell: quiet, at the foot (it asks first).
	var sell := UI.text_btn("Sell company")
	sell.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sell.tooltip_text = "Sell for half its value; it asks first"
	sell.pressed.connect(_on_sell)
	# Its words start on the cards' text line (DeskPanel.PAD in), not the button's own padding.
	var sb := sell.get_theme_stylebox("normal")
	var sm := MarginContainer.new()
	sm.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sm.add_theme_constant_override("margin_left", maxi(0, DeskPanel.PAD - int(sb.content_margin_left if sb != null else 0.0)))
	sm.add_child(sell)
	_d_rest.add_child(sm)
	_d_build_edge()
	refresh()
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(func():
		if is_visible_in_tree():
			refresh())
	add_child(t)


func _d_build_summary() -> void:
	## Income an hour, the stage, and the one best next step.
	var sp := DeskPanel.new()
	sp.name = "CompanySummary"
	_d_top.add_child(sp)
	sp.body.add_theme_constant_override("separation", 12)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	sp.body.add_child(top)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 2)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lv)
	_d_inc = DeskPanel.Stat.new("Income", "", true, 32)
	lv.add_child(_d_inc)
	_d_inc_note = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	lv.add_child(_d_inc_note)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	rv.custom_minimum_size.x = 180
	rv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rv.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(rv)
	_d_stage_t = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_d_stage_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_d_stage_t)
	_d_stage_track = HBoxContainer.new()
	_d_stage_track.add_theme_constant_override("separation", 3)
	_d_stage_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(_d_stage_track)
	for i in Data.MAX_STAGE:
		var sq := ColorRect.new()
		sq.custom_minimum_size = Vector2(12, 6)
		sq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_stage_track.add_child(sq)
	_stage_cap = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	_stage_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stage_cap.visible = false   # the next badge is in the stage's tooltip
	rv.add_child(_stage_cap)
	_d_stage_t.set_meta("box", rv)
	# The phone's summary nodes, kept for refresh() (the figures above show them).
	_income = CountLabel.new(Game.money_short)
	_stage_l = UI.label("", Kit.fs_body())
	_stage_bar = _thin_bar(Data.MAX_STAGE)
	_boost_note = UI.label("", Kit.fs_caption())
	for n in [_income, _stage_l, _stage_bar, _boost_note]:
		n.visible = false
		sp.body.add_child(n)
	sp.body.add_child(DeskUI.hairline())
	# The best next step: a caption and its payback, the button, one line.
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 6)
	sp.body.add_child(nv)
	# No caption: the button names the step, one line under it the payback
	# or what is missing (what it adds is in its tooltip).
	_d_main_pay = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	_d_main_pay.visible = false
	nv.add_child(_d_main_pay)
	_d_main = DeskUI.button("", "primary")
	_d_main.name = "NextStep"
	_d_main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_main.pressed.connect(_d_on_main)
	nv.add_child(_d_main)
	_d_main_bar = _thin_bar(1.0)
	nv.add_child(_d_main_bar)
	_d_main_sub = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	_d_main_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(_d_main_sub)


func _d_build_condition() -> void:
	## Condition with Service in the header (in Improve).
	var cp := DeskPanel.new("Condition")
	_d_into.add_child(cp)
	_service_btn = DeskUI.button("Service", "secondary")
	_service_btn.pressed.connect(_on_service)
	cp.header_right.add_child(_service_btn)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	cp.body.add_child(ch)
	_cond_val = UI.label("", Kit.fs_body(), UI.TEXT, true)
	ch.add_child(_cond_val)
	_cond_cap = UI.label("", Kit.fs_body(), UI.SUB_DESK)
	ch.add_child(_cond_cap)
	_cond_bar = _thin_bar(1.0)
	cp.body.add_child(_cond_bar)
	_cond_note = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	_cond_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cp.body.add_child(_cond_note)


func show_group(i: int) -> void:
	## Brings one group (Grow, Improve or Extras) into view (a test or a
	## picture; they all show, one under another, since 1.9).
	if not _desk:
		return
	if i == 2 and not _d_has_extras:
		i = 0
	refresh()
	_d_scroll_to(_d_heads[i])


func _d_build_edge() -> void:
	## A 1 px edge under the fixed header once the page is scrolled, so the
	## cards slide under a line rather than vanishing mid-row.
	if scroll == null:
		return
	var edge := DeskUI.hairline()
	edge.name = "HeaderEdge"
	edge.anchor_right = 1.0
	edge.offset_top = HEADER_H
	edge.offset_bottom = HEADER_H + 1.0
	edge.visible = false
	add_child(edge)
	scroll.get_v_scroll_bar().value_changed.connect(func(v: float): edge.visible = v > 0.5)


func _d_scroll_to(head: Control) -> void:
	## Its heading at the top of the view, once the layout has settled.
	await get_tree().process_frame
	if scroll == null or not is_instance_valid(head) or scroll.get_child_count() == 0:
		return
	var top := (scroll.get_child(0) as Control).get_global_rect().position.y
	scroll.scroll_vertical = int(head.get_global_rect().position.y - top)


func _d_fit() -> void:
	## Wide (over the whole section): the summary stands beside the groups.
	if _d_split == null:
		return
	_d_ban.custom_minimum_size.y = 112.0 if in_inspector() else 140.0   # beside the table: the next step sits higher
	var wide := size.x >= D_SPLIT_AT and not in_inspector()
	if _d_split.vertical == (not wide):
		return
	_d_split.vertical = not wide
	_d_top.custom_minimum_size.x = 400.0 if wide else 0.0
	_d_top.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL


func _d_next() -> Dictionary:
	## The single best next step, from the same sum as Business's Next buy
	## (BusinessPage.next_buy), so the table and this page name one step.
	## Fully expanded and full: the next upgrade step instead.
	## {what, text, cost, gain, hours, run_to}
	var nb := BusinessPage.next_buy(id)
	var stage := int(Game.biz[id]["stage"])
	var cost := float(nb["cost"])
	var gain := float(nb["gain"])
	match String(nb["what"]):
		"unit":
			return {"what": "unit", "cost": cost, "gain": gain, "hours": nb["hours"], "run_to": nb["run_to"],
				"text": "Buy 1 unit · %s" % Game.money_short(cost)}
		"expand":
			return {"what": "expand", "cost": cost, "gain": gain, "hours": nb["hours"],
				"text": "Expand to stage %d · %s" % [stage + 1, Game.money_short(cost)]}
		"building":
			return {"what": "building", "cost": 0.0, "gain": 0.0,
				"text": "Expanding to stage %d · %s left" % [stage + 1, BusinessPage.clk(float(nb["left"]))]}
	var nx: Dictionary = Game.biz_up_next(id)
	if not nx.is_empty() and bool(nx["ready"]):
		var ug := Game.biz_income_after_up(id) - Game.biz_income(id)
		return {"what": "upgrade", "cost": float(nx["cost"]), "gain": ug, "hours": float(nx["cost"]) / ug if ug > 0.0 else INF,
			"text": "Buy %s · %s" % [String(nx["name"]), Game.money_short(float(nx["cost"]))]}
	return {"what": "none", "cost": 0.0, "gain": 0.0, "text": "Fully built"}


func _d_refresh_main() -> void:
	var nx := _d_next()
	var what := String(nx["what"])
	var cost := float(nx["cost"])
	var gain := float(nx["gain"])
	var can := cost > 0.0 and Game.cash >= cost
	if _d_main.text != String(nx["text"]):
		_d_main.text = String(nx["text"])
	_d_main_bar.visible = what == "building"
	_d_main_what = what
	_d_main_pay.text = BusinessPage.pays_text(nx)
	var adds := ""
	match what:
		"unit", "upgrade":
			adds = "Adds %s" % UI.per_h(gain)
		"expand":
			adds = "Adds %s now, %s when full" % [UI.per_h(_exp_gain.x), UI.per_h(_exp_gain.y)]
		"building":
			var total := Game.expansion_total(id)
			_d_main_bar.max_value = total
			_d_main_bar.value = total - Game.expansion_left(id)
	var sub := _d_main_pay.text
	if cost > 0.0 and not can:
		sub = BusinessPage._need_text(cost)
	_d_main_sub.text = sub
	_d_main_sub.visible = sub != ""
	Plain.desk_enabled(_d_main, can, true)
	_d_main.tooltip_text = "Best next step (Next buy on Business)" + ("" if adds == "" else "\n" + adds)


func _d_on_main() -> void:
	if _gone():
		return
	## The best next step: the same calls the groups use, so it is the same buy.
	var nx := _d_next()
	var what := String(nx["what"])
	if what != "unit" and BusinessPage.unit_just_bought(id):
		return   # r7: a double click on "Buy 1 unit" doesn't start the step that follows it
	if what != "unit" and not BusinessPage.once_key(_d_main, what):   # units are repeatable; one-shots act once per tap
		return
	var cost := float(nx["cost"])
	if what in ["building", "none"]:
		Kit.toast(String(nx["text"]) if what == "building" else "Nothing left to build here")
		return
	if Game.cash < cost:
		Motion.shake(_d_main)
		Kit.toast(BusinessPage._need_text(cost))
		return
	match what:
		"unit":
			var m0 := Game.milestone_mult(id)
			if Game.buy_units(id, 1) > 0:
				BusinessPage.unit_bought(id)
				_milestone_check(m0)
				Kit.haptic("light")
				Motion.pop(_d_main, 1.04)
				Game.flush_changes()
		"expand":
			_on_expand()
		"upgrade":
			_on_upgrade()
	refresh()


func _on_service() -> void:
	if _gone():
		return
	if _service_btn.get_meta("blocked", false):
		Motion.shake(_service_btn)
		Kit.toast("Need %s more" % Game.money_short(Game.service_cost(id) - Game.cash))
		return
	var before := Game.condition(id)
	if Game.service(id):
		Kit.haptic("success")
		Kit.toast("Serviced: back to 100%% (was %d%%)" % int(before * 100.0))
		Game.flush_changes()
		refresh()


func _d_build_units(b: Dictionary) -> void:
	var up := DeskPanel.new("Units")
	_d_into.add_child(up)
	_units_card = up.body
	_units_title = up.title_l
	_units_value = UI.label("", Kit.fs_body(), UI.TEXT, true)
	up.header_right.add_child(_units_value)
	# One row however many units: segments while they stay readable, a
	# solid bar with a tick every five beyond that (UnitBar). The phone's
	# squares are never made here, so the shared refresh skips them.
	_d_units_bar = UnitBar.new()
	up.body.add_child(_d_units_bar)
	_unit_note = UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
	_unit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	up.body.add_child(_unit_note)
	# Buy, how many, and which model new units are, in one row.
	_buy_row = HBoxContainer.new()
	_buy_row.add_theme_constant_override("separation", 8)
	up.body.add_child(_buy_row)
	_buy = button("+1", false, _on_buy)   # the summary's next step is the one pale button
	_buy.set_meta("why", func(): return buy_why_not(id, _buy_n()))
	_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buy.tooltip_text = "Hold on ×1 to keep buying"
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.timeout.connect(_on_hold)
	add_child(_hold)
	_buy.button_down.connect(func():
		_held = 0
		if _mult == 1:
			_hold.start(0.7))
	_buy.button_up.connect(func(): _hold.stop())
	_buy_row.add_child(_buy)
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 2)
	_buy_row.add_child(seg)
	for i in MULTS.size():
		var q := UI.pill(MULT_TEXT[i], Color(0, 0, 0, 0), UI.SUB_DESK, Kit.fs_secondary(), 6)
		q.custom_minimum_size = Vector2(44, Kit.primary_h())
		q.tooltip_text = "Buy as many as cash covers" if MULTS[i] == 0 else "Buy %d at a time" % MULTS[i]
		var qi := i
		q.pressed.connect(func():
			Kit.tick()
			_mult_i = qi
			_mult = MULTS[qi]
			_d_paint_qty()
			refresh())
		seg.add_child(q)
		_d_qty.append(q)
	_d_paint_qty()
	_model_row = HBoxContainer.new()
	_model_row.add_theme_constant_override("separation", 8)
	up.body.add_child(_model_row)
	var ml := UI.label("New units", Kit.fs_secondary(), UI.SUB_DESK)
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_model_row.add_child(ml)
	_model_pill = Kit.drop_pill("Standard")
	UI.paint_outline(_model_pill, UI.TEXT, 8)
	_model_pill.tooltip_text = "Budget, Standard or Premium: price, pay and wear"
	_model_pill.pressed.connect(_on_model)
	_model_row.add_child(_model_pill)
	# The expansion, under a hairline: filling up and growing are one job.
	up.body.add_child(DeskUI.hairline())
	var eh := HBoxContainer.new()
	eh.add_theme_constant_override("separation", 12)
	up.body.add_child(eh)
	var et := VBoxContainer.new()
	et.add_theme_constant_override("separation", 2)
	et.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	et.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eh.add_child(et)
	_exp_title = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_exp_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	et.add_child(_exp_title)
	_exp_body = UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
	_exp_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	et.add_child(_exp_body)
	# The build time and the two gains, each kept whole: a narrow inspector
	# moves a whole fact to the next line, never "+£7.93K/" then "h".
	_d_exp_flow = HFlowContainer.new()
	_d_exp_flow.add_theme_constant_override("h_separation", 4)
	_d_exp_flow.add_theme_constant_override("v_separation", 0)
	et.add_child(_d_exp_flow)
	for i in 3:
		_d_exp_flow.add_child(UI.label("", Kit.fs_secondary(), UI.SUB_DESK))
	_exp_eta = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	et.add_child(_exp_eta)
	_exp_btn = button("Expand", false, _on_expand)
	_exp_btn.set_meta("why", _expand_why)
	_exp_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_exp_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eh.add_child(_exp_btn)
	_exp_bar = _thin_bar(1.0)
	_exp_bar.custom_minimum_size.y = 4
	up.body.add_child(_exp_bar)


func _d_paint_qty() -> void:
	for i in _d_qty.size():
		var q: Button = _d_qty[i]
		if i == _mult_i:
			UI.paint(q, UI.RAISED, UI.TEXT, 6)
		else:
			UI.paint_outline(q, UI.SUB_DESK, 6)


func _d_build_upgrades() -> void:
	## The five named steps as a table: done, the next with its price (a
	## click buys it), and the ones still to come.
	_d_up_panel = DeskPanel.new("Upgrades", true)
	_d_into.add_child(_d_up_panel)
	_up_btn = DeskUI.button("", "secondary")
	_up_btn.pressed.connect(_on_upgrade)
	_d_up_panel.header_right.add_child(_up_btn)
	var nm := MarginContainer.new()
	nm.add_theme_constant_override("margin_left", DeskPanel.PAD)
	nm.add_theme_constant_override("margin_right", DeskPanel.PAD)
	nm.add_theme_constant_override("margin_bottom", 4)
	_d_up_panel.body.add_child(nm)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 2)
	nm.add_child(nv)
	_up_change = UI.label("", Kit.fs_secondary(), UI.TEXT)
	_up_change.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(_up_change)
	_up_note = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	nv.add_child(_up_note)
	# The phone's labels (refresh() fills them); the table shows the steps.
	_up_title = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	_up_name = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_up_line = UI.label("", Kit.fs_caption(), UI.SUB_DESK)
	for n in [_up_title, _up_name, _up_line]:
		n.visible = false
		nv.add_child(n)
	# Columns fit their words: the step names as wide as the longest, the
	# cost as wide as a price or "Stage 5"; what it does takes the rest and
	# wraps to a second line rather than being cut.
	var name_w := 0.0
	for st in Data.biz_ups(id):
		name_w = maxf(name_w, UI.SEMI.get_string_size(String(st[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_body()).x)
	var cost_w := 0.0
	for t in ["Stage %d" % Data.MAX_STAGE, "Done", "£999.9K"]:
		cost_w = maxf(cost_w, UI.SEMI.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_body()).x)
	_d_up_table = DeskTable.new([
		{"key": "n", "title": "", "width": 28, "sortable": false},   # (its header is still a 28-unit target)
		{"key": "name", "title": "Step", "semibold": true, "min": ceilf(name_w) + 2.0, "sortable": false},
		{"key": "cost", "title": "Cost", "width": ceilf(cost_w) + 2.0, "align": "right", "sortable": false},
	])   # what a step does is flavour: it sits in the row's tooltip
	_d_up_table.row_clicked.connect(func(rid):
		if int(rid) == Game.biz_up_level(id):
			_on_upgrade())
	_d_up_table.selectable = false
	_d_up_panel.body.add_child(_d_up_table)
	_d_up_all = DeskUI.button("", "plain")
	_d_up_all.name = "AllSteps"
	_d_up_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_d_up_all.pressed.connect(func():
		Kit.tick()
		_d_up_open = not _d_up_open
		_d_refresh_upgrade())
	_d_up_panel.body.add_child(_d_up_all)


func _d_refresh_upgrade() -> void:
	var steps := Data.biz_ups(id)
	var k := Game.biz_up_level(id)
	var nx: Dictionary = Game.biz_up_next(id)
	var inc := Game.biz_income(id)
	var rows: Array = []
	for i in steps.size():
		var cells := {"n": str(i + 1), "name": String(steps[i][0]), "cost": ""}
		var row := {"id": i, "cells": cells, "dim": i != k, "tip": String(steps[i][1])}
		if i < k:
			cells["cost"] = "Done"
		elif i == k and not nx.is_empty():
			var cost := float(nx["cost"])
			cells["cost"] = Game.money_short(cost) if bool(nx["ready"]) else "Stage %d" % int(nx["need_stage"])
			row["colors"] = {"cost": UI.TEXT if bool(nx["ready"]) and Game.cash >= cost else UI.SUB_DESK}
			row["tip"] = String(steps[i][1]) + "\n" + BusinessPage.change_text(inc, Game.biz_income_after_up(id)) + ("\nClick to buy" if bool(nx["ready"]) else "\nOpens at stage %d" % int(nx["need_stage"]))
		rows.append(row)
	_d_up_table.set_rows(rows)
	# Beside the table there is little room: the steps fold away while none can be bought.
	var closed := in_inspector() and (nx.is_empty() or not bool(nx["ready"]))
	_d_up_all.visible = closed
	_d_up_all.text = "Hide steps" if _d_up_open else "Show all %d steps" % steps.size()
	_d_up_table.visible = _d_up_open or not closed
	_d_up_panel.set_title("Upgrades  %d/%d" % [k, steps.size()])
	if nx.is_empty():
		_up_btn.visible = false
		_up_change.text = "All %d done" % steps.size()
		_up_change.visible = true
		_up_note.visible = false
		return
	var cost2 := float(nx["cost"])
	var ready := bool(nx["ready"])
	_up_btn.visible = true
	_up_btn.text = ("Buy · %s" % Game.money_short(cost2)) if ready else "Opens at stage %d" % int(nx["need_stage"])
	PriceChip.paint(_up_btn, PriceChip.state(ready and Game.cash >= cost2))
	_up_btn.tooltip_text = String(nx["name"]) + "\n" + BusinessPage.change_text(inc, Game.biz_income_after_up(id))
	_up_change.visible = inc > 0.0
	_up_change.text = BusinessPage.change_text(inc, Game.biz_income_after_up(id))
	var wait := BusinessPage.eta(cost2)
	_up_note.text = ("Afford in " + wait) if ready and Game.cash < cost2 and wait != "" else ""
	_up_note.visible = _up_note.text != ""


func _d_build_extras() -> void:
	## The early companies' own twist, in a panel: its control in the header.
	if not EXTRA_TITLE.has(id):
		return
	_d_extra_panel = DeskPanel.new(String(EXTRA_TITLE[id]), true)
	_d_into.add_child(_d_extra_panel)
	if Data.TWISTS.has(id):
		_tw_pill = Kit.drop_pill("Normal")
		UI.paint_outline(_tw_pill, UI.TEXT, 8)
		_tw_pill.pressed.connect(_on_twist)
		_d_extra_panel.header_right.add_child(_tw_pill)
	elif id == Game.GAMING_ID:
		_d_extra_panel.header_right.add_child(_edge_stepper())
	elif id == "taxi":
		_night = Switch.new(Game.night_on(id))
		_night.custom_minimum_size.y = 32
		_night.tooltip_text = "Night cars"
		_night.toggled_on.connect(func(on: bool):
			Kit.tick()
			if not Game.set_night(id, on):
				_night.set_on(Game.night_on(id))
				Kit.toast("You can change this again in %s" % BusinessPage.clk(Game.twist_lock_left(id)))
			refresh())
		_d_extra_panel.header_right.add_child(_night)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", DeskPanel.PAD)
	m.add_theme_constant_override("margin_right", DeskPanel.PAD)
	_d_extra_panel.body.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	_tw_note = UI.label("", Kit.fs_secondary(), UI.SUB_DESK)
	_tw_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_tw_note)
	if id == "shop":
		_tw_btn = DeskUI.button("Restock", "secondary")
		_tw_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_tw_btn.pressed.connect(func():
			var left := Game.restock_left(id)
			if left > RESTOCK_FULL_S:
				Kit.toast("Still stocked for %s" % BusinessPage.clk(left))
				return
			if not Game.restock(id):
				Kit.toast("Need %s to restock" % Game.money_short(Game.restock_cost(id)) if Game.cash < Game.restock_cost(id) else "Can't restock yet")
				return
			Game.flush_changes()
			refresh())
		v.add_child(_tw_btn)
	if id == Game.GAMING_ID:
		_edge_set = DeskUI.button("Set", "secondary")
		_edge_set.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_edge_set.pressed.connect(_on_edge_set)
		v.add_child(_edge_set)
	if Data.JOBS.has(id):
		var jm := MarginContainer.new()   # rows (12 px inside) line up with the panel's 16
		jm.add_theme_constant_override("margin_left", DeskPanel.PAD - 12)
		jm.add_theme_constant_override("margin_right", DeskPanel.PAD - 12)
		_d_extra_panel.body.add_child(jm)
		_job_box = VBoxContainer.new()
		_job_box.add_theme_constant_override("separation", 0)
		jm.add_child(_job_box)


func _d_build_partners() -> void:
	var syns := Game.synergies_for(id)
	if syns.is_empty():
		return
	var p := DeskPanel.new("Partners", true)
	_d_into.add_child(p)
	p.tooltip_text = "Pay once: another company you own lifts this one until you rebirth"
	for i in range(syns.size()):
		if i > 0:
			p.body.add_child(DeskUI.hairline())
		var sy: Array = syns[i]
		var r := Row.new("", String(Data.business(sy[2])["kind"]), false)
		(r.lead as Art.Scene).muted = true
		(r.lead as Art.Scene).seed_id = String(sy[2])
		var sid: String = sy[0]
		r.pressed.connect(func(): _on_synergy(sid, r))
		p.body.add_child(r)
		_syn_rows[sid] = r


func _d_refresh_stats() -> void:
	## The summary (income, stage, the next step) and the group tabs; the
	## working of each figure is in its tooltip.
	var s: Dictionary = Game.biz[id]
	var stage := int(s["stage"])
	var units := int(s["units"])
	var cap := Game.capacity(id)
	var inc := Game.biz_income(id)
	var plain := Game.biz_income(id, false)
	_d_inc.set_value(UI.per_h(inc))
	var notes: Array = []
	if Game.merger_mult(id) > 1.0:
		notes.append("Merger ×%s" % str(snappedf(Game.merger_mult(id), 0.1)))
	if Game.ibost_active():
		notes.append("×2 on")
	var bonus := int(round(Data.WELL_KEPT * Game.well_kept(id) * 100.0))
	if bonus > 0:
		notes.append("Well kept +%d%%" % bonus)
	# Two facts at most on the line; all of them in the tooltip.
	_d_inc_note.text = " · ".join(notes.slice(0, 2))
	_d_inc_note.visible = not notes.is_empty()
	var tip := "%s a day · %s each %s\nBefore bonuses %s" % [Game.money_short(inc * 24.0), UI.per_h(inc / float(maxi(1, units))),
		"unit", UI.per_h(plain)]
	if not notes.is_empty():
		tip += "\n" + "\n".join(notes)
	if Game.has_manager(id):
		tip += "\nManager " + ("on" if Game.manager_on(id) else "off")
	_d_inc.tooltip_text = tip
	_d_stage_t.text = "Stage %d of %d" % [stage, Data.MAX_STAGE]
	(_d_stage_t.get_meta("box") as Control).tooltip_text = "Each stage: room for %d more, more income\n%s" % [Data.UNITS_PER_STAGE, _stage_cap.text]
	var building := Game.expanding(id)
	for i in _d_stage_track.get_child_count():
		var sq := _d_stage_track.get_child(i) as ColorRect
		sq.color = UI.TEXT if i < stage else (UI.sub() if building and i == stage else UI.track())
	_d_refresh_main()
	# Each heading says where its group stands.
	var ups := Data.biz_ups(id).size()
	var head_t := ["Grow  %d/%d" % [units, cap] if not building else "Grow  building",
		"Improve  %d/%d" % [Game.biz_up_level(id), ups], "Extras"]
	for i in _d_heads.size():
		if (_d_heads[i] as Label).text != head_t[i]:
			(_d_heads[i] as Label).text = head_t[i]
	_scene.lit = 1 + stage / 4
	_badge.set_stage(stage)
	_boost_note.visible = false            # the income line says it
	_d_mgr_panel.visible = _mgr.visible    # a fully expanded company has no manager's job
	_exp_bar.visible = building
	_d_up_panel.visible = true
	_d_exp_flow.visible = _exp_btn.visible
	if _exp_btn.visible:
		# Shorter lines for the narrow inspector: the build time moves under
		# the title, and each fact is one unbreakable piece.
		_exp_body.visible = false
		var facts := ["%s now ·" % UI.per_h(_exp_gain.x, true), "%s when full" % UI.per_h(_exp_gain.y, true), ""]
		for i in 3:
			(_d_exp_flow.get_child(i) as Label).text = facts[i]
			(_d_exp_flow.get_child(i) as Label).visible = facts[i] != ""
		_exp_btn.tooltip_text = "Room for %d more and more income" % Data.UNITS_PER_STAGE
		# The best next step above already says what is missing for it.
		_exp_eta.visible = _exp_eta.visible and _d_main_what != "expand"


class UnitBar extends Control:
	## Computer: the units filled of the room this stage has, in one row.
	## Up to SEG_MAX units each is a segment; past that one solid bar with a
	## tick every five (a long row of slivers reads as noise). Filled in
	## TEXT, room in TRACK; red stays for the sun.
	const SEG_MAX := 15
	const H := 6.0
	var _units := 0
	var _cap := 0

	func _init() -> void:
		custom_minimum_size.y = H
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func set_units(units: int, cap: int) -> void:
		if units == _units and cap == _cap:
			return
		_units = units
		_cap = cap
		queue_redraw()

	func _draw() -> void:
		if _cap <= 0 or size.x < 10.0:
			return
		var w := size.x
		if _cap <= SEG_MAX:
			var gap := 3.0
			var seg := (w - gap * float(_cap - 1)) / float(_cap)
			for i in _cap:
				draw_rect(Rect2(float(i) * (seg + gap), 0.0, seg, H), UI.TEXT if i < _units else UI.TRACK)
			return
		draw_rect(Rect2(0.0, 0.0, w, H), UI.TRACK)
		var fw := w * clampf(float(_units) / float(_cap), 0.0, 1.0)
		if fw > 0.0:
			draw_rect(Rect2(0.0, 0.0, fw, H), UI.TEXT)
		for k in range(5, _cap, 5):
			var x := roundf(w * float(k) / float(_cap))
			draw_rect(Rect2(x - 1.0, 0.0, 2.0, H), UI.PANEL)
