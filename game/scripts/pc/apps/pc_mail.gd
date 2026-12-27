class_name PcMail
extends AppWindow
## Mail (1.7, free once your first video is up; 1.8 brand deals, owner):
## emails from made-up companies ("A games studio: make a Gaming video, get
## up to £12K"). Accept or Decline an offer; an accepted deal says what to
## upload and by when; once a video that meets it is live the email says
## "Ready to claim" and Claim pays it (never paid by itself). An offer or deal
## not met in time ends politely. Every email can be deleted (Mail asks first
## for a deal under way or money to claim), and Clear old takes claimed and
## ended deals and the notes away. The notes are made from the channel as it
## is (the first upload, video pay, merch, each award); a deleted one stays
## gone (Game.delete_note).
## 1.13: each fact once. The sender's line says how a deal stands, the line
## under the request only the time left, and Claim alone names the money. Offers,
## deals and money to claim always show; past three finished emails or three
## notes the rest wait behind Show more.

var deals_cap: Label
var deals_box: VBoxContainer
var none_l: Label
var notes_cap: Label
var notes_box: VBoxContainer
var clear_b: Button
const SHOW_FEW := 3    # finished emails, and notes, before Show more

var old_b: Button      # Show more under the deals (finished ones only)
var notes_b: Button    # the same under the notes
var _all_old := false
var _all_notes := false
var _sig := ""
var _notes_sig := ""
var _rows := {}   # sponsor id -> {left, accept, decline, claim, delete}


func _init() -> void:
	super()
	pref_size = Vector2(480, 600)


func build_app() -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	content.add_child(head)
	deals_cap = VidKit.caption("Brand deals")
	deals_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deals_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(deals_cap)
	clear_b = small_btn("Clear old")
	clear_b.name = "ClearOld"
	clear_b.focus_mode = Control.FOCUS_NONE
	clear_b.tooltip_text = "Delete claimed and ended deals and the notes"
	clear_b.pressed.connect(func():
		if not BusinessPage.once(self):
			return
		var n := Game.clear_old_mail(notes().map(func(x): return String(x[2])))
		Kit.tick()
		Kit.toast("Nothing old to clear" if n == 0 else "%d email%s deleted" % [n, "" if n == 1 else "s"])
		refresh_app())
	head.add_child(clear_b)
	deals_box = VBoxContainer.new()
	deals_box.add_theme_constant_override("separation", 10)
	content.add_child(deals_box)
	old_b = VidKit.show_btn("ShowOld")
	old_b.pressed.connect(func():
		Kit.tick()
		_all_old = not _all_old
		refresh_app())
	content.add_child(old_b)
	none_l = AppWindow.line("", UI.sub())
	content.add_child(none_l)
	notes_cap = VidKit.caption("Notes")
	content.add_child(notes_cap)
	notes_box = VBoxContainer.new()
	notes_box.add_theme_constant_override("separation", 0)
	content.add_child(notes_box)
	notes_b = VidKit.show_btn("ShowNotes")
	notes_b.pressed.connect(func():
		Kit.tick()
		_all_notes = not _all_notes
		refresh_app())
	content.add_child(notes_b)


static func notes() -> Array:
	## [title, line, key] newest first, made from the channel as it is now,
	## less the ones deleted.
	var out: Array = []
	var lv := Game.award_level()
	for i in range(lv - 1, -1, -1):
		var a: Array = Data.VID_AWARDS[i]
		out.append(["%s creator award" % String(a[1]), "%s subscribers. Well done." % VidKit.count(float(a[0])), "award%d" % i])
	if Game.merch_open():
		out.append(["Your merch shop is open", "It earns %s while the channel grows." % UI.per_h(Game.merch_per_hour()), "merch"])
	if Game.monetised():
		out.append(["Brand deals are open", "%s subscribers: brands can write to you now." % Game.group(int(Data.VID_PAY_SUBS_MIN)), "deals"])
	# 1.11.4: views pay from the first, so the first-video note says so; it
	# goes once brands write (pt1 8, pt2 5).
	if int(Game.channel.get("uploaded", 0)) > 0 and not Game.monetised():
		out.append(["Your first video is up", "Views arrive over a few days, and every view pays.", "first"])
	if not Game.monetised():
		out.append(["Welcome to Mail", "Brands write here once your channel has %s subscribers." % Game.group(int(Data.VID_PAY_SUBS_MIN)), "welcome"])
	return out.filter(func(n): return not Game.note_deleted(String(n[2])))


