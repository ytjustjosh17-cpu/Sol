class_name SaveCode
## Short backup codes (1.12): "S2" + base64url( 3-byte check + deflate(JSON) ).
## The JSON holds only what differs from a frozen base game (save_code_base.gd),
## leaves out the market (a restore keeps today's market anyway) and keeps the
## Stats chart as small columns. The check is the first 3 bytes of SHA-256 of
## the packed bytes, so a typo is caught before anything is unpacked.
## Old "SOL1:" codes still restore (Game.restore_code reads both).
## Never edit the base: every S2 code depends on it. A new base needs a new
## prefix ("S3"), and the decoder must keep reading S2 with this base.

const PREFIX := "S2"
const DEL := "~del~"   # a key the base has and the game doesn't
const MAX_RAW := 5000000
# Kept on the device on restore (Game.restore_code takes today's), so never sent.
const MARKET_KEYS := ["prices", "price_hist", "hist_q", "hist_h", "hist_m", "market", "moods",
	"coin_shift", "trends", "fair_log", "news", "deal", "deal_wait", "mine_eff"]
const CHART_MAX := 120   # Stats chart points a short code keeps

static var _base: Dictionary = {}


static func base() -> Dictionary:
	if _base.is_empty():
		var b = JSON.parse_string(SaveCodeBase.JSON_TEXT)
		_base = b if typeof(b) == TYPE_DICTIONARY else {}
	return _base


static func encode(d: Dictionary) -> String:
	## d: the backup dict (Game._code_dict()). Returns the short code.
	var c: Dictionary = d.duplicate()
	for k in MARKET_KEYS:
		c.erase(k)
	if typeof(c.get("history")) == TYPE_ARRAY:
		c["history"] = _chart_pack(c["history"])
	if typeof(c.get("bot")) == TYPE_DICTIONARY and typeof(c["bot"].get("hist")) == TYPE_ARRAY:
		c["bot"] = (c["bot"] as Dictionary).duplicate()
		c["bot"]["hist"] = {"lq": _log_pack(c["bot"]["hist"])}
	var j = JSON.parse_string(JSON.stringify(c))   # the same numbers the decoder sees
	var diff := _diff(j, base())
	var raw := JSON.stringify(diff, "", false).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var body := _check(packed)
	body.append_array(packed)
	return PREFIX + _b64url(body)


