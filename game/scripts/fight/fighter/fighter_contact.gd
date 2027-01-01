@abstract
class_name FighterContact
extends FighterMotion

var _advancing := false
var _entered_by_input := false
var _in_cond := false
var _new_pattern := false

func _det_touch() -> bool:
	if opponent == null:
		return false
	for a in world_boxes("det"):
		if not opponent.cur().get("nocol", false) and _overlap(a, opponent.push_box()):
			return true
	return false

func hit_point(attacker: Fighter, proj: Dictionary) -> Vector2i:
	var cp := contact_point(attacker.pos_x if proj.is_empty() else int(proj["x"]))
	if proj.is_empty():
		for hb in attacker.world_boxes("hit"):
			for hu in world_boxes("hurt"):
				var x0 := maxi(int(hb[0]), int(hu[0])); var x1 := mini(int(hb[2]), int(hu[2]))
				var y0 := maxi(int(hb[1]), int(hu[1])); var y1 := mini(int(hb[3]), int(hu[3]))
				if x0 <= x1 and y0 <= y1:
					cp = Vector2i((x0 + x1) / 2, (y0 + y1) / 2)
	return cp

func _touch_done(c: Dictionary, tgt, tx: int, e: Dictionary) -> void:
	var stop := int(c.get("stop", 0))
	if stop > 0:
		if tgt is Fighter: tgt.hitstop = stop
		elif tgt is Dictionary: tgt["hitstop"] = stop
		if e.is_empty(): hitstop = stop
		else: e["hitstop"] = stop
	var x := pos_x if e.is_empty() else int(e["x"])
	if c.has("face") and tx != x:
		var f := signi(tx - x) * int(c["face"])
		if e.is_empty():
			facing = f
		elif f != int(e["facing"]):
			e["facing"] = f
			e["vx"] = -int(e.get("vx", 0)); e["ax"] = -int(e.get("ax", 0))

func world_boxes(key: String) -> Array:
	var out := []
	for b in cur().get(key, []):
		var x1: int = int(b[0]) * facing
		var x2: int = int(b[2]) * facing
		var bx := box_x(pos_x)
		var by := box_y(pos_y)
		out.append([bx + mini(x1, x2) * UNITS, by + int(b[1]) * UNITS,
				bx + maxi(x1, x2) * UNITS, by + int(b[3]) * UNITS])
	return out

static func box_x(x: int) -> int:
	return x - posmod(x - screen_origin.x, UNITS)

static func box_y(y: int) -> int:
	return y - posmod(y - screen_origin.y, UNITS)

static func _overlap(a: Array, b: Array) -> bool:
	return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]

const CLASH_HITSTOP := 16
const CLASH_INV := 18
const CLASH_FX := 5
const ATF1_NO_CLASH := 8
const ATF1_LAUNCH := 16
const ATF1_HITS_OWN := 0x200

func hits_remaining() -> int:
	if clash_spent:
		return 0
	return hits_left - hit_ids.size()

func _effect_hits_sync(e: Dictionary) -> void:
	if int(e.get("hs_fi", -1)) == int(e["fi"]) and String(e.get("hs_pat", "")) == String(e["pat"]):
		return
	e["hs_fi"] = int(e["fi"])
	if String(e.get("hs_pat", "")) != String(e["pat"]):
		e["hs_pat"] = String(e["pat"])
		e["hits_left"] = 0
		e["clash_spent"] = false
		e["clashed"] = false
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	if fr.has("hits_set"):
		e["hits_left"] = int(fr["hits_set"])
		e["hit_ids"] = {}
		e["clash_spent"] = false
		e["clashed"] = false

func _effect_hits_remaining(e: Dictionary) -> int:
	if e.get("clash_spent", false):
		return 0
	return int(e.get("hits_left", 0)) - e["hit_ids"].size()

func _effect_world_boxes(e: Dictionary, key: String) -> Array:
	var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
	var f := int(e["facing"])
	var out := []
	for b in fr.get(key, []):
		var x1: int = int(b[0]) * f
		var x2: int = int(b[2]) * f
		var ex := box_x(int(e["x"]))
		var ey := box_y(int(e["y"]))
		out.append([ex + mini(x1, x2) * UNITS, ey + int(b[1]) * UNITS, ex + maxi(x1, x2) * UNITS, ey + int(b[3]) * UNITS])
	return out

