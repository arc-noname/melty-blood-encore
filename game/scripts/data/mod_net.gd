class_name ModNet
extends RefCounted

static var _stamp := -1
static var _net := {}

static func info() -> Dictionary:
	if _stamp == Mods.stamp:
		return _net
	var out := {"rules": {}, "chars": {}, "stages": {}}
	var by := {}
	for m in Mods.list:
		if not m.on:
			continue
		var h := ""
		if m.script_file != "" and m.rules:
			var gd := Array(DirAccess.get_files_at(m.dir)).filter(func(f): return f.get_extension() == "gd")
			gd.sort()
			for f: String in gd:
				h += FileAccess.get_file_as_string(m.dir + f).replace("\r", "").md5_text()
		for f in ["sprites/effect/char.json", "sprites/effect/char.patch.json"]:
			if m.files.has(f):
				h += FileAccess.get_md5(m.files[f])
		if h != "":
			out["rules"][m.id] = [m.title(), m.version, h.md5_text().left(12)]
		for s: String in m.stages:
			out["stages"][s] = m.title()
		for b: String in m.fighters:
			by[b] = m
	for b: String in Roster.ids():
		var who := [b] + (Array(Roster.info(b)["pair"]["parts"]) if Roster.info(b).has("pair") else [])
		for w: String in who:
			if by.has(w):
				var h := fighter_hash(b)
				if h != fighter_hash(b, true):
					out["chars"][b] = [by[w].title(), by[w].version, h]
				break
	_net = out
	_stamp = Mods.stamp
	return out

static func fighter_hash(b: String, vanilla := false) -> String:
	var p := "res://chars/%s.json" % b
	var d = Mods._parse(ProjectSettings.globalize_path(p)) if vanilla and FileAccess.file_exists(p) else ({} if vanilla else Roster.info(b))
	if not d is Dictionary or d.is_empty():
		return ""
	var s := JSON.stringify([d.get("pair", {}), d.get("moons", [])])
	for x: String in (d["pair"]["parts"] if d.has("pair") else [b]):
		for m in ["", "_h", "_f"]:
			s += Mods.md5("res://sprites/%s%s/char.json" % [x, m], vanilla) + "|"
	return s.md5_text().left(12)

static func compare(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {"error": "", "locked": {}, "stages": {}}
	var bad := []
	for id in _both(a["rules"], b["rules"]):
		var why := _differs(a["rules"].get(id), b["rules"].get(id))
		if why != "":
			bad.append(why)
	if not bad.is_empty():
		out["error"] = Loc.t("Mods that change the rules must match. ") + " ".join(bad.slice(0, 3))
	for c in _both(a["chars"], b["chars"]):
		var why := _differs(a["chars"].get(c), b["chars"].get(c))
		if why != "":
			out["locked"][c] = why
	for s in a["stages"]:
		if b["stages"].has(s):
			out["stages"][s] = true
	return out

static func _both(a: Dictionary, b: Dictionary) -> Array:
	var out := a.keys()
	out.append_array(b.keys().filter(func(k): return not a.has(k)))
	return out

static func _differs(x: Variant, y: Variant) -> String:
	if x == null:
		return Loc.t("You don't have the mod \"%s\" (%s).") % [y[0], y[1]]
	if y == null:
		return Loc.t("Your opponent doesn't have the mod \"%s\" (%s).") % [x[0], x[1]]
	if x[2] == y[2]:
		return ""
	if x[1] != y[1]:
		return Loc.t("Mod \"%s\": you have %s, your opponent has %s.") % [x[0], x[1], y[1]]
	return Loc.t("Mod \"%s\" (%s): your files differ.") % [x[0], x[1]]
