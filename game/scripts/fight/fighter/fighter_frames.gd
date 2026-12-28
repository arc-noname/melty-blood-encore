@abstract
class_name FighterFrames
extends FighterObjects

func set_pattern(name: String, frame := 0) -> void:
	if _macro_cancel:
		_macro_cancel = false
		cancel_turn(name)
	if ko and (KNOCK_PATS.has(pattern) or name in ["wakeup", "s32"]) and name != pattern and stance != "air" and hitstun == 0:
		frame_time = -1000000
		return
	nx = {}
	bgm_off = false
	launch_hj = false
	sine_x = []; sine_y = []
	pat_serial += 1
	if is_attack(name) or name.begins_with("s"):
		chain_used[name] = true
	else:
		chain_used.clear()
	if holding != null and name != pattern and grab_obj.is_empty() and not _hold_passes(name, frame):
		drop_held()
	if (KNOCK_PATS.has(pattern) and name != pattern and stance != "air" or name in ["wakeup", "s32"]) and hitstun == 0 and blockstun == 0 and held_by == null:
		combo_end()
	if name == "stand" or name == "crouch":
		air_count = 0
		guard_count = 0
	ghost = []
	print_mode = -1
	pt_moved = true
	has_max_vx = false
	reverse_beat(pattern, name)
	counter_state = 0
	pattern = name
	pattern_time = 0
	_entered_by_input = true
	loop_counter = 0
	connected = false
	connected_hit = false
	shielded = false
	otg_hit = false
	contact_side = 0
	touches = 0
	released_in_pattern = false
	landed_in_pattern = false
	landed_lf = -1
	shield_cancel = false
	shield_ex = false
	shield_next = -1
	shield_hold_t = 0
	charge_t = 0
	hit_ids.clear()
	hits_left = 0
	clash_spent = false
	clashed = false
	_new_pattern = true
	enter_frame(frame)
	_new_pattern = false

func set_draw_prio(p: int) -> void:
	if p == 1:
		if opponent != null and opponent.draw_layer >= draw_layer:
			opponent.draw_layer = maxi(EffectView.FIGHTER_LAYER_MIN, opponent.draw_layer - 4)
		draw_layer = EffectView.FIGHTER_LAYER_MAX
	elif p == 2:
		if opponent != null and opponent.draw_layer <= draw_layer:
			opponent.draw_layer = mini(EffectView.FIGHTER_LAYER_MAX, opponent.draw_layer + 4)
		draw_layer = EffectView.FIGHTER_LAYER_MIN

