class_name SysFx
extends Node2D

const MAX_LIFE := 240
const ALIAS := {29: 28}
const SUSTAIN := {120: "shield"}
const PAT_SCALE := {188: 2.0, 189: 2.0, 110: 2.0, 111: 2.0, 112: 2.0, 115: 2.0, 116: 2.0, 117: 2.0,
	2: 1.3, 65: 1.3, 130: 1.5, 77: 1.5, 78: 1.5}
const CHILD_TURN := {67: 0.25}

var data: Dictionary
var skin: SpriteSkin
var items: Array = []
var _under: Node2D
var sounds: Array = []
var screens: Array = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	z_index = 2
	var path := SpriteSkin.char_json("effect")
	if Mods.exists(path):
		data = SpriteSkin.take_char("effect")
		skin = SpriteSkin.load_skin("effect")
	material = EffectView.fx_material(false)
	_under = Node2D.new()
	_under.z_index = -3
	_under.material = EffectView.fx_material(false)
	_under.draw.connect(func(): _draw_items(_under, true))
	add_child(_under)

func available() -> bool:
	return skin != null and not data.is_empty()

func spawn(n: int, x: int, y: int, facing: int, k := 1.0, turn := 0.0, owner: Node = null) -> void:
	if not available():
		return
	n = ALIAS.get(n, n)
	var pat := "s%d" % n
	if not data["patterns"].has(pat):
		return
	var e := {"pat": pat, "fi": 0, "ft": 0, "life": 0, "lc": 0, "x": float(x), "y": float(y), "vx": 0.0, "facing": facing}
	k *= float(PAT_SCALE.get(n, 1.0))
	if k != 1.0:
		e["k"] = k
	if turn != 0.0:
		e["turn"] = turn
	e["child_turn"] = float(CHILD_TURN.get(n, 0.0)) + turn
	if owner != null:
		e["owner"] = owner
	if SUSTAIN.has(n):
		e["sustain"] = SUSTAIN[n]
	items.append(e)
	_enter(e)

func clear() -> void:
	items.clear()
	sounds.clear()
	screens.clear()

func _frame(e: Dictionary) -> Dictionary:
	return data["patterns"][e["pat"]]["frames"][e["fi"]]

func _enter(e: Dictionary) -> void:
	var fr := _frame(e)
	if int(fr.get("prio", 0)) != 0:
		e["layer"] = EffectView.layer(int(fr["prio"]), EffectView.FIGHTER_LAYER_MAX)
	if fr.has("loop_count"):
		e["lc"] = int(fr["loop_count"])
	if fr.has("vec"):
		var v: Dictionary = fr["vec"]
		if v.get("xm", "") == "set":
			e["vx"] = float(v.get("x", 0)); e["ax"] = float(v.get("ax", 0))
		if v.get("ym", "") == "set":
			e["vy"] = float(v.get("y", 0)); e["ay"] = float(v.get("ay", 0))
	if fr.has("evel"):
		for v in fr["evel"]:
			Fighter.evel_self(e, v)
	for s in fr.get("spawn", []):
		var dx := int(s["x"]) + (_rng.randi_range(-int(s.get("rw", 0)), int(s.get("rw", 0))) if s.has("rw") else 0)
		var dy := int(s["y"]) + (_rng.randi_range(-int(s.get("rh", 0)), int(s.get("rh", 0))) if s.has("rh") else 0)
		var sn := String(s["pat"]).substr(1).to_int()
		spawn(sn, int(e["x"]) + dx * int(e["facing"]) * Fighter.UNITS, int(e["y"]) + dy * Fighter.UNITS, int(e["facing"]),
			float(e.get("k", 1.0)), float(e.get("child_turn", 0.0)), e.get("owner", null))
	if fr.has("screen"):
		var sc: Dictionary = fr["screen"]
		Fighter.start_shake(int(sc["shake"]), 0)
		if int(sc["bg"]) >= 0 and int(sc["len"]) > 0:
			var o = e.get("owner", null)
			screens.append([int(o.player) if o != null and is_instance_valid(o) else 0, int(sc["bg"]), int(sc["len"])])
	for s in fr.get("sound", []):
		sounds.append({"kind": "se", "bank": int(s["bank"]), "id": int(s["id"]), "n": int(s["n"]), "prob": int(s["prob"])})
	for s in fr.get("sysfx", []):
		spawn(int(s["n"]), int(e["x"]) + int(s["x"]) * int(e["facing"]) * Fighter.UNITS, int(e["y"]) + int(s["y"]) * Fighter.UNITS, int(e["facing"]),
			1.0, 0.0, e.get("owner", null))

func tick() -> void:
	if not available():
		return
	var keep := []
	var was := items.size()
	for e in items.duplicate():
		var fr: Array = data["patterns"][e["pat"]]["frames"]
		e["life"] += 1
		e["ft"] += 1
		e["x"] += e["vx"] * int(e["facing"])
		if e.has("ax"):
			var nv: float = e["vx"] + e["ax"]
			e["vx"] = 0.0 if e["vx"] != 0.0 and signf(nv) != signf(e["vx"]) else nv
		if e.has("vy"):
			e["y"] += e["vy"]
			e["vy"] += e.get("ay", 0.0)
		var alive := true
		if e.has("sustain") and not _sustained(e):
			continue
		if _released(e, fr[e["fi"]]):
			pass
		elif e["ft"] >= int(fr[e["fi"]]["dur"]):
			e["ft"] = 0
			var nx = fr[e["fi"]].get("next", null)
			if nx != null and nx.has("loop_end"):
				e["lc"] = int(e["lc"]) - 1
				e["fi"] = int(nx["loop_end"]) if int(e["lc"]) <= 0 else int(nx["goto"])
				_enter(e)
			elif nx != null and nx.has("goto"):
				if not nx.get("wrap", false):
					e["lc"] = maxi(int(e["lc"]) - 1, 0)
				e["fi"] = int(nx["goto"])
				_enter(e)
			elif nx != null or e["fi"] + 1 >= fr.size():
				alive = false
			else:
				e["fi"] += 1
				_enter(e)
		if alive and (e["life"] < MAX_LIFE or _frame(e).has("cond")):
			keep.append(e)
	keep.append_array(items.slice(was))
	items = keep
	queue_redraw()
	_under.queue_redraw()

