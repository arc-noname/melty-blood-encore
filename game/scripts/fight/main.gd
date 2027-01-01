class_name Main
extends Node2D

const SCREEN_W := 640
const SCREEN_H := 480
const FLOOR_Y := 432
const STAGE_HALF := 560 * Fighter.UNITS
const WALL_HALF := 512 * Fighter.UNITS
const SEPARATION_HALF := 365 * Fighter.UNITS
const FightCamera := preload("res://scripts/fight/fight_camera.gd")
var cam := FightCamera.new()
var world_pos0 := Vector2.ZERO
const FrameScript := preload("res://scripts/menu/frame.gd")

var p1: Fighter
var p2: Fighter
var world: Node2D
var shake_px := Vector2.ZERO
var screen_bgs := {}
const DIM_ALPHA := 120
const BLACK_FADE := 45
var cutin: CutinView
var black_fade_t := 0
var dark_now := 0.0
var resim := false
var paused := false
var step_once := false
var show_debug := false
var hud: Label
var music: MusicPlayer
var sysfx: SysFx
var tracefx: TraceFx
var sfx: SfxPlayer
var stage_back: StageView
var stage_front: StageView
var overlay: Node2D
var stages: Array = []
var stage_idx := -1
var history_label: Label
var adv_track := false
var adv_t := 0
var adv_att_free := -1
var adv_def_free := -1
var adv_attacker: Fighter
var adv_text := ""
var menu: SettingsMenu
var hp_refill := true
var _refill_t := {}
const REFILL_DELAY := 60
var hud_view: Hud
var fade_back: FadeView
var fade_top: FadeView
var combo_hud: ComboHud
const ROUND_FRAMES := 99 * 60
const TIMER_HOLD := 120
var round_left := ROUND_FRAMES
var timer_hold := 0
var timer_on := true

func _ready() -> void:
	mode = _arg_str("--mode=", mode)
	Fighter.crit_mode = int(_arg_str("--crit=", "0"))
	Fighter.crit_rng.seed = randi()
	Fighter.rng.seed = randi()
	var fc := Main.fixed_cfg()
	if fc.has("seed"):
		Fighter.crit_rng.seed = int(fc.get("seed0", fc["seed"]))
		Fighter.rng.seed = int(fc.get("seed0", fc["seed"]))
	_setup_input()
	RenderingServer.set_default_clear_color(Color.BLACK)
	stage_back = StageView.new()
	add_child(stage_back)
	fade_back = FadeView.new()
	add_child(fade_back)
	cutin = CutinView.new()
	add_child(cutin)
	for back in [stage_back, fade_back, cutin]:
		back.z_index = -10
	world = Node2D.new()
	add_child(world)
	stage_front = StageView.new()
	stage_front.foreground = true
	add_child(stage_front)
	overlay = Node2D.new()
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	p1_who = _arg_str("--char=", menu_p1 if menu_p1 != "" else "shiki")
	p2_who = _arg_str("--char2=", menu_p2 if menu_p2 != "" else p1_who)
	var sm := _arg_str("--screen=", "")
	if sm != "":
		_screen_arg.call_deferred(int(sm))
	p1 = _make_fighter("p1_", -110, p1_who)
	p2 = _make_fighter("p2_", 110, p2_who)
	menu_pal[0] = _arg_int("--pal=", menu_pal[0])
	menu_pal[1] = _arg_int("--pal2=", menu_pal[1])
	for w: String in [p1_who, p2_who]:
		CutinView.warm(SpriteSkin.dir_for(w))
	p1.opponent = p2
	p2.opponent = p1
	p1.set_palette(menu_pal[0])
	p2.set_palette(Main.mirror_pal(p1_who, p2_who, menu_pal[0], menu_pal[1], p2.palette_count()))
	sysfx = SysFx.new()
	world.add_child(sysfx)
	tracefx = TraceFx.new()
	world.add_child(tracefx)
	sfx = SfxPlayer.new()
	sfx.common_started.connect(func(p: String): if Rumble.cur != null: Rumble.cur.sound(self, _se_from, p))
	add_child(sfx)
	for r in [sfx._rng, sysfx._rng, tracefx._rng]:
		r.seed = randi()
	for w in [p1_who, p2_who]:
		SfxPlayer.preload_dir(SpriteSkin.dir_for(w) + "se/")
		if Pair.is_pair(w):
			SfxPlayer.preload_dir(SpriteSkin.dir_for(Pair.part(w, 1)) + "se/")
	SfxPlayer.preload_dir(SfxPlayer.COMMON_DIR)
	p2.controlled = false
	if not _meter_ready:
		_meter_ready = true
		Fighter.meter_infinite = false
	for f in [p1, p2]:
		f.meter = _start_meter(f)
	p2.gtech_mode = 1
	_link_foes()
	p2.facing = -1
	hud_view = Hud.new()
	hud_view.main = self
	hud_view.z_index = 10
	add_child(hud_view)
	fade_top = FadeView.new()
	fade_top.z_index = 10
	add_child(fade_top)
	combo_hud = ComboHud.new()
	combo_hud.main = self
	combo_hud.z_index = 11
	add_child(combo_hud)
	round_left = clampi(_arg_int("--time=", 99), 0, 99) * 60
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(6, 84)
	hud.add_theme_font_size_override("font_size", 10)
	hud.add_theme_constant_override("outline_size", 3)
	hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	layer.add_child(hud)
	music = MusicPlayer.new()
	add_child(music)

	stages = StageView.list()
	var want := menu_stage
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			want = a.substr(8)
	_set_stage(maxi(stages.find(StageView.by_name(want)), 0) if not stages.is_empty() else -1)
	if _arg_int("--bgm=", -1) >= 0:
		music.play_id(_arg_int("--bgm=", -1))
	history_label = Label.new()
	history_label.position = Vector2(6, 400)
	history_label.add_theme_font_size_override("font_size", 10)
	history_label.add_theme_constant_override("outline_size", 3)
	history_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	layer.add_child(history_label)
	menu = SettingsMenu.new()
	menu.main = self
	add_child(menu)
	if _arg_int("--circuit=", 0) > 0:
		p1.start_circuit(_arg_int("--circuit=", 0), 99999, 0)
	_show_panels()
	if mode == "versus":
		_start_versus()
	ModCode.fight(self)
	if Net.in_match():
		Net.cur.attach(self)
		add_child(NetHud.new() if Net.cur.me() >= 0 else NetWatch.new())
	elif Replay.cur != null and versus != null:
		replay = ReplayView.new()
		replay.attach(self, Replay.cur)
		add_child(replay)

