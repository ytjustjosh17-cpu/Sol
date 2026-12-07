class_name MapPage
extends Page
## Town map (1.8): your companies as pins on your own streets, or on a
## made-up town. Chips filter the pins (All, Owned, Buyable, Save up); a pin
## opens a card at the foot of the map with the company's numbers, Details
## and Buy. Buy calls the same Game functions as the Business tab and the
## Choose a company page, so the price shown is the price paid.
##
## Phone: the title, the chips, then the map down to the bottom bar (the map
## moves, not the page: RebirthPage's pattern). Sideways (short and at least SIDE_MIN wide): the
## title and the chips in a slim column on the left, the card on the right.
## A computer: map_desk.gd lays it out (chips in the header, the card in the
## panel beside the map).

const FILTERS := [["all", "All"], ["owned", "Owned"], ["buyable", "Buyable"], ["locked", "Save up"]]
const CHIP_FS := UI.FS_SECONDARY
const CHIP_PAD := 10.0
const CHIP_GAP := 4.0
const COL_W := 132.0        # the sideways chip column
const CARD_SIDE_W := 280.0  # the sideways card: a column down the map's right side
const CARD_SIDE_MIN := 176.0
const CARD_SIDE_PART := 0.45  # of the map's width
const COMPACT_H := 460.0    # a map shorter than this (a small phone) gets the compact card
const SIDE_MIN := 480.0     # a short window this wide or more lays out sideways; a narrower one (a split screen) stays upright and scrolls

var view: MapView
var filter := "all"
var picked := ""                  # the pin whose card is open
var _area: Object = null
var _ids_key := ""                # which companies the pins were placed for
var _chips_scroll: ScrollContainer
var _chips: BoxContainer
var _chip := {}                   # filter -> Chip
var _split: HBoxContainer         # sideways: [left column | map]
var _left: VBoxContainer
var _card: PanelContainer
var _c_name: Label
var _c_kind: Label
var _c_facts: Label
var _c_details: Button
var _c_buy: Button
var _c_gap: Control
var _c_margin: MarginContainer
var _f_title: Label               # the first-time card's words (the phone's card tightens on a short map)
var _f_text: Label
var _f_tight := false
var compact := false              # the small phone's card: one line of facts, tighter edges
var _first: PanelContainer        # the first-time choice
var _loading: Control
var _offline: PanelContainer
var desk: MapDesk                 # a computer's layout (map_desk.gd)
var net: MapNet                   # while a real area loads (map_net())


func _init(pushed := true) -> void:
	super("Town map", true)
	if Kit.desktop and pushed:
		set_meta("desk_full", true)   # a computer: the whole section area, not the inspector (main.gd)


static func desk_section() -> Page:
	## A computer's Map sidebar section (1.8): the same page, hosted as a
	## section instead of pushed over one (no "desk_full", no Back), as Bank.
	return MapPage.new(false)


static func open_from(from: Node, focus := "") -> void:
	## Any page's way to the map (PcRoute's pattern): main.gd's open_map()
	## picks a pushed page (a phone) or the Map section (a computer).
	if from == null or not from.is_inside_tree():
		return
	var m := from.get_tree().root.get_node_or_null("Main")
	if m != null and m.has_method("open_map"):
		m.call("open_map", focus)


func show_pin(id: String) -> void:
	## "Show on map" (Choose a company): once the map has its size, the pin
	## comes to the middle and its card opens. The first-time choice stays
	## in charge until it is answered.
	for i in 3:
		await get_tree().process_frame
		if not is_instance_valid(view):
			return
	if first_showing() or not view.pos.has(id):
		return
	view.centre_on(id)
	open_card(id)


func build() -> void:
	filter = String(Game.ui.get("map_filter", "all"))
	if not _filter_ok(filter):
		filter = "all"
	view = MapView.new(Kit.desktop)
	view.matches = map_pin_matches
	view.filter = filter
	view.pin_tapped.connect(open_card)
	view.empty_tapped.connect(close_card)
	view.drag_started.connect(close_card)
	view.credit_info.connect(_credit_sheet)
	if Kit.desktop:
		desk = MapDesk.new(self)
		desk.build()
	else:
		_build_phone()
	_load()


