@abstract
class_name FighterGrabs
extends FighterBase

var ukemi := 0
var ukemi_all := 0
var combo_hits := 0
var dmg_hits := 0
var combo_damage := 0
var combo_prorate := 100
var connected := false
var connected_hit := false
var shielded := false
var otg_hit := false
var contact_side := 0
var hit_by_proj := false
var nx: Dictionary = {}       # {"prio", "kind": cmd / normal / jump / dash / pat, "v"}
var air_neutral := false
var proj_counts: Dictionary = {}
var hits_left := 0
var clash_spent := false
var clashed := false
var touches := 0
var hit_ids: Dictionary = {}
var guard_mode := 0
var dummy_dir := 5
var guard_window := 0
const GUARD_AFTER_HIT := 60
var last_damage := 0

func is_throw_invuln() -> bool:
	return throw_inv_t > 0 or armor_t == ARMOR_FOREVER or int(cur().get("inv", 0)) == 4

func can_grab_target(air: bool) -> bool:
	var o := opponent
	if o == null or o.held_by != null or o.holding != null:
		return false
	if (o.stance == "air") != air or o.blockstun != 0 or o.is_throw_invuln():
		return false
	if o.waking and not air:
		return false
	if air:
		return o.hitstun == 0 or o.hitstun == -1
	return o.hitstun == 0 and o.strike_inv_t <= 0 and not o.cur().get("invuln", false)

func can_throw(air: bool) -> bool:
	if not can_grab_target(air):
		return false
	var o := opponent
	var reach := AIR_THROW_REACH if air else int(data.get("throw_reach", THROW_REACH))
	if o.cur().has("shield_hold") or int(cur().get("inv", 0)) == 3:
		reach += THROW_REACH_BONUS
	var dx := (o.pos_x - pos_x) * facing
	if dx < 0 or dx > reach * UNITS:
		return false
	var dy := o.pos_y - pos_y
	return not air or (dy >= -AIR_THROW_UP * UNITS and dy <= AIR_THROW_DOWN * UNITS)

func link_set(v: Fighter, obj: Dictionary = {}) -> void:
	if link_victim != null or holding != null or v.held_by != null or v.linked_by != null:
		return
	link_victim = v
	link_obj = obj
	link_t = 0
	v.linked_by = self
	v.pos_x -= v.vel_x * v.facing
	v.pos_y = mini(v.pos_y - v.vel_y, 0)
	v.vel_x = 0; v.vel_y = 0; v.acc_x = 0; v.acc_y = 0
	v.hitstun = 0
	v.blockstun = 0

func link_clear() -> void:
	if link_victim != null and link_victim.linked_by == self:
		link_victim.linked_by = null
	link_victim = null
	link_obj = {}

func link_valid() -> bool:
	link_t += 1
	if link_victim == null or link_t > LINK_MAX or hitstun != 0 or blockstun != 0 or held_by != null or ko:
		return false
	if not link_obj.is_empty() and has_ref(effects, link_obj):
		return true
	return not (cur().get("control", false) or cur().get("air_control", false))

func apply_grab(g: Dictionary) -> void:
	var v := mate if mate != null and holding == mate else opponent
	if v == null:
		return
	if v.held_by != self:
		var follow_up: bool = (connected_hit or v.linked_by == self) and v.held_by == null and v.holding == null
		if released_in_pattern and v.linked_by != self or not (follow_up or can_grab_target(v.stance == "air")):
			return
		link_clear()
		v.held_by = self
		v.armor_t = 0   # 0x46FE90
		holding = v
		v.hitstun = 0
		v.blockstun = 0
		v.facing = -facing
		v.vel_x = 0; v.vel_y = 0; v.acc_x = 0; v.acc_y = 0
		v.connected = false
		_hold_start(v)
	elif not grab_obj.is_empty():
		grab_obj = {}
		_hold_start(v)
	elif v == mate:
		v.facing = -facing
	grab = g
	_grab_step(v, g)
	for g2 in fr_grab_more:
		_grab_step(v, g2)
	fr_grab_more = []
	place_held()
	if g.get("release", false):
		release_held(g)

var fr_grab_more: Array = []

func _hold_start(v: Fighter) -> void:
	var b := _hold_base()
	v.hold_rel = Vector2i(v.pos_x - b.x, v.pos_y - b.y)
	v.hold_off = Vector2i.ZERO

func _hold_base() -> Vector3i:
	if not grab_obj.is_empty():
		return Vector3i(int(grab_obj["x"]), int(grab_obj["y"]), int(grab_obj["facing"]))
	return Vector3i(pos_x, pos_y, facing)

