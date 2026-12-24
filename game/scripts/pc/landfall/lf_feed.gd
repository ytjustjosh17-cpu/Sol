class_name LfFeed
extends Control
## Landfall's live event feed (1.12): the last three or four things that
## happened ("Ember took a town", "Fern sank your trade boat", "Gale is a
## traitor"), a small dark pill each with a dot in the actor's colour, bottom
## left over the map (or down the side on a computer). Lines fade after
## FULL_S and go at SHOW_S (at once, no fade, with Reduce motion). It never
## takes a tap (mouse_filter IGNORE) and sits at the map's foot, not its
## middle. Drawing and words only: the lines are LfSim.feed()'s.

const MAX_LINES := 4
const FULL_S := 6.0          # a line shows in full this long...
const SHOW_S := 9.0          # ...then fades out by this age

var from_top := false        # a computer's side rail stacks downward
var _lines: Array = []       # [{text, p, born}]
var _clock := 0.0
var _keys := {}              # events already shown: key -> true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func words(e: Dictionary, name: Callable) -> String:
	## One feed line for an event, "" for the ones the feed leaves out.
	## `name` turns a player number into a name ("You" for 1).
	var p := int(e.get("p", 0))
	var q := int(e.get("q", e.get("with", 0)))
	match String(e.get("t", "")):
		"town":
			return "%s took a town" % name.call(p)
		"out":
			return "%s %s out" % [name.call(p), "are" if p == 1 else "is"]
		"truce_broken":
			return ("%s broke your truce" % name.call(p)) if q == 1 and p != 1 else "%s broke a truce" % name.call(p)
		"struck":
			var hit := int(e.get("hit", 0))
			if hit == 1 and p != 1:
				return "%s struck your land" % name.call(p)
			if hit > 1:
				return "%s struck %s" % [name.call(p), name.call(hit)]
			return "%s's shell hit open land" % name.call(p) if p != 1 else "Your shell hit open land"
		"trade":
			if p != 1 and q != 1:
				return ""
			return "Trade with %s paid %d gold" % [name.call(q if p == 1 else p), int(e.get("gold", 0))]
		"sunk":
			var what := "trade boat" if bool(e.get("trade", true)) else "boat"
			if p == 1:
				return "You sank %s's %s" % [name.call(q), what]
			if q == 1:
				return "%s sank your %s" % [name.call(p), what]
			return "%s sank %s's %s" % [name.call(p), name.call(q), what]
		"ally_made":
			return "%s and %s are allies" % [name.call(p), name.call(q)]
		"ally_no":
			return "%s refused an alliance" % name.call(p)
		"traitor":
			return "%s %s a traitor" % [name.call(p), "are" if p == 1 else "is"]
		"lead":
			return "%s %s the lead" % [name.call(p), "take" if p == 1 else "takes"]
	return ""


func set_feed(feed: Array, now: float, name: Callable) -> void:
	## Takes the sim's feed (new lines only are added) and drops old ones.
	var changed := false
	for e in feed:
		var ev: Dictionary = e
		var age := now - float(ev.get("at", now))
		if age > SHOW_S or age < 0.0:
			continue
		var key := "%s|%s|%s|%s" % [ev.get("t", ""), ev.get("p", 0), ev.get("at", 0.0), ev.get("cell", 0)]
		if _keys.has(key):
			continue
		_keys[key] = true
		var t := words(ev, name)
		if t == "":
			continue
		_lines.append({"text": t, "p": int(ev.get("p", 0)), "born": _clock - age})
		changed = true
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
		changed = true
	if changed:
		queue_redraw()


func clear() -> void:
	_lines = []
	_keys = {}
	queue_redraw()


func tick(dt: float) -> void:
	_clock += dt
	if _lines.is_empty():
		return
	var keep: Array = []
	for l in _lines:
		if _clock - float(l["born"]) < SHOW_S:
			keep.append(l)
	var gone := keep.size() != _lines.size()
	_lines = keep
	if gone or not Motion.reduced():
		queue_redraw()


func texts() -> Array:
	## The lines showing (tests).
	var out: Array = []
	for l in _lines:
		out.append(String(l["text"]))
	return out


func alpha_of(l: Dictionary) -> float:
	var age := _clock - float(l["born"])
	if Motion.reduced() or age <= FULL_S:
		return 1.0
	return clampf(1.0 - (age - FULL_S) / (SHOW_S - FULL_S), 0.0, 1.0)


func _draw() -> void:
	if _lines.is_empty():
		return
	var fs := Kit.fs_caption()
	var lh := float(fs) * 1.7
	var gap := 3.0
	var n := _lines.size()
	for i in n:
		var l: Dictionary = _lines[i]
		var a := alpha_of(l)
		if a <= 0.01:
			continue
		var t := String(l["text"])
		var tw := minf(UI.REG.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, size.x - float(fs) * 2.2)
		var w := tw + float(fs) * 1.8
		var y := (float(i) * (lh + gap)) if from_top else (size.y - float(n - i) * (lh + gap) + gap)
		var pill := Rect2(Vector2(0.0, y), Vector2(w, lh))
		draw_colored_polygon(UI.rounded_rect_poly(pill, lh * 0.5), Color(UI.INK, 0.74 * a))
		draw_circle(Vector2(float(fs) * 0.8, y + lh * 0.5), float(fs) * 0.25, Color(LfLook.color(int(l["p"])), a))
		draw_string(UI.REG, Vector2(float(fs) * 1.4, y + lh * 0.5 + float(fs) * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, tw + 2.0, fs, Color(UI.TEXT, a))