func _build_phone() -> void:
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # the map moves, not the page
	_chips_scroll = ScrollContainer.new()
	_chips_scroll.scroll_deadzone = 10   # (rule R2)
	_chips_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_chips_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_chips_scroll.custom_minimum_size.y = 48
	body.add_child(_chips_scroll)
	_make_chips(false)
	body.add_child(view)
	_split = HBoxContainer.new()
	_split.add_theme_constant_override("separation", 12)
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 2)
	_left.custom_minimum_size.x = COL_W
	_split.add_child(_left)
	_build_card()
	_build_first()
	_build_status()
	Kit.layout_changed.connect(func(_l: bool): _arrange())
	resized.connect(func(): _fit_map.call_deferred())
	scroll.get_v_scroll_bar().value_changed.connect(func(_v: float): _place_card())   # a short window's page scrolls: the cards follow the map


func _ready() -> void:
	super()
	if not Kit.desktop:
		_arrange()
	# Kit lets every button pass presses to what is behind it: over the map
	# that would also reach a pin under the card. Stop them here.
	for root_c in [_card, _first, _offline]:
		if root_c != null:
			for b in (root_c as Node).find_children("*", "BaseButton", true, false):
				(b as Control).mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and view != null and is_visible_in_tree() and _load_key != _key_now():
		_load()   # a computer's Map section, shown again after Settings > Map changed the choice (1.8)
	if what == NOTIFICATION_PREDELETE:
		# The sideways columns are only in the tree when sideways: free them
		# with the page when they aren't (RebirthPage's orphan fix).
		if _split != null and is_instance_valid(_split) and _split.get_parent() == null:
			_split.free()
		if _chips_scroll != null and is_instance_valid(_chips_scroll) and _chips_scroll.get_parent() == null:
			_chips_scroll.free()


# ---- pins as data (Game, TECH 3.1) -------------------------------------------------
# The pins, the counts and the player's choice are the game's own: the page
# only reads them, so a price on a pin is the price Game charges.

static func map_pins() -> Array:
	return Game.map_pins()


static func map_pin(id: String) -> Dictionary:
	return Game.map_pin(id)


static func map_count(f: String) -> int:
	return Game.map_count(f)


static func map_pin_matches(id: String, f: String) -> bool:
	return Game.map_pin_matches(id, f)


static func map_mode() -> String:
	return Game.map_mode()


static func map_set_mode(m: String) -> void:
	Game.map_set_mode(m)


static func map_seed() -> int:
	return Game.map_seed()


static func map_town() -> int:
	return Game.map_town()


# ---- the area (MapStore and MapNet) ---------------------------------------------
# A real area comes from MapStore (the place file and the cache) and MapNet
# (the download, owned by this page while it is open). The credit is the
# area's own source, so a cached area names the right service offline.

static func has_place() -> bool:
	return MapStore.place() != null


static func source_credit(a: Object) -> String:
	## The corner credit of a real area: the map service that drew it.
	if a == null or String(a.get("kind")) != "real":
		return ""
	return String(MapNet.source_by_id(String(a.get("source")))["credit"])


func map_net() -> MapNet:
	## The page's own MapNet (tests drive it through its seams).
	if net == null:
		net = MapNet.new()
		net.name = "MapNet"
		add_child(net)
		net.area_ready.connect(_on_area_ready)
		net.area_failed.connect(_on_area_failed)
	return net


func _fetch_real() -> void:
	## The cache first (offline too), then the download: area_ready or area_failed.
	var c = MapStore.place()
	if not c is Vector2i:
		_on_area_failed.call_deferred("bad")
		return
	map_net().load_area(c)


static func sideways() -> bool:
	## A phone held sideways: short, and wide enough for a column beside the map.
	return Kit.short and Kit.page_width() >= SIDE_MIN


static func _filter_ok(f: String) -> bool:
	for fl in FILTERS:
		if String(fl[0]) == f:
			return true
	return false


# ---- loading ----------------------------------------------------------------------

var _load_key: Array = []


static func _key_now() -> Array:
	## What the map shows comes from these (kept in memory only, never logged).
	return [map_mode(), map_town(), MapStore.place()]


func _load() -> void:
	## The first time: the choice card over the made-up town (nothing fetched).
	## A real area: the spinner, then the area (or the made-up town and a
	## quiet offline line). The made-up town: at once.
	_load_key = _key_now()
	var mode := map_mode()
	_show_made_up()
	if mode == "" or (mode == "real" and not has_place()):
		_set_first(true)
		return
	_set_first(false)
	if mode == "real":
		_set_loading(true)
		_fetch_real()


