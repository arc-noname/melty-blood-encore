@abstract
class_name FighterObjects
extends FighterGuard

const SPARK_CLIP := {0: "hit_s", 1: "hit_m", 2: "hit_l", 3: "hit_s", 4: "hit_m", 5: "hit_l", 6: "hit_l",
	7: "hit_l", 8: "slash", 10: "hit_m", 12: "hit_l", 13: "hit_s", 15: "slash", 16: "slash"}

func spawn_hit_spark(atk: Dictionary, attacker: Fighter, proj: Dictionary) -> void:
	var t := int(atk.get("hfx", 0))
	if t == 14:
		return
	var cp := hit_point(attacker, proj)
	var dir := attacker.facing if proj.is_empty() else int(proj["facing"])
	match t:
		9:
			sys_events.append({"kind": "flame", "x": cp.x, "y": cp.y})
			return
		11: spawn_sys_effect(178, cp.x, cp.y, dir)
	spawn_trace_fx(String(SPARK_CLIP.get(t, "hit_m")), cp.x, cp.y, dir, false, String(atk.get("spark", "")) == "red")

func add_effect(atk: Dictionary) -> void:
	var k := int(atk.get("added", 0))
	if k == 0:
		return
	added_fx = k if k in [1, 2, 3, 100] else 0
	added_t = 120 if added_fx != 0 else 0

func added_tick() -> void:
	if added_t <= 0:
		return
	added_t -= 1
	if added_t == 0 or added_fx == 100 or added_fx == 0:
		return
	if added_fx == 2 and added_t % 2 != 0 or added_fx == 3 and added_t % 5 != 0:
		return
	var b: Array = cur().get("push", [])
	var x := pos_x; var y := pos_y
	if b.size() == 4 and b[0] != b[2] and b[1] != b[3]:
		x += int(rng.randf_range(int(b[0]), int(b[2])) * UNITS) * facing
		y += int(rng.randf_range(int(b[1]), int(b[3])) * UNITS)
	if added_fx == 3:
		spawn_sys_effect(179, x, y)
	else:
		sys_events.append({"kind": "flame" if added_fx == 1 else "frost", "x": x, "y": y})

func added_tint() -> Color:
	if added_t <= 0:
		return Color.WHITE
	match added_fx:
		1: return [Color8(255, 0, 0), Color8(255, 100, 100), Color8(255, 50, 50)][tick_count % 3]
		2: return [Color8(64, 100, 200), Color8(200, 200, 255), Color8(64, 100, 250)][added_t % 3]
		3: return [Color8(255, 255, 128), Color8(0, 0, 0), Color8(128, 128, 128)][added_t % 3]
		100: return Color.BLACK
	return Color.WHITE

func guard_point(attacker: Fighter, proj: Dictionary) -> Vector2i:
	var cp := contact_point(attacker.pos_x if proj.is_empty() else int(proj["x"]))
	var y := cp.y
	if proj.is_empty():
		y = hit_point(attacker, proj).y
	elif proj.has("y"):
		y = int(proj["y"])
	cp.y = clampi(y, pos_y - height_units() + 12 * UNITS, pos_y - 14 * UNITS)
	return cp

func spawn_effect(e: Dictionary) -> void:
	if not has_pattern(e["pat"]):
		return
	var op := _spawn_point(e)
	var ox := op.x
	var oy := op.y
	var sf := -facing if e.get("flip", false) else facing
	var pat := _spawn_pat(e)
	fx_no += 1
	effects.append({"_u": fx_no * 4 + player, "pat": pat, "fi": 0, "ft": 0, "life": 0, "lc": int(data["patterns"][pat]["frames"][0].get("loop_count", 0)), "follow": e["follow"], "hitstop": 0, "hit_ids": {},
		"screen": e.get("screen", false),
		"sync": e.get("sync", false), "erase_pat": e.get("erase_pat", false), "erase_hit": e.get("erase_hit", false),
		"pdec": e.get("pdec", []), "stop_owner": e.get("stop_owner", false), "with_owner": e.get("with_owner", false),
		"owner_pat": pattern, "owner_fi": frame_idx, "owner_serial": pat_serial,
		"dx": ox * sf * UNITS, "dy": oy * UNITS,
		"x": pos_x + ox * sf * UNITS, "y": pos_y + oy * UNITS, "facing": sf})
	if e.get("top", false):
		effects[-1]["layer"] = EffectView.LAYER_TOP
	_spawn_rot(effects[-1], e)
	_spawn_anchor(effects[-1], e, ox * sf * UNITS, oy * UNITS)
	effect_frame_events(effects[-1])
	_flush_child_fx(effects)

func _spawn_anchor(fx: Dictionary, c: Dictionary, ox: int, oy: int) -> void:
	var at_opp: bool = c.get("opp", false) and opponent != null
	var edge := int(c.get("edge", 0))
	if not c.get("cam", false) and not c.get("floor", false) and not at_opp and edge == 0:
		return
	if edge != 0:
		fx["x"] = screen_origin.x + edge * int(fx["facing"]) * (int(EDGE_X / edge_zoom) - EDGE_IN) + ox
	if at_opp:
		fx["x"] = opponent.logical_x() + ox
	if c.get("cam", false):
		fx["x"] = screen_origin.x + ox
		fx["y"] = screen_origin.y + oy
	if c.get("floor", false):
		fx["y"] = oy
	fx["dx"] = int(fx["x"]) - pos_x
	fx["dy"] = int(fx["y"]) - pos_y
	if c.get("cam", false) and fx.get("screen", false):
		fx["dx"] = ox; fx["dy"] = oy

func _spawn_point(c: Dictionary) -> Vector2i:
	var at := Vector2i(int(c["x"]), int(c["y"]))
	if c.has("circle"):
		return at + Vector2i(Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, float(c["circle"])))
	return at + Vector2i(rng.randi_range(0, int(c.get("rw", 0))), rng.randi_range(0, int(c.get("rh", 0))))

