class_name InvestPage
extends Page
## Invest tab: shares, property and crypto. Since 1.7 shares and coins live
## in apps on the PC: the phone's Invest tab shows Property, and its Shares
## and Crypto tabs a card each that opens the Stocks or Coin Wallet app in My
## PC (or the App Installer, or the PC's buy screen: main.open_pc). The apps
## host this same page with one market and no tabs (`only`, app_page()).

var _seg   # Segmented on phones, Plain.DeskTabs on a computer (same API)
var _views: Array = []
var _park: VBoxContainer   # rows not in a list right now (filtered out) wait here, hidden but in the tree
var _my_props_l: Label
var _my_props: VBoxContainer
var _all_props_l: Label
var _all_props: VBoxContainer
var _prop_rows_s := {}
var _psub: Segmented       # the Property tab's own Buy | My properties tabs
var _buy_box: VBoxContainer
var _mine_box: VBoxContainer
var _buy_empty: Label
var _mine_empty: Label
var _sum_value: Label
var _sum_sub: Label
var _sum_right: Label
var _sum_right_sub: Label
var _sum_right_note: Label
var _sum_line2: Label
var _sum_line3: Label
var _sum_paid: Label
var _reinvest_box: HBoxContainer
var _reinvest_sw: Switch
var _share_rows := {}
var _prop_rows := {}
var _prop_pill: Button
var _prop_filter := 0   # Market filter: 0 all, 1 can buy, 2 locked
var _coin_rows := {}
var _sector := ""
var _sector_pill: Button
var _my_shares: VBoxContainer
var _all_shares: VBoxContainer
var _my_shares_l: Label
var _all_shares_l: Label
var _my_coins: VBoxContainer
var _all_coins: VBoxContainer
var _my_coins_l: Label
var _all_coins_l: Label
var _counts := {}   # "Yours" label -> its count label
var _hint: Label
var _sort_pills: Array = []
var _order_key := {}   # list -> last order, so rows only move when it changes
var _sorted := {}   # list -> [mode, order]; kept until the player asks again
const SORTS := [["", "Sort"], ["up", "Rising"], ["down", "Falling"], ["pays", "Pays most"]]   # "Pays most": shares only
var _news_rows: Array = []   # one news Row per tab that has one
var _tc: TwoCol
var _head_pads: Array = []   # wide only: insets the section titles to the rows (_head)
var _two := false   # two columns now (Plain.two_cols())
var _pill_lines: Array = []   # [drop-downs, "Yours" line, "Market" line] per tab
var _mood_box: Control
var _mood_bar: Control
var _mood_label: Label
var only := -1             # -1: the Invest tab; 0: Shares only (Stocks), 2: Crypto only (Coin Wallet)
var _sum_card: Control     # the summary card (hidden on the Invest tab's Shares and Crypto)
var _pc_cards := {}        # tab -> {"line": Label, "btn": Button, "row": Row} (the Invest tab)
const TAB_APP := {0: "stocks", 2: "wallet"}
var _mood_sub: Label     # 1.7: the mood banner's second line
var _alert_l: Label      # 1.7: the latest price alert crossed, for a while (alert_line)
var _pip_link: BotPage.PipLink   # 1.9: the Shares page's small "Open Pip" link (the Bot Trader lives in Pip)
var _prop_lock: Control   # C1: Property before it opens (when, and why it's worth it)
var _prop_lock_sub: Label
var _prop_bar: ColorRect
var _prop_fill: ColorRect
var _prop_in: Array = []   # the Property tab's own two halves, hidden while it is shut
const ALERT_SHOW_S := 6.0 * 3600.0   # a crossed alert stays on the summary this long once first shown


func _init(only_tab := -1) -> void:
	only = only_tab
	super("Invest" if only_tab < 0 else ("Shares" if only_tab == 0 else "Crypto"))
	wide = true   # wide screens: summary and yours on the left, the market on the right (TwoCol)


static func app_page(kind: String) -> Page:
	## The page the Stocks ("share") or Coin Wallet ("coin") app hosts: the
	## computer's market section page, or the phone's one-market Invest page.
	if Kit.desktop:
		return DeskMarket.new(kind)
	return InvestPage.new(2 if kind == "coin" else 0)


static func desk_section(kind: String) -> Page:
	## A computer's own sidebar sections (1.4): "shares", "property" or
	## "crypto", each a full page (desktop_market.gd, desktop_property.gd).
	## The combined Invest page stays for phones and for links.
	match kind:
		"property":
			return DeskProperty.new()
		"crypto":
			return DeskMarket.new("coin")
		_:
			return DeskMarket.new("share")


func build() -> void:
	Game.game_reset.connect(func(): _sorted.clear())   # r18: "Yours" listed what the last game held
	if Kit.desktop:
		Plain.top_fade(self)   # a soft edge under the header once scrolled
		_build_desk()
		return
	_seg = Segmented.new(["Shares", "Property", "Crypto"], "tabs")
	_seg.changed.connect(func(i):
		Kit.haptic("selection")
		if only < 0:
			Game.ui["invest_tab"] = i
		_sorted.clear()
		refresh_view())
	# Lists re-sort only when the page is shown or a choice is made, so a
	# row never jumps away just as the player taps it.
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_sorted.clear()
			# A way in that asks for one tab (C1: the New line asks for Property).
			if only < 0 and _views.size() == 3 and _seg.index != clampi(int(Game.ui.get("invest_tab", 0)), 0, 2):
				_seg.select(clampi(int(Game.ui.get("invest_tab", 0)), 0, 2))
				refresh_view())
	_seg.select(only if only >= 0 else clampi(int(Game.ui.get("invest_tab", 0)), 0, 2))
	# Narrow: one column. Wide (Plain.two_cols()): tabs, the summary and what you own
	# on the left, the market on the right, so both lists show at once.
	var tc := TwoCol.new(0.5, 0.5)
	_tc = tc
	body.add_child(_seg)   # above both columns, so a tab's two halves share a top edge
	body.add_child(tc)
	_seg.visible = only < 0   # an app shows one market: no tabs
	_summary_card(tc.left)
	_park = VBoxContainer.new()
	_park.visible = false
	if only < 0:
		# The Invest tab: Property, and a card each for the apps.
		# Shares and Crypto: the app's card on the left; wide, the prices
		# move beside it (_fit_cols), so the page is not one column on a tablet.
		var sb0 := _half(tc.left)
		sb0.add_child(_pc_card(0))
		var sr0 := _half(tc.right)
		var pm := _half(tc.right)
		# C1: Property opens at a net worth (Data.UNLOCKS); until then the
		# tab shows one quiet card saying when, never an empty market. Wide,
		# the summary is on the left and Buy | My properties heads the right
		# column, over the list it switches.
		_prop_lock = _prop_lock_card(pm)
		_prop_in = [_half(pm)]
		_build_props(_prop_in[0], _prop_in[0])
		var cb0 := _half(tc.left)
		cb0.add_child(_pc_card(2))
		var cr0 := _half(tc.right)
		_pc_cards[0]["side"] = sr0
		_pc_cards[2]["side"] = cr0
		_views = [[sb0, sr0], [pm], [cb0, cr0]]
	elif only == 0:
		_views = [_build_shares(tc), [_half(tc.left), _half(tc.right)], [_half(tc.left), _half(tc.right)]]
	else:
		_views = [[_half(tc.left), _half(tc.right)], [_half(tc.left), _half(tc.right)], _build_coins(tc)]
	body.add_child(_park)
	_fit_cols(true)
	Kit.layout_changed.connect(_fit_cols)
	resized.connect(_fit_cols.bind(false), CONNECT_DEFERRED)   # a resize within one size class
	refresh_view()


func _build_shares(tc: TwoCol) -> Array:
	var shares_box := _half(tc.left)
	shares_box.add_child(_news_card())
	# One slim line: "Yours" and its count on the left, the drop-downs on the right.
	var drops := HBoxContainer.new()
	drops.add_theme_constant_override("separation", 8)
	shares_box.add_child(drops)
	_my_shares_l = _head(drops, "Yours")
	_my_shares_l.get_parent().size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sgap := Control.new()   # keeps the drop-downs on the right even when "Yours" is hidden
	sgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drops.add_child(sgap)
	_sector_pill = filled(Kit.drop_pill(""))
	_sector_pill.pressed.connect(func():
		var opts: Array = [["", "All sectors"]]
		for sec in Data.SECTORS:
			opts.append([sec, sec])
		Kit.pick("Sector", opts, _sector, func(v):
			Kit.haptic("selection")
			_sector = String(v)
			Game.ui["sector"] = _sector
			_paint_chips()
			refresh()))
	Kit.press_fx(_sector_pill)
	var spills := _pills(drops)
	spills.add_child(_sector_pill)
	spills.add_child(_sort_pill("shares"))
	_sector = String(Game.ui.get("sector", ""))
	if _sector != "" and not Data.SECTORS.has(_sector):
		_sector = ""
	_paint_chips()
	# A narrow Stocks window (Extra text on a 320 phone): "Sector" for "All
	# sectors" when the line would be wider than its box (it once ran past the window).
	var lead_box := _my_shares_l.get_parent() as Control
	var fit_sec := func():
		if is_instance_valid(shares_box) and is_instance_valid(lead_box) and is_instance_valid(spills):
			_fit_sector(shares_box, lead_box, spills)
	shares_box.resized.connect(func():
		Kit.layout_soon(fit_sec)
		Kit.layout_soon(_place_pills))
	# Your shares first, then the rest of the market.
	_my_shares = card(shares_box)
	_bot_card(shares_box)   # 1.8: under your own shares, before the market
	var shares_mkt := _half(tc.right)
	_all_shares_l = _head(shares_mkt, "Market")
	_pill_lines.append([spills, drops, _market_line(_all_shares_l)])
	_all_shares = card(shares_mkt)
	return [shares_box, shares_mkt]


static func default_tab() -> int:
	## The Property screen opens on My properties (1) once you own one, else
	## on Buy (0).
	return 1 if Game.props_owned() > 0 else 0


func _build_props(tabs_box: VBoxContainer, lists_box: VBoxContainer) -> void:
	# Two tabs: Buy (only what is for sale) and My properties (only what you
	# own). A bought property leaves one list and joins the other at once.
	_psub = Segmented.new(["Buy", "My properties"], "tabs")
	_psub.name = "PropTabs"
	tabs_box.add_child(_psub)
	_psub.select(default_tab())
	_psub.changed.connect(func(_i: int):
		Kit.haptic("selection")
		refresh())
	# Buy: the list, its filter on the title line.
	_buy_box = VBoxContainer.new()
	_buy_box.add_theme_constant_override("separation", 12)
	lists_box.add_child(_buy_box)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	_buy_box.add_child(prow)
	_all_props_l = _head(prow, "For sale")
	_all_props_l.get_parent().size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pgap := Control.new()
	pgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(pgap)
	_prop_pill = filled(Kit.drop_pill(""))
	_prop_pill.pressed.connect(func():
		Kit.pick("Show", [[0, "All"], [1, "Can buy"], [2, "Locked"]], _prop_filter, func(v):
			Kit.haptic("selection")
			_prop_filter = int(v)
			_paint_prop_pill()
			refresh()))
	Kit.press_fx(_prop_pill)
	_pills(prow).add_child(_prop_pill)
	_paint_prop_pill()
	_all_props = card(_buy_box)
	_buy_empty = _empty_note(_buy_box, "You own every property.")
	# My properties: what you own, to open, upgrade and manage.
	_mine_box = VBoxContainer.new()
	_mine_box.add_theme_constant_override("separation", 12)
	lists_box.add_child(_mine_box)
	_my_props_l = _head(_mine_box, "Yours")
	_my_props = card(_mine_box)
	_mine_empty = _empty_note(_mine_box, "None yet. Pick one in Buy.")
	# The rows are made when the tab first shows (_make_prop_rows).


