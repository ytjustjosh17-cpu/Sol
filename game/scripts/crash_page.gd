class_name CrashPage
extends CasinoGame
## Crash: the multiplier climbs until it crashes; cash out before it does.
## The crash point is fixed before the round starts (CrashMath) and kept in
## Game.ui["crash_round"] with the stake, so closing the app can't re-roll
## it. An auto cash-out target pays when the climb passes it, never before
## (r8: paid at the start, the button said early whether the target would be
## reached, and cashing out by hand when it wouldn't beat the house). A manual
## cash-out pays the moment you tap; leaving the page mid-climb cashes out
## there. A round left open by closing the app is settled when Sol starts
## again (Game.settle_crash_round): the auto target if the climb reached it,
## else lost.

const TARGETS := [0.0, 1.2, 1.5, 2.0, 3.0, 5.0, 10.0, 25.0, 100.0]   # 0 = off
const CRASH_HOLD_MS := 600   # after a crash, taps this soon were meant for Cash out
const DESK_MAX := Vector2(1500, 1100)   # a computer: the arcade screen fills the stage

var _cm := CrashMath.new()
var _cab: Cabinet
var _graph: Graph
var _bet: BetBar
var _go: Button
var _auto_row: HBoxContainer
var _auto_l: Label
var _pays_l: Label        # under the stepper: what the target pays at this bet
var _target_i := 0
var _round := {}          # the live round: crash, stake, target, paid
var _t := 0.0
var _running := false
var _history: Array = []
var _go_key := ""
var _tick_at := 1.1       # the next multiplier that ticks (a rising tick as it climbs)
var _tick_ms := 0
const TICK_STEP := 0.1
const TICK_GAP_MS := 80   # never a buzz, however fast it climbs


func _init() -> void:
	super("Crash", true)


func play_button() -> Button:
	return _go


func finish_for_test() -> void:
	if _running:
		_on_go()   # cash out at once
	await get_tree().create_timer(0.2).timeout


func build_game() -> void:
	_settle_left_over()
	add_results_strip("crash_x")
	# The screen sits in its bezel (drawn once); only the curve redraws.
	_cab = Cabinet.new()
	_cab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not Kit.desktop:
		_cab.custom_minimum_size.y = 200.0   # the ladder's labels never overlap on a short phone at Extra text: the page scrolls instead
	area.add_child(_cab)
	_graph = Graph.new()
	_cab.add_child(_graph)
	_cab.fit()
	pin_results(_graph)   # the last crash points ride the screen's top edge
	_bet = BetBar.new()
	_bet.key = game_id()
	_bet.pay_x = full_pay_x()
	dock.add_child(_bet)
	# Auto cash-out target: - and + step through the choices.
	_auto_row = HBoxContainer.new()
	_auto_row.add_theme_constant_override("separation", 8)
	dock.add_child(_auto_row)
	# "Auto stop", and under it what the number set pays (nothing when Off).
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 0)
	av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_auto_row.add_child(av)
	var al := UI.label("Auto stop", UI.FS_SECONDARY, UI.TEXT)
	av.add_child(al)
	_pays_l = UI.label("", DESK_CAP_FS if Kit.desktop else UI.FS_SECONDARY, UI.GOLD, true)
	_pays_l.clip_text = true
	av.add_child(_pays_l)
	var down := icon_quiet("minus", func(): _step_target(-1))
	_auto_row.add_child(down)
	_auto_l = UI.label("", UI.FS_BODY, UI.TEXT, true)
	_auto_l.custom_minimum_size = Vector2(84, 0)
	_auto_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auto_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto_row.add_child(_auto_l)
	var up := icon_quiet("plus", func(): _step_target(1))
	_auto_row.add_child(up)
	for b in [down, up]:
		b.size_flags_horizontal = Control.SIZE_FILL
	_go = primary("Bet", _on_go)
	dock.add_child(_go)
	_target_i = clampi(int(Game.ui.get("crash_target_i", 0)), 0, TARGETS.size() - 1)
	tree_exiting.connect(func(): settle_mine(_on_leave))