static func wants_text(sp: Dictionary) -> String:
	## "Upload a Gaming video", "... (Normal or Long)", "a Long ...", and
	## " (quality 60 or more)" when it asks for that too.
	var topic := Game.topic_name(String(sp["topic"]))
	var t := "Upload a %s video" % topic
	match int(sp.get("len", 1)):
		2:
			t += " (Normal or Long)"
		3:
			t = "Upload a Long %s video" % topic
	if int(sp.get("q", 0)) > 0:
		t += ", quality %d or more" % int(sp["q"])
	return t


static func offer_text(sp: Dictionary) -> String:
	return "%s for up to %s." % [wants_text(sp).replace("Upload", "Make"), Game.money_short(float(sp["pay"]))]


static func state_text(sp: Dictionary) -> String:
	## The line under an email: the time left or a word more ("" when the
	## sender's line and Claim say it all). How it stands is subject()'s.
	var id := int(sp["id"])
	match String(sp.get("state", "")):
		"offer":
			return "Answer within %s." % UI.dur(Game.sponsor_left_s(id))
		"deal":
			return "%s left to upload it." % UI.dur(Game.sponsor_left_s(id))
		"up":
			return "Uploading. Claim the money once it is live."
		"done":
			return "Thank you for the video."
		"gone":
			return "No harm done."
	return ""


static func subject(sp: Dictionary) -> String:
	match String(sp.get("state", "")):
		"ready":
			return "Ready to claim"
		"done":
			return "Paid"
		"gone":
			return "Deal ended"
		"deal", "up":
			return "Deal on"
	return "New offer"


static func shown(list: Array, every: bool) -> Array:
	## The emails that show: every one that waits for you, and the newest
	## SHOW_FEW finished ones (all after Show more).
	var old := 0
	var out: Array = []
	for sp in list:
		if String(sp.get("state", "")) in ["done", "gone"]:
			old += 1
			if old > SHOW_FEW and not every:
				continue
		out.append(sp)
	return out


func refresh_app() -> void:
	if deals_box == null:
		return
	var list: Array = Game.sponsors().duplicate()
	list.reverse()   # newest first
	var all_n := list.size()
	list = shown(list, _all_old)
	old_b.visible = _all_old and all_n > shown(list, false).size() or list.size() < all_n
	old_b.text = "Show less" if _all_old else "Show more"
	var sig := str(list.map(func(sp): return "%d%s" % [int(sp["id"]), String(sp.get("state", ""))]))
	if sig != _sig:
		_sig = sig
		for c in deals_box.get_children():
			c.queue_free()
		_rows.clear()
		var filled := false   # one filled button: the first Claim
		for sp in list:
			var ready := String(sp.get("state", "")) == "ready"
			deals_box.add_child(_deal(sp, ready and not filled))
			filled = filled or ready
	deals_box.visible = not list.is_empty()
	none_l.visible = list.is_empty()
	none_l.text = "No offers yet." if Game.monetised() else "No offers yet. Brands write from %s subscribers." % Game.group(int(Data.VID_PAY_SUBS_MIN))
	for sp in list:
		var r: Dictionary = _rows.get(int(sp["id"]), {})
		if not r.is_empty():
			(r["left"] as Label).text = state_text(sp)
			(r["left"] as Label).visible = (r["left"] as Label).text != ""
	var ns := notes()
	notes_b.visible = ns.size() > SHOW_FEW
	notes_b.text = "Show less" if _all_notes else "Show more"
	if not _all_notes:
		ns = ns.slice(0, SHOW_FEW)
	notes_cap.visible = not ns.is_empty()
	var nsig := str(ns)
	if nsig != _notes_sig:
		_notes_sig = nsig
		for c in notes_box.get_children():
			c.queue_free()
		for i in ns.size():
			if i > 0:
				notes_box.add_child(VidKit.rule())
			notes_box.add_child(_note(ns[i]))