func enter_frame(i: int) -> void:
	frame_idx = clampi(i, 0, frames().size() - 1)
	if frames()[frame_idx].has("hits_set"):
		hits_left = int(frames()[frame_idx]["hits_set"])
		hit_ids.clear()
		clash_spent = false
		clashed = false
	frame_time = 0 if _advancing and not (_in_cond and _new_pattern) else -1
	var fr := cur()
	_slide_enter(int(fr.get("slide", 0)))
	set_draw_prio(int(fr.get("prio", 0)))
	if pattern != String(data.get("circuit", {}).get("charge", "")):
		charge_aura = false
	elif fr.has("charge_fx") and not charge_aura:
		charge_aura = true
		spawn_sys_effect(CHARGE_FX, pos_x, pos_y)
	if fr.has("gq"):
		add_gq(GQ_VALUE.get(int(fr["gq"]), 0) / 10000.0)   # EF 6 no 24
	if fr.has("ch"):
		counter_state = 0 if int(fr["ch"]) == 3 else int(fr["ch"])
	if fr.has("loop_count"):
		loop_counter = int(fr["loop_count"])
	if waking and held_by == null and hitstun == 0 and (fr.get("control", false) or fr.get("air_control", false)):
		waking = false
		throw_inv_t = maxi(throw_inv_t, THROW_INV_AFTER_HIT)
		strike_inv_t = maxi(strike_inv_t, 1)
	if hitstun != 0 or blockstun != 0:
		return
	if held_by != null:
		return
	if fr.has("stance"):
		if not (stance == "air" and fr["stance"] != "air" and pos_y < GROUND_Y and air_from_vec):
			stance = fr["stance"]
			air_from_vec = false
	if fr.has("vec"):
		apply_vec(fr["vec"])
	for tu in fr.get("turn", []):
		if not tu.get("after_tp", false):
			apply_turn(tu)
	if fr.has("vsave"):
		apply_vsave(fr["vsave"])
	var grab_early: bool = fr.has("grab") and (fr["grab"].get("mover", false) or fr["grab"].get("first", false))
	if grab_early:
		fr_grab_more = fr.get("grab_more", [])
		apply_grab(fr["grab"])
	_frame_tp(fr, {})
	for tu in fr.get("turn", []):
		if tu.get("after_tp", false):
			apply_turn(tu)
	_camera_cmds(fr)
	if fr.has("out_of_play"):
		out_of_play = int(fr["out_of_play"])
	if fr.has("break_now"):   # EF 6 no 114 (0x45D700 case 0x72)
		var bt: Fighter = self if fr["break_now"]["own"] else opponent
		if bt != null:
			bt.circuit_break(int(fr["break_now"]["t"]), 0, Vector2i.MAX, fr["break_now"].get("bare", false))
	if fr.has("circuit_set"):
		var cs: Array = fr["circuit_set"]
		start_circuit(int(cs[0]), int(cs[1]), int(cs[2]))
		heat_total = maxi(int(cs[1]), 1)
		meter = 0
	if fr.has("circuit_on") and circuit_pending:
		activate_circuit()
	if fr.has("gauge"):
		apply_gauge(fr["gauge"])
	if fr.has("glow"):
		glow_t = 0
		glow_len = maxi(int(fr["glow"][1]), GLOW_WHITE + 1)
	if fr.has("added"):
		for o in [self] + others():
			o.added_fx = int(fr["added"][0]); o.added_t = int(fr["added"][1])
	if fr.has("trail"):
		var gh: Array = fr["trail"]
		if int(gh[0]) == 255:
			ghost = []
		else:
			if ghost.is_empty() or int(ghost[0]) != int(gh[0]):
				trail.clear()
			ghost = [int(gh[0]), int(gh[1]), int(gh[2])]
	if fr.has("prints"):
		print_mode = -1 if int(fr["prints"]) == 255 else int(fr["prints"])
	if fr.has("inv_t"):
		strike_inv_t = maxi(strike_inv_t, int(fr["inv_t"][0]))
		throw_inv_t = maxi(throw_inv_t, int(fr["inv_t"][1]))
	if fr.has("armor"):
		armor_t = int(fr["armor"])
	_var_set(fr)
	for o in fr.get("order", []):
		Pair.order(self, o)
	if fr.has("air_count"):
		air_count = maxi(air_count + int(fr["air_count"]), 0)
	for e in fr.get("spawn", []):
		spawn_effect(e)
	if fr.get("intro_done", false):
		intro_done = true
	if fr.get("pose_done", false):
		pose_done = true
	var td: Dictionary = fr.get("throw_dmg", {})
	if td.get("first", false):
		throw_damage(td)
	if fr.has("grab") and not grab_early:
		fr_grab_more = fr.get("grab_more", [])
		apply_grab(fr["grab"])
	if fr.has("flip_victim") and holding != null:
		holding.facing = -holding.facing
	if not td.is_empty() and not td.get("first", false):
		throw_damage(td)
	if fr.has("corr"):
		_combo_corr(int(fr["corr"][0]), int(fr["corr"][1]))
	if fr.has("bgm"):
		bgm_off = not fr["bgm"]   # EF 6 no 15
	if fr.has("stop_all"):
		freeze = int(fr["stop_all"]) - 1
		for o in others():
			o.freeze = freeze
	if fr.has("shield_fx"):
		var has_se := false
		for e in fr.get("sound", []):
			has_se = has_se or (int(e["bank"]) == 0 and int(e["id"]) == SHIELD_SE)
		if not has_se:
			sys_events.append({"kind": "se", "bank": 0, "id": SHIELD_SE, "n": 1, "prob": 0})
		flash_t = SHIELD_FLASH_T
	for e in fr.get("sysfx", []):
		var sx := pos_x + int(e["x"]) * facing * UNITS
		var sy := pos_y + int(e["y"]) * UNITS
		spawn_sys_effect(int(e["n"]), sx, sy)
		if int(e["n"]) == SPARK_FX and has_pattern(SPARK_HIT):
			spawn_effect({"pat": SPARK_HIT, "x": int(e["x"]), "y": int(e["y"]), "follow": false})
			effects[-1]["ft"] = -1
		if int(e["n"]) == 31:
			shield_palm = Vector2i(int(e["x"]), int(e["y"]))
			spawn_trace_fx("shield", sx, sy, facing)
	_frame_sounds(fr.get("sound", []))
	if fr.has("pay"):
		pay_meter()
	if fr.has("superflash"):
		var sf: Dictionary = fr["superflash"]
		if not sf.get("bare", false):
			spawn_trace_fx("exflash", 0, -EX_FLASH_Y * UNITS, facing, true)
		if int(sf["len"]) > 0:
			for o in others():
				o.freeze = int(sf["len"]) - 1
		if sf["self"]:
			freeze = int(sf["len"]) - 1
		sys_events.append({"kind": "se", "bank": 0, "id": SUPERFLASH_SE, "n": 1, "prob": 0})
		if sf.has("cutin") and typeof(sf["cutin"]) != TYPE_BOOL:
			sys_events.append({"kind": "cutin", "img": char_dir + "cutin/%02d.png" % int(sf["cutin"]), "dir": facing})
	if fr.has("portrait"):
		sys_events.append({"kind": "cutin", "img": char_dir + "cutin/%02d.png" % int(fr["portrait"]), "dir": facing, "bare": true})
	if fr.has("bite_fx"):
		_bite_fx(fr["bite_fx"], pos_x, pos_y, facing)
	if fr.has("cut_fx"):
		spawn_trace_fx("slash", pos_x + int(fr["cut_fx"][0]) * facing * UNITS, pos_y + int(fr["cut_fx"][1]) * UNITS, facing)
	if fr.has("dust"):
		_dust(fr["dust"], pos_x, pos_y, facing)
	for fd in fr.get("fade", []):
		sys_events.append(fd.merged({"kind": "fade"}))
	if fr.has("screen"):
		var sc: Dictionary = fr["screen"]
		Fighter.start_shake(int(sc["shake"]), 0)
		if int(sc["bg"]) >= 0:
			sys_events.append({"kind": "screen", "bg": int(sc["bg"]), "len": int(sc["len"])})
	if fr.has("slow"):
		for f in [self] + others():
			f.slow_left = int(fr["slow"]); f.slow_phase = 0

