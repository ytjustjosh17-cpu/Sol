extends RefCounted
## Round 8: at every choice in a casino round, the screen must look the same
## whichever way the round will go. Crash once said "Skip" early when Auto
## stop was going to pay. Each game is played to its choices twice, on the
## same bet and the same cards you can see, with the opposite result hidden;
## words, buttons, colours and sounds are compared, and the picture too when
## there is a screen (not --headless).
## Used by casino12_test (phone) and casino_desk_test (computer). By hand, with
## the picture: xvfb-run godot --path . -s res://tests/casino12_test.gd -- --same [--desktop]

const PAGES := {"crash": "crash_page", "crash auto": "crash_page", "tower": "tower_page", "blackjack": "blackjack_page", "blackjack ace": "blackjack_page", "poker": "video_poker_page"}


class Crash extends CrashMath:
	var next := 1.0
	func roll() -> float:
		return next


class Tower extends TowerMath:
	var bad := 0
	func roll_layout(m: String) -> Array:
		var out: Array = []
		for r in int(TowerMath.mode(m)["rows"]):
			out.append([bad])
		return out


class Jack extends BlackjackMath:
	var cards: Array = []
	func _draw() -> Dictionary:
		var c = super()
		return {"rank": cards.pop_front(), "suit": "spades"} if not cards.is_empty() else c


class Poker extends PokerMath:
	var other := false
	func deal() -> Array:
		rng.seed = 5
		super()
		if other:
			deck.reverse()
		return hand


class Ears extends Sfx:
	var heard: Array = []
	func _init() -> void:
		pass
	func play(name: String) -> void:
		heard.append(name)


static func run(tree: SceneTree, main: Node, ok: Callable) -> void:
	var g = tree.root.get_node("Game")
	var kit = tree.root.get_node("Kit")
	var was_rm: bool = g.reduce_motion
	var real: Sfx = kit.sfx
	var ears := Ears.new()
	kit.sfx = ears
	for rm in [false, true]:
		g.reduce_motion = rm
		for id in PAGES:
			var a: Array = await _play(tree, main, id, false)
			var b: Array = await _play(tree, main, id, true)
			ok.call(a.size() >= 2 and a.size() == b.size(), "same: %s%s reaches its choices (%d)" % [id, ", reduced motion" if rm else "", a.size()])
			for i in mini(a.size(), b.size()):
				var why := _diff(a[i], b[i], rm)
				ok.call(why == "", "same: %s%s, choice %d looks the same whichever way it goes %s" % [id, ", reduced motion" if rm else "", i + 1, why])
	g.reduce_motion = was_rm
	kit.sfx = real
	ears.free()


static func _play(tree: SceneTree, main: Node, id: String, other: bool) -> Array:
	var g = tree.root.get_node("Game")
	var keep := [g.casino.duplicate(true), g.counters.duplicate(true), g.ui.duplicate(true)]
	var kit = tree.root.get_node("Kit")
	kit._toast_q.clear()   # what the last round said isn't this round's
	if is_instance_valid(kit._toast):
		kit._toast.free()
	kit._toast = null
	seed(3)
	var pg = load("res://scripts/%s.gd" % PAGES[id]).new()
	main.set("_last_push_ms", -100000)
	main.push(pg)
	tree.root.get_node("Kit").sfx.heard = []
	await tree.create_timer(0.8).timeout
	var shots: Array = []
	match id:
		"crash", "crash auto":
			pg.set_process(false)
			var cm := Crash.new()
			cm.next = 50.0 if other else 3.0
			pg._cm = cm
			pg._target_i = 6 if id == "crash auto" else 0
			pg.refresh()
			pg._bet.value = 100.0
			pg._on_go()
			for t in [0.0, 1.0, 3.0, 4.5]:   # up to about 2.8x
				pg._process(t)
				shots.append(await _shot(tree, pg))
		"tower":
			var tm := Tower.new()
			tm.bad = 1 if other else 0
			pg._tm = tm
			pg._bet.value = 100.0
			pg._on_go()
			shots.append(await _shot(tree, pg))
			for i in 2:
				pg._on_pick(2)
				shots.append(await _shot(tree, pg))
		"blackjack", "blackjack ace":
			var bj := Jack.new()
			# You, dealer, you, dealer's hidden card, then the next one you take.
			bj.cards = ["9", "7", "4", "10" if other else "2", "3"] if id == "blackjack" else ["9", "A", "4", "9" if other else "2", "3"]
			pg._bj = bj
			pg._bet = 100.0
			pg._on_deal()
			shots.append(await _shot(tree, pg, 1.6))
			pg._on_hit()
			shots.append(await _shot(tree, pg))
		"poker":
			var pm := Poker.new()
			pm.other = other
			pg._pm = pm
			pg._bet.value = 100.0
			pg._on_go()
			shots.append(await _shot(tree, pg, 1.2))
			pg._toggle(1)
			shots.append(await _shot(tree, pg))
	main.pop()
	await tree.create_timer(0.6).timeout
	g.ui = keep[2]
	g.casino = keep[0]
	g.counters = keep[1]
	return shots


static func _shot(tree: SceneTree, pg: Node, wait := 0.4) -> Dictionary:
	await tree.create_timer(wait).timeout
	var words: Array = ["sounds: %s" % str(tree.root.get_node("Kit").sfx.heard)]
	_read(pg, words)
	_read(tree.root.get_node("Kit"), words)
	var out := {"words": words}
	if DisplayServer.get_name() != "headless":
		# The game's own area: on a wide window Earn's tower blinks beside it.
		var pic := tree.root.get_texture().get_image()
		out["pic"] = pic.get_region(Rect2i(tree.root.get_final_transform() * (pg as Control).get_global_rect()).intersection(Rect2i(Vector2i.ZERO, pic.get_size())))
	return out


static func _read(n: Node, out: Array) -> void:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	var line := ""
	if n is Label:
		line = "%s %s" % [n.text, n.get_theme_color("font_color")]
	elif n is BaseButton:
		line = "%s off:%s tip:%s" % [n.get("text"), n.disabled, n.tooltip_text]
	if line != "":
		out.append("%s: %s, alpha %.2f" % [n.name if not String(n.name).begins_with("@") else n.get_class(), line, n.modulate.a])
	for c in n.get_children():
		_read(c, out)


static func _diff(a: Dictionary, b: Dictionary, still: bool) -> String:
	if a["words"].size() != b["words"].size():
		return "(%d and %d things to read)" % [a["words"].size(), b["words"].size()]
	for i in a["words"].size():
		if a["words"][i] != b["words"][i]:
			return "(%s / %s)" % [a["words"][i], b["words"][i]]
	if still and a.has("pic") and a["pic"].get_data() != b["pic"].get_data():
		return "(the picture differs)"
	return ""
