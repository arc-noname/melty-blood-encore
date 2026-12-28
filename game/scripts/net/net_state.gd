class_name NetState
extends RefCounted
##

const SKIP := ["mate", "forms", "in_pair", "data", "view", "fx_views", "char_dir", "buffer", "bot", "opponent", "scripted", "scripted_raw",
	"_cmd_normals", "_cmds_by_id", "_spec_cmds", "main", "skin", "clips", "textures", "nav", "result_sel", "result_music", "music_now", "fx", "fx_old", "fx_extra",
	"top", "font_big", "font_serif", "font_reg", "font_tall", "font_win", "font_jp", "font_sans", "font_counter"]
const MAIN := ["shake_px", "screen_bgs", "black_fade_t", "dark_now", "round_left", "timer_hold"]

static var _names := {}

static func names_of(o: Object) -> Array:
	var sc: Script = o.get_script()
	if not _names.has(sc):
		var out := []
		for p in o.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p["name"]) in SKIP:
				out.append(StringName(p["name"]))
		_names[sc] = out
	return _names[sc]

static var _deep := {}

static func deep_of(o: Object) -> Array:
	var sc: Script = o.get_script()
	if not _deep.has(sc):
		names_of(o)
		var out := []
		for p in o.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p["name"]) in SKIP \
					and (int(p["type"]) == TYPE_NIL or int(p["type"]) >= TYPE_DICTIONARY):
				out.append(StringName(p["name"]))
		_deep[sc] = out
	return _deep[sc]

static func _objects(m: Main) -> Array:
	var v: Versus = m.versus
	var out := [m.p1, m.p2, m.p1.buffer, m.p2.buffer, m.cam, m.sysfx, m.tracefx, m.cutin, m.combo_hud, m.fade_back, m.fade_top] + ([v] if v != null else [])
	for f: Fighter in Pair.all(m.p1, m.p2).slice(2):
		out.append_array([f, f.buffer])
	return out

static func _rngs(m: Main) -> Array:
	return [Fighter.rng, Fighter.crit_rng, m.sfx._rng, m.sysfx._rng, m.tracefx._rng]

static func save(m: Main) -> Array:
	var memo := {}
	var out := []
	for o: Object in _objects(m):
		var d := inst_to_dict(o)
		for n: StringName in deep_of(o):
			var v = d[n]
			if typeof(v) >= TYPE_DICTIONARY:
				d[n] = v.duplicate() if n == &"trail" else _copy(v, memo)
		out.append(d)
	var mv := []
	for n in MAIN:
		mv.append(_copy(m.get(n), memo))
	mv.append(_copy(ModCode.save_state(), memo))
	out.append(mv)
	out.append([Fighter.shake_t, Fighter.shake_mode, Fighter.screen_origin, Fighter.view_zoom, Fighter.edge_zoom, _copy(Fighter.camera_cmds, memo)])
	var rs := []
	for r: RandomNumberGenerator in _rngs(m):
		rs.append(r.state)
	out.append(rs)
	return out

static func load_into(m: Main, s: Array) -> void:
	var memo := {}
	var i := 0
	for o: Object in _objects(m):
		var d: Dictionary = s[i]
		for n: StringName in names_of(o):
			var v = d[n]
			o.set(n, v if typeof(v) < TYPE_DICTIONARY else (v.duplicate() if n == &"trail" else _copy(v, memo)))
		i += 1
	for f: Fighter in Pair.all(m.p1, m.p2):
		Pair.sync_form(f)
	for k in MAIN.size():
		m.set(MAIN[k], _copy(s[i][k], memo))
	ModCode.load_state(_copy(s[i][MAIN.size()], memo))
	var st: Array = s[i + 1]
	Fighter.shake_t = st[0]; Fighter.shake_mode = st[1]
	Fighter.screen_origin = st[2]; Fighter.view_zoom = st[3]; Fighter.edge_zoom = st[4]
	Fighter.camera_cmds = _copy(st[5], memo)
	var rn := _rngs(m)
	for k in rn.size():
		rn[k].state = s[i + 2][k]

static func _copy(v, memo: Dictionary):
	var t := typeof(v)
	if t == TYPE_DICTIONARY:
		if v.is_read_only():
			return v
		var u = v.get("_u")
		if u != null and memo.has(u):
			return memo[u]
		var d: Dictionary = v.duplicate()
		if u != null:
			memo[u] = d
		for k in d:
			var x = d[k]
			if typeof(x) >= TYPE_DICTIONARY:
				d[k] = _copy(x, memo)
		return d
	if t == TYPE_ARRAY:
		if v.is_read_only():
			return v
		var a: Array = v.duplicate()
		for k in a.size():
			var x = a[k]
			if typeof(x) >= TYPE_DICTIONARY:
				a[k] = _copy(x, memo)
		return a
	return v.duplicate() if t > TYPE_ARRAY else v

static func freeze(v) -> void:
	if v is Dictionary:
		if v.is_read_only():
			return
		for x in v.values():
			if typeof(x) >= TYPE_DICTIONARY:
				freeze(x)
		v.make_read_only()
	elif v is Array:
		if v.is_read_only():
			return
		for x in v:
			if typeof(x) >= TYPE_DICTIONARY:
				freeze(x)
		v.make_read_only()

const SUM := [&"pos_x", &"pos_y", &"vel_x", &"vel_y", &"facing", &"pattern", &"frame_idx", &"frame_time", &"hp", &"red_hp",
	&"meter", &"circuit", &"heat_left", &"hitstun", &"blockstun", &"hitstop", &"freeze", &"combo_hits", &"combo_prorate", &"guard_gauge",
	&"tick_count", &"vars", &"proj_counts", &"sound_left"]

static func checksum(s: Array) -> int:
	return hash(sum_values(s))

static func sum_values(s: Array) -> Array:
	var out := []
	var who := [0, 1]
	for i in range(2, s.size() - 3):
		if s[i].has(&"hitstun"):
			who.append(i)
	for f in who:
		for n in SUM:
			var v = s[f][n]
			out.append(v if v is int or v is String else str(v))
		for e in s[f][&"effects"]:
			out.append_array([String(e["pat"]), int(e["fi"]), int(e["x"]), int(e["y"])])
	var k := s.size() - 1
	out.append(int(s[k][0])); out.append(int(s[k][1]))
	out.append(int(s[k - 2][MAIN.find("round_left")]))
	for v in ModCode.rules_only(s[k - 2][MAIN.size()]):
		out.append(str(v))
	return out
