class_name PcTube
extends AppWindow
## VidTube (1.7, PLAN_1.7.md section 10; the name is Data.TUBE_NAME): the
## channel (its name, which you can change, subscribers, video pay, merch once
## open), the upload flow for an edited video (one of three titles, one of
## three thumbnail styles, the numbers Game.upload_preview fixes, then Upload
## with the PcTransfer animation and Game.upload_progress), and the videos.
## 1.12.27: kept short. The newest three videos show, Show more opens the rest;
## what is only good to know (pay per 1,000 views, what feeds the viral chance,
## the channel's totals, a video's likes and curve) sits under Details.
##
## Lists are rebuilt only when what is in them changes; a poll moves the
## numbers, the curves and the upload bars in place.

const SHOW_MAX := 20   # videos listed (newest first); the rest are counted
const SHOW_FEW := 3    # before Show more (the videos, and the edited ones to pick from)

var name_f: LineEdit
var subs_l: Label
var views_p: HBoxContainer
var earned_p: HBoxContainer
var awards_p: HBoxContainer
var pay_l: Label
var merch_l: Label
var best_l: Label
var up_box: VBoxContainer
var vids_cap: Label
var vids_box: VBoxContainer
var more_l: Label
var all_b: Button      # Show more / Show less under the videos
var chan_more: VBoxContainer   # the channel's totals, under its Details
var chan_b: Button

static var want := -1   # 1.9.2: Video Editor's Upload: this video is chosen when VidTube opens
var up_cap: Label
var sel := -1          # the edited video chosen to upload
var title_i := 0
var thumb_i := 0
var _up_sig := ""
var _vid_sig := ""
var _transfers := {}   # video id -> PcTransfer
var _vid_rows := {}    # video id -> {views, money, extra, spark}
var _pre := {}         # the preview's labels: views, rpm, pay, notes
var thumbs: Array = []
var _opt := {}   # upload options: "t0".."t2" title rows, "h0".."h2" thumbnail range labels
var upload_b: Button
var _all_vids := false    # Show more pressed: every listed video
var _all_picks := false   # the same for the edited videos to pick from
var _pre_open := false    # the preview's Details
var _chan_open := false   # the channel's Details


func _init() -> void:
	super()
	pref_size = Vector2(520, 660)


func build_app() -> void:
	# The channel.
	var cc := VidKit.card()
	cc.name = "Channel"
	content.add_child(VidKit.wrap(cc))
	name_f = LineEdit.new()
	name_f.name = "ChannelName"
	name_f.placeholder_text = "Name your channel"
	name_f.max_length = 24
	name_f.custom_minimum_size = Vector2(0, 40 if Kit.desktop else 48)
	name_f.add_theme_font_override("font", UI.SEMI)
	name_f.add_theme_font_size_override("font_size", Kit.fs_body())
	name_f.add_theme_color_override("font_color", UI.TEXT)
	name_f.add_theme_color_override("font_placeholder_color", UI.sub())
	var edge := UI.box(Color(0, 0, 0, 0), 0, 4, 0)
	edge.border_color = UI.DIM
	edge.border_width_bottom = 1
	for st in ["normal", "focus", "read_only"]:
		name_f.add_theme_stylebox_override(st, edge)
	name_f.tooltip_text = "Your channel's name. Enter to keep it."
	name_f.text_submitted.connect(func(_t: String):
		_save_name()
		name_f.release_focus())
	name_f.focus_exited.connect(_save_name)
	cc.add_child(name_f)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 10)
	cc.add_child(sh)
	subs_l = UI.display("0", UI.FS_FIGURE if not Kit.desktop else Kit.fs_figure())
	subs_l.name = "Subs"
	sh.add_child(subs_l)
	var sw := UI.label("subscribers", Kit.fs_secondary(), UI.sub())
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(sw)
	sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw.clip_text = true   # never wider than its row; the short word when the whole one won't fit
	sw.resized.connect(func():
		var f := sw.get_theme_font("font")
		var full := f.get_string_size("subscribers", HORIZONTAL_ALIGNMENT_LEFT, -1, sw.get_theme_font_size("font_size")).x
		sw.text = "subscribers" if full <= sw.size.x else "subs")
	chan_b = _fold_btn("ChannelDetails")
	chan_b.pressed.connect(func():
		Kit.tick()
		_chan_open = not _chan_open
		refresh_app())
	sh.add_child(chan_b)
	pay_l = AppWindow.line("", UI.TEXT)
	pay_l.name = "Pay"
	cc.add_child(pay_l)
	merch_l = AppWindow.line("", UI.TEXT)
	merch_l.name = "Merch"
	cc.add_child(merch_l)
	chan_more = VBoxContainer.new()
	chan_more.name = "ChannelMore"
	chan_more.add_theme_constant_override("separation", 6)
	cc.add_child(chan_more)
	views_p = VidKit.pair("Total views", "")
	chan_more.add_child(views_p)
	earned_p = VidKit.pair("Earned", "")
	chan_more.add_child(earned_p)
	awards_p = VidKit.pair("Awards", "")
	chan_more.add_child(awards_p)
	best_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	chan_more.add_child(best_l)
	# Upload.
	up_cap = VidKit.caption("Upload")
	content.add_child(up_cap)
	up_box = VBoxContainer.new()
	up_box.add_theme_constant_override("separation", 8)
	content.add_child(up_box)
	# The videos.
	vids_cap = VidKit.caption("Your videos")
	content.add_child(vids_cap)
	vids_box = VBoxContainer.new()
	vids_box.add_theme_constant_override("separation", 10)
	content.add_child(vids_box)
	all_b = _show_btn("ShowVideos")
	all_b.pressed.connect(func():
		Kit.tick()
		_all_vids = not _all_vids
		_open_vid = -1   # what was open may just have been folded away
		_refresh_videos())
	content.add_child(all_b)
	more_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	content.add_child(more_l)


