@abstract
class_name FighterReaction
extends FighterDamage

class Hit extends RefCounted:
	var atk: Dictionary
	var attacker: Fighter
	var proj: Dictionary
	var by_obj := false
	var flags := 0                # ATF1
	func is_projectile() -> bool:
		return attacker.data["patterns"].get(proj["pat"] if by_obj else attacker.pattern, {}).get("proj", false)
	var side := 0
	var counter := 0
	var techable := false
	var was_air := false
	var lying := false
	var stance := ""
	var blocked := false
	var crouch_block := false
	var crushed := false
	var bid := 0
	var bound: Dictionary
	var vec: Array
	var dir := 1
	var rev := false
	var nox := false
	var otg_vec := false
	var armored := false
	var no_react := false

	func _init(a: Dictionary, by: Fighter, p: Dictionary) -> void:
		atk = a; attacker = by; proj = p
		by_obj = not p.is_empty()
		flags = int(a.get("flags", 0))

	func has(bit: int) -> bool:
		return flags & bit != 0

func take_hit(atk: Dictionary, attacker: Fighter, proj: Dictionary = {}) -> bool:
	var was_lethal := lethal
	var from_seq := attacker.seq_of(attacker.pattern if proj.is_empty() else String(proj["pat"]))
	if int(attacker.cur().get("prio", 0)) != 2:
		set_draw_prio(2)
	var r := _take_hit(Hit.new(atk, attacker, proj))
	if lethal and not was_lethal:
		lethal_seq = from_seq
		lethal_char = int(attacker.data.get("char_id", -1))
	return r

func _take_hit(h: Hit) -> bool:
	h.side = side_bit(String(cur().get("stance", "stand")))
	hit_by_proj = h.by_obj and not h.proj.get("with_owner", false)
	h.counter = counter_state
	counter_hit = false
	h.techable = hitstun == -1 and stance == "air" and ukemi == 0 and air_tech_ok and combo_hits > 0 and not ko
	if cur().has("clash_ok") and held_by == null and not h.atk.get("ng", false):
		_hit_clash(h)
		return false
	if shield_catch(h.atk, h.attacker, h.proj):
		_hit_shield(h)
		return false
	if h.atk.get("ng", false):
		return _hit_check_obj(h) if h.by_obj else _hit_check_body(h)
	if linked_by != null:
		linked_by.link_clear()
	var holder := _hit_holder(h)
	if holder != null:
		_hit_held(h, holder)
		return true
	_hit_prepare(h)
	_hit_vector(h)
	_hit_stop(h)
	if h.blocked:
		_hit_blocked(h)
	else:
		_hit_landed(h)
	_hit_launch(h)
	if not h.blocked and h.bid == OTG_BOUND:
		if h.by_obj:
			if not h.proj.get("connected_hit", false):
				h.proj["otg_hit"] = true
		elif not h.attacker.connected_hit:
			h.attacker.otg_hit = true
	_mark_touch(h, not h.blocked)
	jitter = CRUSH_TIME if h.crushed and crush_t > 0 else mini(hitstop, JITTER_MAX)
	if h.armored and hitstun == 0:
		combo_end()
	return not h.blocked


func _mark_touch(h: Hit, landed: bool, count := true, shielded := false) -> void:
	var id := int(h.atk["id"])
	if not h.by_obj:
		h.attacker.hit_ids[id] = true
		h.attacker.connected = true
		h.attacker.contact_side |= h.side
		h.attacker.shielded = h.attacker.shielded or shielded
		h.attacker.connected_hit = h.attacker.connected_hit or landed
		if count:
			h.attacker.touches += 1
		return
	var p := h.proj
	p["hit_ids"][id] = true
	p["connected"] = true
	p["contact_side"] = int(p.get("contact_side", 0)) | h.side
	if shielded:
		p["shielded"] = true
	else:
		p["connected_hit"] = p.get("connected_hit", false) or landed
	if count:
		p["touches"] = int(p.get("touches", 0)) + 1