func apply_vec(v: Dictionary) -> void:
	sine_x = sine_of(v, "x", facing, sine_x)
	sine_y = sine_of(v, "y", 1, sine_y)
	match v.get("xm", ""):
		"set":
			vel_x = int(v.get("x", 0)); acc_x = int(v.get("ax", 0))
		"add":
			vel_x += int(v.get("x", 0)); acc_x = int(v.get("ax", acc_x))
	match v.get("ym", ""):
		"set":
			vel_y = int(v.get("y", 0)); acc_y = int(v.get("ay", 0))
		"add":
			vel_y += int(v.get("y", 0)); acc_y = int(v.get("ay", acc_y))
	if not v.has("xm") and v.has("ax"): acc_x = int(v["ax"])
	if not v.has("ym") and v.has("ay"): acc_y = int(v["ay"])
	if v.has("xm"):
		has_max_vx = v.has("max_x")
		max_vx = int(v.get("max_x", 0))

func advance_animation() -> void:
	_advancing = true
	_advance_animation()
	_advancing = false

func _advance_animation() -> void:
	frame_time += 1
	pattern_time += 1
	pt_moved = true
	var fr := cur()
	if frame_time < int(fr["dur"]):
		return
	if fr.has("hold"):
		var h: Dictionary = fr["hold"]
		var d := buffer.dir(facing)
		var held := (InputBuffer.is_fwd(d) if h["dir"] == "fwd" else InputBuffer.is_back(d))
		if held:
			enter_frame(int(h["goto"]))
			return
	var nx = fr.get("next", null)
	var stunned: bool = hitstun != 0 or blockstun != 0 or held_by != null
	if stunned and (nx == null and frame_idx + 1 >= frames().size() or nx != null and (nx.has("end") or nx.has("pattern"))):
		frame_time = int(fr["dur"]) - 1
		return
	if nx == null:
		if frame_idx + 1 < frames().size():
			enter_frame(frame_idx + 1)
		else:
			end_pattern()
	elif nx.get("wrap", false):
		end_pattern()
	elif nx.has("loop_end"):
		loop_counter -= 1
		enter_frame(int(nx["loop_end"]) if loop_counter <= 0 else int(nx["goto"]))
	elif nx.has("goto"):
		if loop_counter > 0:
			loop_counter -= 1
		enter_frame(int(nx["goto"]))
	elif nx.has("pattern"):
		set_pattern(nx["pattern"])
	else:
		end_pattern()