func layout_compact(on: bool) -> void:
	## A short phone: the screen may be shorter, so Bet stays on screen.
	if _cab == null or Kit.desktop:
		return
	_cab.custom_minimum_size.y = 140.0 if on else 200.0


func desk_board_max() -> Vector2:
	return DESK_MAX


func is_busy() -> bool:
	## The rail waits while the curve climbs (its result isn't shown yet).
	return _running


func bet_live() -> bool:
	return _running and not bool(_round.get("paid", false))   # cashed out, the curve climbs on for show


func go_word() -> String:
	return "bet, cash out"


func game_id() -> String:
	return "crash"


func details_text(_extra := "") -> String:
	return super("The crash point is set when you bet.")


func info_content() -> Control:
	return how_to(["Cash out before it crashes.", "Win your bet × the number.", "Auto: cashes out at your number."])


func on_leaving() -> void:
	## r13: Back cashes out as it is tapped. The climb ran on while the page
	## slid away, and could crash before it was closed: the whole bet, unsaid.
	super()
	_on_leave()


func _on_leave() -> void:
	## Leaving mid-climb cashes out at the current multiplier (if it hasn't crashed).
	if Kit.moving_pages:
		return   # r6: moved on a turn, not left
	if _running:
		_running = false   # once: Back, then the page closing
		hold_taps(CRASH_HOLD_MS)   # still on screen for a moment: no new bet
		var had := bool(_round.get("paid", false))   # r12: cashed out before you left, and said it paid again
		_cash_out()
		# Said, not silent (as blackjack does): the chips moved after you'd gone.
		if had:
			pass
		elif bool(_round.get("paid", false)) and _graph.cashed > 0.0:
			Kit.toast("You left, so Crash cashed out: %s" % Game.money_short(float(_round.get("got", 0.0))))
		elif bool(_round.get("paid", false)):
			Kit.toast("You left mid-climb. Auto stop paid %s" % Game.money_short(float(_round.get("got", 0.0))))
		else:
			Kit.toast("Crashed as you left: bet lost")
		if results != null:   # a round played: on the "Last" strip as any other
			var at := float(_round.get("crash", 1.0))
			results.add_text("%s×" % _fmt(at), at >= 2.0)
		Game.ui.erase("crash_round")
		Game.save_game()


func _settle_left_over() -> void:
	## A round still open from before the app closed (main settles it at the
	## start; this one catches a switch of game).
	var got := Game.settle_crash_round()
	if got > 0.0:
		Kit.toast("Crash: Auto stop paid %s" % Game.money_short(got))
	elif Game.crash_lost > 0.0:
		Kit.toast(Game.crash_lost_words())


func _step_target(d: int) -> void:
	if _running:
		return
	Kit.haptic("selection")
	_target_i = clampi(_target_i + d, 0, TARGETS.size() - 1)
	Game.ui["crash_target_i"] = _target_i
	refresh()


func refresh() -> void:
	if _go == null:
		return
	_bet.locked = _running
	_bet.refresh()
	var tg: float = TARGETS[_target_i]
	_auto_l.text = "Off" if tg <= 0.0 else "%s×" % _fmt(tg)
	# What the target pays back at this bet, after the jackpot's share.
	_pays_l.text = "" if tg <= 0.0 else "Win %s" % Game.money_short(Game.casino_net(_bet.value * tg, _bet.value))
	_pays_l.visible = tg > 0.0
	_auto_row.modulate.a = 0.4 if _running else 1.0
	status.set_chips(Game.chips())
	_update_go()


func _update_go() -> void:
	## Touches the button only when its words change (this runs every frame
	## mid-round). Cash out is the one red button while it climbs.
	var t := "Bet · " + Game.money_short(_bet.value)
	var state := 0
	if _running and not bool(_round.get("paid", false)):
		t = "Cash out · " + Game.money_short(Game.casino_net(float(_round["stake"]) * CrashMath.at(_t), float(_round["stake"])))
		state = 1
	elif _running:
		t = "Skip"   # you're paid: no need to watch the rest
		state = 2
	var key := "%d|%s" % [state, t]
	if key == _go_key:
		return
	_go_key = key
	_go.text = t
	set_go(_go, true, state == 1)
	if state == 1 and not Kit.desktop:
		# A phone: Cash out is a pale button like every other main button,
		# with a red edge (never a red fill).
		UI.paint(_go, UI.TEXT, UI.INK, rad(28), UI.RED)