func _make_prop_rows() -> void:
	## _place() puts each row in a list, or in the park. Island estates (a
	## Rebirth tree unlock) are rows after the others and join once it is open.
	## Made once, the first time Property shows: 30 scenes no other tab needs.
	if not _prop_rows_s.is_empty():
		return
	for i in range(Data.PROPERTIES.size() + Data.ISLES.size()):
		var src: Array = Data.PROPERTIES[i] if i < Data.PROPERTIES.size() else Data.ISLES[i - Data.PROPERTIES.size()]
		var r := _prop_row(String(src[3]), String(src[0]), i)
		_prop_rows_s[str(i)] = r


func _empty_note(parent: Control, text: String) -> Label:
	var l := UI.label(text, UI.FS_SECONDARY, UI.SUB)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _build_coins(tc: TwoCol) -> Array:
	var coins_box := _half(tc.left)
	coins_box.add_child(_news_card())
	# One line: "Yours" and its count on the left, the sort drop-down on the right.
	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 8)
	coins_box.add_child(sort_row)
	_my_coins_l = _head(sort_row, "Yours")
	_my_coins_l.get_parent().size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gap := Control.new()   # keeps Sort on the right even when "Yours" is hidden
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sort_row.add_child(gap)
	var cpills := _pills(sort_row)
	cpills.add_child(_sort_pill("coins"))
	_my_coins = card(coins_box)
	var coins_mkt := _half(tc.right)
	_all_coins_l = _head(coins_mkt, "Market")
	_pill_lines.append([cpills, sort_row, _market_line(_all_coins_l)])
	coins_box.resized.connect(func(): Kit.layout_soon(_place_pills))
	_all_coins = card(coins_mkt)
	return [coins_box, coins_mkt]


static func _wrap(r: Row) -> void:
	## A long name beside a long price wraps to a second line, never "...",
	## and the row grows with it, so its place line is never cut (a3 M11).
	r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.title_l.max_lines_visible = 2
	# The place line too: when even its shortest wording is wider than the room
	# (quadrillions at Extra text on 320) it wraps, never "...".
	r.sub_l.clip_text = false
	r.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	r.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.set_meta("fixed_h", true)
	var fit := func():
		if is_instance_valid(r):
			r.custom_minimum_size.y = maxf(Kit.row_h(r.sub_l.visible), r._m.get_combined_minimum_size().y + (6.0 if Kit.desktop else 16.0))
	r._m.minimum_size_changed.connect(fit)
	fit.call_deferred()
	if not Kit.desktop:
		# A name that cannot get the room for its longest word (Extra text, a 320
		# phone: "Avalanche" beside a long price) would break mid-word: the row
		# takes the smaller text size, a tighter gap and slimmer sides, once.
		var tighten := func():
			if not is_instance_valid(r) or r.has_meta("tight") or r.title_l.size.x < 8.0:
				return
			var f: Font = r.title_l.get_theme_font("font")
			var fs := r.title_l.get_theme_font_size("font_size")
			for w in r.title_l.text.split(" ", false):
				if f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.title_l.size.x + 0.5:
					r.set_meta("tight", true)
					r.title_l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
					r.value_l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
					r._h.add_theme_constant_override("separation", 8)
					r._m.add_theme_constant_override("margin_left", 10)
					r._m.add_theme_constant_override("margin_right", 8)
					return
		r.title_l.resized.connect(func(): Kit.layout_soon(tighten))
		r.title_l.minimum_size_changed.connect(func(): Kit.layout_soon(tighten))


func _fit_cols(_l := false) -> void:
	## Side by side only when both lists fit (TwoCol alone flips at Kit.wide,
	## and runs first on the same signal).
	var was := _two
	_two = Plain.two_cols()
	_tc.vertical = not _two
	_tc.add_theme_constant_override("separation", 20 if _two else 12)
	_place_pills()
	for pad in _head_pads:
		(pad as Control).visible = Kit.wide or hosted()   # an app window: the rows are inset there too
	for c in _pc_cards.values():
		# Wide: the My PC row or the prices beside the app's card; narrow: under it.
		if not c.has("side"):
			continue
		var to: Control = c["side"] if _two else c["box"]
		for k in ["rc", "list"]:
			var part: Control = c[k]
			if part.get_parent() != to:
				part.get_parent().remove_child(part)
				to.add_child(part)
	_tidy_cols()
	if was != _two and _seg != null and _views.size() == 3:
		refresh()


func _pills(line: HBoxContainer) -> HBoxContainer:
	## A tab's drop-downs (sector, sort, show), kept together so they can move.
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	line.add_child(h)
	return h


func _market_line(market_l: Label) -> HBoxContainer:
	## The "Market" title line, with room on the right for the drop-downs.
	var h := market_l.get_parent() as HBoxContainer
	market_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	return h


func _place_pills() -> void:
	## The drop-downs sit with the list they sort and filter: on the "Yours"
	## line in one column, beside "Market" when the market has its own column.
	for it in _pill_lines:
		var pills: Control = it[0]
		var line: Control = it[1]
		var to: Control = it[2] if _two else line
		# One column: when "Yours" and the drop-downs can't share a line (320
		# wide at Extra text, "Pays most"), they take their own line under it
		# instead of widening the page.
		if not _two and size.x > 10.0 and line.is_inside_tree():
			var head_w := line.get_combined_minimum_size().x
			if pills.get_parent() == line:
				head_w -= pills.get_combined_minimum_size().x + 8.0
			var avail := size.x - 2.0 * (line.global_position.x - global_position.x)
			if head_w + 8.0 + pills.get_combined_minimum_size().x > avail + 0.5:
				if it.size() < 4:
					var own := HBoxContainer.new()
					own.alignment = BoxContainer.ALIGNMENT_END
					line.add_sibling(own)
					it.append(own)
				to = it[3]
		if it.size() > 3:
			(it[3] as Control).visible = to == it[3]
		if pills.get_parent() != to:
			pills.get_parent().remove_child(pills)
			to.add_child(pills)


func _half(parent: Control) -> VBoxContainer:
	## One tab's half of the page: shown only while its tab is picked.
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	parent.add_child(v)
	return v


func _head(parent: Control, text: String) -> Label:
	## A section title with a small count beside it ("Yours  3").
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	# Wide: the title lines up with the rows' inset under it (8 + the 8 gap = 16).
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(8, 0)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.visible = Kit.wide or hosted()
	h.add_child(pad)
	_head_pads.append(pad)
	var l := UI.label(text, UI.FS_BODY, UI.TEXT, true)
	h.add_child(l)
	var n := UI.label("", UI.FS_SECONDARY, UI.SUB)
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(n)
	_counts[l] = n
	return l


func _prop_row(art: String, seed_id: String, i: int) -> Row:
	var r := Row.new("", art)   # its own little scene
	(r.lead as Art.Scene).seed_id = seed_id
	# List thumbnails get a quiet sun; the big red one stays on the detail page.
	if "muted" in r.lead:
		r.lead.set("muted", true)
	r.set_bold()
	_wrap(r)
	r.pressed.connect(func(): _property(i))
	_prop_rows[i] = r
	return r


func _summary_card(parent: Control) -> void:
	## One template for all three tabs: what it's worth on the left, what it
	## earns an hour on the right.
	var sc := card(parent)
	_sum_card = sc.get_parent()
	var sp := padded(sc, 16, 8)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	sp.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(left)
	_sum_sub = UI.label("", UI.FS_CAPTION, UI.SUB)
	left.add_child(_sum_sub)
	_sum_value = UI.display("", 28)
	left.add_child(_sum_value)
	_sum_line2 = UI.label("", UI.FS_CAPTION, UI.SUB)
	left.add_child(_sum_line2)
	_sum_line3 = UI.label("", UI.FS_CAPTION, UI.SUB)
	left.add_child(_sum_line3)
	_sum_paid = UI.label("", UI.FS_CAPTION, UI.SUB)   # shares: dividends paid so far
	left.add_child(_sum_paid)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)
	h.add_child(right)
	_sum_right_sub = UI.label("", UI.FS_CAPTION, UI.SUB)
	_sum_right_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_sum_right_sub)
	_sum_right = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_sum_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_sum_right)
	_sum_right_note = UI.label("", UI.FS_CAPTION, UI.SUB)
	_sum_right_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_sum_right_note)
	# Shares only (1.3): dividends can buy more of the same share instead.
	_reinvest_box = HBoxContainer.new()
	_reinvest_box.add_theme_constant_override("separation", 12)
	sp.add_child(_reinvest_box)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reinvest_box.add_child(rv)
	rv.add_child(UI.label("Reinvest dividends", UI.FS_SECONDARY, UI.TEXT))
	var rsub := UI.label("Payouts buy more shares", UI.FS_CAPTION, UI.SUB)
	rsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(rsub)
	_reinvest_sw = Switch.new(Game.div_reinvest)
	_reinvest_sw.name = "ReinvestSwitch"
	_reinvest_sw.toggled_on.connect(func(on: bool):
		Game.div_reinvest = on
		Game.save_game()
		Kit.toast("Dividends now buy more shares" if on else "Dividends now pay cash"))
	_reinvest_box.add_child(_reinvest_sw)
	# For someone who owns nothing yet: what this tab is for, in one line.
	_hint = UI.label("", UI.FS_CAPTION, UI.SUB)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sp.add_child(_hint)
	# Crypto only (1.7): the market mood as a banner: a short bar in its
	# colour, its name and how long it has run, and what it means.
	var mb := HBoxContainer.new()
	mb.name = "MoodBanner"
	mb.add_theme_constant_override("separation", 10)
	sp.add_child(mb)
	_mood_box = mb
	_mood_bar = Control.new()
	_mood_bar.custom_minimum_size = Vector2(4, 0)
	_mood_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mood_bar.draw.connect(_draw_mood)
	mb.add_child(_mood_bar)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 0)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mb.add_child(mv)
	_mood_label = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	mv.add_child(_mood_label)
	_mood_sub = UI.label("", UI.FS_CAPTION, UI.SUB)
	_mood_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_mood_sub)
	# A price alert that crossed lately: one line, no pop-up.
	_alert_l = UI.label("", UI.FS_CAPTION, UI.TEXT, true)
	_alert_l.name = "AlertLine"
	_alert_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_alert_l.visible = false
	mv.add_child(_alert_l)


func _bot_card(parent: Control) -> void:
	## 1.9: the Bot Trader lives in Pip, its own PC app; Shares keeps a small
	## link to it (a little Pip, the balance and today, Open Pip).
	var c := card(parent)
	_pip_link = BotPage.PipLink.new()
	c.add_child(_pip_link)


func _news_card() -> Control:
	## A single tappable row with the latest headline; opens the news feed.
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 16))
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	var r := Row.new()
	r.caption_on_top()
	r.title_l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	# A long headline wraps to a second line rather than being cut off.
	r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.title_l.max_lines_visible = 3
	r.value_l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	r.align_top(10)
	r.pressed.connect(func():
		Kit.tick()
		push_page.emit(NewsPage.new({0: 1, 2: 2}.get(_seg.index, 0))))
	pc.add_child(r)
	_news_rows.append(r)
	return pc


func set_prop_filter(i: int) -> void:
	## The property Market filter: 0 all, 1 can buy, 2 locked (tests use it too).
	_prop_filter = clampi(i, 0, 2)
	_paint_prop_pill()
	refresh()


func _paint_prop_pill() -> void:
	if _prop_pill:
		_prop_pill.text = "Show: " + ["All", "Can buy", "Locked"][_prop_filter] + "  " + UI.DROP


var _sector_short := false   # a narrow line: "Sector" for "All sectors"


func _paint_chips() -> void:
	if _sector_pill:
		_sector_pill.text = (("Sector" if _sector_short else "All sectors") if _sector == "" else _sector) + "  " + UI.DROP


func _fit_sector(box: Control, lead: Control, pills: Control) -> void:
	if _sector_pill == null or not is_instance_valid(box) or not is_instance_valid(lead) or not is_instance_valid(pills) or box.size.x < 10.0:
		return
	_sector_short = false
	_paint_chips()
	if lead.get_combined_minimum_size().x + 8.0 + pills.get_combined_minimum_size().x > box.size.x + 0.5:
		_sector_short = true
		_paint_chips()


