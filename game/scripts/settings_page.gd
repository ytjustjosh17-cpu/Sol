class_name SettingsPage
extends Page
## Settings, pushed from Profile: feel, pop-ups, updates, help, backup and reset.

const VOLUMES := [[0.0, "Off"], [0.25, "Low"], [0.5, "Medium"], [1.0, "High"]]

var _vib: Switch
var _tap_vib: Switch
var _sw_rows: Array = []   # [switch, row, title]: each switch row says On or Off in words
var _motion: Switch
var _news: Switch
var _autofx: Switch
var _autoidle: Switch   # Keep clicking while idle (1.10.x)
var _awake: Switch
var _rotate: Switch
var _sound_row: Row
var _text_row: Row
var _sci: Switch
var _upd_row: Row
var _full_sw: Switch      # 1.11.2: a browser only: the page full screen
var _auto_upd: Switch      # desktop: Update automatically (window.cfg)
var _report_row: Row
var _checking := false
var _storage := ""
var _about_l := {}           # desktop: the About panel's values
var _desk := false          # the desktop layout (Kit.desktop)
var _smart: SmartSpendForm  # what Spend smart may buy and how much
var _blocked_l: Label       # the save on disk is from a newer Sol (Game.save_blocked)
var _backup_row: Row        # shows how long ago the last backup was
const BACKUP_OLD_DAYS := 7  # after this the line turns amber


func _init() -> void:
	super("Settings", true)
	compact_title_land = true   # landscape: a smaller title, so the rows start sooner


func build() -> void:
	_build_blocked()
	if WebHost.on():
		WebHost.watch_full(_on_window_size)   # full screen came or went (Esc, the browser's own exit)
	if Kit.desktop:
		_build_desk()
		HorizonBand.attach(self)
		return
	# On/off settings use switches; rows with a chevron open a choice.
	var play_from := body.get_child_count()
	section("Play")
	var st := card()
	_sound_row = _row(st, "sound", true)
	_sound_row.pressed.connect(_on_sound)
	separator(st, 50)
	# How it feels, together: buzz for buys and errors, a separate (lighter,
	# off unless chosen) buzz for tower taps, and Less motion.
	_vib = _switch_row(st, "vibrate", "Buzz", Game.vibrate, func(on: bool):
		Game.vibrate = on)
	separator(st, 50)
	_tap_vib = _switch_row(st, "hand-tap", "Tap buzz", Kit.tap_buzz_on(), func(on: bool):
		Game.ui["tap_buzz"] = on
		if on:
			Kit.tap_buzz())
	separator(st, 50)
	_motion = _switch_row(st, "sparkle", "Less motion", Game.reduce_motion, func(on: bool):
		Game.reduce_motion = on)
	separator(st, 50)
	# Rings on the tower where the auto clicker taps.
	_autofx = _switch_row(st, "cpu", "Auto clicker taps", TowerCard.auto_fx_on(), func(on: bool):
		Game.ui["auto_fx_off"] = not on)
	_autofx.name = "AutoFx"
	separator(st, 50)
	# 1.10.x: the auto clicker keeps going (slowly) while the game is open.
	_autoidle = _switch_row(st, "clock", "Keep clicking while idle", Game.auto_idle_on(), func(on: bool):
		Game.ui["auto_idle"] = on)
	_autoidle.name = "AutoIdle"
	separator(st, 50)
	# Two choices is a switch, not a sheet.
	_sci = _switch_row(st, "hash", "Scientific numbers", Game.sci, func(on: bool):
		Game.sci = on
		Game.ui["sci"] = on
		Game.flush_changes())
	separator(st, 50)
	# Deals never pop up (they wait on Business); only news can.
	_news = _switch_row(st, "news", "News pop-ups", not bool(Game.ui.get("news_quiet", false)), func(on: bool):
		Game.ui["news_quiet"] = not on)
	separator(st, 50)
	_awake = _switch_row(st, "eye", "Keep screen on", bool(Game.ui.get("keep_awake", false)), func(on: bool):
		Game.ui["keep_awake"] = on
		DisplayServer.screen_set_keep_on(on))
	separator(st, 50)
	_rotate = _switch_row(st, "update", "Auto-rotate", bool(Game.ui.get("rotate", true)), func(on: bool):
		Game.ui["rotate"] = on
		Kit.apply_rotation_setting())
	separator(st, 50)
	if WebHost.on():
		# 1.11.2: a browser can't hold the screen on or turn it; it can go full screen.
		_hide_row(_awake)
		_hide_row(_rotate)
		if WebHost.can_full():   # 1.12: an iPhone's browser has no full screen for a page
			_full_sw = _switch_row(st, "corners-out", "Full screen", DeskWindow.web_full(), func(on: bool):
				_set_full(on))
			_full_sw.name = "FullScreen"
			separator(st, 50)
	# Bigger text makes everything bigger, the same on every screen.
	_text_row = _row(st, "magnifying-glass-plus", true)
	_text_row.pressed.connect(_on_text_size)

	# What the Spend button on Earn may buy, and how much each press spends.
	var rest_from := body.get_child_count()
	section("Smart spend")
	_smart = SmartSpendForm.new(Game.smart_spend, true, true)
	card().add_child(_smart)

	section("Game")
	var hc := card()
	var web_from := hc.get_child_count()
	_upd_row = _row(hc, "update", true)
	_upd_row.pressed.connect(_check_updates)
	separator(hc, 50)
	# On: a new version downloads by itself.
	_switch_row(hc, "download", "Update automatically", Updater.auto_on(), func(on: bool):
		Updater.set_auto(on))
	separator(hc, 50)
	if WebHost.on():   # 1.9: a browser always loads the newest Sol; 1.11.2: Updates checks now or loads it
		for i in range(web_from + 2, hc.get_child_count()):
			(hc.get_child(i) as Control).visible = false
	_report_row = _row(hc, "bug", true)
	_report_row.pressed.connect(_on_report)
	separator(hc, 50)
	_licences_row(hc)
	separator(hc, 50)
	var bk := _row(hc, "copy", true)
	_backup_row = bk
	bk.set_texts("Backup")
	bk.pressed.connect(_on_backup_menu)
	separator(hc, 50)
	_saves_row(hc)
	separator(hc, 50)
	var gd := _row(hc, "info", true)
	gd.set_texts("Replay guide")
	gd.pressed.connect(func():
		Kit.tick()
		_start_guide())
	_storage = GameLog.bytes(GameLog.storage_used())
	Updater.state_changed.connect(_on_update_state)
	Updater.check_finished.connect(_on_check_finished)

	# Reset: a quiet row of its own, with a confirm. Never next to the rest.
	_reset_row(card())
	# Wide (a tablet, a phone sideways): Play on the left, the rest beside it,
	# so a switch is never a long way from its name. Nodes move, nothing is rebuilt.
	var all := body.get_children()
	_cols = TwoColMove.new(body, all.slice(play_from, rest_from), all.slice(rest_from), 0.5)
	_fit_cols.call_deferred()
	Kit.layout_changed.connect(_fit_cols)   # after TwoColMove's own Kit.wide
	resized.connect(_fit_cols.bind(false), CONNECT_DEFERRED)
	_logo_foot()


var _cols: TwoColMove   # phone and tablet only: Play beside the rest when wide


func _fit_cols(_l := false) -> void:
	_cols.apply(Plain.two_cols())


func _logo_foot() -> void:
	## The phone's quiet sign-off: the Sol mark and the version, centred at
	## the foot of Settings. Ten taps on it find a secret (LogoEgg).
	var foot := VBoxContainer.new()
	foot.name = "LogoFoot"
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 6)
	foot.custom_minimum_size = Vector2(0, 84)
	body.add_child(foot)
	var mark := SunMark.new(9.0)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(mark)
	var v := UI.label("Sol v" + Updater.current_version(), UI.FS_CAPTION, UI.SUB)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(v)
	var egg := LogoEgg.new()
	egg.name = "LogoEgg"
	egg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	foot.add_child(egg)
	egg.top_level = false