static func _fmt(x: float) -> String:
	return ("%.2f" % x) if x < 10.0 else ("%.1f" % x if x < 100.0 else "%d" % int(x))


func _on_go() -> void:
	if _running:
		if bool(_round.get("paid", false)):
			_skip()
		else:
			_cash_out()
		return
	_bet.refresh()
	var bet := _bet.value
	if bet > Game.chips() + 0.001:
		Kit.toast("Not enough chips")
		Motion.shake(_go)
		offer_chips()
		return
	var crash := _cm.roll()
	var target: float = TARGETS[_target_i]
	_round = {"crash": crash, "stake": bet, "target": target, "paid": false}
	Game.ui["crash_round"] = _round   # saved with the stake, so it can't re-roll
	if not Game.casino_stake(bet):
		Game.ui.erase("crash_round")
		Kit.toast("That bet isn't allowed")
		Motion.shake(_go)
		return
	Kit.sound("tap")
	status.clear_win()
	_t = 0.0
	_tick_at = 1.0 + TICK_STEP
	_running = true
	hold_taps()   # Bet becomes Cash out under the finger: a double tap only bets
	_graph.start()
	refresh()


func _cash_out() -> void:
	if bool(_round.get("paid", false)):
		return
	var m := CrashMath.at(_t)
	if m >= float(_round["crash"]):
		return   # too late: it already crashed
	_pay_out(m)
	hold_taps()   # Cash out becomes Skip: a double tap doesn't skip the rest


func _pay_out(m: float) -> void:
	## Pays the round at m, by hand or at the auto target.
	var got := Game.casino_pay(float(_round["stake"]) * m, true, float(_round["stake"]))
	_round["got"] = got
	_round["paid"] = true
	_round["paid_at"] = m
	Game.save_game()
	_graph.cashed = m
	if is_inside_tree():
		_paid_sound(got, float(_round["stake"]))
		win_fx(got, float(_round["stake"]))
		refresh()


func _paid_sound(paid: float, stake: float) -> void:
	## Chips paid across, and a small win tune for a real win that win_fx
	## doesn't already celebrate (a big win or a jackpot has its own).
	Kit.sound("chip_pay")
	if is_real_win(paid, stake) and paid < stake * CONFETTI_X and Game.jackpot_pending() <= 0.0:
		Kit.sound("win_small")


func _skip() -> void:
	## After you've been paid: jump to the end of the round.
	if not _running:
		return
	_t = CrashMath.time_to(float(_round["crash"]))
	_finish()


func _process(delta: float) -> void:
	if not _running:
		return
	_t += delta
	var m := CrashMath.at(_t)
	var crash := float(_round["crash"])
	var target := float(_round["target"])
	if target > 0.0 and not bool(_round["paid"]) and m >= target and crash >= target:
		_pay_out(target)   # the auto cash-out point goes past (before the crash check: one slow frame can pass both)
		hold_taps()   # a Cash out tap that came just too late doesn't skip the rest
	if m >= crash:
		_finish()
		return
	if m >= _tick_at:
		# A tick each tenth as it climbs: further apart at first, then faster.
		while _tick_at <= m:
			_tick_at += TICK_STEP
		var ms := Time.get_ticks_msec()
		if ms - _tick_ms >= TICK_GAP_MS:
			_tick_ms = ms
			Kit.sound("ball_tick")
	_graph.now = m
	_graph.queue_redraw()
	_update_go()


func _finish() -> void:
	var crash := float(_round["crash"])
	_running = false
	hold_taps(CRASH_HOLD_MS)   # a Cash out tap that came just too late is not a new bet
	_graph.now = crash
	_graph.crashed = true
	_graph.queue_redraw()
	if not bool(_round.get("paid", false)):
		Kit.sound("reel_stop")   # the crash: a dull thud
		win_fx(0.0, float(_round["stake"]))
	if results != null:
		results.add_text("%s×" % _fmt(crash), crash >= 2.0)
	Game.ui.erase("crash_round")
	Game.save_game()
	Game.flush_changes()
	refresh()