func _spawn_pat(c: Dictionary) -> String:
	return String(c["pats"][rng.randi() % c["pats"].size()]) if c.has("pats") else String(c["pat"])

func _spawn_rot(fx: Dictionary, c: Dictionary) -> void:
	if c.get("shadow", false):
		fx["shadow"] = true
	var r := int(c.get("rot", 0)) + (rng.randi() % int(c["rot_rand"]) if int(c.get("rot_rand", 0)) > 0 else 0)
	if r != 0:
		fx["rot"] = r / 10000.0

var fx_no := 0
var fx_pending: Array = []

func _effect_layer(e: Dictionary) -> void:
	var up := draw_layer
	if e.has("parent"):
		if not has_ref(effects, e["parent"]) and e.has("layer") and int(e["prio"]) in [23, 24]:
			return
		up = int(e["parent"].get("layer", EffectView.LAYER_NONE))
	e["layer"] = EffectView.layer(int(e["prio"]), up)

var _slots := {}
var _slot_free := 0

func _take_slot(e: Dictionary) -> void:
	if e.has("slot"):
		return
	if effects.size() + fx_pending.size() <= 1:
		_slots.clear()
		_slot_free = 0
	while _slots.has(_slot_free):
		_slot_free += 1
	_slots[_slot_free] = true
	e["slot"] = _slot_free

func effect_frame_events(e: Dictionary) -> void:
	_take_slot(e)
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	var f := int(e["facing"])
	e["hs_fi"] = -1
	if int(fr.get("prio", 0)) != 0:
		e["prio"] = int(fr["prio"])
		_effect_layer(e)
	_effect_hits_sync(e)
	if fr.has("drain"):
		_effect_drain(e, fr["drain"])
	if fr.has("gq_raw"):
		add_gq(int(fr["gq_raw"]) / 10000.0)
	if fr.has("guard_add") and guard_state == GUARD_STATE_OK:
		guard_gauge = clampf(guard_gauge + int(fr["guard_add"]), 0.0, float(guard_moon()["max"]))   # EF 6 no 20
	if fr.has("age"):
		e["pt"] = int(fr["age"][0]) + (int(e.get("pt", 0)) if int(fr["age"][1]) == 1 else 0)   # EF 6 no 107
	if fr.has("gauge"):
		apply_gauge(fr["gauge"])
	_frame_tp(fr, e)
	_camera_cmds(fr)
	if fr.has("dust"):
		_dust(fr["dust"], int(e["x"]), int(e["y"]), f)
	for c in fr.get("spawn", []):
		if not has_pattern(String(c["pat"])):
			continue
		var cp := _spawn_point(c)
		var cf := -f if c.get("flip", false) else f
		var cx := cp.x * cf * UNITS
		var cy := cp.y * UNITS
		var cpat := _spawn_pat(c)
		var follow: bool = c.get("follow", false) and e["follow"]
		var pfollow: bool = c.get("follow", false) and not e["follow"] and not c.get("screen", false)
		var own_screen: bool = c.get("screen", false)
		fx_no += 1
		fx_pending.append({"_u": fx_no * 4 + player, "pat": cpat, "fi": 0, "ft": 0, "life": 0,
			"lc": int(data["patterns"][cpat]["frames"][0].get("loop_count", 0)),
			"follow": follow, "hitstop": 0, "hit_ids": {}, "screen": e.get("screen", false) or c.get("screen", false),
			"sync": false, "erase_pat": c.get("erase_pat", false) and follow, "erase_hit": c.get("erase_hit", false),
			"pdec": c.get("pdec", []), "stop_owner": c.get("stop_owner", false), "with_owner": c.get("with_owner", false),
			"parent": e, "parent_pat": e["pat"], "parent_erase": c.get("erase_pat", false),
			"owner_pat": e.get("owner_pat", pattern), "owner_fi": frame_idx, "owner_serial": e.get("owner_serial", pat_serial),
			"dx": int(e["dx"]) + cx, "dy": int(e["dy"]) + cy,
			"x": int(e["x"]) + cx, "y": int(e["y"]) + cy, "facing": cf})
		if pfollow:
			fx_pending[-1]["pfollow"] = true
			fx_pending[-1]["pdx"] = cx; fx_pending[-1]["pdy"] = cy
		_take_slot(fx_pending[-1])
		if c.get("top", false):
			fx_pending[-1]["layer"] = EffectView.LAYER_TOP
		_spawn_rot(fx_pending[-1], c)
		_spawn_anchor(fx_pending[-1], c, cx, cy)
		if own_screen:
			fx_pending[-1]["dx"] = cx; fx_pending[-1]["dy"] = cy
			fx_pending[-1]["x"] = screen_origin.x + cx; fx_pending[-1]["y"] = screen_origin.y + cy
	for s in fr.get("sysfx", []):
		spawn_sys_effect(int(s["n"]), int(e["x"]) + int(s["x"]) * f * UNITS, int(e["y"]) + int(s["y"]) * UNITS, f)
	_frame_sounds(fr.get("sound", []))
	_var_set(fr)
	for fd in fr.get("fade", []):
		sys_events.append(fd.merged({"kind": "fade"}))
	if fr.has("screen") and int(fr["screen"]["bg"]) >= 0:
		Fighter.start_shake(int(fr["screen"]["shake"]), 0)
		sys_events.append({"kind": "screen", "bg": int(fr["screen"]["bg"]), "len": int(fr["screen"]["len"])})
	if fr.has("slow") and int(fr["slow"]) > 0:
		for w in [self] + others():
			w.slow_left = int(fr["slow"]); w.slow_phase = 0
	if fr.get("keep_on_hit", false):
		e["erase_hit"] = false
	if fr.has("vec"):
		_effect_vec(e, fr["vec"])
	for tu in fr.get("turn", []):
		_effect_turn(e, int(tu["mode"]))
	var etd: Dictionary = fr.get("throw_dmg", {})
	if etd.get("first", false):
		throw_damage(etd)
	for o in fr.get("order", []):
		Pair.order(self, o)
	if fr.has("grab"):
		_effect_grab(e, fr["grab"])
	if not etd.is_empty() and not etd.get("first", false):
		throw_damage(etd)
	if fr.has("bite_fx"):
		_bite_fx(fr["bite_fx"], int(e["x"]), int(e["y"]), f)
	if fr.has("cut_fx"):
		spawn_trace_fx("slash", int(e["x"]) + int(fr["cut_fx"][0]) * f * UNITS, int(e["y"]) + int(fr["cut_fx"][1]) * UNITS, f)
	if fr.has("aim") and opponent != null:
		var to := Vector2(opponent.pos_x - int(e["x"]), opponent.pos_y - 32 * UNITS - int(e["y"])).normalized() * float(fr["aim"])
		e["vx"] = int(e.get("vx", 0)) + int(to.x) * int(e["facing"])
		e["vy"] = int(e.get("vy", 0)) + int(to.y)
		e["ax"] = 0; e["ay"] = 0
	if fr.has("evel_ang"):
		var ea: Array = fr["evel_ang"]
		var ang := float(int(ea[0]) + (rng.randi() % int(ea[1]) if int(ea[1]) > 0 else 0))
		var sp := float(int(ea[2]) + rng.randi() % (int(ea[3]) + 1))
		e["vx"] = int(cos(deg_to_rad(ang)) * sp)
		e["vy"] = int(sin(deg_to_rad(ang)) * sp)
	if fr.has("evel_to"):
		var et: Array = fr["evel_to"]
		var n := maxi(int(et[2]), 1)
		@warning_ignore("integer_division")
		e["vx"] = (int(et[0]) * UNITS - int(e["x"]) + screen_origin.x) / n * int(e["facing"])
		@warning_ignore("integer_division")
		e["vy"] = (int(et[1]) * UNITS - int(e["y"]) + screen_origin.y) / n
		e["ax"] = 0
		e["ay"] = 0
	for ev in fr.get("evel", []):
		_effect_evel(e, ev)
	for of in fr.get("oform", []):
		var ov := (int(of[1]) + (rng.randi() % int(of[2]) if int(of[2]) > 0 else 0)) / 10000.0
		match int(of[0]):
			0: e["sx"] = ov
			1: e["sy"] = ov
			2: e["sx"] = ov; e["sy"] = ov
			10: e["rot"] = ov