func _show_made_up() -> void:
	_area = MapView.made_up_area(map_seed(), map_town())
	view.set_area(_area)
	view.credit_text = ""   # Sol draws the made-up town itself: no map data, no credit
	_ids_key = ""
	_place_pins()
	if view.size.x > 0.0:
		view.zoom = view.home_zoom
		view.pan = view.home_pan()


func _on_area_ready(a: Object) -> void:
	_set_loading(false)
	_set_offline(false)
	_area = a
	view.set_area(a)
	view.credit_text = source_credit(a)
	_ids_key = ""
	_place_pins()
	view.recentre()


func _on_area_failed(_why: String) -> void:
	_set_loading(false)
	_show_made_up()
	_set_offline(true)


func _first_star() -> String:
	## A fresh game: the cheapest company is the one to find first.
	var best := ""
	var cost := INF
	for b in Game.businesses():
		var id := String(b["id"])
		if Game.owns(id):
			return ""
		if float(b["cost"]) < cost:
			cost = float(b["cost"])
			best = id
	return best


func _place_pins() -> void:
	## Pins are placed once per area and set of companies (the Casino and the
	## Frontier add theirs when they open); names, states and prices never
	## depend on where they sit.
	var ids: Array = []
	for b in Game.businesses():
		ids.append(String(b["id"]))
	view.star = _first_star()
	var key := ",".join(ids)
	if key != _ids_key and _area != null:
		_ids_key = key
		# Each company's own kinds of spot come from MAP_PIN_SPOTS by its id.
		view.set_pins(map_pins(), _area.call("place_pins", ids, {}, map_seed()))
	else:
		view.set_pins(map_pins(), view.pos)


func choose_area() -> void:
	## "Choose my area": the picker; it calls back with the chosen square.
	var p := MapPicker.new()
	p.chosen.connect(func():
		map_set_mode("real")
		_load())
	p.made_up.connect(use_made_up)
	push_page.emit(p)


func use_made_up() -> void:
	map_set_mode("made")
	_set_first(false)
	_set_offline(false)
	_show_made_up()


func retry() -> void:
	_set_offline(false)
	_load()


# ---- filters ----------------------------------------------------------------------

class Chip extends Button:
	## A filter chip: a 48 pill on a phone, a 36 pill inside a 48 tap target on a computer. The chosen one is
	## filled RAISED; the rest are a 1 px DIM edge.
	var on := false
	var word := ""
	var n := -1
	var vertical := false
	var hot := false   # the pointer is over it (a computer)

	func _set_hot(h: bool) -> void:
		hot = h
		queue_redraw()

	func _init(w: String) -> void:
		word = w
		flat = true
		focus_mode = Control.FOCUS_ALL if Kit.desktop else Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		set_meta("own_hover", true)
		custom_minimum_size = Vector2(maxf(48.0, want_w()), 48)   # the word always fits (counts widen it later)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(func(): _set_hot(true))   # a computer: the pointer lights a chip
		mouse_exited.connect(func(): _set_hot(false))

	func caption() -> String:
		return word if n < 0 else "%s %d" % [word, n]

	func want_w() -> float:
		return ceilf(UI.SEMI.get_string_size(caption(), HORIZONTAL_ALIGNMENT_LEFT, -1, MapPage.CHIP_FS).x + MapPage.CHIP_PAD * 2.0)

	func set_look(o: bool, count: int) -> void:
		if o == on and count == n:
			return
		on = o
		n = count
		custom_minimum_size.x = maxf(48.0, want_w()) if not vertical else 0.0
		tooltip_text = "%s (%d)" % [word, count] if count >= 0 else ""
		queue_redraw()

	func _draw() -> void:
		var h := 36.0 if Kit.desktop else 48.0   # a phone's pill is the whole 48 tap target
		var r := Rect2(0, (size.y - h) * 0.5, size.x, h)
		var sb := UI.box(UI.RAISED if on else (UI.HOVER if hot else Color(0, 0, 0, 0)), 8 if Kit.desktop else 18)
		if not on:
			sb.set_border_width_all(1)
			sb.border_color = UI.DIM
		draw_style_box(sb, r)
		if has_focus():
			draw_style_box(UI.focus_ring(8), r)
		var t := caption()
		var tw := UI.SEMI.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, MapPage.CHIP_FS).x
		var x := MapPage.CHIP_PAD if vertical else (size.x - tw) * 0.5
		draw_string(UI.SEMI, Vector2(x, r.position.y + h * 0.5 + MapPage.CHIP_FS * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, MapPage.CHIP_FS, UI.TEXT if on else UI.sub())


func _make_chips(vertical: bool) -> void:
	if _chips != null:
		_chips.queue_free()
	_chips = VBoxContainer.new() if vertical else HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 0 if vertical else int(CHIP_GAP))
	_chip.clear()
	for fl in FILTERS:
		var c := Chip.new(String(fl[1]))
		c.vertical = vertical
		c.name = "chip_" + String(fl[0])
		if vertical:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var f := String(fl[0])
		c.pressed.connect(func(): set_filter(f))
		_chips.add_child(c)
		_chip[f] = c
	if vertical:
		_left.add_child(_chips)
	else:
		_chips_scroll.add_child(_chips)
	_paint_chips()