class Cabinet extends Control:
	## The arcade screen's housing, drawn once (and again on a resize): a
	## walnut case and a brass bezel on a computer, a thin brass rim on a
	## phone, round a dark screen with faint scan lines and a fine grid. The
	## curve (Graph) is its child, inset to the glass.

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		resized.connect(fit)

	func inset() -> float:
		## From the edge to the glass.
		if not Kit.desktop:
			return 5.0
		return clampf(minf(size.x, size.y) * 0.03, 14.0, 26.0)

	func fit() -> void:
		var k := inset()
		for c in get_children():
			if c is Control:
				(c as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
				(c as Control).offset_left = k
				(c as Control).offset_top = k
				(c as Control).offset_right = -k
				(c as Control).offset_bottom = -k
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if size.x < 60.0 or size.y < 60.0:
			return   # not laid out yet (a first frame)
		var k := inset()
		var rad := 18.0 if Kit.desktop else 16.0
		if Kit.desktop:
			# The case: dark walnut with a lit top edge, then a brass bezel.
			draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 6), r.size), rad), Color(UI.INK, 0.6))
			draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.WALNUT_DARK)
			CasinoDecor.wood_rail(self, r, rad, k * 0.55)
			CasinoDecor.brass_rect(self, r.grow(-k * 0.55), maxf(6.0, rad - k * 0.55), maxf(3.0, k * 0.22))
		else:
			draw_colored_polygon(UI.rounded_rect_poly(r, rad), UI.SIDE)
			CasinoDecor.brass_rect(self, r, rad, 3.0)
		var glass := r.grow(-k)
		var gr := maxf(4.0, rad - k * 0.7)
		draw_colored_polygon(UI.rounded_rect_poly(glass.grow(1.0), gr + 1.0), UI.INK)
		draw_colored_polygon(UI.rounded_rect_poly(glass, gr), UI.VIGNETTE)
		# A soft teal bloom in the middle of the tube, darker in the corners.
		var poly := UI.rounded_rect_poly(glass, gr)
		var uv := PackedVector2Array()
		for p in poly:
			uv.append((p - glass.position) / glass.size)
		draw_colored_polygon(poly, Color(UI.NEON_TEAL, 0.07), uv, CasinoDecor.radial_texture(1.2))
		# Scan lines and a fine grid, like an old display.
		var y := glass.position.y + 2.0
		var step := 3.0 if Kit.desktop else 4.0
		while y < glass.end.y - 2.0:
			draw_line(Vector2(glass.position.x + 3.0, y), Vector2(glass.end.x - 3.0, y), Color(UI.INK, 0.35), 1.0)
			y += step
		var cell := maxf(28.0, glass.size.x / 16.0)
		var gx := glass.position.x + cell
		while gx < glass.end.x - 4.0:
			draw_line(Vector2(gx, glass.position.y + 4.0), Vector2(gx, glass.end.y - 4.0), Color(UI.NEON_TEAL, 0.05), 1.0)
			gx += cell
		var gy := glass.end.y - cell
		while gy > glass.position.y + 4.0:
			draw_line(Vector2(glass.position.x + 4.0, gy), Vector2(glass.end.x - 4.0, gy), Color(UI.NEON_TEAL, 0.035), 1.0)
			gy -= cell
		if Kit.desktop:
			# A night sky the sun climbs into: faint stars, more of them higher up.
			var rng := RandomNumberGenerator.new()
			rng.seed = 41
			var n := int(clampf(glass.size.x * glass.size.y / 9000.0, 40.0, 220.0))
			for i in n:
				var u := rng.randf()
				var v := pow(rng.randf(), 1.6) * 0.75
				var sp := glass.position + Vector2(10.0 + u * (glass.size.x - 20.0), 10.0 + v * (glass.size.y - 20.0))
				var a := rng.randf_range(0.08, 0.32) * (1.0 - v)
				var sr := rng.randf_range(0.6, 1.5)
				if rng.randf() < 0.08:
					draw_circle(sp, sr * 3.0, Color(UI.IVORY, a * 0.25))
				draw_circle(sp, sr, Color(UI.IVORY, a))
		# The glass: a faint sheen across the top left, a dark lip under the bezel.
		var sheen := Color(UI.TEXT, 0.035)
		var clear := Color(UI.TEXT, 0.0)
		draw_polygon(PackedVector2Array([glass.position + Vector2(gr, 2), glass.position + Vector2(glass.size.x * 0.42, 2),
			glass.position + Vector2(glass.size.x * 0.18, glass.size.y * 0.5), glass.position + Vector2(2, glass.size.y * 0.5)]),
			PackedColorArray([sheen, clear, clear, Color(UI.TEXT, 0.01)]))
		draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(glass, gr)), Color(UI.INK, 0.8), 2.0, true)