func _effect_evel(e: Dictionary, ev: Array) -> void:
	evel_self(e, ev)
	if int(ev[0]) != 2:
		return
	var p := ev.slice(1).map(func(v): return int(v))
	var n: int = maxi(p[0], 1)
	@warning_ignore("integer_division")
	e["vx"] = (pos_x - int(e["x"])) / n * int(e["facing"])
	@warning_ignore("integer_division")
	e["vy"] = (p[2] * UNITS + pos_y - int(e["y"]) - n * (n + 1) / 2 * p[1]) / n
	e["ax"] = 0; e["ay"] = p[1]

static func evel_self(e: Dictionary, ev: Array) -> void:
	var p := ev.slice(1).map(func(v): return int(v))
	match int(ev[0]):
		0:
			var k := "y" if p[4] != 0 else "x"
			e["v" + k] = rand_span(p[0], p[1])
			e["a" + k] = rand_span(p[2], p[3])
		1:
			var ang: float = (p[3] + (rng.randi() % p[4] if p[4] > 0 else 0)) / 10000.0 * TAU
			var sp: int = p[0] + (rng.randi() % p[1] if p[1] > 0 else 0)
			var ac: int = p[2]
			if p[5] == 1:
				@warning_ignore("integer_division")
				ac = -(sp / p[2]) if p[2] != 0 else 0
			e["vx"] = int(sin(ang) * sp); e["vy"] = -int(cos(ang) * sp)
			e["ax"] = int(sin(ang) * ac); e["ay"] = -int(cos(ang) * ac)

func _effect_grab(e: Dictionary, g: Dictionary) -> void:
	var v := opponent
	if held_by == self and is_same(grab_obj, e):
		facing = -int(e["facing"])
		grab = g
		_grab_step(self, g)
		place_held()
		if g.get("release", false):
			release_held(g)
		return
	if v == null:
		return
	if v.held_by == self and not is_same(grab_obj, e):
		grab_obj = e
		_hold_start(v)
	elif v.held_by != self:
		if v.held_by != null or v.holding != null \
				or not (e.get("connected_hit", false) or v.linked_by == self):
			return
		link_clear()
		v.held_by = self
		v.armor_t = 0
		holding = v
		grab_obj = e
		v.hitstun = 0
		v.blockstun = 0
		v.facing = -int(e["facing"])
		v.vel_x = 0; v.vel_y = 0; v.acc_x = 0; v.acc_y = 0
		v.connected = false
		_hold_start(v)
	grab = g
	_grab_step(v, g)
	place_held()
	if g.get("release", false):
		release_held(g)

func _effect_grab_owner(e: Dictionary, c: Dictionary) -> bool:
	if held_by != null or holding != null or hitstun != 0 or blockstun != 0 or ko or linked_by != null:
		return false
	var touch := false
	for a in effect_boxes(e, "det"):
		for b in world_boxes("tbox%d" % int(c["box"])):
			touch = touch or _overlap(a, b)
	if not touch:
		return false
	held_by = self
	holding = self
	grab_obj = e
	grab = {}
	armor_t = 0
	land_pending = ""
	vel_x = 0; vel_y = 0; acc_x = 0; acc_y = 0
	sine_x = []; sine_y = []
	connected = false
	_hold_start(self)
	return true

func _var_set(fr: Dictionary) -> void:
	for v in fr.get("var_set", []):
		var n := int(v["num"])
		vars[n] = (int(vars.get(n, 0)) + int(v["val"])) if v["add"] else int(v["val"])
		if not _var_late:
			vars_seen[n] = vars[n]
	for pc in fr.get("pcount", []):
		var i := int(pc[0])
		proj_counts[i] = maxi(int(proj_counts.get(i, 0)) + int(pc[1]), 0)