func _released(e: Dictionary, lf: Dictionary) -> bool:
	for c in lf.get("cond", []):
		if c["t"] != "abc_release" or not c.has("frame"):
			continue
		var o = e.get("owner", null)
		var held: bool = o != null and is_instance_valid(o) and o.abc_held() \
			and o.pattern == String(o.data.get("circuit", {}).get("charge", ""))
		if held:
			return false
		e["fi"] = int(c["frame"])
		e["ft"] = 0
		_enter(e)
		return true
	return false

func _sustained(e: Dictionary) -> bool:
	var o = e.get("owner", null)
	if o == null or not is_instance_valid(o):
		return false
	return bool(o.cur().get(String(e["sustain"]), false))

func _draw() -> void:
	_draw_items(self, false)

func _draw_items(ci: CanvasItem, under: bool) -> void:
	if skin == null:
		return
	var list: Array = []
	for e in items:
		var ly := int(e.get("layer", EffectView.LAYER_NONE))
		if (ly < EffectView.FIGHTER_LAYER_MIN) == under:
			list.append([ly, list.size(), e])
	list.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for it in list:
		var e: Dictionary = it[2]
		var lf: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
		var ref = lf.get("spr", null)
		if ref == null:
			continue
		var fr := skin.frames(int(ref[0]))
		var i := int(ref[1])
		if i < 0 or i >= fr.size():
			continue
		var f: Dictionary = fr[i]
		if not skin.has_spr(int(f["spr"])):
			continue
		if f.get("interp", false):
			f = SysFx.tween(data["patterns"][e["pat"]]["frames"], e, f, fr)
		var at := (Vector2(e["x"], e["y"]) / float(Fighter.UNITS)).round()
		var t := SpriteSkin.layer_xform(at, float(e["facing"]) * float(e.get("k", 1.0)), f)
		if e.has("k"):
			t = Transform2D(t.x, t.y * float(e["k"]), t.origin)
		if e.has("turn"):
			var tr := Transform2D(float(e["turn"]) * TAU * float(e["facing"]), Vector2.ZERO)
			t = Transform2D(tr.basis_xform(t.x), tr.basis_xform(t.y), t.origin)
		skin.draw_fx(ci, t, f)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func tween(pf: Array, e: Dictionary, f: Dictionary, sk: Array) -> Dictionary:
	var fi := int(e["fi"])
	var ni := fi + 1
	var nx = pf[fi].get("next", null)
	if nx != null:
		if not nx.has("goto") or nx.get("wrap", false):
			return f
		ni = int(nx["goto"])
		if nx.has("loop_end") and int(e.get("lc", 0)) <= 1:
			ni = int(nx["loop_end"])
	if ni < 0 or ni >= pf.size():
		return f
	var nref = pf[ni].get("spr", null)
	if nref == null or int(nref[1]) < 0 or int(nref[1]) >= sk.size():
		return f
	var nf: Dictionary = sk[int(nref[1])]
	var w := ease_w(int(f["interp"]), 1.0 - clampf(float(e["ft"]) / maxf(1.0, float(pf[fi]["dur"])), 0.0, 1.0))
	var out := f.duplicate()
	out["w"] = w
	out["next_spr"] = int(nf["spr"])
	var s0: Array = f.get("scale", [1.0, 1.0])
	var s1: Array = nf.get("scale", [1.0, 1.0])
	out["scale"] = [lerpf(float(s1[0]), float(s0[0]), w), lerpf(float(s1[1]), float(s0[1]), w)]
	out["alpha"] = lerpf(float(nf.get("alpha", 1.0)), float(f.get("alpha", 1.0)), w)
	if f.has("rgb") or nf.has("rgb"):
		var c0: Array = f.get("rgb", [255, 255, 255])
		var c1: Array = nf.get("rgb", [255, 255, 255])
		out["rgb"] = [lerpf(c1[0], c0[0], w), lerpf(c1[1], c0[1], w), lerpf(c1[2], c0[2], w)]
	if f.has("rot") or nf.has("rot"):
		var r0: Array = f.get("rot", [0.0, 0.0, 0.0])
		var r1: Array = nf.get("rot", [0.0, 0.0, 0.0])
		out["rot"] = [SpriteSkin.turn_lerp(r0[0], r1[0], 1.0 - w), SpriteSkin.turn_lerp(r0[1], r1[1], 1.0 - w), SpriteSkin.turn_lerp(r0[2], r1[2], 1.0 - w)]
	return out

static func ease_w(kind: int, p: float) -> float:
	match kind:
		1: return p
		2: return 1.0 - (1.0 - p) * (1.0 - p)
		3: return p * p
		4: return 2.0 * p * p if p <= 0.5 else 1.0 - 2.0 * (1.0 - p) * (1.0 - p)
		5: return 0.5 - 0.5 * (1.0 - 2.0 * p) * (1.0 - 2.0 * p) if p <= 0.5 else 0.5 + 0.5 * (2.0 * p - 1.0) * (2.0 * p - 1.0)
	return 1.0