func chips() -> Dictionary:
	return _chip if desk == null else desk.chips


func _paint_chips() -> void:
	var cs := chips()
	if cs.is_empty():
		return
	var counts := {}
	for fl in FILTERS:
		counts[String(fl[0])] = map_count(String(fl[0]))
	# Counts show where they fit beside the words (from about 360 wide).
	var room := _chip_room()
	var with_n := Kit.desktop or (_chips is VBoxContainer)
	if not with_n:
		var w := 0.0
		for fl in FILTERS:
			var c: Chip = cs[String(fl[0])]
			w += UI.SEMI.get_string_size("%s %d" % [c.word, int(counts[String(fl[0])])], HORIZONTAL_ALIGNMENT_LEFT, -1, CHIP_FS).x + CHIP_PAD * 2.0
		with_n = w + CHIP_GAP * float(FILTERS.size() - 1) <= room and Kit.page_width() >= 360.0
	for fl in FILTERS:
		var f := String(fl[0])
		(cs[f] as Chip).set_look(f == filter, int(counts[f]) if with_n else -1)


func _chip_room() -> float:
	if _chips_scroll != null and _chips_scroll.size.x > 0.0:
		return _chips_scroll.size.x
	return Kit.column_width()


func set_filter(f: String) -> void:
	if not _filter_ok(f) or f == filter:
		return
	Kit.tick()
	filter = f
	Game.ui["map_filter"] = f   # remembered, like every screen choice
	view.filter = f
	_paint_chips()
	view.queue_redraw()
	view._over.queue_redraw()


func next_filter() -> void:
	## A computer's F key: steps through the four.
	var i := 0
	for k in FILTERS.size():
		if String(FILTERS[k][0]) == filter:
			i = k
	set_filter(String(FILTERS[(i + 1) % FILTERS.size()][0]))


# ---- the pin card -----------------------------------------------------------------

func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "PinCard"
	var sb := UI.box(Color(UI.PANEL, 0.97), 16)
	sb.set_border_width_all(1)
	sb.border_color = UI.RAISED
	_card.add_theme_stylebox_override("panel", sb)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.visible = false
	add_child(_card)
	var m := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_right", 4)
	_card.add_child(m)
	_c_margin = m
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	m.add_child(v)
	_fill_card(v)
	var close := UI.pill("", Color(0, 0, 0, 0), UI.TEXT, UI.FS_BODY, 24)
	close.custom_minimum_size = Vector2(48, 48)
	close.tooltip_text = "Close"
	var ci := Icon.new("close", UI.sub(), 18.0)
	ci.position = Vector2(15, 15)
	close.add_child(ci)
	close.pressed.connect(close_card)
	(v.get_child(0) as HBoxContainer).add_child(close)


func _fill_card(v: VBoxContainer) -> void:
	## The card's contents (the phone's card and the desktop's panel).
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	v.add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tv)
	_c_name = UI.label("", Kit.fs_body() if not Kit.desktop else Kit.fs_section() + 3, UI.TEXT, true)   # desktop-ok
	_c_name.clip_text = true
	_c_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(_c_name)
	_c_kind = UI.label("", Kit.fs_caption(), UI.sub())
	_c_kind.clip_text = true
	_c_kind.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(_c_kind)
	_c_facts = UI.label("", Kit.fs_secondary(), UI.TEXT)
	_c_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_c_facts)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	_c_gap = gap
	var bh := BoxContainer.new()   # side by side; stacked in the slim sideways card
	bh.name = "Actions"
	bh.add_theme_constant_override("separation", 8)
	v.add_child(bh)
	_c_details = button("Details", false, func(): details(picked))
	_c_details.size_flags_horizontal = Control.SIZE_FILL
	_c_details.custom_minimum_size.x = 96
	bh.add_child(_c_details)
	_c_buy = button("Buy", true, func(): buy(picked, _c_buy))
	_c_buy.name = "Buy"
	bh.add_child(_c_buy)