static func _show_btn(nm: String) -> Button:
	## Show more / Show less under a list.
	var b := UI.text_btn("Show more", UI.TEXT)
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return b


static func _fold_btn(nm: String) -> Button:
	## The small Details / Less button on a card.
	var b := UI.text_btn("Details")
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	return b


func _save_name() -> void:
	var t := Game.clean_channel_name(name_f.text)
	if t != String(Game.channel.get("name", "")):
		Game.set_channel_name(t)
	name_f.text = String(Game.channel.get("name", ""))


static func awards_text() -> String:
	## "Silver", "Silver and Gold", or when the first one comes.
	var n := Game.award_level()
	if n <= 0:
		var a: Array = Data.VID_AWARDS[0]
		return "%s at %s" % [String(a[1]), VidKit.count(float(a[0]))]
	var got: Array = []
	for i in n:
		got.append(String(Data.VID_AWARDS[i][1]))
	return " and ".join(got) if got.size() <= 2 else ", ".join(got.slice(0, got.size() - 1)) + " and " + String(got[-1])


const SLOW_S := 120.0   # an upload this long says where faster internet comes from


static func views_pay_h() -> float:
	## What views pay an hour now, merch left out (video_pay_per_hour counts
	## both; merch has its own line, so it is never shown twice).
	return maxf(0.0, Game.video_pay_per_hour() - Game.merch_per_hour())


static func pay_text() -> String:
	return "Views pay %s" % UI.per_h(views_pay_h())


func refresh_app() -> void:
	if subs_l == null:
		return
	if not name_f.has_focus():
		name_f.text = String(Game.channel.get("name", ""))
	subs_l.text = VidKit.count(float(Game.channel.get("subs", 0.0)))
	VidKit.set_pair(views_p, VidKit.count(float(Game.channel.get("views", 0.0))))
	VidKit.set_pair(earned_p, Game.money_short(Game.video_earned()))
	VidKit.set_pair(awards_p, awards_text())
	pay_l.text = pay_text()
	merch_l.visible = Game.merch_open()
	if Game.merch_open():
		merch_l.text = "Merch pays %s" % UI.per_h(Game.merch_per_hour())
	var best: Dictionary = Game.channel.get("best", {})
	chan_more.visible = _chan_open
	chan_b.text = "Less" if _chan_open else "Details"
	best_l.visible = not best.is_empty()
	if not best.is_empty():
		best_l.text = "Best: %s, %s views" % [String(best.get("title", "")), VidKit.count(float(best.get("views", 0.0)))]
	_refresh_upload()
	_refresh_videos()