func _draw_mood() -> void:
	## The banner's bar: a short upright line in the mood's colour (the name
	## beside it says the mood, so colour is never the only sign).
	var r := Rect2(Vector2(0, 3), Vector2(_mood_bar.size.x, maxf(0.0, _mood_bar.size.y - 6.0)))
	_mood_bar.draw_colored_polygon(UI.rounded_rect_poly(r, 2.0), mood_color(Game.coin_mood()))


static func mood_color(id: String) -> Color:
	## Bull run UP, Crash DOWN, Frenzy WARN, Calm quiet.
	match id:
		"bull":
			return UI.UP
		"crash":
			return UI.DOWN
		"frenzy":
			return UI.WARN
	return UI.SUB


static func alert_line() -> String:
	## "Alert: BTC is over £80K · 12 min ago": the newest price alert, for
	## ALERT_SHOW_S from when the summary first shows it (one crossed while
	## you were away still shows when you come back), else "" (the news feed
	## keeps it). Game.ui "alert_shown": {k: the crossing's time, at: first shown}.
	for i in range(Game.news.size() - 1, -1, -1):
		var it: Dictionary = Game.news[i]
		if not it.has("alert"):
			continue
		var t := float(it.get("t", 0.0))
		var seen: Dictionary = Game.ui.get("alert_shown", {})
		if absf(float(seen.get("k", -1.0)) - t) > 0.001:
			seen = {"k": t, "at": Game.now()}
			Game.ui["alert_shown"] = seen
		if Game.now() - float(seen["at"]) > ALERT_SHOW_S:
			return ""
		var age := maxf(0.0, Game.now() - t)
		return "Alert: %s · %s" % [String(it["text"]), "just now" if age < 60.0 else _span(age) + " ago"]
	return ""


static func mood_line() -> String:
	## "Bull run for 5 h": how long it has run (a "· 5 h" read like a
	## countdown, and nothing says when a mood ends).
	var age := Game.mood_age_s()
	return Game.mood_name() if age < 60.0 else "%s for %s" % [Game.mood_name(), _span(age)]


func _open(k: String, sym: String) -> void:
	Kit.tick()
	push_page.emit(AssetDetail.new(k, sym))


func refresh_view() -> void:
	var was := -1
	for i in range(_views.size()):
		if (_views[i][0] as Control).visible:
			was = i
	for i in range(_views.size()):
		for half in _views[i]:
			(half as Control).visible = i == _seg.index
	refresh()
	# Shares, Property and Crypto fade in, not a hard cut.
	if was >= 0 and was != _seg.index:
		for half in _views[_seg.index]:
			var now := half as Control
			now.modulate.a = 0.0
			var t := Motion.tween(now, "seg")
			t.set_parallel(true)
			t.tween_property(now, "modulate:a", 1.0, Motion.d(0.2))


func _latest_news(kind: String) -> Dictionary:
	for i in range(Game.news.size() - 1, -1, -1):
		var it: Dictionary = Game.news[i]
		var is_coin := Game.news_is_coin(it)   # 1.7: the crypto mood counts as crypto news
		if is_coin == (kind == "coin"):
			return it
	return {}


func _set_news(r: Row, it: Dictionary) -> void:
	## A "News" caption with the ticker, the headline, then the move it caused.
	r.get_parent().visible = not it.is_empty()   # no empty "No news" card
	if it.is_empty():
		return
	r.set_texts(String(it["text"]), news_caption(it), NewsPage.move_text(it))
	r.value_l.add_theme_color_override("font_color", NewsPage.move_color(it))


static func news_caption(it: Dictionary) -> String:
	## The news card's caption: "News · DPW · Small" ("Crypto" for the mood).
	var tag := Game.news_size(it)
	var sym := String(it["sym"]) if String(it["sym"]) != "" else "Crypto"
	return "News · " + sym + (" · " + tag if tag != "" else "")


static func qty_short(q: float) -> String:
	## A count that always fits a row: 5,534 or 12.4M.
	if q >= 1.0e6:
		return Game.money_short(q).substr(Game.CUR.length())
	return AssetDetail.qty_text(q)


func _today(book: Dictionary, coins: bool) -> float:
	## How much what you hold moved in the last 24 hours, in £.
	var d := 0.0
	for sym in book.keys():
		var held := Game.holding(book, sym) + (Game.staked(sym) if coins else 0.0)
		if held <= 0.0:
			continue
		var pct := Game.change_pct(sym, 1440)
		var v := held * Game.price(sym)
		d += v - v / (1.0 + pct / 100.0)
	return d


func _sum_lines(v: float, today: float, gain: float) -> void:
	## Today's market move as a % (coloured), then the all-time profit; each hidden when it's nothing.
	# As a %: a £ move would count coins bought minutes ago as a day's loss.
	var pct := today / maxf(v - today, 0.01) * 100.0
	_sum_line2.visible = v > 0.0 and absf(pct) >= 0.05
	_sum_line2.text = ("▲ +" if pct >= 0.0 else "▼ −") + "%.1f%% today" % absf(pct)
	_sum_line2.add_theme_color_override("font_color", UI.change_color(today))
	_sum_line3.visible = v > 0.0 and absf(gain) >= maxf(0.01, v * 0.001)
	_sum_line3.text = "Profit " + ("+" if gain >= 0.0 else "−") + Game.money_short(absf(gain))


func refresh() -> void:
	if _seg == null:
		return
	if Kit.desktop:
		_refresh_desk()
		return
	_refresh_tab()
	_tidy_cols()


func _tidy_cols() -> void:
	## The Invest tab: a column with nothing in it hides, so the other one
	## takes the width (wide: the locked Property card, Shares before a PC)
	## and no empty column leaves a gap (narrow).
	if only >= 0 or _tc == null:
		return
	for col in [_tc.left, _tc.right]:
		var any := false
		for half in (col as Control).get_children():
			if (half as Control).visible and (half is not VBoxContainer or _shows(half)):
				any = true
				break
		if (col as Control).visible != any:
			(col as Control).visible = any


static func _shows(box: Control) -> bool:
	for ch in box.get_children():
		if (ch as Control).visible:
			return true
	return false


func _refresh_tab() -> void:
	var pc_tab: bool = only < 0 and _seg.index != 1   # the Invest tab's Shares or Crypto: the app's card
	_sum_card.visible = not pc_tab
	if pc_tab:
		_refresh_pc_card(_seg.index)
		return
	if _prop_lock != null:
		var shut := not Game.unlock_open("property")
		_prop_lock.visible = shut
		for h in _prop_in:
			(h as Control).visible = not shut
		if shut:
			_sum_card.visible = false
			_refresh_prop_lock()
			return
		if _seg.index == 1 and is_visible_in_tree():
			Game.unlock_seen("property")   # looked at: no more New
	if _seg.index == 1:
		_make_prop_rows()
	var hints := ["Shares pay every hour.", "Rent pays every hour.", "Prices swing. Lock coins to earn."]
	var none: bool = [Game.shares.is_empty(), Game.props.is_empty(), Game.coins.is_empty()][_seg.index]
	var plan := Game.plan_note("rent") if _seg.index == 1 else ""
	_hint.text = plan if plan != "" else String(hints[_seg.index])
	_hint.visible = none or plan != ""
	match _seg.index:
		0:
			var v := Game.book_value(Game.shares)
			var dph := Game.dividends_per_hour()   # once a refresh: it walks every share
			_sum_sub.text = "My shares"
			_sum_value.text = Game.money(v)
			_sum_lines(v, _today(Game.shares, false), v - Game.book_cost(Game.shares))
			_sum_right_sub.text = "Dividends"
			_sum_right.text = Game.money_short(dph) + " /h"
			_sum_right_note.text = "capped by income" if div_capped() else "next in %d min" % int(ceil(Game.next_dividend_in() / 60.0))
			_sum_right_note.visible = dph > 0.0
			_reinvest_box.visible = dph > 0.0
			# Profit counts prices only; what the shares have paid out so far sits under it.
			var paid_out := float(Game.counters.get("dividends_earned", 0.0))
			_sum_paid.visible = paid_out >= 0.01
			_sum_paid.text = "Paid so far +" + Game.money_short(paid_out)
			_mood_box.visible = false
			_set_news(_news_rows[0], _latest_news("share"))
			if _pip_link != null:
				_pip_link.refresh()
			var stocks := _ordered(Data.STOCKS, "shares")
			var mine: Array = []
			var rest: Array = []
			var owned := _owned_set("shares", Game.shares)
			for st in stocks:
				if owned.has(st[0]):
					mine.append(st)
				elif _sector == "" or st[4] == _sector:
					rest.append(st)
			_place("shares", mine, rest, _share_rows, _my_shares, _all_shares, _my_shares_l, _all_shares_l)
			for st in mine + rest:
				_fill_share(st)
		1:
			_sum_sub.text = "My property"
			_sum_value.text = Game.money(Game.props_value())
			_sum_line2.visible = true
			_sum_line2.text = "%d of %d owned" % [Game.props_owned(), Game.property_count()]
			_sum_line2.add_theme_color_override("font_color", UI.SUB)
			_sum_line3.visible = false
			_sum_paid.visible = false
			_sum_right_sub.text = "Rent"
			_sum_right.text = Game.money_short(Game.rent_shown_h()) + " /h"
			_sum_right_note.visible = false
			_mood_box.visible = false
			_reinvest_box.visible = false
			var pmine: Array = []
			var prest: Array = []
			var powned := _props_owned()
			for i in range(Game.property_count()):
				if powned.has(i):
					pmine.append([str(i)])
				else:
					# The Buy filter: All / Can buy / Locked.
					var can_buy := Game.cash >= Game.prop_price(i)
					if _prop_filter == 0 or (_prop_filter == 1 and can_buy) or (_prop_filter == 2 and not can_buy):
						prest.append([str(i)])
			_place("props", pmine, prest, _prop_rows_s, _my_props, _all_props, _my_props_l, _all_props_l)
			# One list at a time: Buy or My properties.
			var buy_tab: bool = _psub.index == 0
			_buy_box.visible = buy_tab
			_mine_box.visible = not buy_tab
			_all_props.get_parent().visible = not prest.is_empty()
			_my_props.get_parent().visible = not pmine.is_empty()
			_all_props_l.get_parent().visible = true
			_my_props_l.get_parent().visible = not pmine.is_empty()
			var for_sale := Game.property_count() - Game.props_owned()
			_buy_empty.visible = prest.is_empty()
			_buy_empty.text = "You own every property." if for_sale <= 0 else "Nothing to show with this filter."
			_mine_empty.visible = pmine.is_empty()
			for i in range(Game.property_count()):
				var p: Array = Data.property(i)
				var r: Row = _prop_rows[i]
				if Game.prop_owned(i):
					# Yours: what it's worth in bold, the rent it pays under it.
					# The place and how far its upgrades are; the rent in bold beside it.
					var ups := 0
					for done in Game.props[str(i)]["imps"]:
						ups += 1 if done else 0
					var up_t := "%d of %d upgrades" % [ups, Data.IMPROVEMENTS.size()] if ups < Data.IMPROVEMENTS.size() else "Fully upgraded"
					var up_s := "%d/%d upgrades" % [ups, Data.IMPROVEMENTS.size()] if ups < Data.IMPROVEMENTS.size() else "Upgraded"
					# Narrow rows keep the place with a shorter count, so every row says the same things.
					r.set_texts(p[0], _sub_alts(r, ["%s · %s" % [p[1], up_t], "%s · %s" % [p[1], up_s], up_s, String(p[1])]), Game.money_short(Game.prop_value(i)), "+%s /h" % Game.money_short(Game.prop_rent(i)))
					r.set_locked(false)
				else:
					var price := Game.prop_price(i)
					var can := Game.cash >= price
					# Not affordable yet: a lock and how far off it is, not a faded row.
					var togo := "%s to go" % Game.money_short(price - Game.cash)
					# Narrow: how far off it is matters more than the town (never "£121K t...").
					var sub: String = _sub_alts(r, [String(p[1])]) if can else _sub_alts(r, ["%s · %s" % [p[1], togo], togo])
					r.set_texts(p[0], sub, Game.money_short(price), "%s /h" % Game.money_short(Game.rent_quote(i)))
					r.set_locked(not can)
		2:
			var v := Game.book_value(Game.coins)
			_sum_sub.text = "My crypto"
			_sum_value.text = Game.money(v)
			_sum_lines(v, _today(Game.coins, true), v - Game.book_cost(Game.coins))
			_sum_paid.visible = false
			var sph := Game.staking_per_hour()
			var mph := Game.mining_value_per_hour()
			_sum_right_sub.text = "Earns"
			_sum_right.text = Game.money_short(sph + mph) + " /h"
			_sum_right_note.visible = sph + mph > 0.0
			_sum_right_note.text = "from locks + mining" if sph > 0.0 and mph > 0.0 else ("from locks" if sph > 0.0 else "from mining")
			_mood_box.visible = true
			_reinvest_box.visible = false
			_mood_label.text = mood_line()
			_mood_sub.text = Game.mood_blurb()
			_alert_l.text = alert_line()
			_alert_l.visible = _alert_l.text != ""
			_mood_bar.queue_redraw()
			_set_news(_news_rows[_news_rows.size() - 1], _latest_news("coin"))
			var cmine: Array = []
			var crest: Array = []
			var cowned := _owned_set("coins", Game.coins)
			for c in _ordered(Data.COINS, "coins"):
				if cowned.has(c[0]):
					cmine.append(c)
				else:
					crest.append(c)
			_place("coins", cmine, crest, _coin_rows, _my_coins, _all_coins, _my_coins_l, _all_coins_l)
			for c in cmine + crest:
				_fill_coin(c)