func _stop_attacker(h: Hit, n: int) -> void:
	if h.has(ATF1_NO_SELF_STOP):
		return
	if h.by_obj:
		Fighter.obj_stop(h.attacker, h.proj, n)
	else:
		h.attacker.hitstop = n

func _hit_sound(h: Hit) -> void:
	if h.atk.has("snd"):
		sys_events.append({"kind": "se", "bank": 0, "id": int(h.atk["snd"]), "n": 1, "prob": 0})

func _hit_break(h: Hit) -> void:
	if int(h.atk.get("break_t", 0)) > 0:
		circuit_break(int(h.atk["break_t"]), h.flags, hit_point(h.attacker, h.proj))


func _hit_clash(h: Hit) -> void:
	hitstop = scaled_hitstop(int(h.atk["hitstop"])) + CLASH_HITSTOP_ADD
	if h.by_obj:
		Fighter.obj_stop(h.attacker, h.proj, hitstop)
		h.proj["hit_ids"][int(h.atk["id"])] = true
	else:
		h.attacker.hitstop = hitstop
		h.attacker.hit_ids[int(h.atk["id"])] = true
	strike_inv_t = hitstop + SHIELD_STRIKE_INV
	add_meter(CLASH_METER)
	var mine := world_boxes("clash")
	var theirs := h.attacker._effect_world_boxes(h.proj, "hit") if h.by_obj else h.attacker.world_boxes("hit")
	var at := hit_point(h.attacker, h.proj)
	for x in mine:
		for y in theirs:
			if _overlap(x, y):
				at = _rect_point([maxi(x[0], y[0]), maxi(x[1], y[1]), mini(x[2], y[2]), mini(x[3], y[3])], tick_count)
	spawn_sys_effect(CLASH_FX, at.x, at.y)
	enter_frame(int(cur()["clash_ok"]))

func _hit_shield(h: Hit) -> void:
	var again: bool = hitstop > 12 and (shield_cancel or sc_pending)
	var cp := Vector2i(pos_x + shield_palm.x * facing * UNITS, pos_y + shield_palm.y * UNITS)
	var ex := is_ex_shield()
	if not again:
		spawn_sys_effect((SHIELD_EX_FX if ex and not is_full() else SHIELD_HIT_FX)[clampi(int(data.get("moon", 0)), 0, 2)], cp.x, cp.y)
	hud_msgs.append(HUD_EX_SHIELD if ex and not is_full() else HUD_SHIELD)
	hitstop = SHIELD_STOP
	if not h.by_obj and stance == "stand" and String(h.attacker.cur().get("stance", h.attacker.stance)) == "crouch":
		reverse_pen = REVERSE_MAX
		reverse_pen_t = maxi(reverse_pen_t, 90)
	_stop_attacker(h, SHIELD_STOP_ATK)
	_mark_touch(h, false, true, true)
	strike_inv_t = SHIELD_STOP_ATK
	add_meter(SHIELD_METER)
	if ex and circuit == CIRCUIT_BLOOD_HEAT and cur().get("shield_la", false) and has_pattern(data.get("last_arc", "")):
		la_pending = true
		set_last_arc_penalty()
		return
	var ok := int(cur().get("shield_ok", -1))
	if is_half() and not h.is_projectile() and data.get("shield", {}).values().has(pattern):
		sc_pending = true
	elif ok >= 0:
		shield_next = ok
	shield_cancel = true
	shield_ex = ex and not is_full()
	shield_count += 1

func _hit_check_obj(h: Hit) -> bool:
	if blocks({"guard": int(h.atk["guard"])}, h.attacker, h.proj):
		return false
	_mark_touch(h, true, false)
	circuit_pause = HITGRAB_PAUSE
	h.attacker.link_set(self, h.proj)
	vel_x = 0; vel_y = 0; acc_x = 0; acc_y = 0
	_hit_sound(h)
	return true