func end_pattern() -> void:
	if KNOCK_PATS.has(pattern) and ko and stance != "air":
		frame_time = -1000000
		return
	if pattern == "down" and has_pattern("wakeup"):
		set_pattern("wakeup")
	elif stance == "air" and not (pos_y >= GROUND_Y and vel_y == 0 and acc_y == 0):
		var fall: Array = data.get("fall", ["jump_up", 4])
		set_pattern(fall[0], int(fall[1]))
	elif stance == "crouch":
		set_pattern("crouch")
		auto_face()
	else:
		set_pattern("stand")
		if hitstun == 0 and blockstun == 0 and held_by == null:
			auto_face()

func check_conditions(from: int = 0) -> void:
	var list: Array = cur().get("cond", [])
	for i in range(from, list.size()):
		var c: Dictionary = list[i]
		if land_pending != "" and not c.has("pattern") and not c.has("pats"):
			continue
		if cond_met(c):
			if c["t"] == "btn" and c["mode"] == "press" and not c.get("neg", false) and int(c["mask"]) != 255:
				buffer.consume_buttons(press_window() + 1)
			if c["t"] == "rand_pat":
				var pats: Array = c["pats"]
				set_pattern(String(pats[rng.randi() % pats.size()]))
				return
			if c["t"] == "throw":
				sys_events.append({"kind": "se", "bank": 0, "id": THROW_SE, "n": 1, "prob": 0})
				if not c["air"]:
					opponent.open_tech(self)
				_advancing = false
			elif c["t"] == "dist":
				_advancing = false
			if c.has("pattern"):
				set_pattern(c["pattern"])
			elif c["t"] == "throw" and c.has("combo") and opponent.hitstun != 0:
				enter_frame(int(c["combo"]))
			elif c["t"] == "player_side":
				enter_frame(int(c["frames"][player % 2]))
			else:
				enter_frame(int(c["frame"]))
				if c["t"] == "near":
					if not _near_entered:
						_near_entered = true
						check_conditions()
						_near_entered = false
				elif c.has("chain"):
					check_conditions(int(c["chain"]))
			return