func _fill_share(st: Array) -> void:
	var r: Row = _share_rows.get(st[0])
	if r == null:
		return   # made in a moment (Page.later)
	var held := Game.holding(Game.shares, st[0])
	var p := Game.price(st[0])
	# Market rows: the price. Yours: what you hold is worth, the price below.
	if held > 0.0:
		# A narrow row (a fold's cover, an app window) drops the word "shares", then the price.
		var q := qty_short(held)
		var pt := AssetDetail.price_text(p)
		r.set_texts_change(st[1], _sub_alts(r, ["%s shares · %s" % [q, pt], "%s · %s" % [q, pt], "%s shares" % q, q]), Game.money_short(held * p), Game.change_pct(st[0], 1440))
	else:
		# Its ticker (news names it) and what it pays, so shares compare without
		# opening each one. How much it swings is on its own page.
		var dp := AssetDetail.pct_text(AssetDetail.div_pct_day(st[0]))
		r.set_texts_change(st[1], _sub_alts(r, ["%s · Pays %s a day" % [st[0], dp], "%s · %s a day" % [st[0], dp], String(st[0])]), AssetDetail.price_text(p), Game.change_pct(st[0], 1440))


func _fill_coin(c: Array) -> void:
	var r: Row = _coin_rows.get(c[0])
	if r == null:
		return
	var held := Game.holding(Game.coins, c[0]) + Game.staked(c[0])
	var cp := Game.price(c[0])
	if held > 0.0:
		var cq := "%s %s" % [AssetDetail.qty_sum([Game.holding(Game.coins, c[0]), Game.staked(c[0])]), c[0]]
		r.set_texts_change(c[1], _sub_alts(r, ["%s · %s" % [cq, AssetDetail.price_text(cp)], cq, AssetDetail.qty_sum([Game.holding(Game.coins, c[0]), Game.staked(c[0])])]), Game.money_short(held * cp), Game.change_pct(c[0], 1440))
	else:
		# The % is how far the price typically moves, not what it pays: say so.
		var sw := swing_text(c[0])
		r.set_texts_change(c[1], _sub_alts(r, ["%s · %s" % [c[0], sw], sw, String(c[0])]), AssetDetail.price_text(cp), Game.change_pct(c[0], 1440))


# ---- the Invest tab's app cards (1.7) ---------------------------------------

func _prop_lock_card(parent: Control) -> Control:
	## C1: "Property · Opens at £5M net worth", its line (the problem, then
	## the answer) and how far along, as a thin bar.
	var v := card(parent)
	var sp := padded(v, 16, 6)
	sp.add_child(UI.label("Property", UI.FS_BODY, UI.TEXT, true))
	_prop_lock_sub = UI.label("", UI.FS_CAPTION, UI.SUB)
	sp.add_child(_prop_lock_sub)
	var line := UI.label(String(Game.unlock_def("property").get("line", "")), UI.FS_CAPTION, UI.SUB)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sp.add_child(line)
	_prop_bar = ColorRect.new()
	_prop_bar.color = UI.TRACK
	_prop_bar.custom_minimum_size = Vector2(0, 3)
	_prop_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(_prop_bar)
	_prop_fill = ColorRect.new()
	_prop_fill.color = UI.TEXT
	_prop_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prop_bar.add_child(_prop_fill)
	return v.get_parent()


func _refresh_prop_lock() -> void:
	_prop_lock_sub.text = Game.unlock_block("property")
	var p := Game.unlock_progress("property")
	_prop_fill.size = Vector2(roundf(_prop_bar.size.x * p), 3)


func _pc_card(tab: int) -> Control:
	## Shares or Crypto on the Invest tab: they live in an app on the PC now.
	## Installed: only what you hold and the button that opens the app, so the
	## prices under it come sooner. Before that: the app's icon and name, what
	## is missing, the button (it buys the PC first) and a row to the PC itself.
	var app := String(TAB_APP[tab])
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var v := card(box)
	var sp := padded(v, 16, 12)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	sp.add_child(h)
	var pic := PcIcons.View.new(app, 48.0, String(Data.pc_app(app).get("icon", "")))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pic)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(words)
	words.add_child(UI.label(String(Data.pc_app(app)["name"]), UI.FS_BODY, UI.TEXT, true))
	var line := UI.label("", UI.FS_CAPTION, UI.SUB)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(line)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 0)
	sp.add_child(wv)
	wv.add_child(UI.label("Your shares" if tab == 0 else "Your coins, locked ones too", UI.FS_CAPTION, UI.SUB))
	var worth := UI.display("", UI.FS_FIGURE)
	worth.name = "Worth"
	wv.add_child(worth)
	var b := button("Open in My PC", false)   # outlined: the rows below buy here too
	b.name = "OpenApp"
	b.pressed.connect(func(): _on_pc_card(tab, b))
	sp.add_child(b)
	var rc := card(box)
	var r := Row.new("desktop")
	r.name = "MyPcRow"
	r.pressed.connect(func():
		Kit.tick()
		PcRoute.open(self, ""))
	rc.add_child(r)
	# Installed: the market right here, so a phone buys without opening My PC.
	var lc := card(box)
	lc.get_parent().name = "MarketList"
	var rows := {}
	_pc_cards[tab] = {"rows_in": lc, "head": h, "line": line, "btn": b, "row": r, "worth": worth, "rc": rc.get_parent(), "box": box, "list": lc.get_parent(), "rows": rows}
	return box


func _on_pc_card(tab: int, b: Button) -> void:
	var app := String(TAB_APP[tab])
	if not Game.pc_owned():
		if not Game.can_buy_pc():
			Motion.shake(b)
			Kit.toast(Game.pc_buy_problem())
			return
		if Game.buy_pc():
			Kit.haptic("success")
			Kit.toast("PC bought · %s is ready" % Data.OS_NAME, true)
			Game.flush_changes()
			PcRoute.open(self, "")   # B11: as on Earn, a new PC opens My PC
		return
	Kit.tick()
	PcRoute.open(self, app)


func _refresh_pc_card(tab: int) -> void:
	var c: Dictionary = _pc_cards.get(tab, {})
	if c.is_empty():
		return
	var app := String(TAB_APP[tab])
	var nm := String(Data.pc_app(app)["name"])
	var line: Label = c["line"]
	var b: Button = c["btn"]
	var worth: Label = c["worth"]
	var r: Row = c["row"]
	var v := Game.book_value(Game.shares) if tab == 0 else Game.book_value(Game.coins)
	worth.text = Game.money(v)
	worth.get_parent().visible = v > 0.0
	var ready := Game.app_installed(app)
	(c["head"] as Control).visible = not ready
	r.visible = Game.pc_owned() and not ready   # installed: the button opens the PC
	(c["rc"] as Control).visible = r.visible   # no empty card (wide, it has a column of its own)
	if not Game.pc_owned():
		line.text = "Trade on a PC" if Game.can_buy_pc() else "Trade on a PC. Tap the tower to save up."   # its price is on the button
		b.text = "Buy a PC · %s" % Game.money_short(Game.pc_price())
		Page.set_enabled(b, Game.can_buy_pc())
	else:
		var p := Game.app_installing(app)
		if ready:
			line.text = ""
		elif p >= 0.0:
			line.text = "Installing · %d%% · %s left" % [int(p * 100.0), UI.dur(Game.app_install_left_s(app))]
		else:
			line.text = "Not installed · %s in App Installer" % Game.money_short(Game.app_price(app))
		b.text = "Open in My PC"
		Page.set_enabled(b, true, not ready)
	_refresh_market_list(tab, c)
	var apps := 0
	for a in Data.PC_APPS:
		if not bool(a["builtin"]) and Game.app_installed(String(a["id"])):
			apps += 1
	r.set_texts("My PC", "%s · %d app%s" % [Data.OS_NAME, apps, "" if apps == 1 else "s"])


func _refresh_market_list(tab: int, c: Dictionary) -> void:
	## The price list under the app's card once the app is installed: name,
	## price, day change, what a share pays (a coin: how far it swings), what you own.
	var show := Game.app_installed(String(TAB_APP[tab]))
	(c["list"] as Control).visible = show
	if not show:
		return
	# The rows are made when the list first shows: the first screen's now, the
	# rest over the next frames.
	var rows: Dictionary = c["rows"]
	var all: Array = Data.STOCKS if tab == 0 else Data.COINS
	if rows.is_empty():
		var room := first_rows(UI.ROW_H, 240.0)
		for i in all.size():
			if i < room:
				_market_row(tab, c, all[i])
			else:
				later(_market_row.bind(tab, c, all[i]))
		return
	for it in all:
		if rows.has(it[0]):
			_fill_market_row(tab, rows[it[0]], it)


func _market_row(tab: int, c: Dictionary, it: Array) -> void:
	var sym: String = it[0]
	var mr := _asset_row("share" if tab == 0 else "coin", sym)
	(c["rows_in"] as Control).add_child(mr)
	c["rows"][sym] = mr
	_fill_market_row(tab, mr, it)


func _asset_row(kind: String, sym: String) -> Row:
	## One share's or coin's row: its tile, name and price; a tap opens it.
	var r := Row.new()
	r.set_lead(AssetTile.new(sym))
	r.set_bold()
	_wrap(r)
	r.pressed.connect(func(): _open(kind, sym))
	return r


func _fill_market_row(tab: int, r: Row, it: Array) -> void:
	var sym: String = it[0]
	var p := Game.price(sym)
	var held := Game.holding(Game.shares, sym) if tab == 0 else Game.holding(Game.coins, sym) + Game.staked(sym)
	var tail := ("Pays %s a day" % AssetDetail.pct_text(AssetDetail.div_pct_day(sym))) if tab == 0 else swing_text(sym)
	var alts: Array
	if tab == 2:
		# A coin's ticker is on its page; here its line says how far it swings.
		alts = [tail] if held <= 0.0 else ["%s · %s owned" % [tail, qty_short(held)], "%s owned" % qty_short(held)]
	elif held > 0.0:
		var q := qty_short(held)
		alts = ["%s · %s · %s owned" % [sym, tail, q], "%s · %s owned" % [sym, q], "%s owned" % q]
	else:
		alts = ["%s · %s" % [sym, tail], String(sym)]
	r.set_texts_change(it[1], _sub_alts(r, alts), AssetDetail.price_text(p), Game.change_pct(sym, 1440))


func _sub_alts(r: Row, texts: Array) -> String:
	## _sub_fit, and again whenever the row's second line changes width (a
	## window opened, turned or resized after the row was first filled), so a
	## line that no longer fits takes its shorter words instead of a "...".
	r.set_meta("sub_alts", texts)
	if not r.has_meta("sub_alts_hooked"):
		r.set_meta("sub_alts_hooked", true)
		r.sub_l.resized.connect(func():
			if is_instance_valid(r) and r.sub_l.visible:
				var t := _sub_fit(r, r.get_meta("sub_alts"))
				if r.sub_l.text != t:
					r.sub_l.text = t)
	return _sub_fit(r, texts)