# ---- upload -------------------------------------------------------------------

func _edited() -> Array:
	var out: Array = []
	for v in Game.videos:
		if String(v["state"]) == "edited":
			out.append(v)
	return out


func _uploading() -> Array:
	var out: Array = []
	for v in Game.videos:
		if String(v["state"]) == "uploading":
			out.append(v)
	return out


func _refresh_upload() -> void:
	var ed := _edited()
	var ids: Array = ed.map(func(v): return int(v["id"]))
	if want >= 0 and want in ids and want != sel:
		sel = want
		title_i = 0
		thumb_i = first_thumb(sel)
	want = -1
	# 1.9.2: a video ready to upload comes first, above the channel's numbers.
	var top := 0 if not ed.is_empty() else 1
	if up_cap.get_index() != top:
		content.move_child(up_cap, top)
		content.move_child(up_box, top + 1)
	if sel not in ids:
		sel = best_edited(ed)
		title_i = 0
		thumb_i = first_thumb(sel)
	var sig := "%s|%s|%d|%d|%d|%s" % [str(ids), str(_uploading().map(func(v): return int(v["id"]))), sel, title_i, thumb_i, _all_picks]
	if sig != _up_sig:
		_up_sig = sig
		_build_upload(ed)
	_tick_upload()


static func best_edited(ed: Array) -> int:
	## The video picked to upload first: the best quality ready (a weak take
	## is never the default when a better one waits), the oldest on a tie.
	var best := -1
	var best_q := -1
	for v in ed:
		if int(v["q"]) > best_q:
			best_q = int(v["q"])
			best = int(v["id"])
	return best


static func picks(ed: Array, chosen: int, every: bool) -> Array:
	## The edited videos to pick from, newest first: three of them (the chosen
	## one always among them) until Show more.
	var out := ed.duplicate()
	out.reverse()
	if every or out.size() <= SHOW_FEW:
		return out
	var few := out.slice(0, SHOW_FEW)
	if not few.any(func(v): return int(v["id"]) == chosen):
		for v in out:
			if int(v["id"]) == chosen:
				few[SHOW_FEW - 1] = v
	return few