func var_cmp(c: Dictionary, own := false) -> bool:
	var x := int((vars_seen if own else vars).get(int(c["num"]), 0))
	match int(c["mode"]):
		0: return x > int(c["val"])
		1: return x < int(c["val"])
		2: return x == int(c["val"])
	return false

func effect_boxes(e: Dictionary, key: String) -> Array:
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	var f := int(e["facing"])
	var out := []
	var src: Array = fr.get(key, []) if key != "push" else ([fr["push"]] if fr.has("push") else [])
	for b in src:
		var x1: int = int(b[0]) * f
		var x2: int = int(b[2]) * f
		var ex := box_x(int(e["x"]))
		var ey := box_y(int(e["y"]))
		out.append([ex + mini(x1, x2) * UNITS, ey + int(b[1]) * UNITS, ex + maxi(x1, x2) * UNITS, ey + int(b[3]) * UNITS])
	return out

func _touch_own_object(key := "det") -> bool:
	for a in world_boxes("det"):
		for o in effects:
			for b in effect_boxes(o, key):
				if _overlap(a, b):
					return true
	return false

func _touch_own_side(c: Dictionary) -> bool:
	var box := int(c.get("box", 0))
	var any_atk: bool = c.get("any_atk", false)
	var cls := int(c.get("cls", 0))
	var key: String = {0: "hit", 1: "push", 2: "hurt", 3: "det"}.get(box, "tbox%d" % box)
	var theirs := []
	if mate.pup != Pair.IDLE:
		if box == 1:
			if not mate.cur().get("nocol", false):
				theirs.append(mate.push_box())
		elif box != 0 or mate.cur().has("atk") and (any_atk or mate.hits_remaining() > 0) and atk_class_ok(mate.cur()["atk"], cls):
			theirs.append_array(mate.world_boxes(key))
	if not c.get("chars_only", false):
		for f: Fighter in [self, mate]:
			for o in f.effects:
				if box == 0 and (not any_atk and o.get("connected", false) \
						or not atk_class_ok(f.data["patterns"][o["pat"]]["frames"][o["fi"]].get("atk", {}), cls)):
					continue
				theirs.append_array(f.effect_boxes(o, key))
	for a in world_boxes("det"):
		for b in theirs:
			if _overlap(a, b):
				return true
	return false

func _grab_mate(c: Dictionary) -> bool:
	if mate == null or mate.pup == Pair.IDLE or holding != null or held_by != null or mate.held_by != null or hitstun != 0 or blockstun != 0:
		return false
	for a in world_boxes("det"):
		for b in mate.world_boxes("tbox%d" % int(c["box"])):
			if _overlap(a, b):
				holding = mate
				mate.held_by = self
				grab = {}
				grab_obj = {}
				mate.hitstun = 0; mate.blockstun = 0
				mate.vel_x = 0; mate.vel_y = 0; mate.acc_x = 0; mate.acc_y = 0
				mate.sine_x = []; mate.sine_y = []
				mate.connected = false
				_hold_start(mate)
				return true
	return false

const WALL_X := 65536

func _effect_touch(e: Dictionary, c: Dictionary) -> bool:
	if int(c.get("side", 0)) >= 2:
		return _effect_touch(e, c.merged({"side": 0}, true)) or _effect_touch(e, c.merged({"side": 1}, true))
	var mine := effect_boxes(e, "det")
	if mine.is_empty():
		mine = effect_boxes(e, "hit")
	if mine.is_empty():
		return false
	var box := int(c.get("box", 0))
	if box > 4 and box != 9:
		return false
	var box_key := "det" if box == 3 else "tbox%d" % box
	var on_atk := box == 0
	var any_atk: bool = c.get("any_atk", false)
	var team: Fighter = self if int(c.get("side", 0)) == 1 else opponent
	if team == null:
		return false
	if c.get("nowall", false) and not c.get("inv", false) and absi(team.pos_x) >= WALL_X:
		return false
	var cls := int(c.get("cls", 0))
	var theirs := []
	var who := []
	if box == 2:
		theirs.append_array(team.world_boxes("hurt"))
	elif box > 1:
		if held_by == null:
			theirs.append_array(team.world_boxes(box_key))
	elif not on_atk:
		if not team.cur().get("nocol", false):
			theirs.append(team.push_box())
	elif team.cur().has("atk") and (any_atk or not team.connected) and atk_class_ok(team.cur()["atk"], cls):
		theirs.append_array(team.world_boxes("hit"))
	for _i in theirs:
		who.append(team)
	if not c.get("chars_only", false):
		for o in team.effects:
			if o == e:
				continue
			if box > 1:
				theirs.append_array(team.effect_boxes(o, box_key))
				continue
			if on_atk and not any_atk and o.get("connected", false):
				continue
			if on_atk and cls != 0 and not atk_class_ok(team.data["patterns"][o["pat"]]["frames"][o["fi"]].get("atk", {}), cls):
				continue
			theirs.append_array(team.effect_boxes(o, "hit" if on_atk else "push"))
			while who.size() < theirs.size():
				who.append(o)
	for a in mine:
		for i in theirs.size():
			if _overlap(a, theirs[i]):
				if (c.has("stop") or c.has("face")) and i < who.size():
					_touch_done(c, who[i], who[i].pos_x if who[i] is Fighter else int(who[i]["x"]), e)
				return true
	return false

func _effect_drain(e: Dictionary, d: Array) -> void:
	var foe: Fighter = self if int(d[0]) == 1 else opponent
	if foe == null or round_over():
		return
	var hit := false
	for a in effect_boxes(e, "det"):
		for b in foe.world_boxes("hurt"):
			hit = hit or _overlap(a, b)
	if not hit or foe.cur().get("invuln", false):
		return
	foe.hp = clampi(foe.hp + int(d[1]), 0, foe.max_hp)
	if circuit == CIRCUIT_NORMAL:
		foe.add_meter(int(d[2]))
	else:
		heat_left = maxi(heat_left + int(d[3]), 0)