static func _sub_fit(r: Row, texts: Array) -> String:
	## The first of `texts` that fits the row's second line as it is laid
	## out now (an app window is narrower than Kit's column, so Kit.narrow()
	## alone can't tell). Before the row has a size: the first.
	var l := r.sub_l
	var w := l.size.x
	if w <= 1.0:
		return String(texts[0])
	var f := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	for t in texts:
		if f.get_string_size(String(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w + 0.5:
			return String(t)
	return String(texts[-1])


const RISK_LOW_X := 17.5 / 13.7
const RISK_MID_X := 29.0 / 13.7


static func risk_name(kind: String, sym: String) -> String:
	## Low / Med / High from how much the price swings (Data volatility).
	## Shares and coins have their own scales: coins all swing more.
	if kind == "share":
		for s in Data.STOCKS:
			if s[0] == sym:
				var v: float = Data.SECTOR_VOL.get(s[4], 0.006)
				return "Low" if v <= 0.005 else ("Medium" if v <= 0.007 else "High")
		return "Medium"
	# Coins: from the real typical day's move (Game.coin_day_swing), so the
	# word never promises less than it moves. Every coin swings a lot: "Low"
	# means calmer than the others, and the % goes with it (risk_swing).
	var sw := Game.coin_day_swing(sym)
	# 1.7's lines (17.5% and 29% at COIN_SWING_X 13.7), scaled with it so each coin keeps its word.
	return "Low" if sw <= Data.COIN_SWING_X * RISK_LOW_X else ("Medium" if sw <= Data.COIN_SWING_X * RISK_MID_X else "High")


static func _span(s: float) -> String:
	## A wait in words: phones say "56 min" under an hour; a computer keeps
	## the one style (UI.dur, which desktop_test holds every page to).
	if Kit.desktop:
		return UI.dur(s)
	if s < 3600.0:
		return "%d min" % maxi(1, int(ceil(s / 60.0)))
	return Plain.dur(s)


static func swing_text(sym: String) -> String:
	## A coin's typical move a day, in one wording everywhere: "Swings 11% a day".
	return "Swings %d%% a day" % int(round(Game.coin_day_swing(sym)))


static func risk_swing(sym: String) -> String:
	## A coin's risk word with its typical move a day: "Low 20%".
	return "%s %d%%" % [risk_name("coin", sym), int(round(Game.coin_day_swing(sym)))]


static func filled(b: Button) -> Button:
	## Phone drop-downs on the page get the same filled pill as those on a
	## company card: one look for one job, never a loose "▾" (a3 L17).
	UI.paint(b, UI.RAISED, UI.TEXT, 24)
	return b


func _sort_pill(key: String) -> Button:
	var b := filled(Kit.drop_pill(""))
	b.set_meta("list", key)
	b.pressed.connect(func():
		var opts: Array = []
		for o in SORTS:
			if o[0] != "pays" or key == "shares":
				opts.append([o[0], "Default order" if o[0] == "" else o[1]])
		Kit.pick("Sort", opts, _sort_mode(key), func(v):
			Kit.haptic("selection")
			Game.ui["sort"] = String(v)
			_sorted.clear()
			_paint_sort()
			refresh()))
	Kit.press_fx(b)
	_sort_pills.append(b)
	_paint_sort.call_deferred()
	return b


func _sort_mode(key: String) -> String:
	## The chosen order for this list. "Pays most" is for shares; coins then keep their own order.
	var mode := String(Game.ui.get("sort", ""))
	return "" if mode == "pays" and key != "shares" else mode


func _paint_sort() -> void:
	for b in _sort_pills:
		var mode := _sort_mode(String(b.get_meta("list", "")))
		var label := "Sort"
		for s in SORTS:
			if s[0] == mode and mode != "":
				label = String(s[1])   # the chosen order alone ("Rising ▾"): it fits a narrow app window
		b.text = label + "  " + UI.DROP
	_place_pills.call_deferred()


func _ordered(list: Array, key: String) -> Array:
	## The list in the chosen order. Kept until the player asks again, so a
	## row never jumps away just as it is tapped.
	var mode := _sort_mode(key)
	var keep: Array = _sorted.get(key, [])
	if keep.size() == 2 and keep[0] == mode:
		return keep[1]
	var out := list.duplicate()
	match mode:
		"up":
			out.sort_custom(func(a, b): return Game.change_pct(a[0], 1440) > Game.change_pct(b[0], 1440))
		"down":
			out.sort_custom(func(a, b): return Game.change_pct(a[0], 1440) < Game.change_pct(b[0], 1440))
		"pays":
			var pays := {}   # worked out once, not inside the sort
			for it in out:
				pays[it[0]] = AssetDetail.div_pct_day(it[0])
			out.sort_custom(func(a, b): return pays[a[0]] > pays[b[0]])
	_sorted[key] = [mode, out]
	return out


func _props_owned() -> Dictionary:
	## Owned properties. A home you just bought moves to "Yours" straight away
	## (rebuilt whenever the number owned changes, not only when the page opens).
	if _sorted.has("props_owned") and (_sorted["props_owned"] as Dictionary).size() == Game.props_owned():
		return _sorted["props_owned"]
	var out := {}
	for i in range(Game.property_count()):
		if Game.prop_owned(i):
			out[i] = true
	_sorted["props_owned"] = out
	return out


func _owned_set(key: String, book: Dictionary) -> Dictionary:
	## What counts as "Yours", worked out when the page is shown or a choice is
	## made, so a row never jumps between lists while you look (e.g. coins mined).
	var k := key + "_owned"
	if _sorted.has(k):
		return _sorted[k]
	var out := {}
	for sym in book.keys():
		if Game.holding(book, sym) + (Game.staked(sym) if key == "coins" else 0.0) > 0.0:
			out[sym] = true
	_sorted[k] = out
	return out


func _place(key: String, mine: Array, rest: Array, rows: Dictionary, my_v: VBoxContainer, all_v: VBoxContainer, my_l: Label, all_l: Label) -> void:
	## Puts rows into "Yours" and "Market"; only rebuilt when the split or order
	## changes. Every row stays in the tree: rows filtered out wait in a hidden list.
	var sig := ""
	for it in mine:
		sig += String(it[0]) + ","
	sig += "|"
	for it in rest:
		sig += String(it[0]) + ","
	var has_mine := not mine.is_empty()
	_counts[my_l].text = str(mine.size())
	my_l.get_parent().visible = has_mine
	my_v.get_parent().visible = has_mine
	# "Market" title only needed when there are two lists, or (wide) for the
	# drop-downs it then carries; an empty "Yours" line then hides.
	all_l.get_parent().visible = has_mine or _two
	my_l.get_parent().get_parent().visible = has_mine or not _two
	if _order_key.get(key, "") == sig:
		return
	_order_key[key] = sig
	# Rows not made yet: the first screen's now, the others in this same order
	# over the next frames. A new order asked for meanwhile makes the rest first
	# (before the old lines go, so the lines it adds go with them).
	finish_later()
	for v in [my_v, all_v]:
		for ch in v.get_children():
			if not (ch is Row):
				v.remove_child(ch)
				ch.queue_free()
	var room := first_rows(UI.ROW_H, 200.0)
	var late: Array = []
	var placed := {}
	for pair in [[mine, my_v], [rest, all_v]]:
		var at := 0
		if _two:
			room = first_rows(UI.ROW_H)   # side by side: both lists start near the top
		for it in pair[0]:
			var r: Row = rows.get(it[0])
			if r == null and room <= 0 and key != "props":
				late.append(_place_late.bind(key, it, pair[1], rows))
				continue
			if r == null:
				r = _asset_row("share" if key == "shares" else "coin", String(it[0]))
				rows[it[0]] = r
			room -= 1
			placed[r] = true
			if r.get_parent() != pair[1]:
				if r.get_parent() != null:   # a new row has not been anywhere yet
					r.get_parent().remove_child(r)
				pair[1].add_child(r)
			if at > 0:
				separator(pair[1])
				pair[1].move_child(pair[1].get_child(pair[1].get_child_count() - 1), at)
				at += 1
			pair[1].move_child(r, at)
			at += 1
	for r in rows.values():
		if not placed.has(r) and r.get_parent() != _park:
			if r.get_parent() != null:
				r.get_parent().remove_child(r)
			_park.add_child(r)
	for f in late:
		later(f)


func _place_late(key: String, it: Array, to: VBoxContainer, rows: Dictionary) -> void:
	## One more row at the end of its list (the order _place() chose).
	if to.get_child_count() > 0:
		separator(to)
	var r := _asset_row("share" if key == "shares" else "coin", String(it[0]))
	rows[it[0]] = r
	to.add_child(r)
	if key == "shares":
		_fill_share(it)
	else:
		_fill_coin(it)


func _property(i: int) -> void:
	Kit.tick()
	if Game.prop_owned(i):
		push_page.emit(PropertyDetail.new(i))
		return
	var p: Array = Data.property(i)
	var price := Game.prop_price(i)
	var rent := Game.rent_quote(i)
	Kit.sheet(p[0], "%s%s rent" % [Game.money(rent), "/h" if Kit.desktop else " /h"], [
		Kit.buy_action(price, func():
			if Game.buy_property(i):
				Kit.toast("You own " + String(p[0]), true),
			"Buy", func(c): return Plain.wait_fix(ItemsPage.wait_text(c))),
		{"text": "Close", "style": "plain"},
	])


# ---- desktop (Kit.desktop) ---------------------------------------------------
# A trading screen: the three markets as tabs in the header, the figures for
# the tab in one panel, the market as a sortable table, and what you own, the
# news in a column beside it when there is room, else
# around it. A row opens its page in the inspector; a right click offers Buy,
# Sell and Lock. Values in the table stay live, but the order only changes
# when the player sorts, picks a tab or comes back, so a row never moves away
# under the mouse.

const DK_SIDE_W := 368.0      # the column beside the market
const DK_SIDE_WIDE := 440.0   # ...on a roomy page (its tables keep their names whole)
const DK_MAIN_MIN := 600.0    # the market needs this much beside it
var _dk_stats: Array = []     # five DeskPanel.Stat figures; the tab names them
var _dk_hint: Label
var _dk_reinvest: HBoxContainer
var _dk_split: BoxContainer
var _dk_main: VBoxContainer
var _dk_side: VBoxContainer
var _dk_market: DeskPanel
var _dk_table: DeskTable
var _dk_set := ""             # the columns the table has now ("tab:level")
var _dk_mine: DeskPanel       # Your shares / property / crypto
var _dk_mine_t: DeskTable
var _dk_mine_set := -1
var _dk_news: DeskPanel
var _dk_news_t: DeskTable
var _dk_news_sig := ""
var _dk_pups: DeskPanel       # Property: the upgrades your homes can still take
var _dk_pups_t: DeskTable
var _dk_pups_more: Button     # Show all / Show fewer
var _dk_pups_all := false
var _dk_leads := {}           # "where:id" -> the logo or picture a row shows (reused)
var _dk_frozen := {}          # id -> sort values, kept until a sort, a tab or a visit
var _dk_wide := -1
var _dk_level := -1
var _dk_sum: DeskPanel
var _dk_sum_row: HBoxContainer


func _fit_column() -> void:
	if Kit.desktop:
		Plain.desk_fit(self)
		_dk_arrange()
		return
	super()


func _build_desk() -> void:
	_seg = Plain.DeskTabs.new(["Shares", "Property", "Crypto"])
	header_right.add_child(_seg)
	_seg.select(int(Game.ui.get("invest_tab", 0)))
	_seg.changed.connect(func(i: int):
		Game.ui["invest_tab"] = i
		_sorted.clear()
		_dk_frozen.clear()
		_dk_build_tables()
		refresh())
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_sorted.clear()
			_dk_frozen.clear())
	_sector = String(Game.ui.get("sector", ""))
	if _sector != "" and not Data.SECTORS.has(_sector):
		_sector = ""
	# The figures for the tab, and the reinvest switch on the right (Shares).
	var sum := DeskPanel.new("")
	body.add_child(sum)
	var sh := Plain.desk_row(24)
	sum.body.add_child(sh)
	var stats_box := VBoxContainer.new()
	stats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(stats_box)
	_dk_stats = Plain.desk_stats(stats_box, [["", "", true], ["", ""], ["", ""], ["", ""], ["", ""]], 5)
	_dk_sum = sum
	_dk_sum_row = sh
	_dk_reinvest = Plain.desk_row(10)
	_dk_reinvest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(_dk_reinvest)
	var rl := UI.label("Reinvest dividends", Kit.fs_secondary(), UI.TEXT)
	rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_reinvest.add_child(DeskUI.tip(rl, "Each payout buys more of the same share"))
	_reinvest_sw = Switch.new(Game.div_reinvest)
	_reinvest_sw.name = "ReinvestSwitch"
	_reinvest_sw.custom_minimum_size = Vector2(56, 32)
	_reinvest_sw.flat = false   # a faint wash under the mouse, like every desktop control
	_reinvest_sw.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 16))
	_reinvest_sw.set_meta("own_hover", true)
	_reinvest_sw.toggled_on.connect(func(on: bool):
		Game.div_reinvest = on
		Game.save_game()
		Kit.toast("Dividends now buy more shares" if on else "Dividends now pay cash"))
	_dk_reinvest.add_child(_reinvest_sw)
	_dk_hint = UI.label("", Kit.fs_caption(), Plain.sub_col())
	_dk_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum.body.add_child(_dk_hint)
	_hint = _dk_hint
	# The market beside what you own (or around it, when narrow).
	_dk_split = BoxContainer.new()
	_dk_split.add_theme_constant_override("separation", 16)
	body.add_child(_dk_split)
	_dk_main = Plain.desk_col(16)
	_dk_split.add_child(_dk_main)
	_dk_side = Plain.desk_col(16)
	_dk_side.size_flags_horizontal = Control.SIZE_FILL
	_dk_side.custom_minimum_size.x = DK_SIDE_W
	_dk_split.add_child(_dk_side)
	_dk_market = DeskPanel.new("Market", true)
	_sector_pill = Kit.drop_pill("")
	_sector_pill.tooltip_text = "Show one sector"
	_sector_pill.pressed.connect(func():
		var opts: Array = [["", "All sectors"]]
		for sec in Data.SECTORS:
			opts.append([sec, sec])
		Kit.pick("Sector", opts, _sector, func(v):
			_sector = String(v)
			Game.ui["sector"] = _sector
			_dk_frozen.clear()
			_paint_chips()
			refresh()))
	_dk_market.header_right.add_child(_sector_pill)
	_paint_chips()
	_prop_pill = Kit.drop_pill("")
	_prop_pill.tooltip_text = "All, the ones you can buy now, or the ones still out of reach"
	_prop_pill.pressed.connect(func():
		Kit.pick("Show", [[0, "All"], [1, "Can buy"], [2, "Locked"]], _prop_filter, func(v):
			_prop_filter = int(v)
			_dk_frozen.clear()
			_paint_prop_pill()
			refresh()))
	_dk_market.header_right.add_child(_prop_pill)
	_paint_prop_pill()
	_dk_mine = DeskPanel.new("Yours", true)
	_dk_news = DeskPanel.new("News", true)
	var all_news := DeskUI.button("All news", "plain", "Every headline that moved a price")
	all_news.custom_minimum_size.y = 32
	all_news.pressed.connect(func():
		push_page.emit(NewsPage.new({0: 1, 2: 2}.get(_seg.index, 0))))
	_dk_news.header_right.add_child(all_news)
	_dk_news_t = DeskTable.new([
		{"key": "head", "title": "Headline", "sortable": false},
		{"key": "move", "title": "Move", "width": 106, "align": "right", "sortable": false},
	])
	_dk_news_t.selectable = false
	# A headline wraps to two lines instead of an ellipsis; only that row grows (_dk_fit_news).
	_dk_news_t.row_clicked.connect(func(id):
		var s := String(id).get_slice("|", 0)
		var k := "share" if not Game._stock(s).is_empty() else ("coin" if not Game._coin(s).is_empty() else "")
		if k != "":
			_dk_open_row(s))
	_dk_news.body.add_child(_dk_news_t)
	_dk_pups = DeskPanel.new("Upgrades to do", true)
	# Grouped by home: the home's name once, its upgrades under it, so the
	# names keep their room (a Home column cut both to "Back Row Ter...").
	_dk_pups_t = DeskTable.new([
		{"key": "name", "title": "Upgrade", "min": 138, "sortable": false},
		{"key": "gain", "title": "Rent/h", "width": 74, "align": "right", "sortable": false, "tip": "What it adds to that home's rent an hour"},
		{"key": "cost", "title": "Cost", "width": 74, "align": "right", "sortable": false},
	])
	_dk_pups_more = DeskUI.button("Show all", "plain")
	_dk_pups_more.custom_minimum_size.y = 32
	_dk_pups_more.pressed.connect(func():
		_dk_pups_all = not _dk_pups_all
		_dk_refresh_pups())
	_dk_pups.header_right.add_child(_dk_pups_more)
	_dk_pups_t.name = "UpgradeTable"
	_dk_pups_t.selectable = false
	_dk_pups_t.row_clicked.connect(func(id): _dk_open_row(String(id).get_slice(":", 0)))
	_dk_pups.body.add_child(_dk_pups_t)
	for n in [_dk_market, _dk_mine, _dk_pups, _dk_news]:
		_dk_main.add_child(n)
	_dk_build_tables()
	Kit.layout_changed.connect(func(_l: bool):
		if not Kit.pane_open and _dk_table != null:
			_dk_table.select(null))