func _build_upload(ed: Array) -> void:
	for c in up_box.get_children():
		c.name = "Old"   # goes at the end of the frame: the new ones keep their names
		c.queue_free()
	_transfers.clear()
	_pre.clear()
	thumbs.clear()
	upload_b = null
	for v in _uploading():
		var col := VBoxContainer.new()
		col.name = "Uploading_%d" % int(v["id"])
		col.add_theme_constant_override("separation", 4)
		var t := AppWindow.line(String(v["title"]), UI.TEXT, Kit.fs_body())
		col.add_child(t)
		var tr := PcTransfer.new("up")
		col.add_child(tr)
		up_box.add_child(col)
		_transfers[int(v["id"])] = tr
	if ed.is_empty():
		if _transfers.is_empty():
			up_box.add_child(AppWindow.line("Edit a video in Video Editor to upload it here.", UI.sub()))
		return
	var v := Game.video_by_id(sel)
	# Which video (when there is more than one).
	if ed.size() > 1:
		var rows: Array = []
		for e in picks(ed, sel, _all_picks):
			var eid := int(e["id"])
			var b := Kit.list_row(PcEditor.what(String(e["topic"]), int(e["len"])), "Quality %d" % int(e["q"]), null, eid == sel)
			b.name = "Pick_%d" % eid
			b.pressed.connect(func():
				Kit.tick()
				sel = eid
				title_i = 0
				thumb_i = first_thumb(eid)
				refresh_app())
			rows.append(b)
		up_box.add_child(Kit.list_block(rows))
		if ed.size() > SHOW_FEW:
			var pb := _show_btn("ShowPicks")
			pb.text = "Show less" if _all_picks else "Show more"
			pb.pressed.connect(func():
				Kit.tick()
				_all_picks = not _all_picks
				refresh_app())
			up_box.add_child(pb)
	else:
		up_box.add_child(AppWindow.line("%s, quality %d" % [PcEditor.what(String(v["topic"]), int(v["len"])), int(v["q"])], UI.TEXT, Kit.fs_body()))
	# Title (the best reach says so; the views show below for the one picked).
	up_box.add_child(VidKit.caption("Title"))
	var ch := Game.upload_choices(sel, title_i, thumb_i)
	_opt.clear()
	var trows: Array = []
	var opts: Array = Game.title_options(sel)
	for i in opts.size():
		var ii := i
		var b := VidKit.option_row(String(opts[i]), "", i == title_i)
		b.name = "Title%d" % i
		b.pressed.connect(func():
			Kit.tick()
			title_i = ii
			refresh_app())
		trows.append(b)
		_opt["t%d" % i] = b
	up_box.add_child(Kit.list_block(trows))
	# Thumbnail: each style trades views for subscribers (Data.VID_THUMB_STYLE).
	up_box.add_child(VidKit.caption("Thumbnail"))
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	up_box.add_child(th)
	for i in Game.thumb_order(sel):   # 1.8: each video shows the styles in its own order
		var ii := int(i)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		th.add_child(col)
		var tb := VidKit.Thumb.new(i)
		tb.set_chosen(i == thumb_i)
		tb.pressed.connect(func():
			Kit.tick()
			thumb_i = ii
			refresh_app())
		col.add_child(tb)
		thumbs.append(tb)
		var tl := UI.label(String(Data.VID_THUMBS[i]), Kit.fs_caption(), UI.TEXT if i == thumb_i else UI.sub(), i == thumb_i)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(tl)
		tb.tooltip_text = String(Game.thumb_style(i)["tag"])   # a computer: what it trades
		var bl := UI.label("Best reach", Kit.fs_caption(), UI.TEXT)
		bl.name = "Best%d" % i
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.visible = false
		col.add_child(bl)
		_opt["b%d" % i] = bl
	if not ch.is_empty():
		_tick_options(ch)
	# What it gets: a likely range, never a promise.
	var pc := VidKit.card()
	pc.name = "Preview"
	up_box.add_child(VidKit.wrap(pc))
	_pre["views"] = VidKit.pair("Views", "")
	pc.add_child(_pre["views"])
	_pre["pay"] = VidKit.pair("Pay", "")
	pc.add_child(_pre["pay"])
	_pre["subs"] = VidKit.pair("Subscribers", "")
	pc.add_child(_pre["subs"])
	_pre["viral"] = VidKit.pair("Viral chance", "")
	pc.add_child(_pre["viral"])
	_pre["notes"] = AppWindow.line("", UI.sub(), Kit.fs_caption())
	pc.add_child(_pre["notes"])
	# Details: pay per 1,000 views and what feeds the viral chance (1.8, Part 2b).
	var db := _fold_btn("PreviewDetails")
	db.pressed.connect(func():
		Kit.tick()
		_pre_open = not _pre_open
		_tick_upload())
	_pre["details"] = db
	var dv := VBoxContainer.new()
	dv.name = "PreviewMore"
	dv.add_theme_constant_override("separation", 6)
	_pre["fold"] = dv
	_pre["rpm"] = VidKit.pair("Pay per 1,000 views", "")
	dv.add_child(_pre["rpm"])
	var parts := VBoxContainer.new()
	parts.name = "Parts"
	parts.add_theme_constant_override("separation", 2)
	dv.add_child(parts)
	_pre["parts"] = parts
	_pre["fit"] = AppWindow.line("", UI.sub(), Kit.fs_caption())
	dv.add_child(_pre["fit"])
	pc.add_child(dv)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	pc.add_child(foot)
	_pre["time"] = AppWindow.line("", UI.sub(), Kit.fs_caption())
	(_pre["time"] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_pre["time"] as Label).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_pre["time"])
	foot.add_child(db)
	upload_b = VidKit.act_btn("Upload", true)
	upload_b.name = "Upload"
	upload_b.pressed.connect(_upload)
	up_box.add_child(upload_b)