static func _clash_atk_ok(atk: Dictionary, ids: Dictionary) -> bool:
	return not ids.has(int(atk["id"])) and not atk.get("ng", false) and int(atk.get("flags", 0)) & ATF1_NO_CLASH == 0

func clash_parts() -> Array:
	var out := []
	if hitstop == 0 and hits_remaining() > 0 and hitstun == 0 and blockstun == 0 and held_by == null \
			and holding == null and not ko and not cur().has("clash_ok"):
		var fr := cur()
		var ab: Array = world_boxes("hit") if fr.has("atk") and _clash_atk_ok(fr["atk"], hit_ids) else []
		var cb := world_boxes("clash")
		if not ab.is_empty() or not cb.is_empty():
			out.append({"f": self, "e": null, "clash": cb, "atk": ab, "side": self})
	for e in effects:
		if int(e["hitstop"]) > 0:
			continue
		var efr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
		if not efr.has("clash") and not efr.has("atk"):
			continue
		_effect_hits_sync(e)
		if _effect_hits_remaining(e) <= 0:
			continue
		var eab: Array = _effect_world_boxes(e, "hit") if efr.has("atk") and _clash_atk_ok(efr["atk"], e["hit_ids"]) else []
		var ecb := _effect_world_boxes(e, "clash")
		if not eab.is_empty() or not ecb.is_empty():
			out.append({"f": self, "e": e, "clash": ecb, "atk": eab, "side": opponent if e.get("refl", false) else self})
	return out

static func clash_find(a: Fighter, b: Fighter) -> Array:
	var parts := a.clash_parts()
	parts.append_array(b.clash_parts())
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			var pa: Dictionary = parts[i]
			var pb: Dictionary = parts[j]
			if pa["side"] == pb["side"]:
				continue
			for pair in [[pa["clash"], pb["clash"]], [pa["atk"], pb["clash"]], [pb["atk"], pa["clash"]]]:
				for x in pair[0]:
					for y in pair[1]:
						if _overlap(x, y):
							return [pa, pb, [maxi(x[0], y[0]), maxi(x[1], y[1]), mini(x[2], y[2]), mini(x[3], y[3])]]
	return []

static func clash_rect(a: Fighter, b: Fighter) -> Array:
	var c := clash_find(a, b)
	return [] if c.is_empty() else c[2]

static func clash_apply(part: Dictionary) -> void:
	var f: Fighter = part["f"]
	if part["e"] == null:
		f.clash_spent = true
		f.clashed = true
		f.connected = true
		f.contact_side |= side_bit(String(f.cur().get("stance", "stand")))
		f.touches += 1
		f.hitstop = CLASH_HITSTOP
		f.strike_inv_t = maxi(f.strike_inv_t, CLASH_INV)
		f.throw_inv_t = maxi(f.throw_inv_t, CLASH_INV)
	else:
		var e: Dictionary = part["e"]
		e["clash_spent"] = true
		e["clashed"] = true
		e["connected"] = true
		e["contact_side"] = int(e.get("contact_side", 0)) | side_bit(String(f.data["patterns"][e["pat"]]["frames"][e["fi"]].get("stance", "stand")))
		e["touches"] = int(e.get("touches", 0)) + 1
		Fighter.obj_stop(f, e, CLASH_HITSTOP)

static func contact_bits(connected_: bool, hit_: bool, clashed_: bool, shielded_ := false, otg_ := false, side_ := 0) -> int:
	var bits := side_
	if hit_: bits |= 2
	if clashed_: bits |= 4
	if shielded_: bits |= 8
	if connected_ and not hit_ and not clashed_ and not shielded_: bits |= 1
	if otg_: bits |= 0x100
	return bits

static func contact_cond(c: Dictionary, bits: int, hits_left_: int) -> bool:
	if hits_left_ > 0 or bits == 0:
		return false
	if c.get("nootg", false) and bits & 0x100:
		return false
	if bits & int(c["mask"]) == 0:
		return false
	match String(c.get("opp", "")):
		"ground": return bits & 0x10 != 0
		"air": return bits & 0x20 != 0
	return true

static func side_bit(st: String) -> int:
	return 0x20 if st == "air" else 0x10

static func obj_stop(f: Fighter, e: Dictionary, n: int) -> void:
	if e.get("stop_owner", false):
		if e.has("parent") and has_ref(f.effects, e["parent"]):
			e["parent"]["hitstop"] = n
		else:
			f.hitstop = n
		e["hitstop"] = 0
	else:
		e["hitstop"] = n