func _dk_arrange() -> void:
	## Beside or under: the market and the column of what you own, from the
	## page's own width; and the market's columns from the room it has.
	if _dk_split == null or _dk_market == null:
		return
	var cw := Plain.desk_width()
	# The figures: five across, or three a row with the switch under them.
	var roomy := cw >= 780.0
	(_dk_stats[0].get_parent() as GridContainer).columns = 5 if roomy else 3
	var rto: Control = _dk_sum_row if roomy else _dk_sum.body
	if _dk_reinvest.get_parent() != rto:
		_dk_reinvest.get_parent().remove_child(_dk_reinvest)
		rto.add_child(_dk_reinvest)
	var wide := cw >= DK_MAIN_MIN + 16.0 + DK_SIDE_W
	var sw := DK_SIDE_WIDE if cw >= 1360.0 else DK_SIDE_W
	_dk_side.custom_minimum_size.x = sw
	if int(wide) != _dk_wide:
		_dk_wide = int(wide)
		_dk_side.visible = wide
		# Narrow: what you own first, then the market and the news.
		var order: Array = [_dk_market, _dk_mine, _dk_pups, _dk_news] if wide else [_dk_mine, _dk_pups, _dk_market, _dk_news]
		for i in order.size():
			var n: Control = order[i]
			var to: Control = _dk_main if (not wide or i == 0) else _dk_side
			if n.get_parent() != to:
				n.get_parent().remove_child(n)
				to.add_child(n)
			to.move_child(n, -1)
	var tw := cw - (sw + 16.0 if wide else 0.0)
	# 3: the widest, with room for the 7-day line too.
	var level := 3 if tw >= 1000.0 else (2 if tw >= 820.0 else (1 if tw >= 640.0 else 0))
	if level != _dk_level:
		_dk_level = level
		_dk_build_tables()
		refresh()


func _dk_cols(tab: int, level: int) -> Array:
	## The market's columns for a tab; narrower tables drop the extras first.
	var full := level >= 2
	var spark := level >= 3
	var mid := level >= 1
	var c: Array = []
	match tab:
		0:
			# Wide: the name keeps its own width and the ticker sits right beside
			# it (the spare room goes after the ticker, not between the two).
			c.append({"key": "name", "title": "Company", "min": 138, "semibold": true, "width": _dk_name_w(Data.STOCKS) if full else 0})
			if full:
				c.append({"key": "tick", "title": "Ticker", "width": 70})
				c.append({"key": "sector", "title": "Sector", "width": 96} if spark else {"key": "sector", "title": "Sector", "min": 92})
				# The spare room: the last 7 days as a small line (sorts by the week's move).
				if spark:
					c.append({"key": "spark", "title": "7 days", "min": 110, "align": "right", "tip": "The price over the last 7 days. Click to sort by the week's move."})
			c.append({"key": "price", "title": "Price", "width": 106, "align": "right"})
			c.append({"key": "ch", "title": "1D", "width": 92, "align": "right", "tip": "How far the price moved in the last day"})
			if mid:
				c.append({"key": "pays", "title": "Pays/day", "width": 96, "align": "right", "tip": "Dividends a day as a share of today's price, paid every hour"})
			if full:
				c.append({"key": "held", "title": "Holding", "width": 96, "align": "right"})
			c.append({"key": "val", "title": "Value", "width": 102, "align": "right", "tip": "What your shares are worth now"})
		1:
			c.append({"key": "name", "title": "Property", "min": 138, "semibold": true})
			if mid:
				c.append({"key": "place", "title": "Where", "min": 104, "ratio": 0.8})
			c.append({"key": "price", "title": "Price", "width": 102, "align": "right", "tip": "What it costs (yours: what it is worth now)"})
			c.append({"key": "rent", "title": "Rent/h", "width": 96, "align": "right"})
			if full:
				c.append({"key": "back", "title": "Pays back", "width": 96, "align": "right", "tip": "Price divided by rent: how long the rent takes to pay for it"})
			c.append({"key": "state", "title": "Status", "width": 120, "align": "right"})
		_:
			c.append({"key": "name", "title": "Coin", "min": 126, "semibold": true, "width": _dk_name_w(Data.COINS) if full else 0})
			if full:
				c.append({"key": "tick", "title": "Ticker", "width": 70} if spark else {"key": "tick", "title": "Ticker", "min": 70})
				if spark:
					c.append({"key": "spark", "title": "7 days", "min": 110, "align": "right", "tip": "The price over the last 7 days. Click to sort by the week's move."})
			c.append({"key": "price", "title": "Price", "width": 116, "align": "right"})
			c.append({"key": "ch", "title": "1D", "width": 92, "align": "right", "tip": "How far the price moved in the last day"})
			if mid:
				c.append({"key": "risk", "title": "Risk", "width": 110, "align": "right", "tip": "How much the price typically moves in a day"})
			if full:
				c.append({"key": "held", "title": "Holding", "width": 96, "align": "right", "tip": "Free and locked together"})
			c.append({"key": "val", "title": "Value", "width": 102, "align": "right"})
	return c