static func first_thumb(id: int) -> int:
	var o := Game.thumb_order(id)
	return int(o[0]) if not o.is_empty() else 0


static func preview_texts(pre: Dictionary) -> Dictionary:
	## The words shown for Game.upload_preview (a test compares them with
	## what the upload fixes and pays).
	return {
		"views": VidKit.range_text(float(pre.get("lo", 0.0)), float(pre.get("hi", 0.0))),
		"pay": "%s to %s" % [Game.money_short(float(pre.get("pay_lo", 0.0))), Game.money_short(float(pre.get("pay_hi", 0.0)))],
		"rpm": Game.money_short(float(pre.get("rpm", 0.0))),
		"subs": "about " + VidKit.count(float(pre.get("subs", 0.0))),
		"viral": pct(float(pre.get("viral", 0.0))),
	}


static func option_text(o: Dictionary) -> String:
	## An upload option's line: "Best reach" on the best, nothing on the rest.
	return "Best reach" if bool(o.get("best", false)) else ""


func _tick_options(ch: Dictionary) -> void:
	## Which title and thumbnail reach the most, kept fresh.
	for i in (ch["titles"] as Array).size():
		var b = _opt.get("t%d" % i)
		if b is Button:
			_set_option(((b as Button).find_child("Sub", true, false)) as Label, ch["titles"][i])
	for i in (ch["thumbs"] as Array).size():
		var bl = _opt.get("b%d" % i)
		if bl is Label:
			(bl as Label).visible = bool((ch["thumbs"][i] as Dictionary).get("best", false))


static func _set_option(l: Label, o: Dictionary) -> void:
	## Text and colour only when they change (a theme override relays out).
	if l == null:
		return
	l.visible = option_text(o) != ""
	var t := option_text(o)
	if l.text != t:
		l.text = t
	var best := bool(o.get("best", false))
	if not l.has_meta("best") or bool(l.get_meta("best")) != best:
		l.set_meta("best", best)
		l.add_theme_color_override("font_color", UI.TEXT if best else UI.sub())


static func pct(x: float) -> String:
	## A chance as shown: "6%", "2.5%", "12%" (a tenth of a point under 10%).
	var p := x * 100.0
	if p >= 10.0:
		return "%d%%" % int(round(p))
	var t := "%.1f" % p
	return (t.trim_suffix(".0") if t.ends_with(".0") else t) + "%"


static func fit_text(id: int, t: int, h: int) -> String:
	## A hint about the pair picked (each one's own fit is in the viral parts).
	if Game.combo_fit(id, t, h) > 1.0:
		return "This title and thumbnail go well together."
	# Half of the pair that suits each other is picked: a nudge to try the other half.
	var c := Game.combo_pair(id)
	if int(c[0]) == t:
		return "This title suits one of the thumbnails."
	if int(c[1]) == h:
		return "This thumbnail suits one of the titles."
	return ""


func _tick_bars() -> void:
	for id in _transfers:
		(_transfers[id] as PcTransfer).set_progress(Game.upload_progress(int(id)), Game.upload_left_s(int(id)))