static func _catch_attacks(a: Fighter, b: Fighter) -> void:
	if not a._can_catch() and not b._can_catch():
		return
	a._catch_attack()
	b._catch_attack()
	var ax := a.pos_x
	var bx := b.pos_x
	resolve_push(a, b)
	var da := a.pos_x - ax
	var db := b.pos_x - bx
	if da == 0 and db == 0:
		return
	a._catch_attack()
	b._catch_attack()
	a.pos_x -= da
	b.pos_x -= db

func _can_catch() -> bool:
	return cur().has("det") and cur().get("cond", []).any(func(c): return c["t"] == "near" and int(c.get("box", 0)) in [0, 1] and int(c.get("side", 0)) == 0)

func _catch_attack() -> void:
	if opponent == null or hitstop > 0 or hitstun != 0 or blockstun != 0 or held_by != null or not cur().has("det"):
		return
	for c in cur().get("cond", []):
		if c["t"] != "near" or int(c.get("side", 0)) != 0 or not c.has("frame"):
			continue
		if int(c.get("box", 0)) == 1:
			if _det_touch() != bool(c.get("inv", false)):
				_advancing = true
				enter_frame(int(c["frame"]))
				_advancing = false
				return
			continue
		if int(c.get("box", 0)) != 0:
			continue
		var mine := world_boxes("det")
		var o := opponent
		if o.hitstop == 0 and o.held_by == null and o.cur().has("atk") and o.hits_remaining() > 0 \
				and atk_class_ok(o.cur()["atk"], int(c.get("cls", 0))) \
				and _clash_atk_ok(o.cur()["atk"], o.hit_ids) and _any_overlap(mine, o.world_boxes("hit")):
			o.hit_ids[int(o.cur()["atk"]["id"])] = true
			o.touches += 1
			enter_frame(int(c["frame"]))
			_touch_done(c, o, o.pos_x, {})
			return
		if c.get("chars_only", false):
			continue
		for e in o.effects:
			var efr: Dictionary = o.data["patterns"][e["pat"]]["frames"][e["fi"]]
			if not efr.has("atk") or int(e["hitstop"]) > 0 or e.get("refl", false):
				continue
			o._effect_hits_sync(e)
			if o._effect_hits_remaining(e) > 0 and atk_class_ok(efr["atk"], int(c.get("cls", 0))) and _clash_atk_ok(efr["atk"], e["hit_ids"]) \
					and _any_overlap(mine, o._effect_world_boxes(e, "hit")):
				e["hit_ids"][int(efr["atk"]["id"])] = true
				e["touches"] = int(e.get("touches", 0)) + 1
				enter_frame(int(c["frame"]))
				_touch_done(c, e, int(e["x"]), {})
				return

static func _any_overlap(xs: Array, ys: Array) -> bool:
	for x in xs:
		for y in ys:
			if _overlap(x, y):
				return true
	return false

static func _rect_point(r: Array, t: int) -> Vector2i:
	return Vector2i(int(r[0]) + posmod(t * 7919, maxi(int(r[2]) - int(r[0]), 1)), int(r[1]) + posmod(t * 104729, maxi(int(r[3]) - int(r[1]), 1)))

static func _shield_rest(att: Fighter, def: Fighter) -> void:
	for i in 8:
		if not def.cur().get("shield", false):
			return
		var r := att.check_effect_hit(def)
		if r.is_empty() or not def.shield_catch(r[1], att, r[0]):
			return
		def.take_hit(r[1], att, r[0])

