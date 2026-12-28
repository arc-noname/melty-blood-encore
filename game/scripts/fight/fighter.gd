class_name Fighter
extends FighterCancels
##
##

func cur() -> Dictionary:
	return data["patterns"][pattern]["frames"][frame_idx]

func frames() -> Array:
	return data["patterns"][pattern]["frames"]

func setup(json_path: String, prefix: String) -> void:
	var who := json_path.get_base_dir().get_file()
	if json_path == SpriteSkin.char_json(who):
		data = SpriteSkin.take_char(who)
	else:
		data = Mods.json(json_path)   # data/proto.json
	var solo_or_pair := 2 if in_pair else 1
	if data.get("commands", []).any(func(c): return int(c.get("pair", 0)) == solo_or_pair):
		data = data.duplicate()
		data["commands"] = data["commands"].filter(func(c): return int(c.get("pair", 0)) != solo_or_pair)
	char_dir = json_path.get_base_dir() + "/"
	max_hp = int(data.get("hp", 11400))
	hp = max_hp
	red_hp = max_hp
	guard_reset()
	if is_half():
		meter = meter_cap() - 1
	buffer = InputBuffer.new(prefix)
	player = 1 if prefix == "p2_" else 0
	view = FighterView.new()
	view.poses = data.get("poses", {})
	if data.has("sprites"):
		view.skin = SpriteSkin.load_skin(data["sprites"])
	add_child(view)
	for t in [EffectView.Tier.ABOVE_OWNER, EffectView.Tier.OVER, EffectView.Tier.TOP, EffectView.Tier.BELOW_OWNER, EffectView.Tier.UNDER, EffectView.Tier.BACKDROP]:
		for ws in [false, true]:
			var v := EffectView.new()
			v.fighter = self
			v.tier = t
			v.world_space = ws
			fx_views.append(v)
			add_child(v)
			if t < EffectView.Tier.ABOVE_OWNER:
				move_child(v, 0)
	_add_spark_hit()
	NetState.freeze(data)
	set_pattern("stand")

const AURA_LIFE := 12
const AURA_PERIOD := 3
var auras: Array = []

func aura_tick() -> void:
	for a in auras:
		a[4] += 1
	auras = auras.filter(func(a): return a[4] < AURA_LIFE)
	if circuit != CIRCUIT_NORMAL and not puppet and pattern_time % AURA_PERIOD == 0 and cur().get("spr", null) != null:
		auras.append([pos_x, pos_y, cur()["spr"], facing, 0, circuit == CIRCUIT_BLOOD_HEAT])
	for a in prints:
		a[4] += 1
	prints = prints.filter(func(a): return a[4] < PRINT_LIFE)
	if print_mode >= 0 and pt_moved and pattern_time % PRINT_PERIOD == 0 and cur().get("spr", null) != null:
		prints.append([pos_x, pos_y, cur()["spr"], facing, 0, print_mode])
	pt_moved = false

