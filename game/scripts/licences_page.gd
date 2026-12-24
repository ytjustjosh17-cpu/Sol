class_name LicencesPage
extends Page
## Settings > Licences: what Sol is built with and the licence of each, with
## the full text a tap away. Data: licences.gd (Licences).

var _open := {}   # row -> its text box, built on the first tap


func _init() -> void:
	super("Licences", true)


func build() -> void:
	var intro := UI.label("Sol is built with these. Tap one to read its licence.", Kit.fs_secondary(), UI.sub())
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)
	section("Sol uses")
	var c := card()
	var first := true
	for item in Licences.LIST:
		if not first:
			separator(c)
		first = false
		_entry(c, String(item["name"]), "%s · %s" % [item["what"], item["licence"]], Licences.text_of.bind(item))
	section("Inside Godot")
	var c2 := card()
	first = true
	for p in Licences.engine_parts():
		if not first:
			separator(c2)
		first = false
		var lic := String(p["licence"])
		_entry(c2, String(p["name"]), lic, func() -> String:
			var t := String(p["copyright"])
			var full := Licences.licence_text(lic)
			return t + ("\n\n" + full if full != "" else ""))


func _entry(parent: Control, title: String, sub: String, text_fn: Callable) -> Row:
	## One row; a tap shows (or hides) its licence text just below it.
	var r := Row.new("", "", false)
	r.set_texts(title, sub)
	parent.add_child(r)
	if Kit.narrow():
		SavesPage._wrap(r)
	r.pressed.connect(func():
		Kit.tick()
		_toggle(r, text_fn))
	return r


func _toggle(r: Row, text_fn: Callable) -> void:
	if _open.has(r):
		var box: Control = _open[r]
		box.visible = not box.visible
		return
	var m := MarginContainer.new()
	var pad := 12 if Kit.desktop else 16   # lines up with the row's title
	m.add_theme_constant_override("margin_left", pad)
	m.add_theme_constant_override("margin_right", pad)
	m.add_theme_constant_override("margin_bottom", 12)
	var l := UI.label(reflow(String(text_fn.call())), Kit.fs_caption(), UI.sub())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 1   # wraps to the card, never widens it
	m.add_child(l)
	r.add_sibling(m)
	_open[r] = m


static func reflow(t: String) -> String:
	## Licence files break lines at a fixed width. A line that runs on into
	## a lower-case word joins it, so the text wraps to the screen instead.
	var lines := t.split("\n")
	var out := ""
	for i in lines.size():
		out += lines[i]
		if i < lines.size() - 1:
			var nxt := lines[i + 1]
			var joins := lines[i].strip_edges() != "" and nxt != "" and nxt[0] >= "a" and nxt[0] <= "z"
			out += " " if joins else "\n"
	return out


func text_box(r: Row) -> Control:
	## Tests: the text shown under a row (null until it is opened).
	return _open.get(r)