static func resolve_hits(a: Fighter, b: Fighter, catches := true) -> Array:
	for f in [a, b]:
		for e in f.effects:
			if e.get("follow", false):
				e["x"] = f.pos_x + int(e["dx"]); e["y"] = f.pos_y + int(e["dy"])
	if catches:
		_catch_attacks(a, b)
	var cf := clash_find(a, b)
	if not cf.is_empty():
		var cr: Array = cf[2]
		for i in 2:
			var by: Dictionary = cf[1 - i]
			if cf[i]["e"] != null:
				cf[i]["e"]["clash_by"] = [by["side"] != cf[i]["f"], by["f"].facing if by["e"] == null else int(by["e"]["facing"])]
		clash_apply(cf[0])
		clash_apply(cf[1])
		var cp := _rect_point(cr, a.tick_count)
		a.spawn_sys_effect(CLASH_FX, cp.x, cp.y)
		return []
	var ha := a.check_hit(b)
	var hb := b.check_hit(a)
	var pa := a.check_effect_hit(b)
	var pb := b.check_effect_hit(a)
	var own_a := false; var own_b := false
	if pa.is_empty():
		pa = b.check_effect_hit(b)
		own_b = not pa.is_empty() and not pa[0].get("refl", false)
	if pb.is_empty():
		pb = a.check_effect_hit(a)
		own_a = not pb.is_empty() and not pb[0].get("refl", false)
	var out := []
	if ha.is_empty() and not pa.is_empty():
		b.take_hit(pa[1], b if own_b else a, pa[0])
		_shield_rest(a, b)
	if hb.is_empty() and not pb.is_empty():
		a.take_hit(pb[1], a if own_a else b, pb[0])
		_shield_rest(b, a)
	if not ha.is_empty():
		b.take_hit(ha, a)
		out.append(a)
	if not hb.is_empty():
		a.take_hit(hb, b)
		out.append(b)
	return out

static func resolve_walls(p1: Fighter, p2: Fighter, stage_half: int, half_view: int) -> void:
	for f in [p1, p2]:
		if f.out_of_play != 0:
			continue
		var want: int = f.pos_x
		f.pos_x = clampi(f.pos_x, -stage_half, stage_half)
		if want == f.pos_x:
			continue
		if f.held_by != null and f.held_by == f.opponent:
			var h: Fighter = f.held_by
			h.pos_x = clampi(h.pos_x + (f.pos_x - want), -stage_half, stage_half)
			continue
		if f.hitstun == -1 and f.stance == "air" and f.bound_flags & 1:
			f.wall_bounce(-signi(want))
			continue
		var o: Fighter = f.opponent
		if (f.hitstun != 0 or f.blockstun > 0) and f.vec_el < f.vec_time and f.vel_x != 0 \
				and o.holding == null and not f.hit_by_proj:
			var push := CORNER_PUSH if f.hitstun < 0 else absi(want - f.pos_x)
			o.pos_x = clampi(o.pos_x - signi(want) * push, -stage_half, stage_half)
	var lf: Fighter = p1 if p1.pos_x <= p2.pos_x else p2
	var rf: Fighter = p2 if lf == p1 else p1
	var excess := (rf.pos_x - lf.pos_x) - 2 * half_view
	if excess > 0 and p1.out_of_play == 0 and p2.out_of_play == 0:
		var out_l := maxi(0, lf.sep_prev_x - lf.pos_x)
		var out_r := maxi(0, rf.pos_x - rf.sep_prev_x)
		var take_l := excess / 2
		if out_l + out_r > 0:
			take_l = int(round(float(excess) * out_l / (out_l + out_r)))
		lf.pos_x += take_l
		rf.pos_x -= excess - take_l
		for pair in [[lf, take_l, 1], [rf, excess - take_l, -1]]:
			var f: Fighter = pair[0]
			if int(pair[1]) > 0 and f.hitstun == -1 and f.stance == "air" and f.bound_flags & 1:
				f.wall_bounce(int(pair[2]))
	p1.sep_prev_x = p1.pos_x
	p2.sep_prev_x = p2.pos_x

static func mate_walls(f: Fighter, stage_half: int) -> void:
	var want := f.pos_x
	f.pos_x = clampi(f.pos_x, -stage_half, stage_half)
	if want != f.pos_x and f.hitstun == -1 and f.stance == "air" and f.bound_flags & 1:
		f.wall_bounce(-signi(want))
	f.sep_prev_x = f.pos_x

func wall_bounce(away: int) -> void:
	var b: Dictionary = data.get("bounds", {}).get("7", {"vec": [250, -2200, 0, 150], "ukemi": 20})
	var v: Array = b["vec"]
	bound_flags = int(b.get("flags", 0))
	bounce_vec = []
	bound_id = 7
	vel_x = int(v[0]) * away * facing
	acc_x = int(v[2]) * away * facing
	vel_y = int(v[1]); acc_y = int(v[3])
	vec_el = 1
	vec_time = int(b.get("gtime", 0))
	air_tech_ok = true
	can_gtech = true
	bound_dir = away * facing
	Fighter.start_shake(WALL_SHAKE, 1)
	sys_events.append({"kind": "se", "bank": 0, "id": WALL_SE, "n": 1, "prob": 0})
	spawn_sys_effect(67, pos_x, pos_y - WALL_FX_Y * UNITS, away)