var replay: ReplayView = null

static func fixed_cfg() -> Dictionary:
	if Net.in_match():
		return Net.cur.cfg
	return Replay.cur.cfg if Replay.cur != null else {}

func _start_versus() -> void:
	mode = "versus"
	show_debug = false
	hp_refill = false
	timer_on = true
	Fighter.meter_infinite = false
	Fighter.hitstop_mode = 2
	_setup_p2_versus()
	versus = Versus.new()
	versus.main = self
	add_child(versus)
	versus.start_match()

func _setup_p2_versus() -> void:
	p2.guard_mode = 0
	p2.auto_tech = false
	p2.gtech_mode = 0
	var net := not Main.fixed_cfg().is_empty()
	p2.controlled = not Settings.vs_cpu and not net
	p2.bot = BotController.new(Settings.vs_level) if Settings.vs_cpu and not net else null

func keep_picks() -> void:
	menu_p1 = p1_who
	menu_p2 = p2_who
	if stage_idx >= 0:
		menu_stage = stages[stage_idx]

func to_char_select() -> void:
	keep_picks()
	FrameScript.change_scene(self, "res://scenes/select.tscn")

func _show_panels() -> void:
	if FrameScript.active():
		FrameScript.current.show_fighters(p1_who, p2_who)

var p1_who := "shiki"
var p2_who := "shiki"
static var menu_p1 := ""
static var menu_p2 := ""
static var menu_stage := "bg01"
static var menu_pal := [0, 0]

static func mirror_pal(who1: String, who2: String, pal1: int, pal2: int, count: int) -> int:
	var b1 := who1.trim_suffix("_h").trim_suffix("_f")
	var b2 := who2.trim_suffix("_h").trim_suffix("_f")
	if b1 == b2 and count > 1 and posmod(pal1, count) == posmod(pal2, count):
		return pal2 + 1
	return pal2
static var _meter_ready := false
static var mode := "training"
var versus: Versus
var snap_interp := false

func _char_json(who: String) -> String:
	if who != "proto" and Mods.exists(SpriteSkin.char_json(who)):
		return SpriteSkin.char_json(who)
	return "res://data/proto.json"

static func char_list() -> Array:
	var out := []
	for n in Mods.dirs("res://sprites/"):
		if n != "effect" and not Pair.is_pair(n) and Mods.exists(SpriteSkin.char_json(n)):
			out.append(n)
	for m in ["", "_h", "_f"]:
		for id: String in Pair.PAIRS:
			if Pair.part(id + m) in out and Pair.part(id + m, 1) in out:
				out.append(id + m)
	out = out.filter(func(n): return not Pair.base(n) in Pair.PARTS_ONLY)
	out.sort_custom(func(a, b): return char_key(a) < char_key(b))
	return out

static func char_key(n: String) -> String:
	var b := n.trim_suffix("_h").trim_suffix("_f")
	return "%s %d" % [b, ["", "_h", "_f"].find(n.substr(b.length()))]

func _screen_arg(i: int) -> void:
	Settings.win_mode = 1 if i == 1 or i == 2 else 0
	Settings.pixel = i != 2
	Settings.panels = i != 3
	if FrameScript.active():
		Settings.apply_window()
		return
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if Settings.pixel else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	if Settings.win_mode == 0:
		w.mode = Window.MODE_WINDOWED
		w.size = Vector2i(1280, 960)
		w.move_to_center()
	else:
		w.mode = Window.MODE_FULLSCREEN

func to_main_menu() -> void:
	keep_picks()
	FrameScript.change_scene(self, "res://scenes/menu.tscn")