func _effect_reflect(e: Dictionary, c: Dictionary) -> void:
	_reflect(effect_boxes(e, "det"), e, c)

func _reflect(mine: Array, e: Dictionary, c: Dictionary) -> void:
	if mine.is_empty() or opponent == null:
		return
	for pair in [[opponent, false], [self, true]]:
		var own: Fighter = pair[0]
		for o in own.effects:
			if is_same(o, e) or o.get("refl", false) != pair[1] or o.get("follow", false):
				continue
			var theirs := own.effect_boxes(o, "refl")
			for a in mine:
				for b in theirs:
					if _overlap(a, b):
						o["refl"] = not o.get("refl", false)
						o["facing"] = -int(o["facing"])
						if int(c.get("scale", 0)) != 0:
							o["vx"] = (int(o.get("vx", 0)) * int(c["scale"])) >> 8
						o["touches"] = int(o.get("touches", 0)) + 1
						return

func _effect_vec(e: Dictionary, v: Dictionary) -> void:
	for a in ["x", "y"]:
		var s := sine_of(v, a, int(e["facing"]) if a == "x" else 1, e.get("sin_" + a, []))
		if s.is_empty(): e.erase("sin_" + a)
		else: e["sin_" + a] = s
	match v.get("xm", ""):
		"set":
			e["vx"] = int(v.get("x", 0)); e["ax"] = int(v.get("ax", 0))
		"add":
			e["vx"] = int(e.get("vx", 0)) + int(v.get("x", 0)); e["ax"] = int(v.get("ax", e.get("ax", 0)))
	match v.get("ym", ""):
		"set":
			e["vy"] = int(v.get("y", 0)); e["ay"] = int(v.get("ay", 0))
		"add":
			e["vy"] = int(e.get("vy", 0)) + int(v.get("y", 0)); e["ay"] = int(v.get("ay", e.get("ay", 0)))
	if not v.has("xm") and v.has("ax"): e["ax"] = int(v["ax"])
	if not v.has("ym") and v.has("ay"): e["ay"] = int(v["ay"])
	if v.has("xm"):
		if v.has("max_x"): e["max_vx"] = int(v["max_x"])
		else: e.erase("max_vx")

func _effect_turn(e: Dictionary, mode: int) -> void:
	var f := int(e["facing"])
	match mode:
		0: f = -f
		1:
			if opponent != null and opponent.pos_x != int(e["x"]):
				f = 1 if opponent.pos_x > int(e["x"]) else -1
		7: f = facing
	if f != int(e["facing"]):
		e["facing"] = f
		e["vx"] = -int(e.get("vx", 0)); e["ax"] = -int(e.get("ax", 0))

func _effect_move(e: Dictionary) -> void:
	_effect_homing(e)
	var cf: Array = data["patterns"][e["pat"]]["frames"][e["fi"]].get("cam_follow", [])
	if not cf.is_empty():
		var was: Vector2i = e.get("cam_at", screen_origin)
		e["x"] = int(e["x"]) + (screen_origin.x - was.x) * int(cf[0])
		e["y"] = int(e["y"]) + (screen_origin.y - was.y) * int(cf[1])
		e["cam_at"] = screen_origin
	var vx := int(e.get("vx", 0)); var ax := int(e.get("ax", 0))
	var vy := int(e.get("vy", 0)); var ay := int(e.get("ay", 0))
	var sx := sine_step(e.get("sin_x", [])); var sy := sine_step(e.get("sin_y", []))
	if vx == 0 and ax == 0 and vy == 0 and ay == 0 and sx == 0 and sy == 0:
		return
	if e.has("max_vx") and ax != 0 and (ax < 0 and vx >= int(e["max_vx"]) and vx + ax < int(e["max_vx"]) \
			or ax > 0 and vx <= int(e["max_vx"]) and vx + ax > int(e["max_vx"])):
		vx = int(e["max_vx"]); ax = 0
	elif ax != 0 and vx != 0 and signi(vx + ax) != signi(vx):
		vx = 0; ax = 0
	else:
		vx += ax
	vy += ay
	e["vx"] = vx; e["ax"] = ax; e["vy"] = vy
	var f := int(e["facing"])
	if e["follow"]:
		e["dx"] = int(e["dx"]) + vx * f + sx; e["dy"] = int(e["dy"]) + vy + sy
		e["x"] = pos_x + int(e["dx"]); e["y"] = pos_y + int(e["dy"])
		return
	e["x"] = int(e["x"]) + vx * f + sx
	e["y"] = int(e["y"]) + vy + sy
	if int(e["y"]) < GROUND_Y:
		e.erase("landed_lf")
	var pd: Dictionary = data["patterns"][e["pat"]]
	var fr: Dictionary = pd["frames"][e["fi"]]
	if fr.has("land_pat") and vy > 0 and int(e["y"]) >= GROUND_Y and has_pattern(String(fr["land_pat"])):
		if fr.get("despawn", {}).get("land", false):
			e["gone"] = true
			return
		e["y"] = GROUND_Y
		e["vx"] = 0; e["ax"] = 0; e["vy"] = 0; e["ay"] = 0
		_effect_set_pattern(e, String(fr["land_pat"]))
		effect_frame_events(e)
		return
	var lf := int(fr.get("land", pd.get("land_frame", -1)))
	if lf == int(e["fi"]) and vy > 0 and int(e["y"]) >= GROUND_Y and not fr.has("atk") \
			and absi(int(e["x"]) - screen_origin.x) > int(EDGE_X / edge_zoom) + DESPAWN_PAD:
		e["gone"] = true
		return
	if lf >= 0 and lf < pd["frames"].size() and vy > 0 and int(e["y"]) >= GROUND_Y \
			and not (int(e.get("landed_lf", -1)) == lf and int(e["fi"]) >= lf):
		e["y"] = GROUND_Y
		e["vy"] = 0; e["ay"] = 0
		e["landed_lf"] = lf
		_effect_enter(e, lf)