func cond_met(c: Dictionary) -> bool:
	match c["t"]:
		"reflect":
			if hitstun == 0 and blockstun == 0 and held_by == null:
				_reflect(world_boxes("det"), {}, c)
			return false
		"always":   # IF 37
			return true
		"puppet":
			return puppet
		"mate_pat":
			return mate != null and mate.pattern == c["pat"]
		"tag":
			return Pair.tag_touch(self)
		"abc_release":
			if not c.has("frame"):
				return false
			return not abc_held() or circuit != CIRCUIT_NORMAL
		"edge":
			if not at_screen_edge(pos_x, facing, c):
				return false
			if c.get("rev", false):
				vel_x = -vel_x; acc_x = -acc_x
			if c.get("turn", false):
				facing = -facing
				vel_x = -vel_x; acc_x = -acc_x
			return true
		"btn":
			return btn_cond(c)
		"hit":
			var ok := false
			if c.has("mask"):
				ok = contact_cond(c, contact_bits(connected, connected_hit, clashed, shielded, otg_hit, contact_side), hits_remaining())
			else:
				match c["on"]:
					"hit": ok = connected_hit
					"any": ok = connected
					"block": ok = connected and not connected_hit
				if ok and c["opp"] != "":
					ok = (opponent.stance == "air") == (c["opp"] == "air")
			return ok
		"lever":
			var d := buffer.dir(facing)
			var w := int(c["dir"])
			var ok: bool = (d == 5) if w == 0 else ((d == 3 or d == 6) if w == 10 else d == w)
			return ok != bool(c["neg"])
		"facing":
			return (facing < 0) == bool(c["left"])
		"circuit":
			return (circuit == int(c["mode"])) != bool(c["neg"])
		"throw":
			return can_throw(bool(c["air"]))
		"near":
			if mate != null and int(c.get("side", 0)) == 1:
				return _touch_own_side(c) != bool(c.get("inv", false))
			if int(c.get("box", 0)) >= 3 and int(c.get("side", 0)) == 1:
				var bx := int(c["box"])
				return _touch_own_object("det" if bx == 3 else "tbox%d" % bx) != bool(c.get("inv", false))
			if int(c.get("box", 0)) == 1 and int(c.get("side", 0)) == 0 and cur().has("det"):
				return _det_touch() != bool(c.get("inv", false))
			if int(c.get("box", 0)) == 0 and int(c.get("side", 0)) == 0 and cur().has("det"):
				return false
			var near := opponent != null and can_grab_target(opponent.stance == "air") \
				and absi(opponent.pos_x - pos_x) <= NEAR_RANGE * UNITS
			return near != bool(c.get("inv", false))
		"own_grab":
			return _grab_mate(c)
		"var":
			return var_cmp(c, true)
		"dist":
			return _dist_cond(c, pos_x, pos_y)
		"pcount":
			return int(proj_counts.get(int(c["idx"]), 0)) >= int(c["n"])
		"time":
			return pattern_time > int(c["ticks"])
		"touches":
			return connected and touches >= int(c["n"])
		"opp_char":
			return opponent != null and int(opponent.data.get("char_id", -1)) in c["ids"].map(func(x): return int(x))
		"silent":
			return sound_left <= 0
		"no_match_point":
			return not match_point
		"rand_pat":
			return int(c["chance"]) >= 512 or rng.randi() % 512 < int(c["chance"])
		"rand":
			return rng.randi() % 512 < int(c["chance"])
		"vel_sign":
			return vel_sign_met(c, vel_x, vel_y)
		"owner_state":
			var m := int(c["mask"])
			return m & 1 != 0 and held_by != null or m & 2 != 0 and hitstun != 0 or m & 4 != 0 and blockstun != 0
		"round_over":   # IF 28
			return round_over()
		"owner_hit":
			return hitstun != 0 or blockstun != 0 or held_by != null
		"hit_var":
			if contact_cond(c, contact_bits(connected, connected_hit, clashed, shielded, otg_hit, contact_side), hits_remaining()):
				_hit_var(c)
			return false
		"player_side":
			return true
		"cmd":
			if int(c.get("meter", 0)) <= meter and cmd_input(c):
				vars[int(c["num"])] = int(c["val"])
				buffer.consume_buttons(press_window() + 1)
			return false
	return false