func _tick_upload() -> void:
	_tick_bars()
	if _pre.is_empty() or sel < 0:
		return
	var pre: Dictionary = Game.upload_preview(sel, title_i, thumb_i)
	if pre.is_empty():
		return
	var tx := preview_texts(pre)
	VidKit.set_pair(_pre["views"], tx["views"])
	VidKit.set_pair(_pre["pay"], tx["pay"])
	VidKit.set_pair(_pre["rpm"], tx["rpm"])
	VidKit.set_pair(_pre["subs"], tx["subs"])
	_tick_options(Game.upload_choices(sel, title_i, thumb_i))
	var notes: Array = []
	(_pre["fit"] as Label).text = fit_text(sel, title_i, thumb_i)
	(_pre["fit"] as Label).visible = (_pre["fit"] as Label).text != ""
	(_pre["fold"] as Control).visible = _pre_open
	(_pre["details"] as Button).text = "Less" if _pre_open else "Details"
	if float(pre.get("boost", 1.0)) > 1.0:
		notes.append("New channel boost: x%s." % str(snappedf(float(pre["boost"]), 0.1)))
	VidKit.set_pair(_pre["viral"], tx["viral"])
	_tick_parts()
	if float(pre.get("sponsor", 0.0)) > 0.0:
		notes.append("Sponsor pays %s." % Game.money_short(float(pre["sponsor"])))
	if bool(pre["trend"]):
		notes.append("Trending topic.")
	if Game.uploads_today() >= Data.VID_FULL_DAY:
		notes.append("%d uploads today: more get fewer views." % Game.uploads_today())
	elif float(pre["soft"]) < 0.999:
		notes.append("Pay is high: new videos pay less.")
	(_pre["notes"] as Label).text = " ".join(notes)
	(_pre["notes"] as Label).visible = not notes.is_empty()
	var ahead := not _uploading().is_empty()
	var t := "Upload takes %s%s." % [UI.dur(Game.upload_secs(sel)), ", after the one going up" if ahead else ""]
	if Game.upload_secs(sel) >= SLOW_S and PcTransfer.faster_hint() != "":
		t += " " + PcTransfer.faster_hint()   # a slow line: where a faster one comes from
	(_pre["time"] as Label).text = t


func _tick_parts() -> void:
	## The viral chance's parts: a row each, its share or a hint.
	var box: VBoxContainer = _pre["parts"]
	var parts := Game.viral_parts(sel, title_i, thumb_i)
	if box.get_child_count() != parts.size():
		for c in box.get_children():
			c.queue_free()
		for p in parts:
			var h := VidKit.pair("", "")
			h.name = "Part_" + String(p["key"])
			box.add_child(h)
	for i in parts.size():
		var p: Dictionary = parts[i]
		var h := box.get_child(i) as HBoxContainer
		var on := float(p["pts"]) > 0.0
		(h.get_child(0) as Label).text = String(p["text"] if on else p["hint"])   # what helps, or what would
		(h.get_child(0) as Label).add_theme_color_override("font_color", UI.TEXT if on else UI.sub())
		VidKit.set_pair(h, "+" + pct(float(p["pts"])) if on else "")


func _process(_d: float) -> void:
	# The bars move every frame; the rest at the window's refresh rate.
	if not _transfers.is_empty() and is_visible_in_tree():
		_tick_bars()


func _upload() -> void:
	if not BusinessPage.once(self):
		return   # Upload is rebuilt after an upload: a second tap would send the next video
	var why := Game.upload_block_reason(sel) if sel >= 0 else "Nothing to upload"
	if why != "":
		AppWindow.no(upload_b, why)
		return
	if Game.upload_video(sel, title_i, thumb_i):
		Kit.haptic("success")
		refresh_app()
	else:
		AppWindow.no(upload_b, "Can't upload that now")


# ---- the videos -----------------------------------------------------------------

func _listed() -> Array:
	var out: Array = []
	for i in range(Game.videos.size() - 1, -1, -1):
		var v: Dictionary = Game.videos[i]
		if String(v["state"]) in ["live", "done"]:
			out.append(v)
	return out


func _refresh_videos() -> void:
	var all := _listed()
	var shown := all.slice(0, SHOW_MAX if _all_vids else SHOW_FEW)
	var sig := str(shown.map(func(v): return "%d%s" % [int(v["id"]), String(v["state"])]))
	if sig != _vid_sig:
		_vid_sig = sig
		for c in vids_box.get_children():
			c.queue_free()
		_vid_rows.clear()
		for v in shown:
			vids_box.add_child(_vid_row(v))
	vids_cap.visible = not all.is_empty()
	all_b.visible = all.size() > SHOW_FEW
	all_b.text = "Show less" if _all_vids else "Show more"
	more_l.visible = _all_vids and all.size() > SHOW_MAX
	more_l.text = "And %d older." % (all.size() - SHOW_MAX)
	for id in _vid_rows:
		var v := Game.video_by_id(int(id))
		if v.is_empty():
			continue
		var r: Dictionary = _vid_rows[id]
		(r["views"] as Label).text = "%s views" % VidKit.count(Game.video_views(v))
		var rt := result_pay_text(v)
		(r["money"] as Label).text = String(rt[0])
		(r["rpm"] as Label).text = String(rt[1])
		var extra := "%s likes, %s subscribers" % [VidKit.count(float(v["likes"])), VidKit.count(float(v["subs"]))]
		if float(v.get("sb", 1.0)) > 1.0:
			extra += ", boosted"
		if String(v["state"]) == "done":
			extra += ", finished"
		(r["extra"] as Label).text = extra
		(r["fold"] as Control).visible = _open_vid == int(id)
		var ar: Icon = r["arrow"]
		var way := "up" if _open_vid == int(id) else "down"
		if ar.kind != way:
			ar.kind = way
			ar.queue_redraw()
		(r["spark"] as VidKit.Spark).set_points(Game.video_curve(int(id)))