func card_view() -> PanelContainer:
	return _card


func buy_button() -> Button:
	return _c_buy


func details_button() -> Button:
	return _c_details


func open_card(id: String) -> void:
	if map_pin(id).is_empty():
		return
	Kit.tick()
	picked = id
	view.selected = id
	_card_texts()
	if desk != null:
		desk.show_card(true)
	else:
		_card.visible = true
		_place_card()
		# Keep the pin in sight above (or beside) the card.
		await get_tree().process_frame
		if is_instance_valid(view) and picked == id:
			_place_card()
			var sp := view.pin_screen(id)
			var room := Rect2(Vector2.ZERO, Vector2(view.size.x - (_card.size.x + 16.0 if sideways() else 0.0), view.size.y - view.inset_bottom)).grow(-MapView.HIT_R - 8.0)
			if room.size.x > 0.0 and room.size.y > 0.0 and not room.has_point(sp):
				view.pan_by(room.get_center() - sp)
	view._over.queue_redraw()


func close_card() -> void:
	if picked == "":
		return
	picked = ""
	view.selected = ""
	if desk != null:
		desk.show_card(false)
	else:
		_card.visible = false
		view.inset_bottom = 0.0
		view.inset_right = 0.0
	view._over.queue_redraw()


func back_first() -> bool:
	if picked == "":
		return false
	close_card()
	return true


func card_open() -> bool:
	return picked != ""


func _card_texts() -> void:
	if picked == "":
		return
	var pin := map_pin(picked)
	if pin.is_empty():
		close_card()
		return
	var t := card_text(pin)
	_c_name.text = String(t["name"])
	_c_kind.text = String(t["kind"])
	_c_facts.text = String(t["facts"])
	if compact:
		# The small phone: the kind and the first line of facts share the
		# line under the name, so the card is two rows (words, buttons).
		_c_kind.text = (String(t["kind"]) + " · " + String(t["facts"]).get_slice("\n", 0)).replace(" /h", "\u00a0/\u2060h")   # "/h" never splits across lines
		_c_kind.tooltip_text = _c_kind.text
	_c_facts.visible = not compact
	_c_buy.text = String(t["buy"])
	_c_buy.tooltip_text = String(t["need"])
	Page.set_enabled(_c_buy, bool(t["can"]))


static func card_text(pin: Dictionary) -> Dictionary:
	## The card's words from the pin's own numbers (the same as Choose a
	## company and the Business tab): {name, kind, facts, buy, can, need}.
	var id := String(pin["id"])
	var b := Data.business(id)
	var cost := float(pin["cost"])
	var per := UI.per_h(float(pin["per_h"]))
	var out := {"name": String(pin["name"]), "kind": String(b["name"]), "facts": "", "buy": "", "can": false, "need": ""}
	if String(pin["state"]) == "owned":
		var units := int(pin["units"])
		out["kind"] = "%s · Stage %d" % [String(b["name"]), int(pin["stage"])]
		out["facts"] = "%d %s · %s" % [units, "unit" if units == 1 else "units", per]
		var nb := BusinessPage.next_buy(id)
		match String(nb["what"]):
			"unit":
				out["buy"] = "+1 unit · " + Game.money_short(cost)
				out["can"] = Game.cash >= cost
			"expand":
				out["buy"] = "Expand · " + Game.money_short(cost)
				out["can"] = Game.cash >= cost
			"building":
				out["buy"] = "Expanding"
				out["need"] = "Ready in " + UI.dur(float(nb["left"]))
				return out
			_:
				out["buy"] = "Fully grown"
				out["need"] = "Nothing left to buy"
				return out
	else:
		out["facts"] = "%s to open · %s" % [Game.money_short(cost), per]
		out["buy"] = "Buy · " + Game.money_short(cost)
		out["can"] = Game.cash >= cost
	if not bool(out["can"]):
		out["buy"] = "Need %s more" % Game.money_short(cost - Game.cash)
		var wait := BusinessPage.eta(cost)
		out["need"] = out["buy"] + ("" if wait == "" else " · " + wait)
		if wait != "":
			out["facts"] = String(out["facts"]) + "\nAbout " + wait
	return out