func _saves_row(parent: Control) -> Row:
	## 1.8: Saves: the games on this device and the older copies.
	var r := _row(parent, "storage", true)
	r.name = "Saves"
	r.set_texts("Saves", "Games and older copies")
	r.pressed.connect(func():
		Kit.tick()
		push_page.emit(SavesPage.new()))
	return r


const AUTO_TITLE := "Keep this backup up to date"
var _autobk_sw: Switch   # PC: the backup file is written again by itself (Game.auto_backup)


static func auto_words() -> String:
	## "Sol backup.txt · written 5 min ago", or why it stopped.
	var a := Game.auto_backup()
	if String(a["note"]) != "":
		return String(a["note"])
	var at := float(a["at"])
	var when := "not written yet"
	if at > 0.0:
		var mins := int((Time.get_unix_time_from_system() - at) / 60.0)
		when = "written just now" if mins < 1 else ("written %d min ago" % mins if mins < 120 else "written " + SavesPage.when_words(at))
	return "%s · %s" % [String(a["path"]).get_file(), when]


func _licences_row(parent: Control) -> Row:
	## Licences: the fonts' and the engine's licence texts.
	var lic := _row(parent, "info", true)
	lic.name = "Licences"
	lic.set_texts("Licences")
	lic.pressed.connect(func():
		Kit.tick()
		push_page.emit(LicencesPage.new()))
	return lic


func _build_blocked() -> void:
	## A lasting line at the top while the save on disk came from a newer
	## Sol: nothing is saved until this copy is updated.
	_blocked_l = UI.label("Made by a newer Sol. Update first. Nothing is saved.", Kit.fs_body(), UI.WARN, true)
	_blocked_l.name = "SaveBlocked"
	_blocked_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blocked_l.visible = Game.get("save_blocked") == true
	body.add_child(_blocked_l)


static func backup_words() -> String:
	## "Last backup: 3 days ago", "Last backup: today", or "Never backed up".
	var at := float(Game.ui.get("backup_at", 0.0))
	if at <= 0.0:
		return "Never backed up"
	var days := int(floorf(maxf(0.0, Time.get_unix_time_from_system() - at) / 86400.0))
	if days == 0:
		return "Last backup: today"
	return "Last backup: %d day%s ago" % [days, "" if days == 1 else "s"]


static func backup_old() -> bool:
	var at := float(Game.ui.get("backup_at", 0.0))
	return at <= 0.0 or Time.get_unix_time_from_system() - at >= BACKUP_OLD_DAYS * 86400.0


static func _mark_backup() -> void:
	Game.ui["backup_at"] = Time.get_unix_time_from_system()
	Game.save_game()


func _sync_extras() -> void:
	## The newer-save line and the backup row's age (phone and PC).
	if _blocked_l != null:
		_blocked_l.visible = Game.get("save_blocked") == true
	if _autobk_sw != null:
		var a := Game.auto_backup()
		var r := _autobk_sw.get_parent()
		while r != null and not (r is Row):
			r = r.get_parent()
		if r != null:
			r.visible = String(a["path"]) != ""
			(r as Row).set_texts(AUTO_TITLE, auto_words(), _on_off(bool(a["on"])))
		if _autobk_sw.on != bool(a["on"]):
			_autobk_sw.set_on(bool(a["on"]))
	if _backup_row != null:
		var t := _backup_row.title_l.text
		var w := backup_words()
		if _backup_row.sub_l.text != w:
			_backup_row.set_texts(t, w)
		_backup_row.sub_l.add_theme_color_override("font_color", UI.WARN if backup_old() else UI.sub())


func _reset_row(rc: Control) -> void:
	var reset := _row(rc, "trash", false)
	reset.set_texts("Reset game")
	reset.title_l.add_theme_color_override("font_color", UI.DOWN)
	(reset.lead as Icon).set_style(UI.DOWN)
	reset.pressed.connect(_on_reset)


func _row(parent: Control, icon: String, chevron: bool) -> Row:
	var r := Row.new(icon, "", chevron)
	if _desk:
		# A computer: every row the same height, switch or chevron, so the
		# panels keep one rhythm.
		r.set_meta("fixed_h", true)
		r.custom_minimum_size.y = Kit.row_h(true)
	parent.add_child(r)
	return r


const SWITCH_WORD_MIN := 300.0   # a switch row narrower than this drops its "On"/"Off" word