func _arg_str(prefix: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def

func set_char(side: int, who: String) -> void:
	var old: Fighter = p1 if side == 1 else p2
	var f := _make_fighter("p1_" if side == 1 else "p2_", 0, who)
	world.move_child(f, old.get_index())
	if f.mate != null:
		world.move_child(f.mate, f.get_index())
	if side == 1:
		f.set_palette(old.view.pal_row)
	else:
		f.set_palette(Main.mirror_pal(p1_who, who, p1.view.pal_row, old.view.pal_row, f.palette_count()))
	f.controlled = old.controlled
	f.guard_mode = old.guard_mode
	f.dummy_dir = old.dummy_dir
	f.auto_tech = old.auto_tech
	f.gtech_mode = old.gtech_mode
	f.auto_attack = old.auto_attack; f.auto_every = old.auto_every
	f.restart_circuit()
	if old.holding != null: old.drop_held()
	if old.opponent != null and old.opponent.holding == old: old.opponent.drop_held()
	if old.mate != null:
		old.mate.queue_free()
		old.mate.mate = null; old.mate = null
	old.queue_free()
	if side == 1:
		p1 = f; p1_who = who
	else:
		p2 = f; p2_who = who
	_link_foes()
	_show_panels()
	_reset()

func _arg_int(prefix: String, def: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return int(a.substr(prefix.length()))
	return def

func _set_stage(i: int) -> void:
	if stages.is_empty():
		stage_idx = -1
		music.play_id(1)
		return
	stage_idx = posmod(i, stages.size())
	var nm: String = stages[stage_idx]
	stage_back.load_stage(nm)
	stage_front.load_stage(nm)
	music.play_stage(nm)

func _make_fighter(prefix: String, x_px: int, who: String) -> Fighter:
	var f := Fighter.new()
	f.in_pair = Pair.is_pair(who)
	f.setup(_char_json(who), prefix)
	f.pos_x = x_px * Fighter.UNITS
	if f.in_pair:
		var m := Fighter.new()
		m.in_pair = true
		m.setup(_char_json(Pair.part(who, 1)), prefix)
		m.pos_x = f.pos_x + signi(x_px) * Pair.START_BACK
		world.add_child(m)
		Pair.link(f, m)
	world.add_child(f)
	return f

func _link_foes() -> void:
	for f: Fighter in Pair.all(p1, p2):
		f.opponent = p2 if f == p1 or f == p1.mate else p1

func _tick_fighters() -> void:
	Pair.tag_step(p1)
	Pair.tag_step(p2)
	for f: Fighter in Pair.all(p1, p2):
		f.tick()
	for f: Fighter in [p1, p2]:
		if f.mate != null:
			f.visible = true
			f.mate.visible = not f.hide_mate

func _physics_process(_dt: float) -> void:
	if replay != null:
		replay.frame_step()
		return
	if Net.cur != null and versus != null:
		_net_frame()
		return
	if Input.is_action_just_pressed("menu"):
		if menu.is_open(): menu.close()
		else: menu.open()
	if menu.is_open():
		_render()
		return
	if versus != null:
		_versus_frame()
		return
	if Input.is_action_just_pressed("pause") and not menu.just_closed():
		paused = not paused
	if Input.is_action_just_pressed("step"):
		step_once = true
	if Input.is_action_just_pressed("reset"):
		_reset()
	if Input.is_action_just_pressed("debug"):
		show_debug = not show_debug
	if Input.is_action_just_pressed("dummy_toggle"):
		p2.controlled = not p2.controlled
	if Input.is_action_just_pressed("tech_toggle"):
		p2.auto_tech = not p2.auto_tech
	if Input.is_action_just_pressed("meter_toggle"):
		Fighter.set_meter_infinite(not Fighter.meter_infinite, [p1, p2])
	if Input.is_action_just_pressed("hitstop_toggle"):
		Fighter.hitstop_mode = (Fighter.hitstop_mode + 1) % 3
	if Input.is_action_just_pressed("guard_toggle"):
		p2.guard_mode = 1 - p2.guard_mode
	if Input.is_action_just_pressed("stage_next"):
		_set_stage(stage_idx + (-1 if Input.is_key_pressed(KEY_SHIFT) else 1))
	if Input.is_action_just_pressed("music_next"):
		music.next(-1 if Input.is_key_pressed(KEY_SHIFT) else 1)
	if Input.is_action_just_pressed("music_mute"):
		music.toggle_mute()
	if Input.is_action_just_pressed("sfx_toggle"):
		sfx.enabled = not sfx.enabled
	if Input.is_action_just_pressed("music_vol_up"):
		Settings.set_volume("music", Settings.music + 1)
	if Input.is_action_just_pressed("music_vol_down"):
		Settings.set_volume("music", Settings.music - 1)
	if Input.is_action_just_pressed("sprites_toggle"):
		for f in Pair.all(p1, p2):
			f.view.use_sprites = not f.view.use_sprites
	if paused and not step_once:
		_render()
		return
	step_once = false
	stage_back.tick()
	stage_front.tick()
	_auto_shot()
	var frozen := _both_frozen()
	ModCode.before_tick(self)
	_tick_fighters()
	_clamp_positions()
	_resolve_push()
	_resolve_hits()
	_drain_events()
	if Rumble.cur != null: Rumble.cur.observe(self)
	_track_advantage()
	_refill_health()
	_tick_timer()
	ModCode.tick(self)
	_update_camera(_camera_held(frozen))
	var dim := Color.WHITE * (1.0 - screen_dark())
	dim.a = 1.0
	stage_back.modulate = dim
	stage_front.modulate = Color(1, 1, 1, dim.r)
	_render()

func _versus_frame() -> void:
	if Input.is_action_just_pressed("pause") and not menu.just_closed() and versus.state != Versus.RESULT:
		menu.open()
		_render()
		return
	stage_back.tick()
	stage_front.tick()
	sim_step()
	if Rumble.cur != null: Rumble.cur.observe(self)
	_show_frame()

func _net_frame() -> void:
	if Net.cur.tick(self):
		stage_back.tick()
		stage_front.tick()
		versus.sync_music()
		if Rumble.cur != null: Rumble.cur.observe(self)
	_show_frame()

func sim_step() -> void:
	if versus.skip_frame():
		_update_camera()
		return
	var frozen := _both_frozen()
	ModCode.before_tick(self)
	_tick_fighters()
	_clamp_positions()
	_resolve_push()
	_resolve_hits()
	_drain_events()
	versus.tick()
	ModCode.tick(self)
	_update_camera(_camera_held(frozen))
	dark_now = screen_dark()

func _show_frame() -> void:
	var dim := Color.WHITE * (1.0 - dark_now)
	dim.a = 1.0
	stage_back.modulate = dim
	stage_front.modulate = Color(1, 1, 1, dim.r)
	_render()

func timer_stopped() -> bool:
	for f in [p1, p2]:
		if f.circuit == Fighter.CIRCUIT_HEAT or f.circuit == Fighter.CIRCUIT_BLOOD_HEAT:
			return true
	return false

func _tick_timer() -> void:
	if not timer_on or cutin.black() > 0:
		return
	if round_left > 0:
		if not timer_stopped():
			round_left -= 1
	else:
		timer_hold += 1
		if timer_hold >= TIMER_HOLD:
			timer_hold = 0
			round_left = ROUND_FRAMES

func time_seconds() -> int:
	if versus != null and versus.time_infinite():
		return -1   # ∞
	return ceili(round_left / 60.0)

func time_fraction() -> float:
	if versus != null:
		return 1.0 if versus.time_infinite() else float(round_left) / maxi(versus.time_s * 60, 1)
	return float(round_left) / ROUND_FRAMES

func screen_dark() -> float:
	var keep := 1.0
	keep *= 1.0 - cutin.black() / 255.0
	cutin.tick()
	var top := -1
	var n := 0
	var black_end := false
	for k in screen_bgs.keys():
		var s: Array = screen_bgs[k]
		s[0] -= 1
		s[1] += 1
		if int(k[1]) > top:
			top = int(k[1]); n = s[1]
		if s[0] <= 0:
			screen_bgs.erase(k)
			black_end = black_end or int(k[1]) == 1
	if top == 0:
		keep *= 1.0 - mini(8 * n, DIM_ALPHA) / 255.0
	if top == 1:
		keep = 0.0
		if black_end:
			black_fade_t = BLACK_FADE
	elif black_fade_t > 0:
		black_fade_t -= 1
		keep *= 1.0 - floori(255 * black_fade_t / BLACK_FADE) / 255.0
	return 1.0 - keep

var _shot_dir := ""
var _shot_tick := 0
const SHOT_PLAN := {20: "stand", 75: "walk", 103: "jump", 140: "dash", 175: "crouch", 215: "airdash"}

func _auto_shot() -> void:
	if _shot_tick == 0:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shots="):
				_shot_dir = a.substr(8)
				var demo := []
				for i in 50: demo.append(5)
				for i in 30: demo.append(6)
				demo.append_array([5, 9]); for i in 20: demo.append(5)
				demo.append_array([6, 5, 6]); for i in 30: demo.append(6)
				for i in 10: demo.append(5)
				for i in 30: demo.append(2)
				demo.append_array([5, 8]); for i in 14: demo.append(5)
				demo.append_array([6, 5, 6])
				p1.scripted = demo
	_shot_tick += 1
	if _shot_dir != "" and "--demo=act" in OS.get_cmdline_user_args():
		_act_demo()
		return
	if _shot_dir != "" and "--demo=pat" in OS.get_cmdline_user_args():
		_pat_demo()
		return
	if _shot_dir != "" and "--demo=attacks" in OS.get_cmdline_user_args():
		_attack_demo()
		return
	if _shot_dir != "" and "--demo=combo" in OS.get_cmdline_user_args():
		_combo_demo()
		return
	if _shot_dir != "" and "--demo=gbreak" in OS.get_cmdline_user_args():
		_gbreak_demo()
		return
	if _shot_dir != "" and SHOT_PLAN.has(_shot_tick):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_dir + "/" + SHOT_PLAN[_shot_tick] + ".png")
	if _shot_dir != "" and _shot_tick > 230:
		get_tree().quit()

func _act_demo() -> void:
	if _shot_tick == 1:
		if p1.circuit == Fighter.CIRCUIT_NORMAL:
			p1.meter = Fighter.METER_MAX
		var abc := (InputBuffer.A | InputBuffer.B | InputBuffer.C) << InputBuffer.BTN_SHIFT
		var seq := []
		for i in 9: seq.append(5)
		seq.append(5 | abc)
		if "--hold" in OS.get_cmdline_user_args():
			p1.meter = 0; Fighter.meter_infinite = false
			for i in 40: seq.append(5 | abc)
		for i in 90: seq.append(5)
		p1.scripted = seq
	if _shot_tick >= 12 and _shot_tick <= 70 and _shot_tick % 2 == 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_dir + "/act_%03d.png" % _shot_tick)
	if _shot_tick > 72:
		get_tree().quit()