func btn_cond(c: Dictionary) -> bool:
	var mask := int(c["mask"])
	var neg: bool = c.get("neg", false)
	if c["mode"] == "release":
		return false
	var lv := int(c.get("lever", 255))
	if lv != 255 and lever_match(lv, buffer.dir(facing)) == neg:
		return false
	if mask == 255:
		return true
	if mask == 0:
		return not neg
	var field := buffer.buttons(0) if c["mode"] == "held" else buffer.fresh_buttons(1)
	var any: bool = c.get("any", true)
	if not neg:
		return field & mask != 0 if any else field & mask == mask
	return field & mask == 0 if any else field & mask != mask

static func lever_match(lv: int, d: int) -> bool:
	if lv == 0:
		lv = 5
	match lv:
		10: return d == 4 or d == 6
		11: return d == 4 or (d > 5 and d < 10)
		12: return d > 6 and d < 10
		13: return d > 0 and d < 4
	return d == lv

func cmd_text(c: Dictionary) -> String:
	return ("0" if c.get("lead0", false) else "") + String(c["motion"])

func motion_in(c: Dictionary, btn: int, stop := 0) -> bool:
	if c["btn"] == "":
		return c["kind"] == "special" and act_ok(c) and buffer.motion_only(cmd_text(c), facing)
	return buffer.lever_button(c["motion"], btn, facing) if c.get("lever", false) else buffer.command(cmd_text(c), btn, facing, stop)

func act_ok(c: Dictionary) -> bool:
	return not c.has("act") or air_count < int(c["act"]) and (stance != "air" or -pos_y > AIRDASH_MIN_HEIGHT)

func cmd_input(c: Dictionary) -> bool:
	var btn := buffer.pressed_button(press_window())
	var letter: String = {InputBuffer.A: "A", InputBuffer.B: "B", InputBuffer.C: "C", InputBuffer.D: "D"}.get(btn, "")
	if letter == "" or letter != String(c["btn"]) or not tobi_ok(c):
		return false
	return motion_in(c, btn, stop_ticks())

func actionable() -> bool:
	if hitstun != 0 or blockstun != 0 or hitstop > 0 or freeze > 0 or held_by != null:
		return false
	var fr := cur()
	return fr.get("control", false) or fr.get("air_control", false)

var saved_vel := [0, 0, 0, 0]

func apply_vsave(v: Dictionary) -> void:
	if int(v["mode"]) == 0:
		saved_vel = [vel_x, vel_y, acc_x, acc_y]
		if v.get("zero", false):
			vel_x = 0; vel_y = 0; acc_x = 0; acc_y = 0
		if int(v.get("ay", 0)) != 0 and vel_y < 1 and acc_y < 1:
			saved_vel[3] = int(v["ay"])
	elif int(v["mode"]) == 1:
		vel_x = int(saved_vel[0]); vel_y = int(saved_vel[1]); acc_x = int(saved_vel[2]); acc_y = int(saved_vel[3])

func apply_turn(tu: Dictionary) -> void:
	var d := buffer.dir(facing)
	var flip := false
	match int(tu["mode"]):
		0: flip = true
		1:
			if opponent != null:
				var ox := opponent.pos_x + int(tu.get("off", 0)) * UNITS * opponent.facing
				flip = ox != pos_x and (1 if ox > pos_x else -1) != facing
		4: flip = facing < 0
		5: flip = facing > 0
		2: flip = InputBuffer.is_back(d)
		3: flip = InputBuffer.is_fwd(d)
	if not flip:
		return
	facing = -facing
	vel_x = -vel_x; acc_x = -acc_x
	if holding != null and int(tu["mode"]) in [2, 3] and tu.get("held", false):
		holding.facing = -holding.facing

var _macro_cancel := false

const THROW_LENIENCY := 2
const THROW_SE := 0

const CHARGE_FX := 130   # effect.HA6 «ゲージため»
var charge_aura := false