static func _dk_name_w(list: Array) -> float:
	## The widest name in a market, in the table's semibold body size.
	var w := 0.0
	for it in list:
		w = maxf(w, UI.SEMI.get_string_size(String(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_body()).x)
	return ceilf(w) + 12.0


func _dk_build_tables() -> void:
	## (Re)makes the market table for this tab and width, and the table of
	## what you own; keeps the sort and the chosen row.
	if _dk_market == null:
		return
	var tab: int = _seg.index
	var want := "%d:%d" % [tab, maxi(0, _dk_level)]
	if want != _dk_set:
		_dk_set = want
		var key := "val" if tab != 1 else "price"
		var asc := tab == 1   # property: cheapest first, the next one to aim for
		var sel = null
		if _dk_table != null:
			sel = _dk_table.selected
			if String(_dk_table.get_meta("tab", "")) == str(tab):
				key = _dk_table.sort_key
				asc = _dk_table.sort_asc
			else:
				sel = null
			_dk_table.get_parent().remove_child(_dk_table)
			_dk_table.queue_free()
		var cols := _dk_cols(tab, maxi(0, _dk_level))
		var has_key := false
		for c in cols:
			has_key = has_key or String(c["key"]) == key
		if not has_key:
			key = "price"
		# Shares and coins: what you hold stays at the top of the market in any sort.
		_dk_table = DeskTable.new(cols, key, asc) if tab == 1 else PinTable.new(cols, key, asc)
		_dk_table.set_meta("tab", str(tab))
		_dk_table.name = "MarketTable"
		_dk_table.selected = sel
		_dk_table.row_clicked.connect(_dk_open_row)
		_dk_table.row_context.connect(_dk_context)
		_dk_table.sort_changed.connect(func(_k: String, _a: bool):
			_dk_frozen.clear()
			refresh())
		_dk_market.body.add_child(_dk_table)
	if _dk_mine_set != tab:
		_dk_mine_set = tab
		if _dk_mine_t != null:
			_dk_mine_t.get_parent().remove_child(_dk_mine_t)
			_dk_mine_t.queue_free()
		var mc: Array = [{"key": "name", "title": "Name", "min": 104, "semibold": true}]
		if tab == 1:
			mc.append({"key": "rent", "title": "Rent/h", "width": 88, "align": "right"})
			mc.append({"key": "val", "title": "Value", "width": 92, "align": "right"})
		else:
			mc.append({"key": "val", "title": "Value", "width": 84, "align": "right"})
			mc.append({"key": "pl", "title": "Profit", "width": 78, "align": "right", "tip": "What it is worth now, less what you paid"})
		_dk_mine_t = DeskTable.new(mc, "val", false)
		_dk_mine_t.name = "MineTable"
		_dk_mine_t.selectable = false
		_dk_mine_t.set_empty_text(["No shares yet", "No property yet", "No coins yet"][tab])
		_dk_mine_t.row_clicked.connect(_dk_open_row)
		_dk_mine_t.sort_changed.connect(func(_k: String, _a: bool):
			_dk_frozen.clear()
			refresh())
		_dk_mine_t.row_context.connect(_dk_context)
		_dk_mine.body.add_child(_dk_mine_t)
		_dk_mine.set_title(["Your shares", "Your property", "Your crypto"][tab])
	_sector_pill.visible = tab == 0
	_prop_pill.visible = tab == 1
	_dk_news.visible = tab != 1
	_dk_pups.visible = tab == 1
	_dk_news_sig = ""


func _dk_lead(where: String, id) -> Control:
	## The small logo at a share's or coin's row. (Property rows have none:
	## each little scene has a red sun, and a page keeps one red.)
	var k := "%s:%s" % [where, str(id)]
	if _dk_leads.has(k) and is_instance_valid(_dk_leads[k]):
		return _dk_leads[k]
	var c := AssetTile.new(str(id), 24.0)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dk_leads[k] = c
	return c


func _dk_spark(sym: String) -> Variant:
	## The 7-day line for a market row: one per symbol, reused, redrawn only
	## when its price moves. Only the widest table has the column.
	if _dk_level < 3:
		return ""
	var k := "spark:" + sym
	var had = _dk_leads.get(k, null)   # untyped: a rebuilt table frees the old line
	if had == null or not is_instance_valid(had):
		had = PriceChart.Spark.new(sym)
		_dk_leads[k] = had
	(had as PriceChart.Spark).poke()
	return had


func _notification(what: int) -> void:
	# Logos waiting out of a table (a row filtered away) go with the page.
	if what == NOTIFICATION_PREDELETE:
		for c in _dk_leads.values():
			if is_instance_valid(c) and (c as Node).get_parent() == null:
				(c as Node).free()


func _dk_sort(id, vals: Dictionary) -> Dictionary:
	## Sort values as they were when the order was last set.
	if not _dk_frozen.has(id):
		_dk_frozen[id] = vals
	return _dk_frozen[id]


static func _dk_prop(id) -> int:
	## Property rows have ids "p3" (tables compare ids as text): the index, or -1.
	var s := str(id)
	return int(s.substr(1)) if s.begins_with("p") and s.substr(1).is_valid_int() else -1


func _dk_open_row(id) -> void:
	## Opens a row's page in the inspector; the market marks that row (and
	## goes back to what it had if the frame didn't take the page).
	if id == null:
		return
	var was = _dk_table.selected
	var p: Page
	if _dk_prop(id) >= 0:
		p = PropertyDetail.new(_dk_prop(id))
	else:
		p = AssetDetail.new("share" if not Game._stock(str(id)).is_empty() else "coin", str(id))
	Kit.tick()
	push_page.emit(p)
	var took := is_instance_valid(p) and not p.is_queued_for_deletion()
	_dk_table.select((id if _dk_table.row_button(id) != null else null) if took else was)


func _dk_context(id, at: Vector2) -> void:
	## Right click: trade straight from the table.
	if id == null:
		return
	var items: Array = []
	if _dk_prop(id) >= 0:
		var i := _dk_prop(id)
		if Game.prop_owned(i):
			items.append({"text": "Open", "call": func(): _dk_open_row(id)})
		else:
			items.append({"text": "Buy · " + Plain.money(Game.prop_price(i)), "call": func(): _property(i)})
			items.append({"text": "Details", "call": func(): _dk_open_row(id)})
		ContextMenu.open(at, items)
		return
	var sym := String(id)
	var k := "share" if not Game._stock(sym).is_empty() else "coin"
	var book := Game.shares if k == "share" else Game.coins
	items.append({"text": "Buy " + sym, "call": func():
		if Game.cash < 0.01:
			Kit.toast("No cash to spend")
		else:
			TradeSheet.open(k, sym, "buy")})
	if Game.holding(book, sym) > 0.0:
		items.append({"text": "Sell " + sym, "call": func(): TradeSheet.open(k, sym, "sell")})
		if k == "coin" and AssetDetail.lock_label(sym) != "Unlock":   # an ended lock is unlocked first, on its page
			items.append({"text": AssetDetail.lock_label(sym), "call": func(): TradeSheet.open(k, sym, "lock")})
	items.append({"sep": true})
	items.append({"text": "Open " + String((Game._stock(sym) if k == "share" else Game._coin(sym))[1]), "call": func(): _dk_open_row(sym)})
	ContextMenu.open(at, items)


func _refresh_desk() -> void:
	if _dk_table == null:
		return
	if not Kit.pane_open and _dk_table.selected != null:
		_dk_table.select(null)
	var tab: int = _seg.index
	var hints := ["Shares pay every hour. Right click to buy.", "Rent pays every hour.", "Prices swing. Lock coins to earn."]
	var none: bool = [Game.shares.is_empty(), Game.props.is_empty(), Game.coins.is_empty()][tab]
	_dk_hint.text = hints[tab]
	_dk_hint.visible = none
	_dk_reinvest.visible = false
	for s in _dk_stats:
		(s as Control).visible = true
	match tab:
		0:
			_dk_refresh_shares()
		1:
			_dk_refresh_props()
		_:
			_dk_refresh_coins()
	if tab != 1:
		_dk_refresh_news(tab == 2)


func _dk_stat(i: int, cap: String, val: String, tip := "", col: Color = UI.TEXT) -> void:
	var s: DeskPanel.Stat = _dk_stats[i]
	s.cap.text = cap
	s.set_value(val, col)
	s.tooltip_text = tip


static func _dk_move(v: float, today: float) -> String:
	## Today's move of a holding as a % ("▲ +1.2%"), or a dash with nothing held.
	if v <= 0.0:
		return "-"
	var pct := today / maxf(v - today, 0.01) * 100.0
	return ("▲ +" if pct >= 0.0 else "▼ −") + "%.1f%%" % absf(pct)


static func div_capped() -> bool:
	## All dividends together have reached the cap (Game.dividends_capped()).
	return Game.dividends_capped()


static func div_cap_note() -> String:
	## One plain line for when dividends are capped, with the part still paid.
	if not div_capped():
		return ""
	var sc := Game.dividend_cap_scale()
	return "Dividends capped by company income: %d%% paid now." % int(round(sc * 100.0))


static func gain_moved(v: float, cost: float) -> bool:
	## One rule for every profit figure (summary, tables, chart, pane): a
	## gain under 0.05% of what you paid (or a penny) reads as "No change".
	return absf(v - cost) >= maxf(0.01, cost * 0.0005)


static func _dk_gain(v: float, cost: float) -> String:
	if v <= 0.0:
		return "-"
	if not gain_moved(v, cost):
		return "No change"
	return ("+" if v - cost >= 0.0 else "−") + Plain.money(absf(v - cost))


func _dk_refresh_shares() -> void:
	var v := Game.book_value(Game.shares)
	var cost := Game.book_cost(Game.shares)
	var dph := Game.dividends_per_hour()
	var today := _today(Game.shares, false)
	var paid_out := float(Game.counters.get("dividends_earned", 0.0))
	_dk_stat(0, "My shares", Game.money(v), "What all your shares are worth at today's prices")
	_dk_stat(1, "Today", _dk_move(v, today), "How your shares moved in the last day: %s%s" % ["+" if today >= 0.0 else "−", Plain.money(absf(today))], UI.change_color(today) if v > 0.0 else Plain.sub_col())
	_dk_stat(2, "Profit", _dk_gain(v, cost), "Worth %s, paid %s. Prices only: dividends are counted apart." % [Plain.money(v), Plain.money(cost)], UI.change_color(v - cost) if v > 0.0 and gain_moved(v, cost) else UI.TEXT)
	_dk_stat(3, "Dividends", UI.per_h(dph), "Paid on the hour. Next in %s." % UI.dur(Game.next_dividend_in()))
	_dk_stat(4, "Paid so far", "+" + Plain.money(paid_out) if paid_out >= 0.01 else Game.CUR + "0", "Every dividend your shares have paid")
	_dk_reinvest.visible = dph > 0.0
	var rows: Array = []
	var mine: Array = []
	for st in Data.STOCKS:
		var sym: String = st[0]
		var held := Game.holding(Game.shares, sym)
		var p := Game.price(sym)
		var ch := Game.change_pct(sym, 1440)
		var pays := AssetDetail.div_pct_day(sym)
		var val := held * p
		var tip := "%s (%s) · %s · %s risk\nPays %s a share an hour: %s a day at today's price" % [st[1], sym, st[4], risk_name("share", sym), AssetDetail.price_text(Game.dividend_rate(sym)), AssetDetail.pct_text(pays)]
		if held > 0.0:
			tip += "\nYou hold %s shares, worth %s" % [qty_short(held), Plain.money(val)]
		if _sector == "" or st[4] == _sector:
			rows.append({"id": sym, "lead": _dk_lead("m", sym), "tip": tip, "pin": held > 0.0,
				"cells": {"name": st[1], "tick": sym, "sector": String(st[4]), "spark": _dk_spark(sym), "price": AssetDetail.price_text(p), "ch": AssetDetail.change_text(ch),
					"pays": AssetDetail.pct_text(pays), "held": qty_short(held) if held > 0.0 else "", "val": Plain.money(val) if held > 0.0 else ""},
				"sort": _dk_sort(sym, {"name": String(st[1]), "tick": sym, "sector": String(st[4]), "spark": PriceChart.Spark.week_change(sym) if _dk_level >= 3 else 0.0, "price": p, "ch": ch, "pays": pays, "held": held, "val": val}),
				"colors": {"ch": UI.change_color(ch), "sector": Plain.sub_col()}})
		if held > 0.0:   # live: a share bought a moment ago is here at once
			mine.append(_dk_mine_row(sym, held, Game.shares, tip))
	_dk_table.set_rows(rows)
	_dk_table.set_empty_text("No shares in this sector")
	_dk_mine_t.set_rows(mine)


func _dk_mine_row(sym: String, held: float, book: Dictionary, tip: String) -> Dictionary:
	var p := Game.price(sym)
	var val := held * p
	var paid: float = float(book[sym]["cost"]) if book.has(sym) else 0.0
	var gain := val - paid
	var pl := ("+" if gain >= 0.0 else "−") + Plain.money(absf(gain))
	if paid <= 0.0:
		pl = "Mined"
	var name := String((Game._stock(sym) if book == Game.shares else Game._coin(sym))[1])
	return {"id": sym, "lead": _dk_lead("y", sym), "tip": tip + ("\nPaid %s" % Plain.money(paid) if paid > 0.0 else ""),
		"cells": {"name": name, "val": Plain.money(val), "pl": pl},
		"sort": _dk_sort("y:" + sym, {"val": val, "pl": gain}),
		"colors": {"pl": UI.change_color(gain) if paid > 0.0 and absf(gain) >= val * 0.0005 else Plain.sub_col()}}


func _dk_refresh_props() -> void:
	_dk_stat(0, "My property", Game.money(Game.props_value()), "What your homes and offices are worth now")
	_dk_stat(1, "Owned", "%d of %d" % [Game.props_owned(), Game.property_count()], "Island estates join the list once the Rebirth tree opens them")
	_dk_stat(2, "Rent", UI.per_h(Game.rent_shown_h()), "Paid every hour, as part of your income")
	var best := -1
	for i in range(Game.property_count()):
		if not Game.prop_owned(i) and Game.cash >= Game.prop_price(i) and (best < 0 or Game.prop_price(i) > Game.prop_price(best)):
			best = i
	_dk_stat(3, "Best you can buy", String(Data.property(best)[0]) if best >= 0 else "-", ("%s for %s rent" % [Plain.money(Game.prop_price(best)), UI.per_h(Game.rent_quote(best))]) if best >= 0 else "Nothing in reach yet")
	(_dk_stats[4] as Control).visible = false
	var rows: Array = []
	var mine: Array = []
	for i in range(Game.property_count()):
		var p: Array = Data.property(i)
		var own := Game.prop_owned(i)
		var price := Game.prop_value(i) if own else Game.prop_price(i)
		var rent := Game.prop_rent(i) if own else Game.rent_quote(i)
		var can := Game.cash >= Game.prop_price(i)
		var back_h := Game.prop_price(i) / maxf(rent, 0.0001)
		var state := "Owned" if own else ("Can buy" if can else Plain.money(Game.prop_price(i) - Game.cash) + " to go")
		var tip := "%s · %s\n%s for %s rent: pays for itself in about %s" % [p[0], p[1], Plain.money(Game.prop_price(i)), UI.per_h(rent), Plain.dur(back_h * 3600.0)]
		if not own:
			var wait := Plain.wait_fix(ItemsPage.wait_text(Game.prop_price(i)))
			if not can and wait != "":
				tip += "\nAfford in " + wait
		if own:
			mine.append({"id": "p%d" % i, "tip": tip,
				"cells": {"name": p[0], "rent": Plain.money(rent), "val": Plain.money(price)},
				"sort": _dk_sort("y:p%d" % i, {"rent": rent, "val": price})})
		if not own and not (_prop_filter == 0 or (_prop_filter == 1 and can) or (_prop_filter == 2 and not can)):
			continue
		rows.append({"id": "p%d" % i, "tip": tip,
			"cells": {"name": p[0], "place": p[1], "price": Plain.money(price), "rent": Plain.money(rent), "back": Plain.dur(back_h * 3600.0), "state": state},
			"sort": _dk_sort("p%d" % i, {"name": String(p[0]), "place": String(p[1]), "price": price, "rent": rent, "back": back_h, "state": 0 if own else (1 if can else 2)}),
			"colors": {"state": UI.TEXT if own or can else Plain.sub_col(), "price": UI.TEXT if own or can else Plain.sub_col()}})
	_dk_table.set_rows(rows)
	_dk_table.set_empty_text("Nothing to show with this filter")
	_dk_mine_t.set_rows(mine)
	_dk_refresh_pups()


const DK_PUPS_MAX := 6   # the cheapest few upgrades across your homes, until Show all


func _dk_refresh_pups() -> void:
	## Every upgrade your homes can still take (the same sums the home's own
	## page shows and charges: Game.improve_property): the cheapest few, or
	## all of them, grouped under their home. A home's line opens it.
	var all: Array = []
	for i in range(Game.property_count()):
		if not Game.prop_owned(i):
			continue
		var imps: Array = Game.props[str(i)]["imps"]
		var extra := 0.0
		for k in range(imps.size()):
			if imps[k]:
				extra += float(Data.IMPROVEMENTS[k][2])
		var base := (Game.prop_rent(i) - Game.prop_lease()) / (1.0 + extra)   # the lease never grows with improvements
		for k in range(imps.size()):
			if imps[k]:
				continue
			var imp: Array = Data.IMPROVEMENTS[k]
			all.append({"i": i, "k": k, "cost": Game.prop_price(i) * float(imp[1]), "gain": base * float(imp[2])})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["cost"]) < float(b["cost"]))
	var more := all.size() > DK_PUPS_MAX
	var shown: Array = all if (_dk_pups_all or not more) else all.slice(0, DK_PUPS_MAX)
	# Homes in the order of their cheapest upgrade shown; under each, its own
	# upgrades cheapest first.
	var homes: Array = []
	var by_home := {}
	for u in shown:
		var i: int = u["i"]
		if not by_home.has(i):
			by_home[i] = []
			homes.append(i)
		(by_home[i] as Array).append(u)
	var rows: Array = []
	var n := 0
	for i in homes:
		var home := String(Data.property(i)[0])
		var left := 0
		for u in all:
			left += 1 if int(u["i"]) == i else 0
		rows.append({"id": "p%d" % i, "tip": "%s: %d upgrade%s to do. Click to open it." % [home, left, "" if left == 1 else "s"],
			"cells": {"name": home}, "colors": {"name": Plain.sub_col()}})
		for u in by_home[i]:
			var imp: Array = Data.IMPROVEMENTS[int(u["k"])]
			var cost: float = u["cost"]
			var can := Game.cash >= cost
			var tip := "%s at %s: %s for %s rent\nPays for itself in about %s. Click to open %s." % [imp[0], home, Plain.money(cost), UI.per_h(float(u["gain"]), true), Plain.dur(cost / maxf(float(u["gain"]), 0.0001) * 3600.0), home]
			if not can:
				var wait := Plain.wait_fix(ItemsPage.wait_text(cost))
				tip += "\nNeed %s more" % Plain.money(cost - Game.cash) + (" · Afford in " + wait if wait != "" else "")
			# An upgrade sits a step in from its home (a small blank lead).
			var pad: Control = _dk_leads.get("pu:%d" % n, null)
			if pad == null:
				pad = Control.new()
				pad.custom_minimum_size = Vector2(4, 1)
				_dk_leads["pu:%d" % n] = pad
			n += 1
			rows.append({"id": "p%d:%d" % [i, int(u["k"])], "tip": tip, "lead": pad,
				"cells": {"name": String(imp[0]), "gain": "+" + Plain.money(float(u["gain"])), "cost": Plain.money(cost)},
				"colors": {"cost": Plain.afford_col(can)}})
	_dk_pups_t.set_rows(rows)
	_dk_pups.visible = not rows.is_empty()
	_dk_pups.set_title(("Upgrades to do · %d of %d" % [shown.size(), all.size()]) if shown.size() < all.size() else "Upgrades to do · %d" % all.size())
	_dk_pups_more.visible = more
	_dk_pups_more.text = "Show fewer" if _dk_pups_all else "Show all"