func tick() -> void:
	tick_count += 1
	start_x = pos_x
	if sound_left > 0:
		sound_left -= 1
	if act_flash > 0:
		act_flash -= 1
	if armor_flash > 0:
		armor_flash -= 1
	if puppet:
		Pair.puppet_step(self)
	aura_tick()
	if flash_t > 0:
		flash_t -= 1
	if glow_t < 999:
		glow_t += 1
	if puppet:
		buffer.push(mate.buffer.history[0])
	elif not scripted_raw.is_empty():
		buffer.push(scripted_raw.pop_front())
	elif not scripted.is_empty():
		buffer.push(InputBuffer.rel(scripted.pop_front(), facing))
	elif input_lock or ko:
		buffer.push(5)
	elif net_input >= 0:
		buffer.push(net_input)
	elif bot != null:
		buffer.push(bot.next_input(self))
	elif controlled:
		buffer.poll()
	else:
		buffer.push(dummy_input())
	reduce_tick()
	ex_guard_tick()
	if meter_infinite and circuit == CIRCUIT_NORMAL and not puppet:
		if is_half():
			meter = meter_cap() - 1
		else:
			add_meter(meter_cap() - meter, false)
	meter = mini(meter, meter_cap())
	if guard_window > 0:
		guard_window -= 1
	if freeze > 0:
		freeze -= 1
		return
	vars_seen = vars.duplicate()
	tick_effects()
	if slow_left > 0:
		slow_left -= 1
		slow_phase = (slow_phase + 1) % SLOW_RATE
		if slow_phase != 1:
			return
	if jitter > 0:
		jitter -= 1
	added_tick()
	if not puppet:
		circuit_tick()
		reverse_tick()
		guard_tick()
	if own_throw_t > 0:
		own_throw_t -= 1
	if strike_inv_t > 0:
		strike_inv_t -= 1
	if throw_inv_t > 0:
		throw_inv_t -= 1
	if armor_t == ARMOR_FOREVER:
		if circuit == CIRCUIT_NORMAL:
			armor_t = 0
	elif armor_t > 0:
		armor_t -= 1
	if stance != "air":
		air_neutral = false
	elif buffer.dir(facing) == 5:
		air_neutral = true
	if hitstop > 0:
		hitstop -= 1
		stop_carry += 1
		if held_by == null and hitstun == 0 and blockstun == 0 and is_attack_like():
			next_scan(cur())
		if connected and held_by == null:
			for c in cur().get("cond", []):
				if c["t"] == "hit_var":
					cond_met(c)
				if c["t"] == "hit" and cond_met(c):
					_advancing = true; _in_cond = true
					if c.has("pattern"):
						set_pattern(c["pattern"])
					elif land_pending == "":
						enter_frame(int(c["frame"]))
					_advancing = false; _in_cond = false
					break
		if hitstun == 0 and blockstun == 0 and held_by == null:
			for c in cur().get("cond", []):
				if c["t"] != "btn" or c.has("shield_ok") or not cond_met(c):
					continue
				if c.has("pattern"):
					next_offer(NX_IF7, "pat", c["pattern"])
					break
				if c.has("frame") and land_pending == "":
					_advancing = true; _in_cond = true
					enter_frame(int(c["frame"]))
					_advancing = false; _in_cond = false
					break
		return
	if stance != "air" and nx.is_empty():
		launch_hj = false
	trail.push_front([pos_x, pos_y, cur().get("spr", null), facing])
	if trail.size() > 16:
		trail.pop_back()
	if vec_el < 0x7FFF:
		vec_el += 1
	if shield_next >= 0:
		var sn := shield_next
		shield_next = -1
		if hitstun == 0 and held_by == null:
			enter_frame(sn)
	if la_pending or sc_pending:
		if la_pending:
			start_last_arc()
		if sc_pending:
			start_shield_counter()
	if tech_by != null:
		throw_tech_tick()
	crush_tick()
	if linked_by != null and not linked_by.link_valid():
		linked_by.link_clear()
	if linked_by != null:
		stop_carry = 0
		return
	if held_by != null:
		if held_by == self:
			place_held()
		stop_carry = 0
		return
	if gtech_pending >= 0:
		start_ground_tech()
	elif gtech_t > 0:
		gtech_tick()
	if hitstun != 0 or blockstun != 0:
		stun_tick()
	else:
		spark_lock = false
		_entered_by_input = false
		if not puppet:
			half_auto_heat()
			auto_face()
			_entered_by_input = false
			decide()
			face_restore()
		if not _entered_by_input:
			_advancing = true; _in_cond = true
			check_conditions()
			_advancing = false; _in_cond = false
		shield_hold_tick()
		charge_tick()
		lever_drift()
	stop_carry = 0
	if land_pending != "" and (land_pending != pattern or stance == "air" or hitstun != 0 or blockstun != 0):
		land_pending = ""
	if land_pending != "":
		land_pending = ""
		pattern_time += 1
		pt_moved = true
		_advancing = true
		apply_landing()
		_advancing = false
	else:
		advance_animation()
	integrate()
	if holding != null:
		place_held()
	check_landing()

func lever_drift() -> void:
	var dr: Dictionary = cur().get("drift", {})
	if dr.is_empty():
		return
	var d := buffer.dir(facing)
	var m := int(dr["mode"]); var dx := int(dr["x"]); var dy := int(dr["y"])
	var ax := 0; var ay := 0
	if m == 10:
		if d == 6 or d == 4:
			ax = dx if d == 6 else -dx
			ay = dy
	elif m == 11:
		match d:
			4: ax = -dx
			6: ax = dx
			7: ax = -dx; ay = dy
			8: ay = dy
			9: ax = dx; ay = dy
	elif m == d:
		ax = dx; ay = dy
	vel_x += ax; vel_y += ay
	var cap := int(dr["cap"])
	if cap != 0:
		if (d == 6 or d == 9) and vel_x > cap:
			vel_x = cap
		elif (d == 4 or d == 7) and vel_x < -cap:
			vel_x = -cap

func combo_end() -> void:
	if combo_hits > 0:
		guard_window = GUARD_AFTER_HIT
	if hud_hits > 0 or hud_damage > 0:
		combo_serial += 1
	hud_hits = 0
	hud_damage = 0
	combo_hits = 0
	grav = 0.0
	untech_pen = 0
	dmg_hits = 0
	combo_prorate = 100
	combo_meter = 100
	combo_invalid = false

var start_x := 0

func after_shield() -> void:
	if not is_crescent() and try_shield_counter():
		return
	if is_full() and try_initiative_heat_any():
		return
	if not shield_ex:
		if not try_attack(false, true, false):
			try_shield_switch()
		return
	if InputBuffer.is_up(buffer.dir(facing)) and stance != "air":
		start_jump(buffer.dir(facing))
		return
	var dash := dash_cancel_input()
	if dash != "":
		buffer.consume_buttons(press_window() + 1)
		set_pattern(dash)
		return
	if try_attack() or try_shield_switch():
		return
	if stance == "air" and jumps_left > 0 and air_neutral and InputBuffer.is_up(buffer.dir(facing)):
		air_jump(buffer.dir(facing))