class Graph extends Control:
	## The climbing curve (a neon tube) and the big multiplier, on the
	## cabinet's glass. The last crash points sit on its top edge
	## (CasinoGame.pin_results). A cash-out flashes the screen gold.
	var now := 1.0
	var started := false
	var crashed := false
	var cashed := 0.0:
		set(v):
			var was := cashed
			cashed = v
			if was <= 0.0 and v > 0.0:
				_flash_now()
	var flash := 0.0:
		set(v):
			flash = v
			queue_redraw()
	var history: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true   # the flash and the glow stay on the glass

	func start() -> void:   # (never told where it will crash)
		started = true
		now = 1.0
		crashed = false
		cashed = 0.0
		flash = 0.0
		queue_redraw()

	func _flash_now() -> void:
		## The cash-out: a gold flash over the glass that fades (none with
		## Reduce Motion, and none while the page is closing).
		if Motion.reduced() or not is_inside_tree() or is_queued_for_deletion():
			return
		flash = 1.0
		var t := create_tween()
		t.tween_property(self, "flash", 0.0, Motion.d(0.7)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	func _tube(pts: PackedVector2Array, col: Color, w: float, on: float) -> void:
		## The neon tube. A phone draws a lighter one (one glow, one core).
		if Kit.desktop:
			CasinoDecor.neon_line(self, pts, col, w, on)
			return
		draw_polyline(pts, Color(col, 0.2 * on), w + 8.0, true)
		draw_polyline(pts, Color(col.lerp(UI.TEXT, 0.35), on), w, true)

	func _glow_text(pos: Vector2, text: String, fs: int, col: Color, on: float) -> void:
		## Neon lettering. A phone: one soft glow and the letters.
		if Kit.desktop:
			CasinoDecor.neon_text(self, UI.DISPLAY, pos, text, fs, col, on, size.x)
			return
		draw_string_outline(UI.DISPLAY, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 10, Color(col, 0.22 * on))
		draw_string(UI.DISPLAY, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(col.lerp(UI.TEXT, 0.3), on))

	func _pill(cx: float, y: float, text: String, fs: int, col: Color, edge: Color) -> void:
		## A small dark pill with a line of text, centred on cx.
		var f: Font = UI.SEMI
		while fs > 11 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 28.0 > size.x - 8.0:
			fs -= 1   # a small phone: the whole line, a little smaller
		var sw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 28.0
		var sb := Rect2(Vector2(cx - sw * 0.5, y), Vector2(sw, fs + 14.0))
		draw_colored_polygon(UI.rounded_rect_poly(sb, sb.size.y * 0.5), Color(UI.VIGNETTE, 0.85))
		if edge.a > 0.0:
			draw_polyline(CasinoDecor.closed(UI.rounded_rect_poly(sb, sb.size.y * 0.5)), edge, 1.2, true)
		draw_string(f, Vector2(sb.position.x, sb.position.y + sb.size.y * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, sw, fs, col)

	static func _grid_steps(top: float) -> Array:
		## Round multipliers for the grid lines: about four to six under the top.
		var all := [1.0, 1.25, 1.5, 2.0, 3.0, 5.0, 10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0]
		var out: Array = []
		for gm in all:
			if float(gm) > top:
				continue
			if (gm == 1.25 and top > 3.0) or (gm == 1.5 and top > 6.0):
				continue   # the low lines would crowd the floor
			out.append(gm)
		while out.size() > 6:
			out.remove_at(1)   # keep 1x and the bigger ones as it climbs
		return out

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return   # not laid out yet (a first frame)
		var desk := Kit.desktop
		var top := maxf(2.0, now * 1.15)
		var pad := Vector2(22, 60) if desk else Vector2(12, 52)   # the last crash points ride along the top
		var bottom := 34.0 if desk else 16.0   # a computer: the seconds along the foot
		var w := size.x - pad.x * 2.0
		var h := size.y - pad.y - bottom
		var f: Font = UI.SEMI
		var fs := 14 if desk else 13
		var floor_y := pad.y + h
		# The horizon: a warm glow along the 1x floor, where the sun rises from.
		if desk:
			draw_polygon(PackedVector2Array([Vector2(pad.x, floor_y - h * 0.22), Vector2(pad.x + w, floor_y - h * 0.22),
				Vector2(pad.x + w, floor_y), Vector2(pad.x, floor_y)]),
				PackedColorArray([Color(UI.LAMP_WARM, 0.0), Color(UI.LAMP_WARM, 0.0), Color(UI.LAMP_WARM, 0.07), Color(UI.LAMP_WARM, 0.07)]))
		draw_line(Vector2(pad.x, floor_y), Vector2(pad.x + w, floor_y), Color(UI.NEON_TEAL, 0.3), 1.0)   # the 1x floor
		# Grid lines at round multipliers, labelled at both ends on a computer.
		for gm in _grid_steps(top):
			var gy: float = floor_y - h * (float(gm) - 1.0) / (top - 1.0)
			if gm > 1.0:
				draw_line(Vector2(pad.x, gy), Vector2(pad.x + w, gy), Color(UI.NEON_TEAL, 0.1), 1.0)
			var gt := "%s×" % CrashPage._fmt(gm)
			draw_string(f, Vector2(pad.x + w - 60, gy - 6), gt, HORIZONTAL_ALIGNMENT_RIGHT, 60, fs, Color(UI.NEON_TEAL, 0.55))
			if desk and gm > 1.0:   # (no 1x at the left: the curve starts there)
				draw_string(f, Vector2(pad.x + 4.0, gy - 6), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.NEON_TEAL, 0.35))
		# The curve so far: a neon tube, teal while it climbs, red once it
		# crashes, gold once you're paid.
		var tt := CrashMath.time_to(now)
		if desk and tt > 0.5:
			# Seconds along the foot: the time it has climbed so far.
			var every := 1.0 if tt <= 8.0 else (2.0 if tt <= 16.0 else (5.0 if tt <= 40.0 else 10.0))
			var s := every
			while s < tt - 0.01:
				var sx := pad.x + w * (s / tt)
				if sx > pad.x + w - 24.0:
					break
				draw_line(Vector2(sx, floor_y), Vector2(sx, floor_y + 5.0), Color(UI.NEON_TEAL, 0.35), 1.0)
				draw_string(f, Vector2(sx - 20.0, floor_y + 22.0), "%ds" % int(s), HORIZONTAL_ALIGNMENT_CENTER, 40, 12, Color(UI.NEON_TEAL, 0.4))
				s += every
		var pts := PackedVector2Array()
		var steps := 48
		for i in steps + 1:
			var m := CrashMath.at(tt * float(i) / float(steps))
			pts.append(Vector2(pad.x + w * (float(i) / float(steps)), floor_y - h * (m - 1.0) / (top - 1.0)))
		var col: Color = UI.NEON if crashed and cashed <= 0.0 else (UI.BRASS_HI if cashed > 0.0 else UI.NEON_TEAL)
		var tube := 4.0 if desk else 3.0
		if pts.size() > 1:
			# r20: the glow under the curve only once it stands a pixel off the
			# floor (before that it is a sliver, all but flat, that the engine
			# can fail to fill), and through Art.tri, which never logs.
			if floor_y - pts[pts.size() - 1].y >= 1.0:
				var fill := pts.duplicate()
				fill.append(Vector2(pts[pts.size() - 1].x, floor_y))
				fill.append(Vector2(pts[0].x, floor_y))
				Art.tri(self, fill, Color(col, 0.07))
			_tube(pts, col, tube, 0.55 if crashed else 1.0)
		if pts.size() > 0:
			# The sun rides the tip of the curve: red, with a halo while it climbs.
			var tip := pts[pts.size() - 1]
			var sr := 9.0 if desk else 7.0
			if not crashed:
				draw_circle(tip, sr * 2.6, Color(UI.RED, 0.1))
				draw_circle(tip, sr * 1.6, Color(UI.RED, 0.22))
			draw_circle(tip, sr, UI.RED if not crashed else UI.RED.darkened(0.3))
			draw_circle(tip + Vector2(-sr * 0.3, -sr * 0.3), sr * 0.35, Color(UI.FLASH, 0.85))
			if crashed:   # a few sparks where it fell
				for k in 8:
					var a := TAU * float(k) / 8.0 + 0.3
					draw_line(tip + Vector2(cos(a), sin(a)) * sr * 1.3, tip + Vector2(cos(a), sin(a)) * sr * 2.3, Color(UI.NEON, 0.7), 2.0, true)
		# Where you cashed out: a gold dot on the curve and a faint gold line
		# across, so your point and the crash point read apart.
		var cash_p := Vector2.INF
		if cashed > 0.0 and cashed <= top:
			var cy: float = floor_y - h * (cashed - 1.0) / (top - 1.0)
			draw_line(Vector2(pad.x, cy), Vector2(pad.x + w, cy), Color(UI.BRASS_HI, 0.35), 1.0)
			var ct := CrashMath.time_to(cashed) / maxf(tt, 0.0001)
			cash_p = Vector2(pad.x + w * clampf(ct, 0.0, 1.0), cy)
			draw_circle(cash_p, 10.0, Color(UI.BRASS_HI, 0.25))
			draw_circle(cash_p, 6.0, UI.BRASS_HI)
		# The big number, in neon: teal while it climbs; your number in gold
		# once you've cashed out (so there's no big number to chase); and once
		# it crashes, the crash point in red with your cash-out as a small pill.
		var big := "%s×" % CrashPage._fmt(now)
		var bc: Color = UI.NEON_TEAL
		if crashed:
			bc = UI.NEON
		elif cashed > 0.0:
			big = "%s×" % CrashPage._fmt(cashed)
			bc = UI.BRASS_HI
		var bfs := int(clampf(h * 0.2, 72.0, 170.0)) if desk else 56
		var by := pad.y + h * 0.42 + bfs * 0.3
		var idle := not started
		_glow_text(Vector2(0, by), big, bfs, bc, 0.45 if idle else 1.0)
		var lfs := 18 if desk else 15
		var py := by + (18.0 if desk else 12.0)
		var cx := size.x * 0.5
		if crashed:
			_pill(cx, py, "Crashed", lfs, UI.NEON_CORE, Color(UI.NEON, 0.5))
			if cashed > 0.0:
				_pill(cx, py + lfs + 22.0, "You cashed out at %s×" % CrashPage._fmt(cashed), lfs - 2, UI.BRASS_HI, Color(UI.BRASS_HI, 0.45))
		elif cashed > 0.0:
			_pill(cx, py, "Cashed out", lfs, UI.BRASS_HI, Color(UI.BRASS_HI, 0.45))
		elif idle and py + lfs + 12.0 < floor_y:   # never over the line on a short glass
			_pill(cx, py, "Cash out in time", lfs, UI.SUB, Color(0, 0, 0, 0))
		# The cash-out flash: the glass lights gold and a ring leaves your point.
		if flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(UI.BRASS_HI, 0.22 * flash))
			if cash_p != Vector2.INF:
				var rr := (1.0 - flash) * minf(size.x, size.y) * 0.35 + 10.0
				draw_arc(cash_p, rr, 0.0, TAU, 48, Color(UI.BRASS_GLINT, 0.8 * flash), 3.0, true)