func _note(n: Array) -> Control:
	var key := String(n[2])
	var h := HBoxContainer.new()
	h.name = "Note_" + key
	h.add_theme_constant_override("separation", 8)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	m.add_child(col)
	h.add_child(m)
	var t := UI.label(String(n[0]), Kit.fs_body(), UI.TEXT, true)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	col.add_child(AppWindow.line(String(n[1]), UI.sub(), Kit.fs_caption()))
	h.add_child(_del_btn(func():
		Game.delete_note(key)
		refresh_app()))
	return h


static func small_btn(text: String) -> Button:
	## Delete and Clear old (pt5 7): a real outlined button, 48 units tall on
	## a phone (a computer's control height), never plain words.
	var b := UI.secondary_btn(text)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Kit.fs_secondary())
	b.custom_minimum_size = Vector2(64 if not Kit.desktop else 0, b.custom_minimum_size.y)
	return b


func _del_btn(act: Callable) -> Button:
	var b := small_btn("Delete")
	b.name = "Delete"
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = "Delete this email"
	b.pressed.connect(func():
		if not BusinessPage.once_key(self, "delete"):
			return   # one guard for every Delete: the next email moves up under a double tap
		Kit.tick()
		act.call())
	return b


func _deal(sp: Dictionary, lead := false) -> Control:
	## `lead`: its Claim is the window's one filled button.
	var id := int(sp["id"])
	var st := String(sp.get("state", ""))
	var col := VidKit.card()
	col.name = "Deal_%d" % id
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	var from := UI.label("%s · %s" % [String(sp["from"]) if String(sp["from"]) != "" else "A sponsor", subject(sp)], Kit.fs_caption(), UI.sub(), st in ["ready", "deal"])
	from.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	from.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(from)
	var del := _del_btn(func(): _delete(id))
	top.add_child(del)
	col.add_child(AppWindow.line(offer_text(sp), UI.TEXT if st in ["offer", "deal", "up", "ready"] else UI.sub(), Kit.fs_body()))
	var left := AppWindow.line(state_text(sp), UI.sub(), Kit.fs_secondary() if st in ["offer", "deal"] else Kit.fs_caption())
	left.name = "Left"
	col.add_child(left)
	var row := {"left": left, "delete": del}
	if st == "offer":
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		col.add_child(h)
		var acc := VidKit.act_btn("Accept")
		acc.name = "Accept"
		acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acc.pressed.connect(func():
			if not BusinessPage.once(self):
				return   # the emails are rebuilt: a second tap would take the next one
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
			if not BusinessPage.once(self):
				return
			Kit.tick()
			if Game.decline_sponsor(id):
				refresh_app())
		h.add_child(dec)
		row["accept"] = acc
		row["decline"] = dec
	elif st == "ready":
		var cl := VidKit.act_btn("Claim %s" % Game.money_short(float(sp.get("got", 0.0))), lead)
		cl.name = "Claim"
		cl.pressed.connect(func():
			if not BusinessPage.once(self):
				return   # one tap, one payment
			var got := Game.claim_deal(id)
			if got > 0.0:
				AppWindow.bought()
				Kit.toast("Brand deal paid · +%s" % Game.money_short(got))
				refresh_app()
			else:
				AppWindow.no(cl, "Already claimed"))
		col.add_child(cl)
		row["claim"] = cl
	_rows[id] = row
	return VidKit.wrap(col)


func _delete(id: int) -> void:
	var warn := Game.deal_delete_warning(id)
	if warn == "":
		if Game.delete_mail(id):
			refresh_app()
		return
	Kit.sheet("Delete this email?", warn, [
		{"text": "Delete", "style": "secondary", "call": func():
			# The deal moved on while this was open (its video met it: money to
			# claim now): the answer was to the old question, so it asks again.
			if Game.deal_delete_warning(id) != warn:
				refresh_app()
				if not Game._sponsor(id).is_empty():
					_delete.call_deferred(id)
				return
			if Game.delete_mail(id):
				refresh_app()},
		{"text": "Keep it", "style": "plain", "default": true},   # r6: Enter never deletes
	])
