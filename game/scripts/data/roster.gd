class_name Roster
extends RefCounted

const DIR := "res://chars/"
const MOONS := {"C": "", "H": "_h", "F": "_f"}

static var _all: Dictionary = _load()

static func _load() -> Dictionary:
	var out := {}
	for f in Mods.files(DIR):
		if f.get_extension() != "json":
			continue
		var v = Mods.json(DIR + f)
		if not v is Dictionary:
			continue
		var d: Dictionary = v
		if d.has("id"):
			d["id"] = int(d["id"])
		d["stars"] = int(d.get("stars", 0))
		out[f.get_basename()] = d
	return out

static func reload() -> void:
	_all = _load()

static func base(who: String) -> String:
	return who.trim_suffix("_h").trim_suffix("_f")

static func has(who: String) -> bool:
	return _all.has(base(who))

static func info(who: String) -> Dictionary:
	return _all.get(base(who), {})

static func ids() -> Array:
	var out := _all.keys()
	out.sort_custom(func(a, b): return _key(a) < _key(b))
	return out

static func _key(b: String) -> String:
	return "%04d %s" % [int(_all[b].get("id", 9999)), b]

static func playable(who: String) -> bool:
	return MOONS.find_key(who.substr(base(who).length())) in info(who).get("moons", [])

static func jp(who: String) -> String:
	return info(who).get("jp", "")

static func en(who: String) -> String:
	return info(who).get("en", base(who).to_upper())

static func hud_name(who: String) -> String:
	return info(who).get("hud", en(who))

static func banner_name(who: String) -> String:
	return info(who).get("banner", en(who))

static func short_name(who: String) -> String:
	return info(who).get("short", en(who).get_slice(" ", 0))

static func result_name(who: String) -> String:
	return info(who).get("result", short_name(who))

static func plain(b: String) -> String:
	if Loc.lang != "en" and info(b).get(Loc.lang) is String:
		return info(b)[Loc.lang]
	if Loc.lang == "ja" and jp(b) != "":
		return jp(b)
	return Loc.t(Loc.title_case(en(b))) if has(b) else b

static func title(who: String) -> String:
	var b := base(who)
	var n := plain(b)
	if who != b or not info(who).get("moons", []).is_empty():
		n += " · " + String(MOONS.find_key(who.substr(b.length())))
	return n

static func art(who: String, kind: String) -> Dictionary:
	return info(who).get("art", {}).get(kind, {})

static func point(d: Dictionary, key: String, def: Vector2) -> Vector2:
	var a: Array = d.get(key, [])
	return Vector2(a[0], a[1]) if a.size() == 2 else def

static func pairs() -> Dictionary:
	var out := {}
	for b: String in _all:
		if _all[b].has("pair"):
			out[b] = _all[b]["pair"]["parts"]
	return out

static func swap_parts() -> Array:
	var out := []
	for b: String in _all:
		if _all[b].get("pair", {}).get("swap", false):
			out.append_array(_all[b]["pair"]["parts"])
	return out

static func parts_only() -> Array:
	var out := []
	for p: Array in pairs().values():
		out.append_array(p.filter(func(x): return not _all.has(x)))
	return out