func _pat_demo() -> void:
	if _shot_tick == 1 and "--swap" in OS.get_cmdline_user_args():
		var x := p1.pos_x
		p1.pos_x = p2.pos_x; p2.pos_x = x
		p1.facing = -1; p2.facing = 1
	if _shot_tick == 1 and "--shield" in OS.get_cmdline_user_args():
		if not "--nohit" in OS.get_cmdline_user_args(): p2.pos_x = p1.pos_x + 60 * Fighter.UNITS * p1.facing
		var d := InputBuffer.D << 4
		var dd := int(_arg_str("--dir=", "5"))
		p1.scripted = [dd | d]; p2.scripted = []
		for i in 120: p1.scripted.append(dd | d)
		for i in 14: p2.scripted.append(5)
		if not "--nohit" in OS.get_cmdline_user_args(): p2.scripted.append(5 | (InputBuffer.A << 4))
		for i in 100: p2.scripted.append(5)
	if _shot_tick == 10 and "--shield" in OS.get_cmdline_user_args():
		pass
	elif _shot_tick == 10 and _arg_str("--fx=", "") != "":
		var ns := _arg_str("--fx=", "").split(",")
		for i in ns.size():
			p1.spawn_sys_effect(int(ns[i]), (-240 + i * 480 / maxi(ns.size() - 1, 1)) * Fighter.UNITS, -100 * Fighter.UNITS, 1)
	elif _shot_tick == 10:
		if _arg_str("--gap=", "") != "":
			p2.pos_x = p1.pos_x + int(_arg_str("--gap=", "60")) * Fighter.UNITS * p1.facing
		if "--la" in OS.get_cmdline_user_args():
			p1.start_circuit(Fighter.CIRCUIT_BLOOD_HEAT, 400, 0)
			p1.start_last_arc()
		else:
			p1.set_pattern(_arg_str("--pat=", "s200"))
	var from := int(_arg_str("--from=", "10")); var to := int(_arg_str("--to=", "110"))
	if _shot_tick >= from and _shot_tick <= to and (_shot_tick - from) % int(_arg_str("--step=", "1")) == 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_dir + "/pat_%03d.png" % _shot_tick)
	if _shot_tick > to + 2:
		get_tree().quit()