func _grab_step(v: Fighter, g: Dictionary) -> void:
	var pat := v.pat_for_seq(int(g["seq"]))
	var ef4 := g.has("flags")
	if v.has_pattern(pat):
		v.set_pattern(pat, clampi(int(g.get("frame", 0)), 0, v.data["patterns"][pat]["frames"].size() - 1))
	v.grab_rot = float(int(g.get("rot", 0)) % 10000) * 0.036
	var b := _hold_base()
	if ef4:
		v.hold_rel += v.hold_off
		v.hold_off = Vector2i.ZERO
		if not int(g["flags"]) & 16:
			v.hold_rel = Vector2i.ZERO
			v.hold_off = Vector2i(int(g["x"]) * b.z * UNITS, int(g["y"]) * UNITS)
			if b.y + v.hold_off.y > 0:
				v.hold_off.y = -b.y
		return
	if g.get("keep", false):
		return
	var raw := Vector2i(int(g["x"]) * b.z * UNITS, int(g["y"]) * UNITS)
	var piv := Vector2i.ZERO
	var part := int(g.get("part", 0))
	v.grab_pivot = Vector2.ZERO
	if part >= 1 and part <= 5:
		var sp = v.cur().get("spec", {}).get(str(part), null)
		if sp != null:
			v.grab_pivot = Vector2(int(sp[0]), int(sp[1]))
			piv = Vector2i(int(sp[0]) * v.facing * UNITS, int(sp[1]) * UNITS)
	if g.get("mover", false):
		var vlog := Vector2i(b.x, b.y) + v.hold_rel
		var nh := vlog + piv - raw
		nh.y = mini(nh.y, 0)
		if grab_obj.is_empty():
			_tp_followers(nh.x - pos_x, nh.y - pos_y)
			pos_x = nh.x; pos_y = nh.y
		else:
			grab_obj["x"] = nh.x; grab_obj["y"] = nh.y
		v.hold_off = vlog - nh
		b = _hold_base()
	else:
		v.hold_off = raw - piv
	v.hold_rel = Vector2i.ZERO
	if not g.get("nofloor", false) and b.y + v.hold_off.y > 0:
		v.hold_off.y = -b.y

func place_held() -> void:
	var v := holding
	if v == null or grab.is_empty():
		return
	var b := _hold_base()
	v.pos_x = b.x + v.hold_rel.x + v.hold_off.x
	v.pos_y = b.y + v.hold_rel.y + v.hold_off.y
	v.stance = "air" if v.pos_y < 0 else "stand"

func logical_x() -> int:
	return pos_x - hold_off.x if held_by != null else pos_x

func release_held(g: Dictionary) -> void:
	var v := holding
	var rf := facing if grab_obj.is_empty() else int(grab_obj["facing"])
	if g.has("rel_xy"):
		var bx := pos_x if grab_obj.is_empty() else int(grab_obj["x"])
		var by := pos_y if grab_obj.is_empty() else int(grab_obj["y"])
		v.pos_x = bx + int(g["rel_xy"][0]) * rf * UNITS
		v.pos_y = by + int(g["rel_xy"][1]) * UNITS
	v.pos_y = 0 if g.get("floor", false) else mini(v.pos_y, 0)
	v.hold_rel = Vector2i.ZERO
	v.hold_off = Vector2i.ZERO
	holding = null
	grab = {}
	grab_obj = {}
	released_in_pattern = true
	v.held_by = null
	v.grab_rot = 0.0
	var raw_b = v.data.get("bounds", {}).get(str(int(g.get("vec", 0))), null)
	if raw_b != null and v.bound_for(int(g.get("vec", 0))).is_empty():
		v.vel_x = 0; v.vel_y = 0; v.acc_x = 0; v.acc_y = 0
		v.hitstun = 0
		v.stance = "air" if v.pos_y < 0 else "stand"
		v.combo_hits = maxi(v.combo_hits, 1) if v != self and v != mate else 0
		if v == mate:
			v.set_pattern(v.pat_for_seq(int(g.get("pose", g.get("seq", 0)))))
		if v == self:
			enter_frame(frame_idx)
		return
	var bound := v.bound_for(int(g.get("vec", 0)))
	if bound.is_empty():
		bound = v.bound_for(57)
	var vec: Array = bound.get("vec", [0, 0, 0, 0])
	var wdir := rf * (-1 if g.get("reverse", false) else 1)
	if v.pos_y < 0 or int(vec[1]) < 0 or bound.get("air", false):
		var hp := ""
		var pose := int(g.get("pose", 350 if g.has("flags") else g.get("seq", 350)))
		if pose != 350 and v.data.get("seq_map", {}).has(str(pose)):
			hp = v.pat_for_seq(pose)
		if not v.has_pattern(hp):
			hp = String(bound.get("hit_pat", ""))
		if not v.has_pattern(hp):
			hp = "hit_air"
		v.set_pattern(hp)
	v.vel_x = int(vec[0]) * wdir * v.facing
	v.acc_x = int(vec[2]) * wdir * v.facing
	v.vel_y = int(vec[1])
	v.acc_y = int(vec[3])
	v.vec_el = 0 if v.tick_count < tick_count else 1
	v.vec_time = int(bound.get("gtime", 0))
	v.hit_by_proj = false
	var airborne: bool = v.pos_y < 0 or int(vec[1]) < 0 or bound.get("air", false)
	if airborne:
		v.stance = "air"
		if v.pos_y == 0:
			v.pos_y = -1
		v.hitstun = -1
		v.ukemi = 9999 if int(g.get("untech", 0)) == 0 else int(g["untech"])
		v.ukemi_all = v.ukemi
		v.air_tech_ok = true
		v.can_gtech = not g.get("hard", false)
	else:
		v.stance = "stand"
		v.pos_y = 0
		v.hitstun = maxi(int(bound.get("time", 20)), 1)
	v.bound_flags = int(bound.get("flags", 0))
	v.bounce_vec = bound.get("bounce", [])
	v.bounce_seq = int(bound.get("bounce_seq", -1))
	v.bound_dir = rf * v.facing
	v.combo_hits = maxi(v.combo_hits, 1) if v != self else 0