func buy(id: String, b: Button) -> void:
	## Buy on a pin: opens the company under the pin's name, or buys its best
	## next step. The very calls the other pages make (the robot checks).
	if id == "" or not BusinessPage.once(b):
		return   # a fast double tap never buys twice
	var pin := map_pin(id)
	var t := card_text(pin)
	if not bool(t["can"]):
		Motion.shake(b)
		if String(t["need"]) != "":
			Kit.toast(String(t["need"]))
		return
	var ok := false
	if String(pin["state"]) != "owned":
		ok = Game.open_business(id, String(pin["name"]))
		if ok:
			Kit.tick(30)
			Kit.toast("Opened %s" % String(pin["name"]), true)
	else:
		match String(BusinessPage.next_buy(id)["what"]):
			"unit":
				ok = Game.buy_unit(id)
				if ok:
					Kit.haptic("light")
					Kit.sound("buy")
			"expand":
				ok = Game.start_expansion(id)
				if ok:
					Kit.haptic("success")
					Kit.toast("Expanding to stage %d" % (int(pin["stage"]) + 1), true)
	if ok:
		Game.flush_changes()
		refresh()


func details(id: String) -> void:
	if id == "":
		return
	push_page.emit(BusinessDetail.new(id) if Game.owns(id) else StartBusinessPage.new())


# ---- first time, loading, offline -----------------------------------------------

func _build_first() -> void:
	_first = PanelContainer.new()
	_first.name = "FirstCard"
	_first.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, 0.97), 16, 20, 20))
	_first.mouse_filter = Control.MOUSE_FILTER_STOP
	_first.visible = false
	add_child(_first)
	_fill_first(_first)


func _fill_first(holder: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	holder.add_child(v)
	var t := UI.label("See your companies on a map?", UI.FS_SHEET_TITLE if not Kit.desktop else Kit.fs_section() + 3, UI.TEXT, true)   # desktop-ok
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	if holder == _first:
		_f_title = t
	var s := UI.label("Pick your own area for real streets, or play on a made-up town. Sol never uses GPS.", Kit.fs_secondary(), UI.sub())
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(s)
	if holder == _first:
		_f_text = s
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	var a := button("Choose my area", true, choose_area)
	a.name = "ChooseArea"
	v.add_child(a)
	var mu := button("Use a made-up town", false, use_made_up)
	mu.name = "MadeUp"
	v.add_child(mu)


func first_card() -> Control:
	return _first if desk == null else desk.first


func _set_first(on: bool) -> void:
	var f := first_card()
	if f != null:
		f.visible = on
	view.modulate = Color(1, 1, 1, 0.35) if on else Color.WHITE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_STOP
	if on:
		close_card()
	_place_card()


func first_showing() -> bool:
	var f := first_card()
	return f != null and f.visible


class Spinner extends Control:
	## Loading: Sol's sun turning slowly; still, with Less motion.
	var mark: SunMark

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 14)
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(v)
		var c := CenterContainer.new()
		v.add_child(c)
		mark = SunMark.new(18.0)
		c.add_child(mark)
		var l := UI.label("Loading map", Kit.fs_secondary(), UI.sub())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		visibility_changed.connect(func(): set_process(is_visible_in_tree() and not Motion.reduced()))

	func _process(delta: float) -> void:
		mark.pivot_offset = mark.size * 0.5
		mark.rotation += delta * 0.9


func _build_status() -> void:
	_loading = Spinner.new()
	_loading.name = "Loading"
	_loading.visible = false
	add_child(_loading)
	_offline = _make_offline()
	add_child(_offline)


func _make_offline() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "Offline"
	p.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, 0.95), 12, 14, 0))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	var l := UI.label("Couldn't load your area. Showing a made-up town.", Kit.fs_caption(), UI.sub())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	var tb := UI.text_btn("Try again", UI.TEXT)
	tb.name = "TryAgain"
	tb.pressed.connect(retry)
	h.add_child(tb)
	return p


func offline_line() -> Control:
	return _offline if desk == null else desk.offline


func loading_view() -> Control:
	return _loading if desk == null else desk.loading


func _set_loading(on: bool) -> void:
	var l := loading_view()
	if l != null:
		l.visible = on
	_place_card()


func _set_offline(on: bool) -> void:
	var o := offline_line()
	if o != null:
		o.visible = on
	_place_card()