func _combo_demo() -> void:
	if _shot_tick == 1:
		p2.pos_x = p1.pos_x + 50 * Fighter.UNITS
		p1.meter = 29000
		show_debug = false
		var seq := []
		for b in [InputBuffer.A, InputBuffer.B, InputBuffer.C]:
			for i in 9: seq.append(5)
			seq.append(5 | (b << InputBuffer.BTN_SHIFT))
		for i in 11: seq.append(2)
		seq.append(2 | (InputBuffer.C << InputBuffer.BTN_SHIFT))
		for i in 150: seq.append(5)
		p1.scripted = seq
	if _shot_tick == 12:
		p1.hud_msgs.append(Fighter.HUD_COUNTER)
		p2.hud_msgs.append(Fighter.HUD_SHIELD)
		p2.hud_msgs.append(Fighter.HUD_EX_SHIELD)
	var step := int(_arg_str("--step=", "4"))
	if _shot_tick >= 10 and _shot_tick <= 170 and _shot_tick % step == 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_dir + "/combo_%03d.png" % _shot_tick)
	if _shot_tick > 172:
		get_tree().quit()

func _gbreak_demo() -> void:
	if _shot_tick == 1:
		p2.pos_x = p1.pos_x + 50 * Fighter.UNITS
		p2.guard_mode = 1
		p2.guard_gauge = maxf(10.0, float(_arg_str("--gauge=", "0")) * float(p2.guard_moon()["max"]))
		show_debug = false
		var seq := []
		for i in 9: seq.append(5)
		seq.append(5 | (InputBuffer.B << InputBuffer.BTN_SHIFT))
		for i in 34: seq.append(5)
		seq.append(5 | (InputBuffer.C << InputBuffer.BTN_SHIFT))
		for i in 150: seq.append(5)
		p1.scripted = seq
	if _shot_tick == 40:
		p2.guard_mode = 0
	var step := int(_arg_str("--step=", "2"))
	if _shot_tick >= 10 and _shot_tick <= 120 and _shot_tick % step == 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_dir + "/gbreak_%03d.png" % _shot_tick)
	if _shot_tick > 122:
		get_tree().quit()

func _resolve_hits() -> void:
	var mates := Pair.all(p1, p2).slice(2)
	var pre := mates.map(func(m: Fighter): return m.opponent.check_hit(m) if m.pup == Pair.BUSY else {})
	var atts := Fighter.resolve_hits(p1, p2)
	for i in mates.size():
		atts.append_array(Pair.resolve(mates[i], mates[i].opponent, pre[i]))
	for att in atts:
		_start_advantage(att)

func _start_advantage(att: Fighter) -> void:
	adv_track = true
	adv_t = 0
	adv_att_free = -1
	adv_def_free = -1
	adv_attacker = att

func _track_advantage() -> void:
	if not adv_track:
		return
	adv_t += 1
	var def := adv_attacker.opponent
	if adv_att_free < 0 and adv_attacker.actionable():
		adv_att_free = adv_t
	if adv_def_free < 0 and def.actionable():
		adv_def_free = adv_t
	if adv_att_free >= 0 and adv_def_free >= 0:
		adv_track = false
		adv_text = "%s %+d" % ["P1" if adv_attacker == p1 else "P2", adv_def_free - adv_att_free]
	elif adv_t > 300:
		adv_track = false

func _refill_health() -> void:
	for f: Fighter in [p1, p2]:
		if not hp_refill or f.hp >= f.max_hp or f.combo_hits > 0 or not f.actionable():
			_refill_t[f] = 0
			continue
		_refill_t[f] = int(_refill_t.get(f, 0)) + 1
		if _refill_t[f] >= REFILL_DELAY:
			f.refill_health()

var _demo_phase := 0
var _demo_t := 0
var _demo_shots := {}

func _attack_demo() -> void:
	p1.scripted.clear()
	var inp := 5
	_demo_t += 1
	var dist := absi(p2.pos_x - p1.pos_x) / Fighter.UNITS
	match _demo_phase:
		0:
			if p1.pattern in ["stand", "walk_fwd"] and dist > 80 and not p1.connected:
				inp = 6
			elif p1.pattern in ["stand", "walk_fwd"] and p2.combo_hits == 0:
				inp = 5 | 16
			elif p1.pattern == "5A" and p1.connected and p1.hitstop == 0:
				inp = 5 | 32
			elif p1.pattern == "5B" and p1.connected and p1.hitstop == 0:
				inp = 5 | 64
			if p1.pattern == "5A" and p1.hitstop > 0: _demo_shot("1_hit_5A")
			if p1.pattern == "5C" and p1.connected: _demo_shot("2_hit_5C")
			if _demo_t > 150: _demo_next(1)
		1:
			if _demo_t == 5: inp = 2 | 32
			if p2.blockstun > 0 and p2.hitstop > 0: _demo_shot("3_block_2B")
			if _demo_t > 70: _demo_next(2)
		2:
			if _demo_t == 2: p2.scripted = [8]
			if p2.stance == "air" and _demo_t < 8: inp = 5 | 16
			if p2.pattern == "hit_air" and p2.hitstun != 0 and p2.pos_y < -40 * Fighter.UNITS: _demo_shot("4_air_hit")
			if p2.pattern == "down": _demo_shot("5_down")
			if _demo_t > 150: _demo_next(3)
		3:  # 236A
			var q := [2, 3, 6 | 16]
			if _demo_t <= 3: inp = q[_demo_t - 1]
			if p1.pattern.begins_with("s") and p1.effects.size() > 0: _demo_shot("6_236A")
			if _demo_t > 90: _demo_next(4)
		4:
			if _demo_t == 2: inp = 6 | 16 | 128
			if p2.held_by != null and absf(p2.grab_rot) > 40: _demo_shot("7_throw")
			if p2.pattern == "down" and p2.pos_y == 0: _demo_shot("8_thrown_down")
			if _demo_t > 120: _demo_next(5)
		5:  # 623A
			var q := [6, 2, 3 | 16]
			if _demo_t <= 3: inp = q[_demo_t - 1]
			if p1.pos_y < -60 * Fighter.UNITS: _demo_shot("9_623A")
			if _demo_t > 90: _demo_next(6)
		6:
			if _demo_t < 20: inp = 6 if _demo_t % 4 != 2 else 5
			if p1.pattern == "dash" and sysfx.items.size() > 0: _demo_shot("10_dash_dust")
			if _demo_t > 60: _demo_next(7)
		7:
			if _demo_t == 1:
				var ad := "s200"
				for c in p1.data.get("commands", []):
					if String(c.get("motion", "")) == "41236" and p1.has_pattern(String(c.get("pattern", ""))):
						ad = String(c["pattern"]); break
				p1.set_pattern(ad)
			for e in p1.effects:
				if e.get("screen", false): _demo_shot("11_AD_lines")
			if p2.hitstun != 0 and p2.pos_y < -200 * Fighter.UNITS: _demo_shot("12_AD_launch")
			if _demo_t > 330: _demo_next(8)
		8:
			if _demo_t == 1 and not p1.has_pattern("s244"):
				get_tree().quit()
				return
			if _demo_t == 1:
				p2.pos_x = WALL_HALF - 30 * Fighter.UNITS; p1.pos_x = p2.pos_x - 90 * Fighter.UNITS
				p1.set_pattern("s244")
			if p2.hitstun == -1 and p2.vel_y < 0 and p2.pos_y < -30 * Fighter.UNITS: _demo_shot("13_22A_wall_bounce")
			if p2.pattern == "down": _demo_shot("14_22A_down")
			if _demo_t > 150: get_tree().quit()
	p1.scripted.append(inp)