func bound_for(id: int) -> Dictionary:
	var b: Dictionary = data.get("bounds", {})
	var r: Dictionary = b.get(str(id), b.get(str(id % 100), {}) if id >= 100 else {})
	if not r.is_empty() and int(r.get("time", 0)) == 0 and String(r.get("hit_pat", "")) == "" \
			and (r.get("vec", []) as Array).all(func(x): return int(x) == 0):
		return {}
	return r

func _orphan_hold() -> void:
	if holding == null or not grab_obj.get("gone", false):
		return
	if hitstun == 0 and blockstun == 0 and held_by == null and not cur().get("control", false) and not cur().get("air_control", false):
		return
	var v := holding
	var air := v.pos_y < 0
	drop_held()
	if air:
		v.set_pattern("hit_air")
		v.ukemi = 9999
		v.ukemi_all = 9999

func _hold_passes(name: String, frame: int) -> bool:
	var frs: Array = data["patterns"].get(name, {}).get("frames", [])
	if frame >= frs.size():
		return false
	for c in frs[frame].get("spawn", []):
		var of: Array = data["patterns"].get(String(c["pat"]), {}).get("frames", [])
		if not of.is_empty() and of[0].has("grab") and not of[0]["grab"].get("release", false):
			return true
	return false

func drop_held() -> void:
	var v := holding
	holding = null
	grab = {}
	grab_obj = {}
	if v == null:
		return
	v.held_by = null
	v.grab_rot = 0.0
	v.combo_end()
	if v.pos_y < 0:
		v.stance = "air"
		v.vel_y = 0
		v.acc_y = 150
		v.hitstun = -1
		v.ukemi = 0
		v.ukemi_all = 0
		v.air_tech_ok = true
	else:
		v.set_pattern("stand")

func _combo_corr(val: int, mode: int) -> void:
	var v := opponent
	if v == null:
		return
	var cur_corr := v.combo_prorate if v.dmg_hits > 0 else 100
	match mode:
		0: cur_corr = mini(cur_corr, val)
		1: cur_corr = cur_corr * val / 100
		2: cur_corr -= val
	v.combo_prorate = maxi(cur_corr, 1)

func throw_damage(t: Dictionary) -> void:
	var v := holding if holding != null else opponent
	if v == null:
		return
	var dmg := int(t["dmg"])
	var red := int(int(t.get("red", 0)) * vs_damage())
	if t.get("scale", false):
		var st := String(v.cur().get("stance", "stand"))
		var corr := mini(v.combo_prorate, reverse_cap())
		red = v.scaled_damage(red, self, v.dmg_hits + 1, corr, st == "air", st, false)
		dmg = v.scaled_damage(dmg, self, v.dmg_hits + 1, corr, st == "air", st, false)
	if v.hp - dmg < 0:
		if not v.lethal:
			v.lethal_char = int(data.get("char_id", -1))
			v.lethal_seq = seq_of(pattern if grab_obj.is_empty() else String(grab_obj["pat"]))
		v.lethal = true
	v.hp = maxi(v.hp - dmg, 0)
	v.lose_red(red)
	v.last_damage = dmg
	v.combo_hits += 1
	v.combo_damage = dmg if v.combo_hits == 1 else v.combo_damage + dmg
	v.hud_damage += dmg
	if t.get("count", true):
		v.dmg_hits += 1
		v.hud_hits += 1
	connected = true
	connected_hit = true
	if t.has("snd"):
		sys_events.append({"kind": "se", "bank": 0, "id": int(t["snd"]), "n": 1, "prob": 0})
