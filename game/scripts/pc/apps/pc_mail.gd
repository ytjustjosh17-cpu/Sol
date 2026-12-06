class_name PcMail
extends AppWindow
## Mail (1.7, free once your first video is up): sponsor offers ("Make a
## Cars video, get £12K", Accept or Decline, the time left to answer; an
## accepted deal then says how long you have to upload that video), and a
## few short notes made from the channel as it is (the first upload, video
## pay, merch, each creator award). Nothing here is saved of its own: the
## notes are read from Game, newest first.

var offers_cap: Label
var offers_box: VBoxContainer
var none_l: Label
var notes_box: VBoxContainer
var _sig := ""
var _notes_sig := ""
var _rows := {}   # sponsor id -> {left, accept, decline}


func _init() -> void:
	super()
	pref_size = Vector2(460, 560)


func build_app() -> void:
	offers_cap = VidKit.caption("Sponsors")
	content.add_child(offers_cap)
	offers_box = VBoxContainer.new()
	offers_box.add_theme_constant_override("separation", 10)
	content.add_child(offers_box)
	none_l = AppWindow.line("", UI.sub())
	content.add_child(none_l)
	content.add_child(VidKit.caption("Notes"))
	notes_box = VBoxContainer.new()
	notes_box.add_theme_constant_override("separation", 0)
	content.add_child(notes_box)


static func notes() -> Array:
	## [title, line] newest first, made from the channel as it is now.
	var out: Array = []
	var lv := Game.award_level()
	for i in range(lv - 1, -1, -1):
		var a: Array = Data.VID_AWARDS[i]
		out.append(["%s creator award" % String(a[1]), "%s subscribers. Well done." % VidKit.count(float(a[0]))])
	if Game.merch_open():
		out.append(["Your merch shop is open", "It earns %s while the channel grows." % UI.per_h(Game.merch_per_hour())])
	if Game.monetised():
		out.append(["Video pay is on", "%s subscribers: your views now pay." % Game.group(int(Data.VID_PAY_SUBS_MIN))])
	if int(Game.channel.get("uploaded", 0)) > 0:
		out.append(["Your first video is up", "Views come in over a few days. Pay starts at %s subscribers." % Game.group(int(Data.VID_PAY_SUBS_MIN))])
	out.append(["Welcome to Mail", "Sponsors write here once your channel has %s subscribers." % Game.group(int(Data.VID_PAY_SUBS_MIN))])
	return out


static func offer_text(sp: Dictionary) -> String:
	return "Make a %s video, get up to %s (a good Long one)." % [Game.topic_name(String(sp["topic"])), Game.money_short(float(sp["pay"]))]


static func left_text(sp: Dictionary) -> String:
	var left := UI.dur(Game.sponsor_left_s(int(sp["id"])))
	if bool(sp["accepted"]):
		return "Deal on: upload a %s video within %s." % [Game.topic_name(String(sp["topic"])), left]
	return "Answer within %s." % left


func refresh_app() -> void:
	if offers_box == null:
		return
	var list: Array = Game.sponsors()
	var sig := str(list.map(func(sp): return "%d%s" % [int(sp["id"]), str(bool(sp["accepted"]))]))
	if sig != _sig:
		_sig = sig
		for c in offers_box.get_children():
			c.queue_free()
		_rows.clear()
		for sp in list:
			offers_box.add_child(_offer(sp))
	offers_box.visible = not list.is_empty()
	none_l.visible = list.is_empty()
	none_l.text = "No offers yet." if Game.monetised() else "No offers yet. Sponsors write from %s subscribers." % Game.group(int(Data.VID_PAY_SUBS_MIN))
	for sp in list:
		var r: Dictionary = _rows.get(int(sp["id"]), {})
		if not r.is_empty():
			(r["left"] as Label).text = left_text(sp)
	var ns := notes()
	var nsig := str(ns)
	if nsig != _notes_sig:
		_notes_sig = nsig
		for c in notes_box.get_children():
			c.queue_free()
		for i in ns.size():
			if i > 0:
				notes_box.add_child(VidKit.rule())
			var col := VBoxContainer.new()
			col.add_theme_constant_override("separation", 0)
			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_top", 8)
			m.add_theme_constant_override("margin_bottom", 8)
			m.add_child(col)
			col.add_child(UI.label(String(ns[i][0]), Kit.fs_body(), UI.TEXT, true))
			col.add_child(AppWindow.line(String(ns[i][1]), UI.sub(), Kit.fs_caption()))
			notes_box.add_child(m)


func _offer(sp: Dictionary) -> Control:
	var id := int(sp["id"])
	var col := VidKit.card()
	col.name = "Offer_%d" % id
	var from := UI.label("From: %s" % String(sp["from"]), Kit.fs_caption(), UI.sub())
	col.add_child(from)
	col.add_child(AppWindow.line(offer_text(sp), UI.TEXT, Kit.fs_body()))
	var left := AppWindow.line(left_text(sp), UI.sub(), Kit.fs_caption())
	left.name = "Left"
	col.add_child(left)
	var row := {"left": left}
	if not bool(sp["accepted"]):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		col.add_child(h)
		var acc := VidKit.act_btn("Accept")
		acc.name = "Accept"
		acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acc.pressed.connect(func():
			if not BusinessPage.once(self):
				return   # the offers are rebuilt: a second tap would take the next one
			if Game.accept_sponsor(id):
				Kit.haptic("success")
				refresh_app()
			else:
				AppWindow.no(acc, "Can't take that offer now"))
		h.add_child(acc)
		var dec := UI.text_btn("Decline")
		dec.name = "Decline"
		dec.focus_mode = Control.FOCUS_NONE
		dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dec.pressed.connect(func():
			Kit.tick()
			if Game.decline_sponsor(id):
				refresh_app())
		h.add_child(dec)
		row["accept"] = acc
		row["decline"] = dec
	_rows[id] = row
	return VidKit.wrap(col)