func _credit_sheet() -> void:
	Kit.sheet("Map credit", MapNet.credit_text(String(_area.get("source")) if _area != null else ""),
		[{"text": "Close", "style": "secondary", "call": func(): pass}])


# ---- layout (phone) ---------------------------------------------------------------

func _arrange() -> void:
	## Upright: title, chips, map. Sideways (Kit.short): title and chips in a
	## slim column on the left, the map beside them. The same nodes move.
	if desk != null or view == null:
		return
	var side := sideways()
	if side and _split.get_parent() == null:
		if _title_label != null and _title_label.get_parent() == body:
			body.remove_child(_title_label)
			_left.add_child(_title_label)
		body.remove_child(_chips_scroll)
		_make_chips(true)
		body.remove_child(view)
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_split.add_child(view)
		body.add_child(_split)
	elif not side and _split.get_parent() != null:
		body.remove_child(_split)
		if _title_label != null and _title_label.get_parent() == _left:
			_left.remove_child(_title_label)
			body.add_child(_title_label)
		body.add_child(_chips_scroll)
		_make_chips(false)
		_split.remove_child(view)
		body.add_child(view)
	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", UI.FS_FIGURE if side else UI.FS_TITLE)
	_fit_map.call_deferred()


func _fit_map() -> void:
	# The map fills what's left of the screen: down to the bottom bar, or to
	# the bottom edge when the tabs are a rail on the left.
	await get_tree().process_frame
	if not is_instance_valid(view) or not is_inside_tree() or desk != null:
		return
	if sideways() != (_split.get_parent() != null):
		_arrange()   # the window crossed SIDE_MIN without a size class change
		return
	var first_time := view.size.y <= 0.0
	var want := fit_height(self, view, 200.0 if sideways() else 280.0)
	if absf(view.custom_minimum_size.y - want) > 0.5:
		view.custom_minimum_size.y = want
	await get_tree().process_frame
	if not is_instance_valid(view):
		return
	if first_time or view.at_home() or view.zoom == 1.0:
		view.zoom = view.home_zoom
		view.pan = view.home_pan()
	_paint_chips()
	_place_card()


static func fit_height(pg: Page, v: Control, floor_h: float) -> float:
	## The height that makes the page exactly fill its slot: what the rest of
	## the page needs (from its own minimum, the bottom room included) taken
	## from the slot. Too short for a usable map (a short split screen): the
	## map keeps floor_h and the page scrolls; drags on the map still move it.
	var slot := pg.size.y
	if pg.get_parent() is Control:
		slot = (pg.get_parent() as Control).size.y
	var rest: float = pg._margin.get_combined_minimum_size().y - v.custom_minimum_size.y + pg.scroll.offset_top   # a computer's header sits above the scroll
	var room := floorf(slot - rest)
	pg.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if room < floor_h - 0.5 else ScrollContainer.SCROLL_MODE_DISABLED
	return maxf(floor_h, room)


func _place_card() -> void:
	## The pin card sits at the foot of the map (sideways: on its right); the
	## first-time card, the spinner and the offline line over the map. Wrapped
	## words only know their height once laid out: a second pass follows.
	_place_now()
	if not _place_queued and is_inside_tree():
		_place_queued = true
		await get_tree().process_frame
		_place_queued = false
		if is_instance_valid(self):
			_place_now()


var _place_queued := false


func _view_rect() -> Rect2:
	## The part of the map on screen, in the page's own coordinates: on a short
	## split screen the page scrolls and the map's foot can sit below the slot
	## (cards then sit where they can be reached).
	var vr := Rect2(view.global_position - global_position, view.size)
	var slot := size.y
	if get_parent() is Control:
		slot = (get_parent() as Control).size.y
	var seen := Rect2(0, 0, size.x, slot - (24.0 if Kit.rail else 104.0))
	var cut := vr.intersection(seen)
	return cut if cut.size.y >= 120.0 else Rect2(vr.position.x, seen.end.y - minf(vr.size.y, seen.size.y), vr.size.x, minf(vr.size.y, seen.size.y))