static func resolve_push(p1: Fighter, p2: Fighter) -> void:
	_push_fighters(p1, p2)
	for refl in [false, true]:
		_push_objects(p1, p1 if refl else p2, refl)
		_push_objects(p2, p2 if refl else p1, refl)

static func _push_objects(own: Fighter, o: Fighter, refl := false) -> void:
	if o.held_by != null or o.hitstun != 0 and o.bound_flags & 8 \
			or o.cur().get("nocol", false) and o.hitstun == 0 and o.blockstun == 0:
		return
	for e in own.effects:
		if e.get("gone", false) or e.get("refl", false) != refl:
			continue
		var frames: Array = own.data["patterns"][e["pat"]]["frames"]
		if int(e["fi"]) >= frames.size() or not frames[e["fi"]].has("push"):
			continue
		var pb: Array = frames[e["fi"]]["push"]
		var fc := int(e["facing"])
		var x1 := (int(pb[0]) if fc > 0 else -int(pb[2])) * UNITS
		var x2 := (int(pb[2]) if fc > 0 else -int(pb[0])) * UNITS
		for i in 5:
			var ex := int(e["x"]); var ey := int(e["y"])
			var c := o.push_box()
			if not (ex + x1 < c[2] and c[0] < ex + x2 and ey + int(pb[1]) * UNITS < c[3] and c[1] < ey + int(pb[3]) * UNITS):
				break
			var overlap := mini(ex + x2 - c[0], c[2] - ex - x1)
			var half := 0 if overlap < UNITS else overlap >> 1
			var dir := -fc
			if ex != o.pos_x: dir = 1 if ex > o.pos_x else -1
			var nx := clampi(ex + dir * (overlap - half), -wall_half, wall_half)
			e["x"] = nx
			if e.get("follow", false): e["dx"] = int(e["dx"]) + nx - ex
			o.pos_x = clampi(o.pos_x - dir * half, -wall_half, wall_half)

static func _push_fighters(p1: Fighter, p2: Fighter) -> void:
	if p1.held_by != null or p2.held_by != null:
		return
	for f in [p1, p2]:
		if f.hitstun != 0 and f.bound_flags & 8:
			return
		if f.cur().get("nocol", false) and f.hitstun == 0 and f.blockstun == 0:
			return
	for pair in [[p1, p2], [p2, p1]]:
		var f: Fighter = pair[0]
		var o: Fighter = pair[1]
		for i in 5:
			var a := f.push_box()
			var c := o.push_box()
			if not (a[0] < c[2] and c[0] < a[2] and a[1] < c[3] and c[1] < a[3]):
				break
			var overlap := mini(a[2] - c[0], c[2] - a[0])
			var half := 0 if overlap < UNITS else overlap >> 1
			var dir := _push_side(f, o)
			f.pos_x = clampi(f.pos_x + dir * (overlap - half), -wall_half, wall_half)
			o.pos_x = clampi(o.pos_x - dir * half, -wall_half, wall_half)

static func _push_side(f: Fighter, o: Fighter) -> int:
	if f.pos_x != o.pos_x:
		return 1 if f.pos_x > o.pos_x else -1
	if f.facing != o.facing:
		return -f.facing
	var to_left: bool = f.pos_x >= wall_half or f.pos_x > -wall_half and f.facing < 0
	return 1 if (o.pos_y <= f.pos_y if to_left else f.pos_y < o.pos_y) else -1

func check_hit(def: Fighter) -> Dictionary:
	var fr := cur()
	if not fr.has("atk") or hitstop > 0:
		return {}
	var atk: Dictionary = fr["atk"]
	if linked_by != null:
		return {}
	if hits_remaining() > 0 and not hit_ids.has(int(atk["id"])) and held_by == null and def.shield_catch(atk, self):
		return atk
	if hits_remaining() <= 0 or hit_ids.has(int(atk["id"])) or def.is_invuln() or (def.held_by != null and def.held_by != self and def.held_by != mate) or held_by != null:
		return {}
	if not def.touchable(atk):
		return {}
	for hb in world_boxes("hit"):
		for hu in def.world_boxes("hurt"):
			if _overlap(hb, hu):
				return atk
	return {}

const GUARD_MISS_BLOCKING := 1 << 12