func _demo_next(phase: int) -> void:
	_demo_phase = phase
	_demo_t = 0
	_reset()
	p2.guard_mode = 1 if phase == 1 else 0
	var gap := 25 if phase == 2 else (30 if phase == 4 else 45)
	p1.pos_x = -gap * Fighter.UNITS
	p2.pos_x = gap * Fighter.UNITS

func _demo_shot(name: String) -> void:
	if _demo_shots.has(name):
		return
	_demo_shots[name] = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shot_dir + "/" + name + ".png")

var _se_this_tick := {}
var _se_from := -1
func _drain_events() -> void:
	for f in Pair.all(p1, p2):
		for ev in f.sys_events:
			if ev["kind"] == "fx":
				sysfx.spawn(int(ev["n"]), int(ev["x"]), int(ev["y"]), int(ev["facing"]), float(ev.get("k", 1.0)), 0.0, ev.get("owner", null))
			elif ev["kind"] == "tfx":
				tracefx.spawn(String(ev["clip"]), int(ev["x"]), int(ev["y"]), int(ev["facing"]), f if ev["follow"] else null, ev.get("red", false))
			elif ev["kind"] == "screen":
				if int(ev["len"]) > 0:
					_screen_bg(f.player, int(ev["bg"]), int(ev["len"]))
			elif ev["kind"] == "fade":
				(fade_back if int(ev["layer"]) == 1 else fade_top).start(ev)
			elif ev["kind"] == "cutin":
				cutin.start(String(ev["img"]), int(ev["dir"]), bool(ev.get("bare", false)))
			elif ev["kind"] == "flame" or ev["kind"] == "frost":
				tracefx.puff(String(ev["kind"]), int(ev["x"]), int(ev["y"]))
			elif ev["kind"] == "dust":
				tracefx.dust(int(ev["x"]), int(ev["y"]), int(ev["f"]), ev["d"])
			elif ev["kind"] == "burst":
				tracefx.burst(int(ev["x"]), int(ev["y"]), int(ev.get("n", TraceFx.BURST_N)), ev.get("life", [10, 21]), int(ev.get("speed", 3000)))
			elif ev["kind"] == "se":
				if versus != null and versus.hush and int(ev["bank"]) == 1:
					continue
				if int(ev["bank"]) == 0:
					if _se_this_tick.has(int(ev["id"])):
						continue
					_se_this_tick[int(ev["id"])] = true
				_se_from = f.player
				f.sound_left = maxi(f.sound_left, ceili(sfx.play_event(ev) * 60.0))
		f.sys_events.clear()
	_se_from = -1
	if p1.mate == null and p2.mate == null:
		if (p1.draw_layer > p2.draw_layer) != (p1.get_index() > p2.get_index()) and p1.draw_layer != p2.draw_layer:
			world.move_child(p1, p2.get_index())
	else:
		var fs := Pair.all(p1, p2)
		var idx := fs.map(func(f): return f.get_index())
		idx.sort()
		fs.sort_custom(func(a, b): return a.draw_layer < b.draw_layer or a.draw_layer == b.draw_layer and a.get_index() < b.get_index())
		for i in fs.size():
			world.move_child(fs[i], idx[i])
	fade_back.tick(_both_frozen())
	fade_top.tick(_both_frozen())
	sysfx.tick()
	tracefx.tick()
	for ev in sysfx.sounds:
		if not _se_this_tick.has(int(ev["id"])):
			_se_this_tick[int(ev["id"])] = true
			sfx.play_event(ev)
	sysfx.sounds.clear()
	for s in sysfx.screens:
		_screen_bg(s[0], s[1], s[2])
	sysfx.screens.clear()
	_se_this_tick.clear()
	combo_hud.tick([p1, p2])

func _screen_bg(who: int, bg: int, n: int) -> void:
	var k := [who, bg]
	if not screen_bgs.has(k):
		screen_bgs[k] = [0, 0]
	screen_bgs[k][0] = n

const START_METER := 10000
static func _start_meter(f: Fighter) -> int:
	return f.meter_cap() - 1 if Fighter.meter_infinite else START_METER