func _hit_check_body(h: Hit) -> bool:
	if int(h.atk["guard"]) & GUARD_MISS_BLOCKING and (blockstun != 0 or blocks({"guard": 7}, h.attacker)):
		return false
	_hit_sound(h)
	_mark_touch(h, true, false)
	if int(h.atk.get("dmg", 0)) > 0:
		apply_hit_damage(h.atk, stance == "air" or pos_y < 0, h.attacker)
	elif not h.has(ATF1_NO_COMBO_COUNT):
		dmg_hits += 1
		hud_hits += 1
		combo_hits = maxi(combo_hits, 1)
	h.attacker.link_set(self)
	circuit_pause = HITGRAB_PAUSE
	vel_x = 0; vel_y = 0; acc_x = 0; acc_y = 0
	return true

func _hit_holder(h: Hit) -> Fighter:
	var holder := held_by if held_by != null and (held_by == h.attacker or held_by == h.attacker.mate) else null
	if holder == null or h.by_obj:
		return holder
	var fr := holder.cur()
	return holder if fr.has("grab") and not fr["grab"].get("release", false) else null

func _hit_held(h: Hit, holder: Fighter) -> void:
	hitstop = scaled_hitstop(int(h.atk["hitstop"]))
	_stop_attacker(h, hitstop)
	apply_hit_damage(h.atk, String(cur().get("stance", "stand")) == "air", h.attacker)
	air_tech_ok = false; can_gtech = false
	if h.by_obj and is_same(h.proj, holder.grab_obj):
		var hpat := String(bound_for(int(h.atk["hv"][1 if stance == "air" else 0])).get("hit_pat", ""))
		if has_pattern(hpat):
			set_pattern(hpat)
	_hit_break(h)
	Fighter.meter_contact(h.atk, h.attacker, self, false, h.by_obj)
	_hit_sound(h)
	spawn_hit_spark(h.atk, h.attacker, h.proj)
	add_effect(h.atk)
	_mark_touch(h, true, h.by_obj)


func _hit_prepare(h: Hit) -> void:
	h.was_air = stance == "air" or pos_y < 0
	if held_by != null:
		h.was_air = String(cur().get("stance", "stand")) == "air"
		held_by.holding = null
		held_by.grab = {}
		held_by = null
		grab_rot = 0.0
	h.lying = is_lying() and not h.was_air
	h.stance = stance
	h.blocked = blocks(h.atk, h.attacker, h.proj)
	critical = false
	h.crouch_block = h.blocked and stance != "air" and (InputBuffer.is_down(buffer.dir(facing)) \
			or (guard_mode != 0 and not controlled and int(h.atk["guard"]) & 1 == 0))
	if stance != "air" and cur().get("control", false) and side_facing() != facing \
			and not (h.blocked and pattern in ["stand", "crouch"]):
		facing = -facing
		vel_x = -vel_x; acc_x = -acc_x

func _hit_vector(h: Hit) -> void:
	var idx := 1 if stance == "air" else (2 if (stance == "crouch" or h.crouch_block) else 0)
	var vec_ids: Array = h.atk["gv"] if h.blocked else h.atk["hv"]
	var bid := int(vec_ids[idx])
	if not h.blocked and (h.lying or hitstun != 0 and bound_id == OTG_BOUND):
		bid = int(h.atk["hv"][1]) if h.has(ATF1_DOWN_VEC) else OTG_BOUND
		if h.lying and h.has(ATF1_DOWN_VEC):
			combo_meter = OTG_METER
	if h.has(ATF1_NO_SPARK):
		spark_lock = true
	stun_el = 0
	h.otg_vec = not h.blocked and bid == OTG_BOUND
	if not h.blocked and (h.lying or h.otg_vec):
		h.stance = "otg"
	h.rev = (bid >> 8) & 1 == 1
	h.nox = (bid >> 9) & 1 == 1
	h.bid = bid & 0xFF
	h.bound = bound_for(h.bid)
	if h.bound.is_empty():
		h.bound = {"vec": [980, 0, -70, 0], "hit_pat": "", "guard_pat": "", "time": 14, "ukemi": 0}
	h.vec = h.bound["vec"]
	h.armored = armor_t > 0 and not h.blocked
	h.no_react = h.armored or not h.blocked and h.bid == NO_REACT_BOUND
	h.dir = (int(h.proj["facing"]) if h.by_obj else h.attacker.facing) * facing
	if h.rev:
		h.dir = -h.dir