func _dk_refresh_coins() -> void:
	var v := Game.book_value(Game.coins)
	var cost := Game.book_cost(Game.coins)
	var today := _today(Game.coins, true)
	var sph := Game.staking_per_hour()
	var mph := Game.mining_value_per_hour()
	_dk_stat(0, "My crypto", Game.money(v), "Free and locked coins at today's prices")
	_dk_stat(1, "Today", _dk_move(v, today), "How your coins moved in the last day: %s%s" % ["+" if today >= 0.0 else "−", Plain.money(absf(today))], UI.change_color(today) if v > 0.0 else Plain.sub_col())
	_dk_stat(2, "Profit", _dk_gain(v, cost), "Worth %s, paid %s. Mined coins cost nothing." % [Plain.money(v), Plain.money(cost)], UI.change_color(v - cost) if v > 0.0 and gain_moved(v, cost) else UI.TEXT)
	_dk_stat(3, "Earns", UI.per_h(sph + mph), "Locks %s · Mining %s" % [UI.per_h(sph), UI.per_h(mph)])
	_dk_stat(4, "Mood", mood_line(), Game.mood_blurb(), mood_color(Game.coin_mood()))
	var rows: Array = []
	var mine: Array = []
	for c in Data.COINS:
		var sym: String = c[0]
		var free := Game.holding(Game.coins, sym)
		var locked := Game.staked(sym)
		var held := free + locked
		var p := Game.price(sym)
		var ch := Game.change_pct(sym, 1440)
		var val := held * p
		var tip := "%s (%s) · %s risk" % [c[1], sym, risk_name("coin", sym)]
		if held > 0.0:
			tip += "\nFree %s · Locked %s · Worth %s" % [qty_short(free), qty_short(locked), Plain.money(val)]
		rows.append({"id": sym, "lead": _dk_lead("m", sym), "tip": tip, "pin": held > 0.0,
			"cells": {"name": c[1], "tick": sym, "spark": _dk_spark(sym), "price": AssetDetail.price_text(p), "ch": AssetDetail.change_text(ch),
				"risk": risk_swing(sym), "held": qty_short(held) if held > 0.0 else "", "val": Plain.money(val) if held > 0.0 else ""},
			"sort": _dk_sort(sym, {"name": String(c[1]), "tick": sym, "spark": PriceChart.Spark.week_change(sym) if _dk_level >= 3 else 0.0, "price": p, "ch": ch, "risk": ["Low", "Medium", "High"].find(risk_name("coin", sym)), "held": held, "val": val}),
			"colors": {"ch": UI.change_color(ch)}})
		if held > 0.0:
			mine.append(_dk_mine_row(sym, held, Game.coins, tip))
	_dk_table.set_rows(rows)
	_dk_mine_t.set_rows(mine)


func _dk_refresh_news(coins: bool) -> void:
	var items: Array = []
	for i in range(Game.news.size() - 1, -1, -1):
		var it: Dictionary = Game.news[i]
		if Game.news_is_coin(it) == coins:   # the crypto mood and price alerts count as crypto news (as on a phone)
			items.append(it)
		if items.size() >= 4:
			break
	_dk_news.visible = not items.is_empty()
	var sig := "%d:%s" % [int(Game.counters.get("news_total", 0)), str(coins)]
	if sig == _dk_news_sig:
		return
	_dk_news_sig = sig
	var rows: Array = []
	for k in items.size():
		var it: Dictionary = items[k]
		var move := NewsPage.move_text(it)   # a mood its name, an alert "Alert", mining its speed
		var sym := String(it["sym"])
		var lead: AssetTile = _dk_leads.get("n:%d" % k, null)   # one per line, reused
		if lead == null:
			lead = AssetTile.new("", 20.0)
			lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_dk_leads["n:%d" % k] = lead
		var named := not Game._stock(sym).is_empty() or not Game._coin(sym).is_empty()
		lead.sym = sym
		lead.col = UI.asset_color(sym)
		lead.modulate.a = 1.0 if named else 0.0   # sector news: an empty slot keeps the lines even
		lead.queue_redraw()
		var hl: Label = _dk_leads.get("nh:%d" % k, null)   # the headline, wrapping to two lines
		if hl == null:
			hl = UI.label("", Kit.fs_body(), UI.TEXT)
			hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hl.max_lines_visible = 2
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hl.resized.connect(_dk_fit_news, CONNECT_DEFERRED)
			_dk_leads["nh:%d" % k] = hl
		hl.text = String(it["text"])
		rows.append({"id": "%s|%d" % [sym, k], "lead": lead, "tip": "%s\n%s · %s" % [String(it["text"]), sym if sym != "" else "Crypto", NewsPage.ago(float(it.get("t", 0.0)))],
			"cells": {"head": hl, "move": move}, "colors": {"move": NewsPage.move_color(it)}})
	_dk_news_t.set_rows(rows)
	_dk_fit_news.call_deferred()


func _dk_fit_news() -> void:
	## A news row is one line high, or taller when its headline needs two.
	if _dk_news_t == null:
		return
	for k in 4:
		var hl = _dk_leads.get("nh:%d" % k, null)
		if hl == null or not is_instance_valid(hl) or not (hl as Label).is_visible_in_tree():
			continue
		var row := (hl as Control).get_parent()
		while row != null and not row is Button:
			row = row.get_parent()
		if row != null:
			var h := float(Kit.row_h()) if (hl as Label).get_line_count() <= 1 else 52.0
			if (row as Control).custom_minimum_size.y != h:
				(row as Control).custom_minimum_size.y = h