func _effect_homing(e: Dictionary) -> void:
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	if not fr.has("homing"):
		return
	var h: Dictionary = fr["homing"]
	var mode := int(h["mode"])
	var tgt: Fighter = self if mode == 2 else opponent
	if tgt == null:
		return
	var f := int(e["facing"])
	if mode == 0:
		var d := Vector2(tgt.pos_x - int(e["x"]), tgt.pos_y - 0x1000 - int(e["y"]))
		if d.length() > 0.0:
			var a := d.normalized() * float(h["y"])
			e["vx"] = int(e.get("vx", 0)) + int(a.x) * f
			e["vy"] = int(e.get("vy", 0)) + int(a.y)
		return
	var px := int(h["x"]) * UNITS * tgt.facing
	var d2 := Vector2(tgt.pos_x + px - int(e["x"]), tgt.pos_y + int(h["y"]) * UNITS - int(e["y"]))
	var w := Vector2.ZERO
	if int(h["speed"]) != 0 and d2.length() > float(h["speed"]):
		w = d2.normalized() * float(h["speed"])
	elif int(h["div"]) != 0:
		w = d2 / float(h["div"])
	elif int(h["speed"]) != 0 or d2 == Vector2.ZERO:
		w = d2
	else:
		w = Vector2(int(e.get("vx", 0)) * f, int(e.get("vy", 0)))
	e["vx"] = int(w.x) * f; e["vy"] = int(w.y); e["ax"] = 0; e["ay"] = 0
	if h.get("turn", false) and tgt.pos_x != int(e["x"]):
		var nf := signi(tgt.pos_x - int(e["x"]))
		e["vx"] = int(e["vx"]) * nf * f
		e["facing"] = nf

const EDGE_X := 0xA000
const EDGE_IN := 0x800
const EDGE_UP := 0xD400
const EDGE_DOWN := 0x1C00
const DESPAWN_PAD := 0x3200

func _effect_despawn(e: Dictionary) -> bool:
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	var d: Dictionary = fr.get("despawn", {})
	if d.is_empty():
		return false
	var x := int(e["x"]); var y := int(e["y"])
	if d.get("h", false) and absi(x - screen_origin.x) > int(EDGE_X / edge_zoom) - EDGE_IN + DESPAWN_PAD:
		return true
	if d.get("v", false) and (y < screen_origin.y - int(EDGE_UP / edge_zoom) - DESPAWN_PAD \
			or y > screen_origin.y + int(EDGE_DOWN / edge_zoom) + DESPAWN_PAD):
		return true
	return d.get("land", false) and y >= GROUND_Y and int(e.get("vy", 0)) > 0

func _effect_enter(e: Dictionary, fi: int) -> void:
	var fr: Array = data["patterns"][e["pat"]]["frames"]
	if fi < 0 or fi >= fr.size():
		return
	e["fi"] = fi
	e["ft"] = 0
	if fr[fi].has("loop_count"):
		e["lc"] = int(fr[fi]["loop_count"])
	effect_frame_events(e)

func _effect_set_pattern(e: Dictionary, pat: String) -> void:
	e["pat"] = pat
	e["fi"] = 0
	e["ft"] = 0
	e["hit_ids"] = {}
	e["pt"] = 0
	e["touches"] = 0
	e["connected"] = false
	e["connected_hit"] = false
	e["shielded"] = false
	e["otg_hit"] = false
	e["contact_side"] = 0
	e.erase("landed_lf")
	var f0: Dictionary = data["patterns"][pat]["frames"][0]
	if f0.has("loop_count"):
		e["lc"] = int(f0["loop_count"])

func _effect_conds(e: Dictionary) -> bool:
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	for c in fr.get("cond", []):
		var ok := false
		match c["t"]:
			"hit":
				if c.has("mask"):
					_effect_hits_sync(e)
					ok = contact_cond(c, contact_bits(e.get("connected", false), e.get("connected_hit", false), e.get("clashed", false),
							e.get("shielded", false), e.get("otg_hit", false), int(e.get("contact_side", 0))), _effect_hits_remaining(e))
				else:
					match c["on"]:
						"hit": ok = e.get("connected_hit", false)
						"any": ok = e.get("connected", false)
						"block": ok = e.get("connected", false) and not e.get("connected_hit", false)
					if ok and c["opp"] != "" and opponent != null:
						ok = (opponent.stance == "air") == (c["opp"] == "air")
			"lever":
				var d := buffer.dir(int(e["facing"]))
				var w := int(c["dir"])
				ok = ((d == 5) if w == 0 else ((d == 3 or d == 6) if w == 10 else d == w)) != bool(c["neg"])
			"btn", "abc_release", "circuit", "always":
				ok = cond_met(c)
			"var":
				ok = var_cmp(c)
			"near":
				ok = _effect_touch(e, c) != bool(c.get("inv", false))
			"own_grab":
				ok = _effect_grab_owner(e, c)
			"facing":
				ok = (int(e["facing"]) < 0) == bool(c["left"])
			"dist":
				ok = _dist_cond(c, int(e["x"]), int(e["y"]))
			"reflect":
				_effect_reflect(e, c)
			"reflect_self":
				_effect_hits_sync(e)
				ok = e.get("clashed", false) and e.has("clash_by") and _effect_hits_remaining(e) == 0
				if ok:
					var by: Array = e["clash_by"]
					e["refl"] = by[0]
					e["facing"] = int(by[1])
					e.erase("clash_by")
					e.erase("hs_fi")
			"time":
				ok = int(e.get("pt", 0)) >= int(c["ticks"])
			"touches":
				ok = e.get("connected", false) and int(e.get("touches", 0)) >= int(c["n"])
			"vel_sign":
				ok = vel_sign_met(c, int(e.get("vx", 0)), int(e.get("vy", 0)))
			"owner_hit", "pcount", "opp_char", "silent", "rand", "owner_state", "round_over":
				ok = cond_met(c)
			"owner_changed":
				ok = pat_serial != int(e.get("owner_serial", pat_serial))
			"owner_pat":
				ok = pattern == String(c["pattern"])
			"player_side":
				ok = true
			"hit_var":
				_effect_hit_var(e, c)
			"edge":
				ok = _effect_edge(e, c)
			"bounce":
				var to := _effect_bounce(e, c)
				if to >= 0:
					e["bounced"] = int(e.get("bounced", 0)) + 1
					if to >= (data["patterns"][e["pat"]]["frames"] as Array).size():
						e["gone"] = true
						return true
					_effect_enter(e, to)
					return true
			"cmd":
				cond_met(c)
		if ok and c.has("pattern") and c["t"] != "owner_pat":
			if has_pattern(String(c["pattern"])):
				_effect_set_pattern(e, String(c["pattern"]))
				effect_frame_events(e)
				return true
		elif ok and c.has("frame"):
			if c.has("pdec"):
				_proj_add(int(c["pdec"][0]), -int(c["pdec"][1]))
			if c["t"] == "btn" and c["mode"] == "press" and not c.get("neg", false) and int(c["mask"]) != 255:
				buffer.consume_buttons(press_window() + 1)
			_effect_enter(e, int(c["frames"][player % 2]) if c["t"] == "player_side" else int(c["frame"]))
			return true
	return false