func _hit_stop(h: Hit) -> void:
	hitstop = scaled_hitstop(int(h.atk["hitstop"]))
	_stop_attacker(h, hitstop)
	if not h.by_obj and h.has(ATF1_LAUNCH):
		h.attacker.launch_hj = true
	if not h.blocked and h.has(ATF1_SCREEN_SHAKE):
		Fighter.start_shake(int(h.atk["hitstop"]), 0)
	if h.otg_vec and hitstop > 0:
		hitstop -= 1
	elif not h.blocked and h.was_air:
		hitstop += AIR_HIT_HITSTOP

func _hit_blocked(h: Hit) -> void:
	guard_window = GUARD_AFTER_HIT
	var ex := is_ex_guard()
	ex_guarded = ex
	var st: String = "air" if stance == "air" else String(cur().get("stance", stance))
	_block_chip(h, ex, st)
	var si := 1 if st == "air" else (2 if st == "crouch" else 0)
	h.crushed = guard_damage(int(h.atk.get("guard_dmg", 0)), ex, si) and not ex
	guard_count += 1
	Fighter.meter_contact(h.atk, h.attacker, self, true, h.by_obj)
	_block_fx(h, ex)
	_block_pose(h, ex)

func _block_chip(h: Hit, ex: bool, st: String) -> void:
	var red := int(h.atk.get("red", 0))
	var chip := int(h.atk["dmg"]) / 8 if h.has(ATF1_GUARD_CHIP) else 0
	var chip_red := red / 8 if not h.has(ATF1_GUARD_CHIP) and red >= 10 else 0
	if ex:
		chip /= 2; chip_red /= 2
		h.attacker.exg_meter_t = EXG_METER_TIME
	chip = scaled_damage(chip, h.attacker, 1, 100, stance == "air", st, false)
	chip_red = int(scaled_damage(chip_red, h.attacker, 1, 100, stance == "air", st, false) * BLOCK_RED_RATE)
	if chip > 0:
		hp = maxi(hp - chip, 0)
		last_damage = chip
	lose_red(chip_red)

func _block_fx(h: Hit, ex: bool) -> void:
	var gp := guard_point(h.attacker, h.proj)
	var gdir := -int(h.proj["facing"]) if h.by_obj else signi(h.attacker.pos_x - pos_x)
	if ex:
		hud_msgs.append(HUD_EX_GUARD)
		spawn_sys_effect(EXG_FX, gp.x, gp.y, gdir)
	elif not h.crushed:
		spawn_sys_effect(GUARD_FX_LOW if guard_low() else GUARD_FX, gp.x, gp.y, gdir, GUARD_FX_SCALE)
	if not h.crushed:
		sys_events.append({"kind": "se", "bank": 0, "id": GUARD_SE, "n": 1, "prob": 0})

func _block_pose(h: Hit, ex: bool) -> void:
	var pat: String = h.bound.get("guard_pat", "")
	if pat == "" or not has_pattern(pat):
		pat = "guard_air" if stance == "air" else ("guard_crouch" if h.crouch_block else "guard_stand")
	var gt := int(h.bound.get("gtime", h.bound["time"]))
	blockstun = maxi((gt if gt > 0 else 14) - STUN_ADJUST, 1)
	if ex:
		blockstun = maxi(blockstun - 2, 1)
		exg_state = 0; exg_t = 0
	hitstun = 0
	if stance != "air" and h.crouch_block:
		stance = "crouch"
	if h.crushed:
		guard_crush(h.attacker, h.proj)
		return
	if has_pattern(pat):
		set_pattern(pat, 0 if stance == "air" else guard_hold_frame(pat))
	else:
		set_pattern("stand")
	if stance != "air":
		stance = "crouch" if h.crouch_block else "stand"