func touchable(atk: Dictionary) -> bool:
	var g := int(atk["guard"])
	if not g & 0x7F00:
		return true
	if g & GUARD_MISS_BLOCKING and blockstun != 0:
		return false
	if g & 0x100 and stance == "stand" or g & 0x200 and stance == "air" or g & 0x400 and stance == "crouch":
		return false
	var lying := is_lying()
	var stun: bool = hitstun != 0 or blockstun != 0 or lying or waking
	var held: bool = held_by != null and not atk.get("ng", false)
	if g & 0x4000 and (not stun or held):
		return false
	if g & 0x800 and (stun or held):
		return false
	return not (g & 0x2000 and lying)

func check_effect_hit(def: Fighter) -> Array:
	var immune: bool = def.is_invuln() or (def.held_by != null and def.held_by != self and def.held_by != opponent and def.held_by != mate)
	if immune and not def.cur().get("shield", false):
		return []
	for e in effects:
		var fr: Dictionary = data["patterns"][e["pat"]]["frames"][e["fi"]]
		if not fr.has("atk") or e["hitstop"] > 0:
			continue
		if e.get("refl", false) != (def == self) and not int(fr["atk"].get("flags", 0)) & ATF1_HITS_OWN:
			continue
		_effect_hits_sync(e)
		if _effect_hits_remaining(e) <= 0 or e["hit_ids"].has(int(fr["atk"]["id"])):
			continue
		if def.shield_catch(fr["atk"], self, e):
			return [e, fr["atk"]]
		if immune or not def.touchable(fr["atk"]):
			continue
		for hb in _effect_world_boxes(e, "hit"):
			for hu in def.world_boxes("hurt"):
				if _overlap(hb, hu):
					return [e, fr["atk"]]
	return []

func guard_kind(attacker: Fighter, proj: Dictionary = {}) -> int:
	var d := buffer.dir(facing)
	var same: bool = held_by == null and (attacker.facing if proj.is_empty() else int(proj["facing"])) == facing
	if stance == "air":
		return 3 if InputBuffer.is_back(d) or same and InputBuffer.is_fwd(d) or blockstun != 0 else 0
	if d == 1 or d == 3 and same:
		return 2
	if d == 4 or d == 6 and same:
		return 1
	if blockstun != 0:
		return 2 if InputBuffer.is_down(d) else 1
	return 0

func blocks(atk: Dictionary, attacker: Fighter, proj: Dictionary = {}) -> bool:
	if held_by != null or linked_by != null:
		return false
	var can_act: bool = blockstun != 0 or (hitstun == 0 and (cur().get("control", false) or cur().get("air_control", false) \
			or in_proxy_guard()))
	if not can_act:
		return false
	var guard := int(atk["guard"])
	if (guard_mode == 1 or (guard_mode == 2 and guard_window > 0)) and not controlled:
		if stance == "air":
			return guard & 2 != 0
		return guard & 1 != 0 or guard & 4 != 0
	if cur().get("no_guard", false):
		return false
	return guard & int([0, 1, 4, 2][guard_kind(attacker, proj)]) != 0

func is_ex_shield() -> bool:
	var t: Dictionary = EX_SHIELD_TIME.get(int(data.get("moon", 0)), {})
	return not t.is_empty() and shield_hold_t <= int(t.get(stance, 4))

const ATF1_UNSHIELD := 0x2000
const SHIELD_STOP := 14
const SHIELD_STOP_ATK := 18

func shields(atk: Dictionary, attacker: Fighter, proj: Dictionary = {}) -> bool:
	if not cur().get("shield", false) or held_by != null or linked_by != null or hitstun != 0 or blockstun != 0:
		return false
	if int(atk.get("flags", 0)) & ATF1_UNSHIELD or atk.get("ng", false) and int(atk["guard"]) & 7 == 0:
		return false
	if not proj.is_empty() or stance == "air":
		return true
	if attacker.is_attack(attacker.pattern) and attacker.pattern_level(attacker.pattern) == 0:
		return true
	return (stance == "crouch") == (String(attacker.cur().get("stance", attacker.stance)) == "crouch")

func shield_catch(atk: Dictionary, attacker: Fighter, proj: Dictionary = {}) -> bool:
	if not shields(atk, attacker, proj):
		return false
	var mine := world_boxes("det") + world_boxes("hurt").slice(0, 1)
	for h in (attacker.world_boxes("hit") if proj.is_empty() else attacker._effect_world_boxes(proj, "hit")):
		for m in mine:
			if _overlap(h, m):
				return true
	return false