func _effect_hit_var(e: Dictionary, c: Dictionary) -> void:
	_effect_hits_sync(e)
	if contact_cond(c, contact_bits(e.get("connected", false), e.get("connected_hit", false), e.get("clashed", false),
			e.get("shielded", false), e.get("otg_hit", false), int(e.get("contact_side", 0))), _effect_hits_remaining(e)):
		_hit_var(c)

func _bite_fx(bf: Array, x: int, y: int, f: int) -> void:
	var bx := x + int(bf[0]) * f * UNITS
	var by := y + int(bf[1]) * UNITS
	spawn_trace_fx("hit_s", bx, by, f)
	sys_events.append({"kind": "burst", "x": bx, "y": by, "n": int(bf[2]), "life": [10, 10], "speed": 2500})

func _dust(v, x: int, y: int, f: int) -> void:
	for d: Dictionary in (v if v is Array else [v]):
		sys_events.append({"kind": "dust", "x": x + int(d["x"]) * f * UNITS, "y": y + int(d["y"]) * UNITS, "f": f, "d": d})

func _effect_bounce(e: Dictionary, c: Dictionary) -> int:
	var x := int(e["x"]); var y := int(e["y"])
	var vx := int(e.get("vx", 0)) * int(e["facing"]); var vy := int(e.get("vy", 0))
	var half := int(EDGE_X / edge_zoom) - EDGE_IN
	var to: Array = c["to"]
	var edges := [[2, screen_origin.x - half], [3, screen_origin.x + half],
		[0, screen_origin.y - int(EDGE_UP / edge_zoom)], [1, screen_origin.y + int(EDGE_DOWN / edge_zoom)]]
	for ed in edges:
		var n := int(to[ed[0]])
		var at := int(ed[1])
		if n < 0:
			continue
		var side: bool = ed[0] >= 2
		var p := x if side else y
		if not (p < at if ed[0] in [0, 2] else p > at):
			continue
		var v := vx if side else vy
		var k := float(at - p) / float(v) if v != 0 else 0.0
		e["x"] = at if side else x + int(vx * k)
		e["y"] = y + int(vy * k) if side else at
		return n
	return -1

func at_screen_edge(x: int, f: int, c: Dictionary) -> bool:
	var half := int(EDGE_X / edge_zoom) - EDGE_IN - int(c["off"]) * UNITS
	var side := int(c["side"])
	for s in [-1, 1]:
		if (side == 0 or side == 1 and s == f or side == 2 and s == -f) and (x - screen_origin.x) * s >= half:
			return true
	return false

func _effect_edge(e: Dictionary, c: Dictionary) -> bool:
	var f := int(e["facing"])
	if not at_screen_edge(int(e["x"]), f, c):
		return false
	if c.get("rev", false):
		e["vx"] = -int(e.get("vx", 0))
	if c.get("turn", false):
		e["facing"] = -f
		e["vx"] = -int(e.get("vx", 0)); e["ax"] = -int(e.get("ax", 0))
	return true

func effect_gone(e: Dictionary) -> bool:
	if e.has("parent"):
		return e["parent_erase"] and (not has_ref(effects, e["parent"]) or e["parent"]["pat"] != e["parent_pat"])
	if e.get("erase_pat", false) and pat_serial != int(e.get("owner_serial", pat_serial)):
		return true
	return e.get("erase_hit", false) and (hitstun != 0 or held_by != null)