func try_shield_switch() -> bool:
	return stance != "air" and buffer.fresh_buttons(press_window()) & InputBuffer.D != 0 \
		and pattern != data.get("shield", {}).get("crouch" if InputBuffer.is_down(buffer.dir(facing)) else "stand", "") and try_shield()

func decide() -> void:
	var fr := cur()
	if move_only:
		if fr.get("control", false):
			if not try_dash_macro_pressed(): ground_control()
		elif fr.get("jump_ok", false):
			if InputBuffer.is_up(buffer.dir(facing)): start_jump()
		elif fr.get("air_control", false):
			if not try_dash_macro_pressed(): air_control()
		return
	if mate != null and Pair.try_tag(self):
		return
	if pattern_time <= THROW_LENIENCY and try_late_throw():
		return
	if shield_cancel:
		after_shield()
		return
	if in_proxy_guard():
		proxy_tick()
		return
	if is_attack_like():
		if fr.has("cmd_ok") and try_continuation(fr, true, true):
			return
		if try_cancel(fr):
			return
	elif fr.has("cmd_ok") and (try_continuation(fr, true) or not special_input_pending() and try_continuation(fr, false)):
		return
	if fr.get("control", false):
		if not try_attack():
			ground_control()
	elif fr.get("jump_ok", false):
		if ground_dash(true) or try_attack():
			return
		if InputBuffer.is_up(buffer.dir(facing)):
			start_jump()
	elif fr.get("air_control", false):
		var jump: bool = jumps_left > 0 and air_neutral and InputBuffer.is_up(buffer.dir(facing))
		if not try_attack(not jump):
			air_control()

func _copy_view(t: Array, mode: int, al: int) -> Array:
	var d := Vector2((t[0] - pos_x) / float(UNITS) * facing, (t[1] - pos_y) / float(UNITS))
	var col: Color = COPY_COLORS[mode] if mode < COPY_COLORS.size() else Color.WHITE
	return [d, t[2], Color(col, minf(al / 255.0, 0.98)), int(t[3]) * facing]

func sync_view() -> void:
	position = Vector2(pos_x / float(UNITS), pos_y / float(UNITS)).round()
	for v in fx_views:
		if v.world_space:
			v.position = -position
	view.scale.x = facing
	view.position.x = jitter_dx()
	view.pose_name = cur().get("pose", "idle0")
	view.spr_ref = cur().get("spr", null)
	view.tween_e = {"fi": frame_idx, "ft": maxi(frame_time, 0), "lc": loop_counter}
	view.tween_pf = frames()
	view.invuln = is_invuln()
	var ft := SHIELD_FLASH_T - flash_t
	view.flash_mul = 1.0 + (maxf(0.0, 127.0 - 127.0 * ft / SHIELD_FLASH_T) + maxf(0.0, 223.0 - 32.0 * ft)) / 255.0 if flash_t > 0 else 1.0
	view.tint = added_tint()
	view.glow = glow_color()
	view.add_white = floori(act_flash * 255 / ACT_FLASH) / 255.0
	view.add_red = floori(armor_flash * 255 / ARMOR_FLASH) / 255.0
	view.ghosts.clear()
	if not ghost.is_empty():
		for k in int(ghost[1]):
			var lag: int = int(ghost[2]) * (k + 1) - 1
			if lag >= 0 and lag < trail.size() and trail[lag][2] != null:
				view.ghosts.append(_copy_view(trail[lag], int(ghost[0]), (int(ghost[1]) - k) * GHOST_ALPHA / int(ghost[1])))
	for i in range(prints.size() - 1, -1, -1):
		view.ghosts.append(_copy_view(prints[i], int(prints[i][5]), (PRINT_LIFE - int(prints[i][4])) * 255 / PRINT_LIFE))
	view.auras.clear()
	for a in auras:
		var age: int = a[4]
		var d := Vector2((a[0] - pos_x) / float(UNITS) * facing, (a[1] - pos_y) / float(UNITS))
		var al := floori(floori((AURA_LIFE - age) * 255 / AURA_LIFE) * 0.5) / 255.0   # exe 0x454240
		var col := FighterView.AURA_YELLOW if a[5] else FighterView.AURA_BLUE
		view.auras.append([d, a[2], Color(col, al), 1.0 + 2.0 * (age + 1) / 256.0, 1.0 + (age + 1) / 256.0, int(a[3]) * facing])
	view.ground_dy = -pos_y / float(UNITS)
	view.rot_deg = grab_rot
	view.pivot = grab_pivot
	for v in fx_views:
		v.queue_redraw_all()
	view.queue_redraw()
	if teleported:
		teleported = false
		reset_physics_interpolation()
	if view.aura_layer != null:
		view.aura_layer.queue_redraw()