static func switch_word_fits(r: Row, sw: Control) -> bool:
	## A switch row shows its On or Off word only while the title still fits
	## whole beside it (Large text on a mid-size phone cut "Scientific numbers").
	if r.size.x < SWITCH_WORD_MIN:
		return false
	var tf: Font = r.title_l.get_theme_font("font")
	var need := tf.get_string_size(r.title_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, r.title_l.get_theme_font_size("font_size")).x
	var vf: Font = r.value_l.get_theme_font("font")
	var vs := r.value_l.get_theme_font_size("font_size")
	var word := maxf(vf.get_string_size("Off", HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x, vf.get_string_size("On", HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x)
	var sep := float(r._h.get_theme_constant("separation"))
	var lead := r.lead.get_combined_minimum_size().x + sep if r.lead != null and r.lead.visible else 0.0
	var marg := float(r._m.get_theme_constant("margin_left") + r._m.get_theme_constant("margin_right"))
	return marg + lead + need + sep + word + sep + sw.get_combined_minimum_size().x + 2.0 <= r.size.x


func _switch_row(parent: Control, icon: String, title: String, start: bool, apply: Callable) -> Switch:
	## A row with a switch at the end; a tap anywhere on the row (switch
	## included) flips it.
	var r := _row(parent, icon, false)
	r.set_texts(title, "", _on_off(start))
	var sw := Switch.new(start)   # built in its real state: no slide on open
	if _desk:
		sw.custom_minimum_size = Vector2(56, Kit.ctrl_h())   # the 31 px track, not a 48 px finger target
	_sw_rows.append([sw, r, title])
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r._h.add_child(sw)
	# On a very narrow screen (a fold's cover) the switch alone shows On or
	# Off and the title may wrap; phones keep the word on one line.
	if not _desk:
		r.value_l.visible = false   # no On/Off word on a phone
		r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long title wraps, never cut off
		r.title_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	r.resized.connect(func():
		var show := _desk and switch_word_fits(r, sw)
		if r.value_l.visible != show:
			r.value_l.visible = show
			# and a long title may take two lines
			r.title_l.autowrap_mode = TextServer.AUTOWRAP_OFF if show else TextServer.AUTOWRAP_WORD_SMART
			r.title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if show else TextServer.OVERRUN_NO_TRIMMING)
	# The row takes the tap (Kit lets button presses pass to parents, so a
	# live switch inside a live row would flip twice).
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.pressed.connect(func():
		sw.set_on(not sw.on)
		r.set_texts(title, "", _on_off(sw.on))
		Kit.haptic("selection")
		apply.call(sw.on)
		Game.save_game())
	return sw


func refresh() -> void:
	_sync_extras()
	if _desk:
		_refresh_desk()
		return
	if _vib == null:
		return
	if _smart != null:
		_smart.sync(Game.smart_spend)
	_sound_row.set_texts("Sound", "", _vol_label())
	_text_row.set_texts("Text size", "", _text_label())
	_sync(_sci, Game.sci)
	_sync(_vib, Game.vibrate)
	_sync(_tap_vib, Kit.tap_buzz_on())
	_sync(_motion, Game.reduce_motion)
	_sync(_news, not bool(Game.ui.get("news_quiet", false)))
	_sync(_autofx, TowerCard.auto_fx_on())
	_sync(_autoidle, Game.auto_idle_on())
	_sync(_awake, bool(Game.ui.get("keep_awake", false)))
	_sync(_rotate, bool(Game.ui.get("rotate", true)))
	_upd_row.set_texts("Updates", "", "Update ready" if Updater.has_update() else "Up to date")
	if _full_sw != null:
		_sync(_full_sw, DeskWindow.web_full())
	_report_row.set_texts("Report a problem")
	for e in _sw_rows:
		var v := _on_off((e[0] as Switch).on)
		if (e[1] as Row).value_l.text != v:
			(e[1] as Row).set_texts(String(e[2]), "", v)


static func _on_off(on: bool) -> String:
	## The word beside a switch: a computer only (a phone's switch says it by itself).
	if not Kit.desktop:
		return ""
	return "On" if on else "Off"


static func _sync(sw: Switch, v: bool) -> void:
	if sw.on != v:
		sw.set_on(v)


static func _vol_label() -> String:
	var v := float(Game.ui.get("vol", 0.5))
	var best: Array = VOLUMES[0]
	for o in VOLUMES:
		if absf(float(o[0]) - v) < absf(float(best[0]) - v):
			best = o
	return best[1]


func _on_sound() -> void:
	if _desk:
		return   # a computer has a slider for each volume, no sheet
	Kit.tick()
	var cur := 0
	for i in range(VOLUMES.size()):
		if VOLUMES[i][1] == _vol_label():
			cur = i
	_seg_sheet("Sound", VOLUMES, cur, func(v):
		Game.ui["vol"] = float(v)
		Kit.sound("buy"))


static func _text_label() -> String:
	var v := Kit.text_scale()
	var best: Array = Kit.TEXT_SIZES[1]
	for o in Kit.TEXT_SIZES:
		if absf(float(o[0]) - v) < absf(float(best[0]) - v):
			best = o
	return best[1]


func _on_text_size() -> void:
	Kit.tick()
	var cur := 1
	for i in range(Kit.TEXT_SIZES.size()):
		if Kit.TEXT_SIZES[i][1] == _text_label():
			cur = i
	_seg_sheet("Text size", Kit.TEXT_SIZES, cur, func(v):
		Game.ui["text_size"] = float(v)
		Kit.relayout())


func _seg_sheet(title: String, options: Array, cur: int, apply: Callable) -> void:
	## A short choice (2 to 4 options) as one segmented control; it applies
	## at once, so the sheet only needs Done.
	var labels: Array = []
	for o in options:
		labels.append(String(o[1]))
	var seg := Segmented.new(labels)
	seg.select(cur)
	seg.changed.connect(func(i: int):
		apply.call(options[i][0])
		Game.save_game()
		refresh())
	Kit.sheet(title, "", [{"text": "Done", "style": "primary"}], true, seg)


func _on_update_state() -> void:
	if is_inside_tree():
		refresh()


func _on_check_finished(found: bool) -> void:
	if _checking and not found:
		Kit.toast("Up to date")
	_checking = false
	if is_inside_tree():
		refresh()


func _hide_row(sw: Switch) -> void:
	## A switch's row, and the line under it on a phone, out of sight.
	var r: Node = sw
	while r != null and not (r is Row):
		r = r.get_parent()
	if r == null:
		return
	(r as Control).visible = false
	var p := r.get_parent()
	var i := r.get_index() + 1
	if i < p.get_child_count() and p.get_child(i) is MarginContainer and p.get_child(i).get_child_count() == 1 and p.get_child(i).get_child(0) is ColorRect:
		(p.get_child(i) as Control).visible = false


func _set_full(on: bool) -> void:
	DeskWindow.set_web_full(on)
	# A browser that says no (or is slow to): the switch shows what it did.
	get_tree().create_timer(0.8).timeout.connect(_on_window_size)


func _on_window_size() -> void:   # (a freed page's handler is never called: Callable.is_valid)
	## A browser: full screen came or went (Esc, the browser's own exit).
	if is_inside_tree() and _full_sw != null:
		_sync(_full_sw, DeskWindow.web_full())


func _check_updates() -> void:
	Kit.tick()
	if WebHost.on():
		# 1.11.2: a browser: a waiting update loads now (the game is saved
		# first), else one check right away (the regular check stays as it was).
		if Updater.has_update():
			Updater.start_update()
			return
		_checking = true
		Kit.toast("Checking…")
		Updater.check(true)
		return
	if not OS.has_feature("android") and not OS.has_feature("desktop"):
		Kit.toast("Updates are checked on your phone")
		return
	_checking = true
	Kit.toast("Checking…")
	Updater.check(true)


func _on_report() -> void:
	## First "What were you doing?" (optional), then the report is copied
	## with those words in it and the old "Copied" card says what to do.
	Kit.tick()
	var box := ReportBox.new()
	Kit.sheet("Report a problem", REPORT_ASK, [
		{"text": "Copy report", "style": "primary", "call": func(): _copy_report(box.note())},
		{"text": "Cancel", "style": "plain"}], true, box)
	if Kit.desktop:
		box.field.grab_focus.call_deferred()   # a computer: type straight away (a phone would pop its keyboard up)


func _copy_report(note: String) -> void:
	GameLog.copy_report(note)
	_storage = GameLog.bytes(GameLog.storage_used())
	var acts: Array = [{"text": "Done", "style": "primary"}]
	if _desk:
		# A computer: the log folder too, so the file can go with an email.
		acts.append({"text": "Show log folder", "style": "secondary", "call": func(): _show_folder(GameLog.DIR)})
	Kit.sheet("Report copied", REPORT_WORDS % _storage, acts)
	refresh()


## What Report a problem says (no app or brand names: the player sends it on).
const REPORT_ASK := "Say what you were doing when it went wrong, then copy the report. It holds no names, places or codes."
const REPORT_WORDS := "Copied a %s log. Send it to the developer and say what went wrong."
const REPORT_HINT := "What were you doing? (optional)"


## The "What were you doing?" box in the Report a problem card. On a phone
## the card lifts above the keyboard while you type (as the trade sheet does).
class ReportBox extends VBoxContainer:
	var field: TextEdit
	var _panel: Control = null
	var _rest_y := NAN

	func _init() -> void:
		field = TextEdit.new()
		field.placeholder_text = REPORT_HINT
		field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		field.custom_minimum_size = Vector2(0, 112)
		field.add_theme_font_override("font", UI.REG)
		field.add_theme_font_size_override("font_size", UI.FS_BODY)
		field.add_theme_color_override("font_color", UI.TEXT)
		field.add_theme_color_override("font_placeholder_color", UI.SUB)
		field.add_theme_color_override("caret_color", UI.TEXT)
		var sb := UI.box(UI.RAISED, 12, 14, 0)
		sb.border_color = UI.TRACK
		sb.set_border_width_all(1)
		for st in ["normal", "focus", "read_only"]:
			field.add_theme_stylebox_override(st, sb)
		field.text_changed.connect(func():
			if field.text.length() > GameLog.NOTE_MAX:
				field.text = field.text.left(GameLog.NOTE_MAX)
				field.set_caret_column(field.get_line(field.get_line_count() - 1).length())
				field.set_caret_line(field.get_line_count() - 1))
		add_child(field)

	func note() -> String:
		return field.text if is_instance_valid(field) else ""

	func _process(_d: float) -> void:
		if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			return
		if _panel == null:
			var n := get_parent()
			while n != null and not (n is GlassPanel):
				n = n.get_parent()
			_panel = n as Control
			return
		var kb := 0.0
		if field.has_focus():
			var win := float(DisplayServer.window_get_size().y)
			kb = float(DisplayServer.virtual_keyboard_get_height()) * get_viewport_rect().size.y / maxf(1.0, win)
		if kb > 0.0 and is_nan(_rest_y):
			_rest_y = _panel.position.y
		if is_nan(_rest_y):
			return
		var lift := 0.0
		if kb > 0.0:
			var bottom := global_position.y + size.y + 120.0 - (_panel.position.y - _rest_y)
			lift = maxf(0.0, bottom - (get_viewport_rect().size.y - kb))
		_panel.position.y = _rest_y - lift
		if kb <= 0.0:
			_rest_y = NAN


func _on_backup_menu() -> void:
	Kit.tick()
	Kit.pick("Backup", [["copy", "Copy code", Icon.new("copy", UI.TEXT, 22.0)], ["paste", "Paste code", Icon.new("download", UI.TEXT, 22.0)]], "", func(v):
		if v == "copy":
			_on_backup()
		else:
			_on_restore(), "Your game as one code. Pasting one replaces this game.")


func _on_backup() -> void:
	Game.save_game()
	DisplayServer.clipboard_set(Game.short_code())   # 1.12: the short code (S2)
	_mark_backup()
	refresh()
	Kit.haptic("success")
	Kit.sheet("Backup", "Copied. Keep it somewhere safe." if _desk else "Copied. Keep it in Notes.", [
		{"text": "Done", "style": "primary"},
	])


func _on_restore() -> void:
	if WebHost.on():
		# 1.12: a browser can't read the clipboard from a game: a box the
		# player pastes into (long press, Paste) instead.
		MoveDevice.get_sheet()
		return
	_ask_restore(DisplayServer.clipboard_get().strip_edges(), "Copy your code first. It starts with S2 or SOL1.")


func _ask_restore(code: String, no_code: String, file := "") -> void:
	## A backup code (pasted or from a file): one question, then it replaces
	## the game. A file's path becomes the one kept up to date (PC) only once
	## it is restored (pt6: Cancel changes nothing).
	code = MoveDevice.code_in(code)   # 1.12: a link's "#" part, spaces from a chat app
	var up := code.to_upper()   # r6: a phone may make the first letter small ("s2..."): the restore itself is case-blind
	if not up.begins_with(Game.BACKUP_PREFIX.to_upper()) and not up.begins_with(SaveCode.PREFIX.to_upper()):
		Kit.haptic("error")
		Kit.sheet("No code found", no_code, [
			{"text": "OK", "style": "primary"},
		])
		return
	Kit.alert("Restore?", "Replaces your progress.", [
		{"text": "Cancel", "style": "secondary", "default": true},   # r6: Enter never replaces the game
		{"text": "Restore", "style": "primary", "call": func():
			if SavesPage.match_asks():
				return
			if Game.restore_code(code):
				if file != "":
					Game.set_auto_backup_file(file)   # 1.8 PC: offered for this file
				Kit.haptic("success")
				Kit.toast("Progress restored", true)
			else:
				Kit.haptic("error")
				Kit.toast(Game.restore_error if Game.restore_error != "" else "That code didn't work")},
	])


func _on_reset() -> void:
	Kit.alert("Reset?", "Starts again from £0. Older copies in Saves can bring this game back.", [
		{"text": "Keep", "style": "primary"},
		{"text": "Reset", "style": "secondary", "guard_ms": Kit.LOSS_GUARD_MS, "call": func():
			if SavesPage.match_asks():
				return
			Game.reset_game()
			Kit.toast("Fresh start")
			_start_guide()},   # a fresh start gets the first-time guide again
	])


func _start_guide() -> void:
	## Shows the guide from its first step, on Earn (where it starts).
	Guide.replay()
	var m: Node = self
	while m != null and m.get("_pages") == null:
		m = m.get_parent()
	if m != null:
		m.show_page(0)
		Guide.maybe_start(m)


# ---- desktop (Kit.desktop) -----------------------------------------------------
# Tabs along the top: Display, Graphics, Sound, Game and Keys, one column
# each (at most DESK_COL wide, so a name and its value stay close). Choices
# with a short list (Monitor, Resolution, Window, Frame rate, Effects) open a
# drop-down under their row. Phone-only rows (buzz, keep screen on,
# auto-rotate) don't show on a computer. Sizes and Graphics are kept on this
# computer (user://window.cfg), never in the save.

const MODE_NAMES := {"windowed": "Windowed", "borderless": "Borderless full screen", "fullscreen": "Full screen"}
const TABS := ["Display", "Graphics", "Sound", "Game", "Keys"]
const DESK_COL := 760.0   # desktop-ok: the widest a settings column gets
const COL_MIN := 520.0    # desktop-ok: two columns from 2 x 520 + the gap
const COL_GAP := 24.0
var _two := false          # two columns now
var _placed := false
var _parts: Array = []     # per tab: [node, "L" / "R" / "W"], in two-column order
var _one_order := {}       # tab -> nodes in one-column order, where it differs
static var _last_tab := 0  # the tab shown last (this run)

var _auto_sw: Switch
var _scale_sl: DeskSlider
var _scale_v: Label
var _text_sl: DeskSlider
var _text_v: Label
var _prev_fig: Label
var _prev_line: Label
var _prev_cap: Label
var _fps_row: Row
var _mode_row: Row
var _fx_row: Row
var _vsync_sw: Switch
var _showfps_sw: Switch
var _stay_sw: Switch
var _screen_row: Row
var _res_row: Row
var _vol_sl := {}   # Game.ui key -> [DeskSlider, its value label]
var _cas_sw: Switch   # Settings > Sound > Casino: on unless the casino is muted
var tabs: Segmented
var _tab_boxes: Array = []
var _col: VBoxContainer
## Settings > Sound on a computer: [Game.ui key, name, node name, the sound
## played to try it]. The master is the phone's one volume.
const VOL_SLIDERS := [["vol", "Master volume", "VolMaster", "buy"], ["vol_fx", "Effects", "VolEffects", "buy"],
	["vol_ui", "Interface clicks", "VolInterface", "tap"]]
## Settings > Game > Your save: where a backup file goes when there is no
## file window (and where a test points it). "" = the Downloads folder.
static var backup_dir := ""


func _build_desk() -> void:
	_desk = true
	tabs = Segmented.new(Array(TABS), "tabs")
	tabs.name = "Tabs"
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body.add_child(tabs)
	_col = VBoxContainer.new()
	_col.name = "Column"
	_col.add_theme_constant_override("separation", 16)
	_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body.add_child(_col)
	body.resized.connect(_fit_col)
	resized.connect(_fit_col)
	_tab_boxes = []
	_parts = []
	_one_order = {}
	for t in TABS:
		var box := VBoxContainer.new()
		box.name = "Tab" + String(t)
		box.add_theme_constant_override("separation", 16)
		_col.add_child(box)
		_tab_boxes.append(box)
		# Two columns side by side when there is room (see _fit_col()).
		var cols := HBoxContainer.new()
		cols.name = "Cols"
		cols.add_theme_constant_override("separation", int(COL_GAP))
		box.add_child(cols)
		for side in ["Left", "Right"]:
			var c := VBoxContainer.new()
			c.name = side
			c.add_theme_constant_override("separation", 16)
			c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			cols.add_child(c)
		_parts.append([])

	# Display: which screen (only with two or more), the resolution, the sizes.
	var disp := DeskPanel.new("Display", true)
	disp.name = "Display"
	disp.body.add_theme_constant_override("separation", 0)   # rows 44 apart, one rhythm
	_put(0, disp, "L")
	_screen_row = _drop_row(disp.body, "copy", "Monitor", _on_screen)   # two screens
	_res_row = _drop_row(disp.body, "corners-out", "Resolution", _on_resolution)
	if WebHost.on():   # 1.11.2: the browser owns its screen and window size
		_screen_row.visible = false
		_res_row.visible = false
	_auto_sw = _switch_row(disp.body, "magnifying-glass-plus", "Automatic interface size", _scale_pref() <= 0.0, func(on: bool):
		Kit.set_ui_scale(0.0 if on else snappedf(DeskWindow.auto_scale(), 0.05))
		refresh())
	_scale_v = UI.label("", Kit.fs_body(), UI.sub())
	_scale_sl = _slider_row(disp.body, "Interface size", _scale_v, DeskWindow.SCALE_MIN, DeskWindow.SCALE_MAX, Kit.ui_scale)
	_scale_sl.name = "InterfaceSize"
	_scale_sl.moved.connect(func(_v: float): _preview())
	_scale_sl.committed.connect(func(v: float):
		Kit.set_ui_scale(v)
		refresh())
	_text_v = UI.label("", Kit.fs_body(), UI.sub())
	_text_sl = _slider_row(disp.body, "Text size", _text_v, DeskWindow.TEXT_MIN, DeskWindow.TEXT_MAX, Kit.text_scale())
	_text_sl.name = "TextSize"
	_text_sl.moved.connect(func(_v: float): _preview())
	_text_sl.committed.connect(func(v: float):
		Kit.set_text_scale(v)
		refresh())
	_build_preview(disp.body)
	var look := DeskPanel.new("Look", true)
	look.name = "Look"
	look.body.add_theme_constant_override("separation", 0)
	_put(0, look, "R")
	_motion = _switch_row(look.body, "sparkle", "Less motion", Game.reduce_motion, func(on: bool):
		Game.reduce_motion = on)
	_sci = _switch_row(look.body, "hash", "Scientific numbers", Game.sci, func(on: bool):
		Game.sci = on
		Game.ui["sci"] = on
		Game.flush_changes())

	# Graphics.
	var gfx := DeskPanel.new("Graphics", true)
	gfx.name = "Graphics"
	gfx.body.add_theme_constant_override("separation", 0)
	_put(1, gfx, "L")
	_mode_row = _drop_row(gfx.body, "corners-out", "WindowMode", _on_mode)
	_fps_row = _drop_row(gfx.body, "gauge", "FrameRate", _on_fps)
	_vsync_sw = _switch_row(gfx.body, "cpu", "VSync", _win_bool("vsync", true), func(on: bool):
		if Kit.window != null:
			Kit.window.set_vsync(on))
	if WebHost.on():
		# 1.11.2: a browser has no window mode or VSync of its own; the page
		# can go full screen (from a press: the browser's rule).
		_mode_row.visible = false
		_hide_row(_vsync_sw)
		_full_sw = _switch_row(gfx.body, "corners-out", "Full screen", DeskWindow.web_full(), func(on: bool):
			_set_full(on))
		_full_sw.name = "FullScreen"
	# What you see on top: effects and the frame counter, beside the window
	# (under it in one column).
	var look_g := DeskPanel.new("Effects and counter", true)
	look_g.name = "GraphicsLook"
	look_g.body.add_theme_constant_override("separation", 0)
	_put(1, look_g, "R")
	_fx_row = _drop_row(look_g.body, "fire", "Effects", _on_fx)
	_showfps_sw = _switch_row(look_g.body, "stats", "Show FPS", _win_bool("show_fps", false), func(on: bool):
		if Kit.window != null:
			Kit.window.set_show_fps(on))
	_put(1, _note("Effects: how much moves and glows. " + ("Esc leaves full screen." if WebHost.on() else "F11 or Alt+Enter for full screen.")), "R")
	Kit.graphics_changed.connect(func():
		if is_inside_tree():
			refresh())

	# Sound: the master and the two kinds of sound (the game has no music).
	var snd := DeskPanel.new("Sound", true)
	snd.name = "Sound"
	snd.body.add_theme_constant_override("separation", 0)   # rows 44 apart, one rhythm
	_put(2, snd, "L")
	_vol_sl = {}
	for v in VOL_SLIDERS:
		var key := String(v[0])
		var vl := UI.label("", Kit.fs_body(), UI.sub())
		var sl := _slider_row(snd.body, String(v[1]), vl, 0.0, 1.0, _vol(key))
		sl.name = String(v[2])
		sl.moved.connect(func(x: float): vl.text = _vol_pct(x))
		sl.committed.connect(func(x: float):
			Game.ui[key] = x
			Game.save_game()
			Kit.sound(String(v[3]))
			refresh())
		_vol_sl[key] = [sl, vl]
	# The casino's own sound beside it: the same switch as its speaker button
	# (Game.ui["cas_mute"]), so the right half is never empty.
	var cas := DeskPanel.new("Casino", true)
	cas.name = "CasinoSound"
	cas.body.add_theme_constant_override("separation", 0)
	_put(2, cas, "R")
	_cas_sw = _switch_row(cas.body, "speaker-high", "Casino sound", not Sfx.casino_muted(), func(on: bool):
		Game.ui["cas_mute"] = not on
		get_tree().call_group("cas_mute", "refresh"))
	_cas_sw.name = "CasinoSoundSwitch"
	_put(2, _note("The casino's speaker button (or M in a game) flips the same switch."), "R")

	# Game: how it plays, then the save, updates and help.
	var play := DeskPanel.new("Play", true)
	play.name = "Play"
	play.body.add_theme_constant_override("separation", 0)
	_put(3, play, "L")
	# News only ever comes as a small note in the corner, never a window
	# that stops play: say so in its name.
	_news = _switch_row(play.body, "news", "News toasts", not bool(Game.ui.get("news_quiet", false)), func(on: bool):
		Game.ui["news_quiet"] = not on)
	_autofx = _switch_row(play.body, "cpu", "Auto clicker taps", TowerCard.auto_fx_on(), func(on: bool):
		Game.ui["auto_fx_off"] = not on)
	_autofx.name = "AutoFx"
	_autoidle = _switch_row(play.body, "cpu", "Keep clicking while idle", Game.auto_idle_on(), func(on: bool):
		Game.ui["auto_idle"] = on)
	_autoidle.name = "AutoIdle"
	if "desk_stay_on" in Game:
		# On: a window left on screen keeps earning live up to the away cap,
		# instead of going still after 5 minutes (window.cfg, not the save).
		_stay_sw = _switch_row(play.body, "clock", "Keep running when idle", _win_bool("stay_on", true), func(on: bool):
			if Kit.window != null:
				Kit.window.set_stay_on(on)
			Game.set("desk_stay_on", on))
		_stay_sw.name = "StayOn"
	var gd := _row(play.body, "info", true)
	gd.set_texts("Replay guide")
	gd.pressed.connect(func():
		Kit.tick()
		_start_guide())
	# Smart spend: what the Spend smart button on Earn may buy.
	var ssp := DeskPanel.new("Smart spend", true)
	ssp.name = "SmartSpend"
	ssp.body.add_theme_constant_override("separation", 0)
	_put(3, ssp, "R")
	_smart = SmartSpendForm.new(Game.smart_spend, true, true)
	ssp.body.add_child(_smart)

	var data := DeskPanel.new("Your save", true)
	data.name = "GameData"
	data.body.add_theme_constant_override("separation", 0)   # rows 44 apart, one rhythm
	_put(3, data, "L")
	var sv := _row(data.body, "download", true)
	sv.name = "SaveFile"
	sv.set_texts("Save a backup file")
	_backup_row = sv
	sv.pressed.connect(func():
		if BusinessPage.once(sv):   # r18: a double click asked for two file windows
			_on_save_file())
	var ld := _row(data.body, "arrows-clockwise", true)
	ld.name = "LoadFile"
	ld.set_texts("Load a backup file")
	ld.pressed.connect(func():
		if BusinessPage.once(ld):
			_on_load_file())
	# 1.8: once a file is chosen, Sol can keep it up to date by itself.
	_autobk_sw = _switch_row(data.body, "clock", AUTO_TITLE, bool(Game.auto_backup()["on"]), func(on: bool):
		Game.set_auto_backup_on(on)
		_sync_extras())
	_autobk_sw.name = "AutoBackup"
	_saves_row(data.body)
	var bk := _row(data.body, "copy", true)
	bk.name = "BackupCode"
	bk.set_texts("Copy or paste a code")
	bk.pressed.connect(_on_backup_menu)
	var of := _row(data.body, "storage", true)
	of.name = "OpenFolder"
	of.set_texts("Open save folder")
	if WebHost.on():   # 1.9: a browser can't save, load or show files: the code and the cloud move a game
		for r in [sv, ld, of]:
			r.visible = false
	of.pressed.connect(func():
		Kit.tick()
		_show_folder("user://"))

	var upd := DeskPanel.new("Updates and help", true)
	upd.name = "Updates"
	upd.body.add_theme_constant_override("separation", 0)
	_put(3, upd, "R")
	var web_upd := upd.body.get_child_count()
	_upd_row = _row(upd.body, "update", true)
	_upd_row.pressed.connect(_check_updates)
	# On: a new version downloads by itself; goes in on Restart.
	_auto_upd = _switch_row(upd.body, "download", "Update automatically", Updater.auto_on(), func(on: bool):
		Updater.set_auto(on))   # PC: it tells the window (window.cfg)
	_auto_upd.name = "AutoUpdate"
	if WebHost.on():   # 1.9: a browser always loads the newest Sol; 1.11.2: Updates checks now or loads it
		for i in range(web_upd + 1, upd.body.get_child_count()):
			(upd.body.get_child(i) as Control).visible = false
	_report_row = _row(upd.body, "bug", true)
	_report_row.pressed.connect(_on_report)
	_licences_row(upd.body)
	_storage = GameLog.bytes(GameLog.storage_used())
	Updater.state_changed.connect(_on_update_state)
	Updater.check_finished.connect(_on_check_finished)

	# About this copy: the version, where the save lives and how much room
	# the game takes.
	var about := DeskPanel.new("About")
	about.name = "About"
	_put(3, about, "L")
	_about_l = {}
	var about_rows := [["Version", "v" + Updater.current_version()], ["Your save", "In the Sol folder, on this computer."],
		["Space used", ""], ["A new Sol.exe", "Windows may warn you the first time it starts. Choose More info, then Run anyway."]]
	if WebHost.on():
		# 1.10: a browser keeps the game in its own storage and has no Sol.exe.
		about_rows = [about_rows[0], ["Your save", "In this browser. Saves can keep it in a file or the cloud."], about_rows[2]]
	var ag := _pairs(about_rows)
	about.body.add_child(ag)
	_about_l["ver"] = ag.get_child(1)
	_about_l["room"] = ag.get_child(5)
	var rp := DeskPanel.new("", true)
	rp.name = "ResetPanel"
	_put(3, rp, "L")
	_reset_row(rp.body)

	# Keys: every key, from the one list (DeskKeys).
	var keys := DeskPanel.new("Keys")
	keys.name = "Keys"
	_put(4, keys, "W")
	keys.body.add_child(DeskKeys.build_list(2))
	_put(4, _note("F1 or ? shows keys anywhere."), "W")

	# One column (a small window): the save, then Smart spend, then updates,
	# as before. Two: what you do on the left, updates and Smart spend on the right.
	_one_order[3] = [play, data, ssp, upd, about, rp]
	# Two columns: Updates above Smart spend on the right.
	var gp: Array = _parts[3]
	gp.sort_custom(func(a, b): return [play, data, about, rp, upd, ssp].find(a[0]) < [play, data, about, rp, upd, ssp].find(b[0]))
	_fit_col()
	tabs.changed.connect(show_tab)
	show_tab(_last_tab)


func show_tab(i: int) -> void:
	## One tab's panels; the others hide.
	_last_tab = clampi(i, 0, TABS.size() - 1)
	if tabs != null and tabs.index != _last_tab:
		tabs.select(_last_tab)
	for k in _tab_boxes.size():
		(_tab_boxes[k] as Control).visible = k == _last_tab
	if scroll != null:
		scroll.scroll_vertical = 0


func tab_of(node_name: String) -> int:
	## Which tab holds a node (for tests): -1 when none does.
	for k in _tab_boxes.size():
		if (_tab_boxes[k] as Node).find_child(node_name, true, false) != null:
			return k
	return -1


func _put(tab: int, n: Control, side: String) -> void:
	## A panel (or note) in a tab: "L" the left column, "R" the right one
	## (under the left when there is room for only one), "W" across both.
	(_parts[tab] as Array).append([n, side])
	_place_part(tab, n, side)


func _place_part(tab: int, n: Control, side: String) -> void:
	var box := _tab_boxes[tab] as Control
	var to: Control = box
	if side != "W":
		to = box.get_node("Cols/Right" if side == "R" and _two else "Cols/Left")
	if n.get_parent() != to:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		to.add_child(n)


func _fit_col() -> void:
	## Two columns of COL_MIN to DESK_COL when the page has the room (1366
	## and up), one column of at most DESK_COL when not; left-aligned (the
	## one content rule).
	if _col == null:
		return
	# The page's own room, never the body's size: the body is never narrower
	# than the columns it holds, so a smaller window would keep it wide.
	var w := desk_content_width()
	var two := w >= COL_MIN * 2.0 + COL_GAP
	var cw := minf(DESK_COL, floorf((w - COL_GAP) * 0.5)) if two else minf(DESK_COL, w)
	if two != _two or not _placed:
		_two = two
		_placed = true
		for t in _parts.size():
			var order: Array = []
			if not two and _one_order.has(t):
				for n in _one_order[t]:
					for it in _parts[t]:
						if it[0] == n:
							order.append(it)
			else:
				order = _parts[t]
			for it in order:
				var n: Control = it[0]
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
			for it in order:
				_place_part(t, it[0], String(it[1]))
	var full := cw * 2.0 + COL_GAP if two else cw
	for t in _tab_boxes.size():
		var box := _tab_boxes[t] as Control
		var left := box.get_node("Cols/Left") as Control
		var right := box.get_node("Cols/Right") as Control
		left.custom_minimum_size.x = cw
		right.custom_minimum_size.x = cw
		right.visible = two and right.get_child_count() > 0
		(box.get_node("Cols") as Control).visible = left.get_child_count() > 0
		for it in _parts[t]:
			if String(it[1]) == "W":
				(it[0] as Control).custom_minimum_size.x = full
	var cw2 := full if _two else cw
	if absf(_col.custom_minimum_size.x - cw2) > 0.5:
		_col.custom_minimum_size.x = cw2


func _note(text: String) -> Label:
	## A quiet line under a panel.
	var l := UI.label(text, Kit.fs_secondary(), UI.sub())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _drop_row(parent: Control, icon: String, node_name: String, open: Callable) -> Row:
	## A row whose value opens a drop-down under it (a short list of choices).
	var r := _row(parent, icon, false)
	r.name = node_name
	var caret := UI.label(UI.DROP, Kit.fs_body(), UI.faint())
	caret.name = "Caret"
	caret.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	caret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r._h.add_child(caret)
	r.pressed.connect(open)
	return r


func _drop(r: Row, opts: Array, cur, apply: Callable) -> void:
	## The choices under a row's value; the chosen one has a tick.
	Kit.tick()
	var items: Array = []
	for o in opts:
		var on: bool = o[0] == cur
		items.append({"text": String(o[1]) + ("  ✓" if on else ""), "call": func():
			apply.call(o[0])
			refresh()})
	var g := r.get_global_rect()
	var w := maxf(220.0, minf(360.0, g.size.x * 0.5))
	var m := ContextMenu.open(Vector2(g.end.x - w - 2.0, g.end.y - 2.0), items, w)
	for b in m.find_children("*", "Button", true, false):
		if (b as Button).text.ends_with("  ✓"):
			b.set_meta("current", true)


func _show_folder(path: String) -> void:
	## Opens a folder of the game's in Explorer (the save, the logs).
	var p := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(p)
	if OS.has_feature("desktop") or OS.has_feature("windows"):
		OS.shell_open(p)
	else:
		Kit.toast(p)


static func backup_name() -> String:
	## "Sol backup 2026-12-02.txt"; Game 2 and 3 say so, so two games saved
	## on one day are two files.
	return "Sol backup %s%s.txt" % ["" if Game.slot <= 1 else "Game %d " % Game.slot, Time.get_date_string_from_system()]


func _on_save_file() -> void:
	## Your game as a small text file, where you choose (Windows' own save
	## window), else in Downloads.
	Kit.tick()
	Game.save_game()
	if backup_dir == "" and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("Save a backup", OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), backup_name(), false,
			DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.txt ; Sol backup"]),
			func(ok: bool, paths: PackedStringArray, _f: int):
				if ok and not paths.is_empty():
					_saved(save_backup_to(paths[0]), paths[0]))
		return
	var dir := backup_dir if backup_dir != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var path := dir.path_join(backup_name())
	_saved(save_backup_to(path), path)


static func save_backup_to(path: String) -> bool:
	## Writes the backup code to `path`. False if it couldn't.
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(Game.backup_code() + "\n")
	f.close()
	_mark_backup()
	Game.set_auto_backup_file(path)   # 1.8 PC: this file can be kept up to date
	return true


func _saved(ok: bool, path: String) -> void:
	refresh()
	if ok:
		Kit.haptic("success")
		Kit.sheet("Backup saved", "Saved as %s. Load it here or on another computer." % path.get_file(), [
			{"text": "Done", "style": "primary"},
			{"text": "Show folder", "style": "secondary", "call": func(): OS.shell_open(path.get_base_dir())},
		])
	else:
		Kit.haptic("error")
		Kit.sheet("Not saved", "Sol couldn't write there. Try another folder.", [{"text": "OK", "style": "primary"}])


func _on_load_file() -> void:
	## A backup file (Windows' own open window, else the newest in Downloads).
	Kit.tick()
	if backup_dir == "" and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("Load a backup", OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.txt ; Sol backup"]),
			func(ok: bool, paths: PackedStringArray, _f: int):
				if ok and not paths.is_empty():
					load_backup_from(paths[0]))
		return
	var dir := backup_dir if backup_dir != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	load_backup_from(newest_backup(dir))


static func newest_backup(dir: String) -> String:
	## The newest "Sol backup ....txt" in `dir`, or "".
	var best := ""
	var best_t := -1
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for f in d.get_files():
		if f.begins_with("Sol backup") and f.ends_with(".txt"):
			var t := FileAccess.get_modified_time(dir.path_join(f))
			if t > best_t:
				best_t = t
				best = dir.path_join(f)
	return best


const BACKUP_MAX_BYTES := 5 * 1024 * 1024


func load_backup_from(path: String) -> void:
	## Reads a backup file and asks before it replaces the game.
	var code := ""
	if path != "" and FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			# A backup code is a few hundred KB: a bigger file is not one, and
			# reading it whole could stall or run a phone out of memory.
			if f.get_length() > BACKUP_MAX_BYTES:
				f.close()
				Kit.toast("That file is too big to be a backup")
				return
			code = f.get_as_text().strip_edges()
			f.close()
	_ask_restore(code, "No backup in that file. A backup starts with S2 or SOL1." if path != "" else "No backup file found in Downloads.", path)


static func _pairs(list: Array) -> GridContainer:
	## A name and its words, two columns (Keys, About).
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	for k in list:
		var kl := UI.label(String(k[0]), Kit.fs_body(), UI.TEXT, true)
		kl.custom_minimum_size.x = 96
		grid.add_child(kl)
		var al := UI.label(String(k[1]), Kit.fs_body(), UI.sub())
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(al)
	return grid


func _slider_row(parent: Control, title: String, value_l: Label, lo: float, hi: float, start: float) -> DeskSlider:
	## A size slider: its name and value on one line, the slider under it.
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 16)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 6)
	parent.add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	m.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var t := UI.label(title, Kit.fs_body(), UI.TEXT, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(value_l)
	var sl := DeskSlider.new(lo, hi, 0.05, start)
	col.add_child(sl)
	return sl


func _build_preview(parent: Control) -> void:
	## A small sample that follows the sliders while you drag; the whole
	## game changes size when you let go.
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 16)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_bottom", 10)
	parent.add_child(m)
	var card := PanelContainer.new()
	card.name = "SizePreview"
	var sb := UI.box(UI.BG, 8, 14, 10)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_LINE
	card.add_theme_stylebox_override("panel", sb)
	card.clip_contents = true
	card.custom_minimum_size.y = 96
	m.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	_prev_cap = UI.label("Cash", Kit.fs_caption(), UI.sub())
	col.add_child(_prev_cap)
	_prev_fig = UI.display(Game.CUR + "12,345", 24)
	col.add_child(_prev_fig)
	_prev_line = UI.label("Preview: the game at this size", Kit.fs_body(), UI.sub())
	col.add_child(_prev_line)
	var reset := DeskUI.button("Reset", "secondary", "Auto size, 100% text")
	reset.name = "ResetSizes"
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(_reset_sizes)
	row.add_child(reset)