func _reset() -> void:
	if mode != "versus":
		for f in [p1, p2]:
			f.meter = _start_meter(f)
	sysfx.clear()
	combo_hud.clear()
	tracefx.clear()
	adv_track = false
	adv_text = ""
	for f in Pair.all(p1, p2):
		if f.holding != null: f.drop_held()
		f.effects.clear()
		f.draw_layer = Fighter.DRAW_LAYER; f.hide_mate = false; f.out_of_play = 0
		f.vars.clear()
		f.proj_counts.clear()
		f.grab_rot = 0.0
		f.refill_health()
		f.hitstun = 0; f.blockstun = 0; f.hitstop = 0; f.freeze = 0; f.slow_left = 0
		f.flash_t = 0; f.start_circuit(Fighter.CIRCUIT_NORMAL, 0, 0); f.meter_penalty_t = 0; f.circuit_pending = false; f.circuit_pause = 0; f.circuit_hold = 0; f.pay_cost = 0; f.combo_meter = 100; f.spark_lock = false; f.auto_spark = false; f.la_pending = false; f.reverse_pen = 0; f.reverse_pen_t = 0; f.reverse_la = false; f.counter_state = 0; f.reduce_t = 0; f.reduce_lock_t = 0; f.strike_inv_t = 0; f.throw_inv_t = 0; f.armor_t = 0; f.armor_flash = 0; f.added_fx = 0; f.added_t = 0; f.glow_t = 999; f.auto_t = 0; f.auto_seq = []; f.ghost = []; f.print_mode = -1; f.prints.clear(); f.trail.clear(); f.auras.clear(); f.act_flash = 0; f.jitter = 0; f.intro_done = false; f.sound_left = 0; f.pose_done = false
		f.combo_end()
		f.guard_reset()
		f.vel_x = 0; f.vel_y = 0; f.acc_x = 0; f.acc_y = 0; f.pos_y = 0; f.slide_reset()
		f.stance = "stand"
		f.air_from_vec = false
		f.set_pattern("stand")
	for f in [p1, p2]:
		if f.form != 0:
			Pair.swap(f)
	p1.pos_x = -110 * Fighter.UNITS; p1.facing = 1
	p2.pos_x = 110 * Fighter.UNITS; p2.facing = -1
	cam.reset()
	Fighter.camera_cmds.clear()
	shake_px = Vector2.ZERO
	for f in [p1, p2]:
		f.sep_prev_x = f.pos_x
		f.tag_state = 0
		if f.mate != null:
			f.mate.pos_x = f.pos_x - f.facing * Pair.START_BACK; f.mate.facing = f.facing; f.mate.pup = Pair.IDLE
	Fighter.shake_t = 0
	screen_bgs.clear(); black_fade_t = 0
	round_left = ROUND_FRAMES; timer_hold = 0
	cutin.stop()
	fade_back.clear(); fade_top.clear()
	snap_interp = true

func _resolve_push() -> void:
	Fighter.resolve_push(p1, p2)

func _clamp_positions() -> void:
	Fighter.resolve_walls(p1, p2, WALL_HALF, SEPARATION_HALF)
	for f in [p1, p2]:
		if f.mate != null:
			Fighter.mate_walls(f.mate, WALL_HALF)

func _update_camera(hold := false) -> void:
	if not hold:
		for c: Array in Fighter.camera_cmds:
			cam.callv("command", c)
		Fighter.camera_cmds.clear()
		cam.step(p1.pos_x, p1.pos_y, p2.pos_x, p2.pos_y, p1.held_by_body() or p1.out_of_play != 0, p2.held_by_body() or p2.out_of_play != 0)
		if cam.snapped:
			snap_interp = true
		shake_px = Vector2(Fighter.shake_offset()) / float(Fighter.UNITS) / cam.view_zoom
	Fighter.screen_origin = Vector2i(cam.x, cam.y)
	Fighter.view_zoom = cam.view_zoom
	Fighter.edge_zoom = cam.zoom
	Fighter.shake_tick()

func _camera_held(frozen: bool) -> bool:
	return frozen or (p1.slow_left > 0 and p2.slow_left > 0 and p1.slow_phase != 1)

func _both_frozen() -> bool:
	return p1.freeze > 0 and p2.freeze > 0

func _render() -> void:
	music.duck(p1.bgm_off or p2.bgm_off)
	var pivot := Vector2(SCREEN_W / 2.0, FLOOR_Y)
	var cam_px := Vector2(cam.x, cam.y) / float(Fighter.UNITS) - shake_px
	world_pos0 = pivot - cam_px
	if cam.view_zoom == 1.0:
		world_pos0 = world_pos0.round()
	var zoom_shift := pivot * (1.0 - cam.view_zoom)
	world.scale = Vector2(cam.view_zoom, cam.view_zoom)
	world.position = zoom_shift + world_pos0 * cam.view_zoom
	Fighter.view_pos = world.position
	for n: Node2D in [stage_back, stage_front, overlay]:
		n.scale = world.scale
		n.position = zoom_shift
	for f: Fighter in Pair.all(p1, p2):
		f.sync_view()
	stage_back.place(pivot, cam_px, cam.view_zoom == 1.0)
	stage_front.place(pivot, cam_px, cam.view_zoom == 1.0)
	queue_redraw()
	overlay.queue_redraw()
	hud.visible = (show_debug or paused) and not menu.is_open()
	history_label.visible = show_debug and not menu.is_open()
	ModCode.frame(self)
	if versus != null:
		versus.visible = not menu.is_open()
	if snap_interp:
		reset_physics_interpolation()
		snap_interp = false
	var lines: Array[String] = []
	if paused:
		lines.append(Loc.t("PAUSED   [Esc] resume   [.] step one frame"))
	if show_debug:
		lines.append_array([_debug_text(p1, "P1"), _debug_text(p2, "P2"), _combat_text()])
		history_label.text = Loc.t("P1 input: ") + _history_string(p1)
	hud.text = "\n".join(lines)