static func decode(text: String):
	## The backup dict, or null for a damaged or mistyped code.
	text = clean(text)
	if not text.begins_with(PREFIX):
		return null
	var s := text.substr(PREFIX.length())
	if s.length() < 8 or s.length() > 4000000:
		return null
	for ch in s:
		if not (ch >= "A" and ch <= "Z" or ch >= "a" and ch <= "z" or ch >= "0" and ch <= "9" or ch == "-" or ch == "_"):
			return null
	var b64 := s.replace("-", "+").replace("_", "/")
	while b64.length() % 4 != 0:
		b64 += "="
	var body := Marshalls.base64_to_raw(b64)
	if body.size() < 4:
		return null
	var packed := body.slice(3)
	if body.slice(0, 3) != _check(packed):
		return null
	var raw := packed.decompress_dynamic(MAX_RAW, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return null
	var diff = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(diff) != TYPE_DICTIONARY:
		return null
	var d := _patch(base(), diff)
	if d.has("history"):
		d["history"] = _chart_unpack(d["history"])
	if typeof(d.get("bot")) == TYPE_DICTIONARY and typeof(d["bot"].get("hist")) == TYPE_DICTIONARY:
		d["bot"]["hist"] = _log_unpack(d["bot"]["hist"].get("lq"))
	return d


static func clean(text: String) -> String:
	## Spaces, line breaks and quotes a chat app or email may add.
	var out := ""
	for ch in text:
		if not (ch in [" ", "\n", "\r", "\t", "\"", "'", "<", ">"]):
			out += ch
	return out


static func _check(packed: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(PREFIX.to_utf8_buffer())
	h.update(packed)
	return h.finish().slice(0, 3)


static func _b64url(b: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(b).replace("+", "-").replace("/", "_").replace("=", "")


static func _diff(a, b) -> Dictionary:
	## What a holds that b doesn't: changed values, new keys, and DEL for keys
	## b has and a lacks. Dictionaries inside are diffed key by key.
	var out := {}
	for k in a:
		if not b.has(k):
			out[k] = a[k]
		elif typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			var sub := _diff(a[k], b[k])
			if not sub.is_empty():
				out[k] = sub
			elif (a[k] as Dictionary).is_empty() != (b[k] as Dictionary).is_empty():
				out[k] = a[k]
		elif typeof(a[k]) != typeof(b[k]) or a[k] != b[k]:
			out[k] = a[k]
	for k in b:
		if not a.has(k):
			out[k] = DEL
	return out


static func _patch(b: Dictionary, diff: Dictionary) -> Dictionary:
	var out := b.duplicate(true)
	for k in diff:
		var v = diff[k]
		if typeof(v) == TYPE_STRING and v == DEL:
			out.erase(k)
		elif typeof(v) == TYPE_DICTIONARY and typeof(out.get(k)) == TYPE_DICTIONARY:
			out[k] = _patch(out[k], v)
		else:
			out[k] = v
	return out


const LOG_STEPS := 200.0   # a chart value to about 1% (log10 steps of 1/200)


static func _log_pack(vals: Array) -> Array:
	## Chart values as small whole numbers: each one's log10 step, written as
	## the change from the one before (most are 0 or 1, which pack tightly).
	var out: Array = []
	var last := 0
	for v in vals:
		var f := float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) else 0.0
		var q := int(round(log(1.0 + absf(f)) / log(10.0) * LOG_STEPS)) * (-1 if f < 0.0 else 1)
		out.append(q - last)
		last = q
	return out


static func _log_unpack(steps) -> Array:
	if typeof(steps) != TYPE_ARRAY:
		return []
	var out: Array = []
	var q := 0
	for s in steps:
		if typeof(s) not in [TYPE_INT, TYPE_FLOAT] or absf(float(s)) > 1.0e6:
			return []
		q += int(s)
		var f := pow(10.0, absf(float(q)) / LOG_STEPS) - 1.0
		f = round(f) if f >= 100.0 else snappedf(f, 0.01)
		out.append(f if q >= 0 else -f)
	return out


static func _chart_pack(h: Array) -> Dictionary:
	## The Stats chart as columns: minutes since the point before, worth and
	## income as log steps (_log_pack). At most CHART_MAX points, newest kept.
	var pts: Array = []
	for p in h:
		if typeof(p) == TYPE_ARRAY and (p as Array).size() >= 3:
			pts.append(p)
	if pts.size() > CHART_MAX:
		var thin: Array = []
		var step := float(pts.size() - 1) / float(CHART_MAX - 1)
		for i in CHART_MAX:
			thin.append(pts[int(round(i * step))])
		pts = thin
	var t: Array = []
	var w: Array = []
	var inc: Array = []
	var last := 0
	for p in pts:
		var at := int(float(p[0]) / 60.0)   # to the minute
		t.append(at - last)
		last = at
		w.append(p[1])
		inc.append(p[2])
	return {"t": t, "w": _log_pack(w), "i": _log_pack(inc)}


static func _chart_unpack(c) -> Array:
	if typeof(c) == TYPE_ARRAY:
		return c   # already a list
	if typeof(c) != TYPE_DICTIONARY:
		return []
	var t = c.get("t", [])
	var w := _log_unpack(c.get("w"))
	var inc := _log_unpack(c.get("i"))
	if typeof(t) != TYPE_ARRAY:
		return []
	var out: Array = []
	var at := 0
	for i in mini(t.size(), mini(w.size(), inc.size())):
		if typeof(t[i]) not in [TYPE_INT, TYPE_FLOAT]:
			return []
		at += int(t[i])
		out.append([at * 60, w[i], inc[i]])
	return out