func _hit_landed(h: Hit) -> void:
	var airborne := _land_pose(h)
	_land_tech(h)
	if h.counter != 0:
		_land_counter(h)
	if h.techable and not h.armored:
		combo_invalid = true
	if h.armored:
		armor_flash = ARMOR_FLASH
	h.attacker.exg_meter_t = 0
	if airborne:
		stance = "air"
		if pos_y == 0:
			pos_y = -1
	_hit_sound(h)
	spawn_hit_spark(h.atk, h.attacker, h.proj)
	add_effect(h.atk)
	_land_damage(h)

func _land_pose(h: Hit) -> bool:
	var bound := h.bound
	var pat: String = bound.get("hit_pat", "")
	var airborne: bool = bound.get("air", false) or int(h.vec[1]) != 0 or stance == "air"
	if airborne:
		if not (KNOCK_PATS.has(pat) and has_pattern(pat)):
			pat = "hit_air"
	elif pat == "" or not has_pattern(pat):
		pat = "hit_crouch" if stance == "crouch" else "hit_body"
	if not has_pattern(pat):
		pat = "stand"
	guard_stop = 0
	if h.no_react:
		return false
	var t := int(bound["time"])
	if t <= 0 and not airborne:
		t = (absi(int(h.vec[0]) / int(h.vec[2])) if int(h.vec[2]) != 0 else 20) + STUN_ADJUST
	hitstun = -1 if airborne or t < 0 else maxi(t - STUN_ADJUST, 1)
	bound_flags = int(bound.get("flags", 0))
	bounce_vec = bound.get("bounce", [])
	bounce_seq = int(bound.get("bounce_seq", -1))
	bound_dir = -h.dir if h.rev else h.dir
	bound_id = h.bid
	blockstun = 0
	set_pattern(pat)
	if not airborne:
		stance = "crouch" if pat == "hit_crouch" else "stand"
	return airborne

func _land_tech(h: Hit) -> void:
	ukemi = int(h.atk.get("untech", h.bound.get("ukemi", 0)))
	if not h.has(ATF1_DOWN_VEC):
		ukemi = decayed_untech(ukemi)
	ukemi_all = ukemi
	if h.has(ATF1_UNTECH_PEN):
		untech_pen += 1
	air_tech_ok = not h.has(ATF1_NO_TECH) and h.counter == 0
	can_gtech = not (h.has(ATF1_NO_GTECH) and h.bid != OTG_BOUND)
	gtech_t = 0
	gtech_pending = -1

func _land_counter(h: Hit) -> void:
	hitstop = hitstop * 2 + (4 if h.counter == 2 else 2)
	if h.armored:
		return
	counter_hit = true
	h.attacker.hud_msgs.append(HUD_COUNTER)

func _land_damage(h: Hit) -> void:
	launch_grav = grav
	apply_hit_damage(h.atk, h.was_air, h.attacker, h.stance)
	if h.has(ATF1_DOWN_VEC):
		launch_grav = 0.0
	if critical:
		var cp := hit_point(h.attacker, h.proj)
		spawn_sys_effect(CRIT_FX, cp.x, cp.y)
		h.attacker.hud_msgs.append(HUD_CRITICAL)
	_hit_break(h)
	if is_half() and circuit == CIRCUIT_HEAT:
		auto_spark = true
	Fighter.meter_contact(h.atk, h.attacker, self, false, h.by_obj)

func _hit_launch(h: Hit) -> void:
	has_max_vx = false
	if h.crushed or h.no_react:
		return
	vel_x = h.dir if h.nox else int(h.vec[0]) * h.dir
	acc_x = 0 if h.nox else int(h.vec[2]) * h.dir
	vel_y = int(h.vec[1]) if not h.blocked or stance == "air" else 0
	if not h.blocked and vel_y < 0 and launch_grav > 0.0:
		vel_y = int(float(vel_y) * maxf(_f32(1.0 - launch_grav), 0.0))
	acc_y = int(h.vec[3]) if vel_y != 0 or stance == "air" else 0
	vec_el = 1
	vec_time = int(h.bound.get("gtime", 0))