func _place_now() -> void:
	if desk != null:
		desk.place()
		return
	if view == null or _card == null or not view.is_inside_tree():
		return
	var vr := _view_rect()
	var acts := _c_buy.get_parent() as BoxContainer
	if acts.vertical != sideways():
		acts.vertical = sideways()
	_set_compact(not sideways() and vr.size.y < COMPACT_H)
	_c_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL if sideways() else Control.SIZE_FILL
	if _card.visible:
		if sideways():
			# A column down the map's right side: the words at the top, the
			# buttons at the foot, a steady width whatever the map's.
			var cw := clampf(vr.size.x * CARD_SIDE_PART, minf(CARD_SIDE_MIN, vr.size.x - 120.0), CARD_SIDE_W)
			_card.size = Vector2(cw, 0)
			_card.size = Vector2(cw, maxf(_card.get_combined_minimum_size().y, vr.size.y - 16.0))
			_card.position = Vector2(vr.end.x - _card.size.x - 8.0, vr.position.y + 8.0)
			view.inset_bottom = 0.0
			view.inset_right = _card.size.x + 8.0
		else:
			_card.size = Vector2(minf(Kit.sheet_width(), vr.size.x - 16.0), 0)
			_card.size = Vector2(_card.size.x, _card.get_combined_minimum_size().y)
			_card.position = Vector2(vr.position.x + (vr.size.x - _card.size.x) * 0.5, vr.end.y - _card.size.y - 8.0)
			view.inset_bottom = maxf(0.0, view.global_position.y - global_position.y + view.size.y - _card.position.y)
			view.inset_right = 0.0
	if _first != null and _first.visible:
		var fw := minf(Kit.sheet_width(), vr.size.x - 16.0)
		_first.size = Vector2(fw, 0)
		_first.size = Vector2(fw, _first.get_combined_minimum_size().y)
		# A short map (a small phone): tighter words, so the card stays on the
		# map and never covers the chips above it.
		var tight := vr.size.y < COMPACT_H
		if tight != _f_tight and _f_title != null:
			_f_tight = tight
			_f_title.add_theme_font_size_override("font_size", Kit.fs_body() if tight else UI.FS_SHEET_TITLE)
			_f_text.text = "Real streets in your area, or a made-up town. Sol never uses GPS." if tight else "Pick your own area for real streets, or play on a made-up town. Sol never uses GPS."
			_first.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, 0.97), 16, 14 if tight else 20, 12 if tight else 20))
			_first.size = Vector2(fw, 0)
			_first.size = Vector2(fw, _first.get_combined_minimum_size().y)
		# Centred on the map, but always whole on screen (a short split screen).
		var low := vr.end.y - _first.size.y - 8.0
		_first.position = Vector2(vr.position.x + (vr.size.x - fw) * 0.5, clampf(vr.position.y + (vr.size.y - _first.size.y) * 0.5, minf(8.0, low), low))
	if _loading != null:
		_loading.position = vr.position
		_loading.size = vr.size
	if _offline != null and _offline.visible:
		var ow := minf(Kit.sheet_width(), vr.size.x - 16.0)
		_offline.size = Vector2(ow, 0)
		_offline.size = Vector2(ow, _offline.get_combined_minimum_size().y)
		_offline.position = vr.position + Vector2((vr.size.x - ow) * 0.5, 8.0)


func _set_compact(on: bool) -> void:
	if on == compact or _c_margin == null:
		return
	compact = on
	_c_margin.add_theme_constant_override("margin_bottom", 10 if on else 16)
	_c_margin.add_theme_constant_override("margin_left", 12 if on else 16)
	_c_gap.custom_minimum_size.y = 4 if on else 8
	# The shared line may wrap there; elsewhere the kind is one trimmed line.
	_c_kind.clip_text = not on
	_c_kind.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if on else TextServer.AUTOWRAP_OFF
	_c_kind.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if on else TextServer.OVERRUN_TRIM_ELLIPSIS
	_card_texts()


# ---- keys (a computer) and refresh ---------------------------------------------------

func _unhandled_key_input(e: InputEvent) -> void:
	## Esc closes an open card before it leaves the page; F steps the filter.
	if not Kit.desktop or not is_visible_in_tree() or Kit.has_open():
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var f := get_viewport().gui_get_focus_owner()
	if (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		return
	if k.keycode == KEY_ESCAPE and picked != "":
		close_card()
	elif k.keycode == KEY_F and not k.is_command_or_control_pressed() and not k.alt_pressed:
		if first_showing():
			return   # the choice card is up: the chips behind it stay put
		next_filter()
	else:
		return
	get_viewport().set_input_as_handled()


func refresh() -> void:
	if view == null:
		return
	_place_pins()
	_paint_chips()
	if picked != "":
		_card_texts()
		if desk == null:
			_place_card()
	if desk != null:
		desk.refresh()