func tick_effects() -> void:
	var keep := []
	for e in effects:
		var fr: Array = data["patterns"][e["pat"]]["frames"]
		if int(e.get("prio", 0)) in [23, 24]:
			_effect_layer(e)
		if e["hitstop"] > 0:
			e["hitstop"] -= 1
			for c in fr[e["fi"]].get("cond", []):
				if c["t"] == "hit_var":
					_effect_hit_var(e, c)
			e["stood"] = true
			keep.append(e)
			continue
		if e.get("with_owner", false):
			var stands: bool = e["parent"].get("stood", false) if e.has("parent") else hitstop > 0 or held_by != null
			if stands:
				e["stood"] = true
				keep.append(e)
				continue
		e["stood"] = false
		if e.has("parent"):
			if e["parent_erase"] and (not has_ref(effects, e["parent"]) or e["parent"]["pat"] != e["parent_pat"]):
				continue
		elif e.get("erase_pat", false) and pat_serial != int(e.get("owner_serial", pat_serial)):
			continue
		if e.get("erase_hit", false):
			if e.has("parent"):
				if not has_ref(effects, e["parent"]):
					continue
			elif hitstun != 0 or held_by != null:
				continue
		e["life"] += 1
		e["pt"] = int(e.get("pt", 0)) + 1
		e["ft"] += 1
		if e["follow"]:
			e["x"] = pos_x + e["dx"]; e["y"] = pos_y + e["dy"]
		elif e.get("pfollow", false) and has_ref(effects, e["parent"]):
			e["x"] = int(e["parent"]["x"]) + int(e["pdx"]); e["y"] = int(e["parent"]["y"]) + int(e["pdy"])
			e["dx"] = int(e["x"]) - pos_x; e["dy"] = int(e["y"]) - pos_y
		var alive := true
		var step := false
		if _effect_conds(e):
			alive = not e.get("gone", false)
		elif e.get("sync", false):
			step = frame_idx != int(e["owner_fi"])
			e["owner_fi"] = frame_idx
		else:
			step = e["ft"] >= int(fr[e["fi"]]["dur"])
		if step:
			e["ft"] = 0
			var nx = fr[e["fi"]].get("next", null)
			if nx != null and nx.has("loop_end"):
				e["lc"] = int(e.get("lc", 0)) - 1
				e["fi"] = int(nx["loop_end"]) if int(e["lc"]) <= 0 else int(nx["goto"])
			elif nx != null and nx.has("goto"):
				if not nx.get("wrap", false):
					e["lc"] = maxi(int(e.get("lc", 0)) - 1, 0)
				e["fi"] = int(nx["goto"])
			elif nx != null and nx.has("pattern") and fr[e["fi"]].get("despawn", {}).get("end", false):
				alive = false
			elif nx != null and nx.has("pattern") and has_pattern(String(nx["pattern"])):
				_effect_set_pattern(e, String(nx["pattern"]))
				fr = data["patterns"][e["pat"]]["frames"]
			elif nx != null or e["fi"] + 1 >= fr.size():
				alive = false
			else:
				e["fi"] += 1
			if alive and fr[e["fi"]].has("loop_count"):
				e["lc"] = int(fr[e["fi"]]["loop_count"])
			if alive:
				_var_late = true
				effect_frame_events(e)
				_var_late = false
		if alive:
			var px := int(e["x"]); var py := int(e["y"])
			_effect_move(e)
			_effect_streak(e, px, py, step)
			alive = not _effect_despawn(e)
		if alive and (e["life"] < EFFECT_MAX_LIFE or fr[e["fi"]].has("pick") or e["life"] < EFFECT_LOOP_LIFE and _loop_ends(String(e["pat"]))) and absi(int(e["x"])) < (EFFECT_LOOP_X if _loop_ends(String(e["pat"])) else EFFECT_MAX_X) * UNITS:
			keep.append(e)
	for e in effects:
		if has_ref(keep, e):
			continue
		if not grab_obj.is_empty() and is_same(grab_obj, e) and holding != null:
			grab_obj = {"x": e["x"], "y": e["y"], "facing": e["facing"], "pat": e["pat"], "gone": true}
		if not e.get("pdec", []).is_empty():
			_proj_add(int(e["pdec"][0]), -int(e["pdec"][1]))
		var frs: Array = data["patterns"][e["pat"]]["frames"]
		var dp: Array = frs[clampi(int(e["fi"]), 0, frs.size() - 1)].get("despawn", {}).get("pdec", [])
		if not dp.is_empty():
			_proj_add(int(dp[0]), -int(dp[1]))
	if keep.size() != effects.size():
		_slots.clear()
		_slot_free = 0
		for e in keep + fx_pending:
			if e.has("slot"):
				_slots[e["slot"]] = true
	_flush_child_fx(keep)
	effects = keep
	_orphan_hold()

func _effect_streak(e: Dictionary, px: int, py: int, entered: bool) -> void:
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	if not fr.has("streak"):
		return
	var st: Dictionary = fr["streak"]
	var d := Vector2(int(e["x"]) - px, int(e["y"]) - py)
	if d == Vector2.ZERO or not (entered or st["each"]) or not has_pattern(String(st["pat"])):
		return
	fx_pending.append({"pat": String(st["pat"]), "fi": 0, "ft": 0, "life": 0, "lc": 0, "follow": false, "hitstop": 0, "hit_ids": {},
		"screen": false, "sync": false, "erase_pat": false, "erase_hit": false, "pdec": [], "stop_owner": false,
		"owner_pat": pattern, "owner_fi": frame_idx, "owner_serial": pat_serial,
		"dx": int(e["x"]) - pos_x, "dy": int(e["y"]) - pos_y, "x": int(e["x"]), "y": int(e["y"]), "facing": 1,
		"rot": d.angle() / TAU, "sx": d.length() / UNITS / float(st["len"])})

var _loops := {}

func _loop_ends(pat: String) -> bool:
	if not _loops.has(pat):
		_loops[pat] = data["patterns"][pat]["frames"].any(func(f): return (f.get("next", {}) as Dictionary).has("loop_end"))
	return _loops[pat]

func _proj_add(idx: int, d: int) -> void:
	proj_counts[idx] = maxi(0, int(proj_counts.get(idx, 0)) + d)

func tobi_ok(c: Dictionary) -> bool:
	var t: Array = c.get("tobi", [])
	if int(c.get("pair", 0)) == 1:
		return mate != null and Pair.cancellable(mate) and (t.is_empty() or int(mate.proj_counts.get(int(t[0]), 0)) < int(t[1]))
	return t.is_empty() or int(proj_counts.get(int(t[0]), 0)) < int(t[1])

func pick_ok(c: Dictionary) -> bool:
	if not c.has("pick"):
		return true
	var r := int(c["pick"]) * UNITS
	for e in effects:
		for b in _effect_world_boxes(e, "pick"):
			if b[0] < pos_x + r and b[2] > pos_x - r and b[1] < pos_y and b[3] > pos_y:
				return true
	return false

func _flush_child_fx(into: Array) -> void:
	var guard := 0
	while not fx_pending.is_empty() and guard < 8:
		guard += 1
		var batch := fx_pending
		fx_pending = []
		for c in batch:
			into.append(c)
			effect_frame_events(c)