func _preview() -> void:
	## The sample at the sizes on the sliders, measured against now.
	if _prev_fig == null:
		return
	var now := maxf(0.01, Kit.ui_scale * Kit.text_scale())
	var k := (_scale_sl.value * _text_sl.value) / now
	_prev_cap.add_theme_font_size_override("font_size", maxi(12, roundi(Kit.fs_caption() * k)))   # size-ok: the preview follows the sliders
	_prev_fig.add_theme_font_size_override("font_size", maxi(12, roundi(24 * k)))   # size-ok: the preview follows the sliders
	_prev_line.add_theme_font_size_override("font_size", maxi(12, roundi(Kit.fs_body() * k)))   # size-ok: the preview follows the sliders
	_scale_v.text = _pct(_scale_sl.value)
	_text_v.text = _pct(_text_sl.value)


func _reset_sizes() -> void:
	Kit.tick()
	Kit.set_text_scale(1.0)
	Kit.set_ui_scale(0.0)
	refresh()


static func _pct(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


static func _scale_pref() -> float:
	return Kit.window.scale_pref() if Kit.window != null else 1.0


static func _win_bool(key: String, fallback: bool) -> bool:
	if Kit.window == null:
		return fallback
	return bool(Kit.window.call(key))


static func _scale_label() -> String:
	var v := _scale_pref()
	if v <= 0.0:
		return "Automatic (%d%%)" % roundi(DeskWindow.auto_scale() * 100.0)
	return _pct(v)


static func fps_label(v: int) -> String:
	## A frame rate limit in words ("Screen (144 Hz)", "120", "Unlimited").
	if v == DeskWindow.FPS_SCREEN:
		return "Screen (%d Hz)" % (Kit.window.screen_hz() if Kit.window != null else 60)
	return "Unlimited" if v <= 0 else str(v)


func _refresh_desk() -> void:
	if _upd_row == null:
		return
	if _smart != null:
		_smart.sync(Game.smart_spend)
	for key in _vol_sl:
		var pair: Array = _vol_sl[key]
		if not (pair[0] as DeskSlider).dragging():
			(pair[0] as DeskSlider).set_value(_vol(String(key)))
			(pair[1] as Label).text = _vol_pct(_vol(String(key)))
	if _scale_sl != null and not _scale_sl.dragging():
		_scale_sl.set_value(Kit.ui_scale)
		_text_sl.set_value(Kit.text_scale())
		_preview()
		_scale_v.text = _scale_label()
	_sync(_auto_sw, _scale_pref() <= 0.0)
	_sync(_cas_sw, not Sfx.casino_muted())
	if Kit.window != null:
		_fps_row.set_texts("Frame rate limit", "", fps_label(Kit.window.fps_pref()))
		_mode_row.set_texts("Window", "", String(MODE_NAMES.get(Kit.window.window_mode(), "Windowed")))
		_fx_row.set_texts("Effects", "", String(DeskWindow.FX_NAMES[Kit.window.fx()]))
		_sync(_vsync_sw, Kit.window.vsync())
		_sync(_showfps_sw, Kit.window.show_fps())
		_sync(_auto_upd, Updater.auto_on())
		if _stay_sw != null:
			_sync(_stay_sw, Kit.window.stay_on())
		var scr: Array = Kit.window.screen_sizes()
		_screen_row.visible = scr.size() > 1 and not WebHost.on()
		var si: int = Kit.window.screen_now()
		if si < scr.size():
			_screen_row.set_texts("Monitor", "", "Screen %d" % (si + 1))
		_res_row.set_texts("Resolution", "", res_label())
	_sync(_motion, Game.reduce_motion)
	_sync(_sci, Game.sci)
	_sync(_news, not bool(Game.ui.get("news_quiet", false)))
	_sync(_autofx, TowerCard.auto_fx_on())
	_sync(_autoidle, Game.auto_idle_on())
	_upd_row.set_texts("Updates", "", "Update ready" if Updater.has_update() else "Up to date")
	if _full_sw != null:
		_sync(_full_sw, DeskWindow.web_full())
	_report_row.set_texts("Report a problem")
	if _about_l.has("room"):
		(_about_l["room"] as Label).text = _storage
	for e in _sw_rows:
		var v := _on_off((e[0] as Switch).on)
		if (e[1] as Row).value_l.text != v:
			(e[1] as Row).set_texts(String(e[2]), "", v)


func _on_fps() -> void:
	var opts: Array = [[DeskWindow.FPS_SCREEN, fps_label(DeskWindow.FPS_SCREEN)]]
	for v in DeskWindow.FPS_CHOICES:
		opts.append([int(v), fps_label(int(v))])
	var cur: int = Kit.window.fps_pref() if Kit.window != null else DeskWindow.FPS_SCREEN
	_drop(_fps_row, opts, cur, func(v):
		if Kit.window != null:
			Kit.window.set_fps(int(v)))


func _on_mode() -> void:
	var opts: Array = []
	for m in DeskWindow.MODES:
		opts.append([String(m), String(MODE_NAMES[m])])
	var cur: String = Kit.window.window_mode() if Kit.window != null else "windowed"
	_drop(_mode_row, opts, cur, func(v):
		if Kit.window != null:
			Kit.window.set_window_mode(String(v)))


func _on_fx() -> void:
	var opts: Array = [[0, "Low"], [1, "Normal"], [2, "High"]]
	var cur: int = Kit.window.fx() if Kit.window != null else 2
	_drop(_fx_row, opts, cur, func(v):
		if Kit.window != null:
			Kit.window.set_fx(int(v)))


class DeskSlider:
	extends Control
	## A smooth slider for a computer: a thin track, a filled part and a round
	## knob, all anti-aliased. `moved` fires while you drag (for a preview),
	## `committed` once when you let go (to apply).
	signal moved(v: float)
	signal committed(v: float)
	var lo := 0.0
	var hi := 1.0
	var step := 0.05
	var value := 0.0
	var _drag := false
	var _hover := false
	var _track := StyleBoxFlat.new()
	var _fill := StyleBoxFlat.new()
	const KNOB := 8.0

	func _init(a: float, b: float, st: float, v: float) -> void:
		lo = a
		hi = b
		step = st
		value = clampf(snappedf(v, st), a, b)
		custom_minimum_size = Vector2(160, 28)
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for sb in [_track, _fill]:
			(sb as StyleBoxFlat).set_corner_radius_all(2)
			(sb as StyleBoxFlat).corner_detail = 8
			(sb as StyleBoxFlat).anti_aliasing = true
		_track.bg_color = UI.track()
		_fill.bg_color = UI.TEXT
		mouse_entered.connect(func():
			_hover = true
			queue_redraw())
		mouse_exited.connect(func():
			_hover = false
			queue_redraw())

	func dragging() -> bool:
		return _drag

	func set_value(v: float) -> void:
		var nv := clampf(snappedf(v, step), lo, hi)
		if absf(nv - value) > 0.0001:
			value = nv
			queue_redraw()

	func _x_of(v: float) -> float:
		return lerpf(KNOB + 1.0, size.x - KNOB - 1.0, (v - lo) / maxf(0.0001, hi - lo))

	func _from_x(x: float) -> void:
		var t := clampf((x - KNOB - 1.0) / maxf(1.0, size.x - 2.0 * KNOB - 2.0), 0.0, 1.0)
		var nv := clampf(snappedf(lerpf(lo, hi, t), step), lo, hi)
		if absf(nv - value) > 0.0001:
			value = nv
			queue_redraw()
			moved.emit(value)

	func _gui_input(e: InputEvent) -> void:
		# The keyboard (DeskFocus): Left and Right move a step and apply.
		var k := e as InputEventKey
		if k != null and k.pressed and (k.keycode == KEY_LEFT or k.keycode == KEY_RIGHT):
			var nv := clampf(snappedf(value + (step if k.keycode == KEY_RIGHT else -step), step), lo, hi)
			accept_event()
			if absf(nv - value) > 0.0001:
				value = nv
				queue_redraw()
				moved.emit(value)
				committed.emit(value)
			return
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag = true
				_from_x(mb.position.x)
				queue_redraw()
			elif _drag:
				_drag = false
				queue_redraw()
				committed.emit(value)
			accept_event()
			return
		var mm := e as InputEventMouseMotion
		if mm != null and _drag and Kit.let_go(mm):
			_drag = false
			queue_redraw()
			committed.emit(value)
		elif mm != null and _drag:
			_from_x(mm.position.x)
			accept_event()

	func _draw() -> void:
		var cy := size.y * 0.5
		var x0 := KNOB + 1.0
		var x1 := size.x - KNOB - 1.0
		var kx := _x_of(value)
		draw_style_box(_track, Rect2(x0, cy - 2.0, x1 - x0, 4.0))
		if kx > x0:
			draw_style_box(_fill, Rect2(x0, cy - 2.0, kx - x0, 4.0))
		var r := KNOB + (1.0 if _hover or _drag else 0.0)
		draw_circle(Vector2(kx, cy), r, UI.TEXT, true, -1.0, true)
		draw_circle(Vector2(kx, cy), r - 3.0, UI.PANEL if _drag else UI.TEXT, true, -1.0, true)


static func _vol(key: String) -> float:
	## A volume from the save: the master starts at 50%, the other two at 100%.
	return clampf(float(Game.ui.get(key, 0.5 if key == "vol" else 1.0)), 0.0, 1.0)


static func _vol_pct(v: float) -> String:
	return "Off" if v <= 0.001 else _pct(v)


static func res_label() -> String:
	## Settings > Display > Resolution: the window's size, or "Desktop" with
	## the screen's own size in full screen (Sol never changes a screen's mode).
	if Kit.window == null:
		return "Desktop"
	if Kit.window.window_mode() != "windowed":
		var scr: Array = Kit.window.screen_sizes()
		var si: int = Kit.window.screen_now()
		if si < scr.size():
			return "Desktop · %d x %d" % [scr[si].x, scr[si].y]
		return "Desktop"
	var ws: Vector2i = Kit.window.window_size()
	return "%d x %d" % [ws.x, ws.y]


func _on_screen() -> void:
	if Kit.window == null:
		return
	var opts: Array = []
	var scr: Array = Kit.window.screen_sizes()
	for i in scr.size():
		opts.append([i, DeskWindow.screen_name(i, scr[i])])
	_drop(_screen_row, opts, Kit.window.screen_now(), func(v):
		Kit.window.set_screen(int(v)))


func _on_resolution() -> void:
	if Kit.window == null:
		return
	if Kit.window.window_mode() != "windowed":
		# Full screen keeps the screen's own size: say how to pick one.
		_drop(_res_row, [["desktop", res_label()], ["windowed", "Pick a size: switch to Windowed"]], "desktop", func(v):
			if String(v) == "windowed":
				Kit.window.set_window_mode("windowed"))
		return
	var opts: Array = []
	for v in Kit.window.window_sizes():
		opts.append([v, "%d x %d" % [v.x, v.y]])
	_drop(_res_row, opts, Kit.window.window_size(), func(v):
		Kit.window.set_window_size(v))