func _debug_text(f: Fighter, tag: String) -> String:
	var st := ""
	if f.held_by != null: st = Loc.t("   grabbed")
	elif f.hitstun != 0: st = Loc.t("   hitstun %s") % (Loc.t("until landing") if f.hitstun < 0 else str(f.hitstun))
	elif f.blockstun != 0: st = Loc.t("   blockstun %d") % f.blockstun
	elif f.shield_cancel: st = Loc.t("   shield")
	return "%s  %s[%d] %d/%d   v=(%d, %d)%s" % [
		tag, f.pattern, f.frame_idx, f.frame_time, int(f.cur()["dur"]), f.vel_x, f.vel_y, st]

func _combat_text() -> String:
	var s := Loc.t("distance %d px") % (absi(p1.pos_x - p2.pos_x) / Fighter.UNITS)
	var victim := p2 if p2.combo_hits > 0 or p1.combo_hits == 0 else p1
	if victim.combo_hits > 0:
		s += Loc.t("   scaling %d%%") % victim.combo_prorate
	return s + (Loc.t("   advantage: ") + adv_text if adv_text != "" else "")

func _history_string(f: Fighter) -> String:
	var parts: Array[String] = []
	var last := ""
	var run := 0
	for i in 40:
		var k := str(f.buffer.dir(f.facing, i))
		var b := f.buffer.buttons(i)
		for n in 4:
			if b & (1 << n): k += "ABCD"[n]
		if k == last:
			run += 1
			continue
		if last != "":
			parts.append("%s×%d" % [last, run])
		last = k
		run = 1
	parts.append("%s×%d" % [last, run])
	return "  ".join(parts.slice(0, 10))

func _draw() -> void:
	if stage_idx >= 0:
		return
	var ox := world_pos0.x
	var FLOOR_Y := world_pos0.y
	draw_rect(Rect2(0, 0, SCREEN_W, SCREEN_H), Color("141a26"))
	for i in 12:
		var t := i / 12.0
		draw_rect(Rect2(0, FLOOR_Y - 300 + i * 25, SCREEN_W, 25), Color("1b2436").lerp(Color("2a2f4a"), t))
	draw_rect(Rect2(0, FLOOR_Y, SCREEN_W, SCREEN_H - FLOOR_Y), Color("232a3a"))
	draw_line(Vector2(0, FLOOR_Y), Vector2(SCREEN_W, FLOOR_Y), Color("6a7fa8"), 2.0)
	var half_px := STAGE_HALF / Fighter.UNITS
	for x in range(-half_px, half_px + 1, 32):
		var sx := ox + x
		if sx < -2 or sx > SCREEN_W + 2:
			continue
		var big := x % 128 == 0
		draw_line(Vector2(sx, FLOOR_Y), Vector2(sx, FLOOR_Y + (14 if big else 6)), Color("6a7fa8"), 1.0)
		if big:
			draw_line(Vector2(sx, FLOOR_Y - 300), Vector2(sx, FLOOR_Y), Color(1, 1, 1, 0.04), 1.0)
	for h in range(64, 320, 64):
		draw_line(Vector2(0, FLOOR_Y - h), Vector2(8, FLOOR_Y - h), Color("6a7fa8"), 1.0)
	for wx in [-half_px, half_px]:
		var sx: float = ox + wx
		if sx >= 0 and sx <= SCREEN_W:
			draw_rect(Rect2(sx - (8 if wx > 0 else 0), 0, 8, FLOOR_Y), Color("3a2030"))

func _draw_overlay() -> void:
	var ox := world_pos0.x
	var FLOOR_Y := world_pos0.y
	if show_debug:
		for f: Fighter in Pair.all(p1, p2):
			var fx := ox + f.pos_x / 128.0
			var fy := FLOOR_Y + f.pos_y / 128.0
			_box(f.push_box(), ox, FLOOR_Y, Color(1, 1, 0, 0.5))
			overlay.draw_line(Vector2(fx - 4, fy), Vector2(fx + 4, fy), Color.WHITE, 1.0)
			for b in f.world_boxes("hurt"):
				_box(b, ox, FLOOR_Y, Color(0.3, 0.6, 1.0))
			for b in f.world_boxes("hit"):
				_box(b, ox, FLOOR_Y, Color(1.0, 0.2, 0.2))

func _box(b: Array, ox: float, fy: float, c: Color) -> void:
	var r := Rect2(ox + b[0] / 128.0, fy + b[1] / 128.0, (b[2] - b[0]) / 128.0, (b[3] - b[1]) / 128.0)
	overlay.draw_rect(r, Color(c, 0.18), true)
	overlay.draw_rect(r, Color(c, 0.8), false, 1.0)


func _setup_input() -> void:
	Settings.ensure()
	_bind("guard_toggle", [KEY_F6], [], 0)
	_bind("hitstop_toggle", [KEY_F7], [], 0)
	_bind("sfx_toggle", [KEY_N], [], 0)
	_bind("meter_toggle", [KEY_F8], [], 0)
	_bind("tech_toggle", [KEY_F9], [], 0)
	_bind("pause", [KEY_ESCAPE], [], 0)
	_bind("menu", [KEY_TAB], [JOY_BUTTON_START], 0)
	_bind("step", [KEY_PERIOD], [], 0)
	_bind("reset", [KEY_R], [], 0)
	_bind("debug", [KEY_F1], [], 0)
	_bind("dummy_toggle", [KEY_F2], [], 0)
	_bind("sprites_toggle", [KEY_F3], [], 0)
	_bind("stage_next", [KEY_F5], [], 0)
	_bind("music_next", [KEY_F4], [], 0)
	_bind("music_mute", [KEY_M], [], 0)
	_bind("music_vol_up", [KEY_EQUAL], [], 0)
	_bind("music_vol_down", [KEY_MINUS], [], 0)

func _bind(action: String, keys: Array, buttons: Array, device: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		j.device = device
		InputMap.action_add_event(action, j)