static func result_pay_text(v: Dictionary) -> Array:
	## A video's results (1.11.4): [earned so far, its pay per 1,000 views],
	## both read from what the game pays (v.earned, v.rpm). Two labels, so a
	## narrow row wraps between them.
	return ["%s earned" % Game.money_short(float(v["earned"])), "%s per 1,000 views" % Game.money_short(float(v["rpm"]))]


var _open_vid := -1   # the one video whose likes, subscribers, rate and chart are open


func _vid_row(v: Dictionary) -> Control:
	var id := int(v["id"])
	var h := HBoxContainer.new()
	h.name = "Video_%d" % id
	h.add_theme_constant_override("separation", 10)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(56, 36) if Kit.desktop else Vector2(60, 40)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ti := int(v["thumb_i"])
	pic.draw.connect(func():
		var r := Rect2(Vector2.ZERO, pic.size)
		pic.draw_rect(r, UI.HAZE, true)
		VidKit.paint_thumb(pic, r, ti))
	h.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	h.add_child(col)
	var t := UI.label(String(v["title"]), Kit.fs_secondary(), UI.TEXT, true)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	var nums := HFlowContainer.new()   # wraps on a narrow phone (views, pay, Going viral)
	nums.add_theme_constant_override("h_separation", 10)
	nums.add_theme_constant_override("v_separation", 0)
	col.add_child(nums)
	var views := UI.label("", Kit.fs_caption(), UI.TEXT)
	views.name = "Views"
	nums.add_child(views)
	var money := UI.label("", Kit.fs_caption(), UI.TEXT)
	money.name = "Earned"
	nums.add_child(money)
	var rpm := UI.label("", Kit.fs_caption(), UI.sub())
	rpm.name = "PerK"
	if bool(v["viral"]):
		nums.add_child(UI.label("Going viral" if String(v["state"]) == "live" else "Viral", Kit.fs_caption(), UI.TEXT, true))
	var extra := AppWindow.line("", UI.sub(), Kit.fs_caption())
	# Title, views and money; Details opens the rest under them.
	var fold := VBoxContainer.new()
	fold.name = "Fold"
	fold.add_theme_constant_override("separation", 2)
	col.add_child(fold)
	rpm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # wraps on a fold's cover, never widens the page
	fold.add_child(rpm)
	fold.add_child(extra)
	var sp := VidKit.Spark.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.custom_minimum_size.y = 24.0
	fold.add_child(sp)
	var more := _fold_btn("More")
	more.text = ""
	more.tooltip_text = "Details"
	more.custom_minimum_size.x = more.custom_minimum_size.y
	var arrow := Icon.new("down", UI.sub(), 12.0)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	more.add_child(arrow)
	more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	more.pressed.connect(func():
		Kit.tick()
		_open_vid = -1 if _open_vid == id else id
		_refresh_videos()
		if _open_vid == id:
			await get_tree().process_frame   # laid out: bring what opened into view
			await get_tree().process_frame
			if is_instance_valid(h) and scroll != null:
				scroll.ensure_control_visible(h))
	h.add_child(more)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_vid_rows[id] = {"views": views, "money": money, "rpm": rpm, "extra": extra, "spark": sp, "fold": fold, "more": more, "arrow": arrow}
	return h
