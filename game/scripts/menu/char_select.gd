extends Control

const W := 640.0
const H := 480.0
const FrameScript := preload("res://scripts/menu/frame.gd")
const Exit := preload("res://scripts/menu/select_exit.gd")
const Hud := preload("res://scripts/hud/hud.gd")

const MOONS := ["", "_h", "_f"]
const MOON_NAMES := ["CRESCENT", "HALF", "FULL"]
const MOON_LETTERS := ["C", "H", "F"]

const INK := Color(0.30, 0.28, 0.46)
const VIOLET := Color(0.50, 0.38, 0.92)
const LILAC := Color(0.80, 0.72, 1.0)
const ICON_ORDER := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 17, 18, 19, 20,
	22, 23, 28, 25, 29, 30, 31, 32, 33, -1, -1, 34, 35, -1, 51]
const COLS := 8
const RANDOM := "random"
const RANDOM_INFO := {"jp": "おまかせ", "en": "RANDOM", "desc": "A random fighter, moon and color. You can roll again.", "stars": 0}
const P_COL := [Color(1.0, 0.50, 0.78), Color(0.45, 0.62, 1.0)]

enum {PH_P1, PH_P2, PH_STAGE}
var phase := PH_P1
var net: Net = null
var me := 0
var net_ready := [false, false]
var sent := {}
var bot_t := 1.2
var net_stages := false

func _turn(i: int) -> bool:
	return phase == i if net == null else not net_ready[i]

func _is_done(i: int) -> bool:
	return phase > i if net == null else net_ready[i]
var bases: Array = []
var open := {}
var cur := [0, 0]
var moon_pick := [false, false]
var rolled := ["", ""]
var by_roll := [false, false]
var deny_t := [0.0, 0.0]
var moon := [0, 0]
var stages: Array = []
var stage_i := 0
var t := 0.0
var fade := 1.0
var leaving := ""              # "go" / "back"
var exit: Exit = null

const MUSIC_INTRO := "res://ui_music/select_intro.ogg"
const MUSIC_LOOP := "res://ui_music/select_loop.ogg"
const MUSIC_END := "res://ui_music/select_end.ogg"
const MUSIC_BPM := 100.0
const MUSIC_FULL := "res://ui_music/select_full.wav"
const FULL_LOOP := [5.15, 7.55]
const FULL_BAR := 2.75
const END_TAIL := 2.4
var music: AudioStreamPlayer
var nav := MenuNav.new()
var _from_intro := false
var _sharp_left := []
var music_end_t := -1.0
var music_wait := 0.0
var _tex := {}
static var _soft_stamp := 0
static var _edges := {}
static var _ready_soft := {}
var _stop_soft := [false]
var _soft := {}
var fig_t := [1.0, 1.0]
var card_y := []
var ready_t := [0.0, 0.0]
var preview_vp: SubViewport
var lost_view: Node2D
var preview: StageView
var font_jp: Font
var font_serif: Font
var font_light: Font
var font_reg: Font
var font_num: Font
var pal := [0, 0]
var pal_view: Array = []

class PalPreview extends Node2D:
	var skin: SpriteSkin
	var row := 0
	var flip := 1.0
	var who := ""
	var stand: Array = []
	var fi := 0
	var ft := 0.0
	func watch(w: String) -> void:
		if who != w:
			who = w
			stand = []
			fi = 0
			ft = 0.0
		if stand.is_empty() and skin != null and not SpriteSkin.loading(w):
			stand = SpriteSkin.char_data(w).get("patterns", {}).get("stand", {}).get("frames", [])
	func step(dt: float) -> void:
		if stand.is_empty():
			return
		ft += dt * 60.0
		for _i in stand.size():
			var d := maxf(float(stand[fi].get("dur", 1)), 1.0)
			if ft < d:
				return
			ft -= d
			var nx = stand[fi].get("next")
			fi = int(nx["goto"]) if nx is Dictionary and nx.has("goto") else fi + 1
			if fi < 0 or fi >= stand.size():
				fi = 0
		ft = 0.0
	func _ready() -> void:
		var m := ShaderMaterial.new()
		m.shader = SpriteSkin.pal_shader(false)
		material = m
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	func _draw() -> void:
		if skin == null:
			return
		var fr := skin.frames(0)
		if fr.is_empty():
			return
		var f: Dictionary = fr[0]
		if not stand.is_empty():
			var sp: Array = stand[fi].get("spr", [0, 0])
			var own := skin.frames(int(sp[0]))
			if int(sp[1]) < own.size():
				f = own[int(sp[1])]
		var spr := int(f["spr"])
		if not skin.textures.has(spr):
			return
		skin.apply_palette(material as ShaderMaterial, row)
		var tex: Texture2D = skin.textures[spr]
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(flip, 1.0))
		var pos: Vector2 = (skin.offsets[spr] + Vector2(int(f["ox"]), int(f["oy"]))) * skin.scale
		skin.draw_spr(self, spr, Rect2(pos, tex.get_size() * skin.scale), Color.WHITE)

func _ready() -> void:
	Settings.ensure()
	if not FrameScript.active():
		var w := get_window()
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_preset(Control.PRESET_FULL_RECT)
	font_jp = _font(["Yu Mincho", "MS Mincho", "Yu Gothic"], 600)
	font_serif = _font(["Georgia", "Times New Roman"], 400)
	font_light = _font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = _font(["Segoe UI", "Arial"], 400)
	font_num = _font(["Bahnschrift", "Segoe UI"], 600)
	for n in Main.char_list():
		var b := _base(n)
		if Roster.has(b):
			open[b] = true
	bases = Roster.ids().filter(func(b): return Roster.info(b).has("id"))
	bases.append(RANDOM)
	bases.append_array(Roster.ids().filter(func(b): return not Roster.info(b).has("id") and open.has(b)))
	card_y.resize(bases.size()); card_y.fill(0.0)
	var p1: String = Main.menu_p1 if Main.menu_p1 != "" else "shiki"
	var p2: String = Main.menu_p2 if Main.menu_p2 != "" else p1
	for i in 2:
		var who: String = [p1, p2][i]
		cur[i] = maxi(bases.find(_base(who)), 0)
		moon[i] = maxi(MOONS.find(who.substr(_base(who).length())), 0)
		_fix_moon(i)
	pal = Main.menu_pal.duplicate()
	if Net.cur != null:
		net = Net.cur
		me = net.me()
		phase = me
		net.to_select = false
		if not net.my_pick.is_empty():
			var w: String = net.my_pick[0]
			cur[me] = maxi(bases.find(_base(w)), 0)
			moon[me] = maxi(MOONS.find(w.substr(_base(w).length())), 0)
			_fix_moon(me)
			pal[me] = net.my_pick[1]
	for i in 2:
		var pv := PalPreview.new()
		pv.flip = 1.0 if i == 0 else -1.0
		pv.scale = Vector2(0.5, 0.5)
		pv.position = Vector2(PAL_X[i], PAL_FEET_Y)
		pv.visible = false
		add_child(pv)
		pal_view.append(pv)
	lost_view = Node2D.new()
	add_child(lost_view)
	lost_view.draw.connect(_draw_lost)
	stages = StageView.list()
	stage_i = maxi(stages.find(Main.menu_stage), 0)
	if _soft_stamp != Mods.stamp:
		_soft_stamp = Mods.stamp
		_ready_soft.clear()
	preview_vp = SubViewport.new()
	preview_vp.size = Vector2i(1280, 960)
	preview_vp.size_2d_override = Vector2i(640, 480)
	preview_vp.size_2d_override_stretch = true
	preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(preview_vp)
	preview = StageView.new()
	preview_vp.add_child(preview)
	_load_stage()
	_panels()
	_start_music()
	SpriteSkin.request("effect")
	_warm_cutins()
	SfxPlayer.preload_dir(SfxPlayer.COMMON_DIR)

func _start_music() -> void:
	if Mods.exists(MUSIC_FULL):
		var w := UiTrack.open(MUSIC_FULL) as AudioStreamWAV
		if w != null:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = int(FULL_LOOP[0] * w.mix_rate)
			w.loop_end = int(FULL_LOOP[1] * w.mix_rate)
			_play_music(w)
			return
	var st := []
	for p in [MUSIC_INTRO, MUSIC_LOOP, MUSIC_END]:
		if not Mods.exists(p):
			return
		var o := AudioStreamOggVorbis.load_from_file(Mods.file(p))
		if o == null:
			return
		o.bpm = MUSIC_BPM
		o.bar_beats = 4
		st.append(o)
	st[1].loop = true
	var ia := AudioStreamInteractive.new()
	ia.clip_count = 3
	for i in 3:
		ia.set_clip_name(i, [&"intro", &"loop", &"end"][i])
		ia.set_clip_stream(i, st[i])
	ia.set_clip_auto_advance(0, AudioStreamInteractive.AUTO_ADVANCE_ENABLED)
	ia.set_clip_auto_advance_next_clip(0, 1)
	ia.initial_clip = 0
	ia.add_transition(0, 2, AudioStreamInteractive.TRANSITION_FROM_TIME_END,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	ia.add_transition(1, 2, AudioStreamInteractive.TRANSITION_FROM_TIME_NEXT_BAR,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	_play_music(ia)

func _play_music(s: AudioStream) -> void:
	music = AudioStreamPlayer.new()
	music.stream = s
	music.volume_db = Settings.MUSIC_BASE_DB
	music.bus = &"Music"
	add_child(music)
	music.play()

func _finish_music() -> void:
	exit = Exit.new(self)
	if music == null or not music.playing:
		music_end_t = END_TAIL
		return
	if music.stream is AudioStreamWAV:
		music.stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		return
	var pb := music.get_stream_playback() as AudioStreamPlaybackInteractive
	pb.switch_to_clip(2)

func _skip_bars() -> void:
	if music == null or not music.stream is AudioStreamWAV or music_end_t >= 0.0:
		return
	var at := music.get_playback_position()
	if at >= FULL_BAR and at < FULL_LOOP[0]:
		music.seek(at + (FULL_LOOP[1] - FULL_BAR if _from_intro else FULL_LOOP[1] - FULL_LOOP[0]))
	elif at < FULL_BAR:
		_from_intro = true

func _music_ending() -> bool:
	if music == null:
		return false
	if music.stream is AudioStreamWAV:
		return music.get_playback_position() >= FULL_LOOP[1]
	var pb := music.get_stream_playback() as AudioStreamPlaybackInteractive
	return pb != null and pb.get_current_clip_index() == 2

static func _font(names: Array, weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

static func _base(who: String) -> String:
	return who.trim_suffix("_h").trim_suffix("_f")

func _open(i: int) -> bool:
	return open.has(bases[i]) and _locked_why(i) == ""

func _locked_why(i: int) -> String:
	return net.locked_who.get(bases[i], "") if net != null else ""

func _info(i: int) -> Dictionary:
	var b: String = bases[i]
	if b == RANDOM:
		return RANDOM_INFO
	if open.has(b):
		if _locked_why(i) != "":
			return {"jp": Roster.jp(b), "en": Roster.en(b), "desc": Loc.t("Locked in this room. ") + _locked_why(i), "stars": 0}
		return Roster.info(b).merged({"desc": "", "jp": "", "en": Roster.en(b)})
	return {"jp": Roster.jp(b), "en": Roster.en(b), "desc": Loc.t("This fighter is not in the game yet."), "stars": 0}

func _roll(p: int) -> void:
	var pool := range(bases.size()).filter(func(i): return _open(i) and bases[i] != "proto" and bases[i] != rolled[p])
	if pool.is_empty():
		return
	cur[p] = pool.pick_random()
	rolled[p] = bases[cur[p]]
	moon[p] = _moons(bases[cur[p]]).pick_random()
	pal[p] = randi() % maxi(_pal_count(p), 1)
	fig_t[p] = 0.0
	_panels()

func _unpick(p: int) -> void:
	moon_pick[p] = false
	if by_roll[p]:
		by_roll[p] = false
		cur[p] = bases.find(RANDOM)
		_fix_moon(p)
		fig_t[p] = 0.0
		_panels()

func _who(i: int) -> String:
	return bases[cur[i]] + MOONS[moon[i]]

func _moons(b: String) -> Array:
	var out := []
	for m in MOONS.size():
		if Mods.exists(SpriteSkin.char_json(b + MOONS[m])) or (m == 0 and b == "proto"):
			out.append(m)
	return out if not out.is_empty() else [0]

func _fix_moon(i: int) -> void:
	var ms := _moons(bases[cur[i]])
	if not moon[i] in ms:
		moon[i] = ms[0]

func _texture(p: String, soften := false) -> Texture2D:
	var key := p + ("~" if soften else "")
	if soften:
		return _ready_soft[key] if _ready_soft.has(key) else _soft_texture(p, key)
	if not _tex.has(key):
		var img := Image.load_from_file(Mods.file(p)) if Mods.exists(p) else null
		_tex[key] = ImageTexture.create_from_image(img) if img != null else null
	return _tex[key]

func _soft_texture(p: String, key: String) -> Texture2D:
	if not _soft.has(key):
		if not Mods.exists(p):
			_ready_soft[key] = null
			return null
		var out := []
		var stop := _stop_soft
		var edges := _edges
		edges[key] = [false, false]
		_soft[key] = [WorkerThreadPool.add_task(func():
			if stop[0]:
				return
			var img := Image.load_from_file(Mods.file(p))
			if img != null:
				edges[key] = _cut_edges(img)
			out.append(img), true), out]
	var job: Array = _soft[key]
	if not WorkerThreadPool.is_task_completed(job[0]):
		return null
	WorkerThreadPool.wait_for_task_completion(job[0])
	_soft.erase(key)
	_ready_soft[key] = ImageTexture.create_from_image(job[1][0]) if job[1][0] != null else null
	return _ready_soft[key]

func _warm_cutins() -> void:
	var order := [cur[0], cur[1]] + range(bases.size())
	for i in order:
		if bases[i] == RANDOM:
			continue
		if not i in _sharp_left and (_open(i) or Roster.info(bases[i]).has("id")):
			_sharp_left.append(i)
		if _open(i):
			_cutin(bases[i])
		else:
			_locked_cutin(i)

func _sharpen(i: int) -> bool:
	if bases[i] == RANDOM or (not _open(i) and not Roster.info(bases[i]).has("id")):
		return false
	var p := _art_path(bases[i]) if _open(i) else _cut_path(i)
	var tex := _texture(p, true)
	HiArt.upgrade(tex, p)
	return HiArt.pending(tex)

func _cell(i: int) -> Vector2:
	return Vector2(i % _cols(), i / _cols())

func _warm_sharp() -> void:
	if not HiArt.on() or _sharp_left.is_empty() or HiArt.jobs() >= clampi(OS.get_processor_count() - 2, 2, 8):
		return
	var best := -1
	var near := INF
	for i: int in _sharp_left:
		var d := minf(_cell(i).distance_to(_cell(cur[0])), _cell(i).distance_to(_cell(cur[1])))
		if d < near and _texture(_art_path(bases[i]) if _open(i) else _cut_path(i), true) != null:
			near = d
			best = i
	if best >= 0:
		_sharp_left.erase(best)
		_sharpen(best)

func _exit_tree() -> void:
	_stop_soft[0] = true
	for job in _soft.values():
		WorkerThreadPool.wait_for_task_completion(job[0])
	_soft.clear()

static func _cut_edges(img: Image) -> Array:
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	return [range(0, w, 4).any(func(x): return img.get_pixel(x, 0).a > 0.1), range(0, h, 4).any(func(y): return img.get_pixel(w - 1, y).a > 0.1)]

func _art_path(who: String) -> String:
	who = _base(who)
	return "res://sprites/%s/cutin/%s.png" % [who, Roster.art(who, "select").get("image", "00")]

func _cut_path(i: int) -> String:
	return "res://sprites/select/cut_%02d.png" % Roster.info(bases[i])["id"]

func _cutin(who: String) -> Texture2D:
	return _texture(_art_path(who), true)

func _locked_cutin(i: int) -> Texture2D:
	if not Roster.info(bases[i]).has("id"):
		return null
	return _texture(_cut_path(i), true)

func _load_stage() -> void:
	if not stages.is_empty():
		preview.load_stage(stages[stage_i])

func _panels() -> void:
	if FrameScript.active():
		FrameScript.current.show_fighters(_who(0), _who(1))


func _command(c: String) -> void:
	if leaving != "" or fade > 0.6:
		return
	if net != null and not net.alive():
		if c == "accept" or c == "cancel":
			leaving = "back"
		return
	var p := mini(phase, 1) if net == null else me
	if net != null:
		if phase == PH_STAGE and me != 0 and c != "cancel":
			return
		if net_ready[me] and phase != PH_STAGE and c != "cancel":
			return
		if not net.mods_ready and c != "cancel":
			return
	match c:
		"left", "right", "up", "down":
			var d := -1 if c == "left" or c == "up" else 1
			if phase == PH_STAGE:
				if c == "left" or c == "right":
					if not stages.is_empty():
						stage_i = posmod(stage_i + d, stages.size())
						_load_stage()
			elif moon_pick[p]:
				if c == "left" or c == "right":
					var n := _pal_count(p)
					if n > 1:
						pal[p] = posmod(pal[p] + d, n)
				else:
					var ms := _moons(bases[cur[p]])
					if ms.size() > 1:
						moon[p] = ms[posmod(ms.find(moon[p]) + d, ms.size())]
						fig_t[p] = 0.0
						_panels()
			else:
				var n := bases.size()
				if c == "left" or c == "right":
					cur[p] = posmod(cur[p] + d, n)
				else:
					var cols := _cols()
					var col: int = cur[p] % cols
					var rows := ceili(float(n) / cols)
					var row: int = posmod(cur[p] / cols + d, rows)
					cur[p] = mini(row * cols + col, n - 1)
				_fix_moon(p)
				fig_t[p] = 0.0
				_panels()
		"accept":
			if phase != PH_STAGE and not moon_pick[p]:
				by_roll[p] = bases[cur[p]] == RANDOM
				if by_roll[p]:
					_roll(p)
			if phase == PH_STAGE and net != null:
				net.start_match(_who(0), _who(1), pal, stages[stage_i] if not stages.is_empty() else "bg01")
			elif phase == PH_STAGE:
				leaving = "go"
				_finish_music()
			elif not _open(cur[p]):
				deny_t[p] = 1.0
			elif not moon_pick[p] and (_moons(bases[cur[p]]).size() > 1 or _pal_count(p) > 1):
				moon_pick[p] = true
				var n := _pal_count(p)
				if n > 0:
					pal[p] = posmod(pal[p], n)
				if p == 1 and n > 1 and bases[cur[0]] == bases[cur[1]] and pal[1] == pal[0]:
					pal[1] = (pal[0] + 1) % n
			else:
				moon_pick[p] = false
				if net != null:
					net_ready[p] = true
				else:
					phase += 1
		"cancel":
			if net != null:
				if net_ready[me]:
					net_ready[me] = false
					moon_pick[me] = true
				elif moon_pick[me]:
					_unpick(me)
				else:
					leaving = "back"
			elif phase != PH_STAGE and moon_pick[p]:
				_unpick(p)
			elif phase == PH_P1:
				leaving = "back"
			else:
				phase -= 1

func _go() -> void:
	if leaving == "back" and net != null:
		if net.room() and net.state != Net.CLOSED:
			if net.lost == "":
				net.quit_match()
			FrameScript.change_scene(self, "res://scenes/lobby.tscn")
			return
		Net.back_online = true
		net.drop()
	if leaving == "back":
		FrameScript.change_scene(self, "res://scenes/menu.tscn")
		return
	if net == null:
		Main.menu_p1 = _who(0)
		Main.menu_p2 = _who(1)
		Main.menu_pal = pal.duplicate()
	if net == null and not stages.is_empty():
		Main.menu_stage = stages[stage_i]
	if exit == null:
		Exit.Night.carry_t = -1.0
	FrameScript.change_scene(self, "res://scenes/vs.tscn")


func _net_step(dt: float) -> void:
	if leaving != "":
		return
	var p := net.take_scene()
	if p != "":
		leaving = "room"
		FrameScript.change_scene(self, p)
		return
	if not net.alive():
		return
	if net.go:
		net.go = false
		leaving = "go"
		_finish_music()
		return
	if net.mods_ready and not net_stages:
		net_stages = true
		var was: String = stages[stage_i] if not stages.is_empty() else ""
		stages = net.stages()
		stage_i = maxi(stages.find(was), 0)
		_load_stage()
	var o := 1 - me
	var s: Dictionary = net.peer_sel
	if not s.is_empty():
		var was := _who(o)
		cur[o] = maxi(bases.find(s["who"]), 0)
		moon[o] = clampi(s["moon"], 0, 2)
		_fix_moon(o)
		pal[o] = s["pal"]
		moon_pick[o] = s["pick"]
		net_ready[o] = s["ready"] and _open(cur[o])
		if _who(o) != was:
			fig_t[o] = 0.0
			_panels()
		if me != 0 and stages.has(s["stage"]) and stages[stage_i] != s["stage"]:
			stage_i = stages.find(s["stage"])
			_load_stage()
	phase = PH_STAGE if net_ready[0] and net_ready[1] else me
	if Net.bot_plays:
		_net_bot(dt)
	var mine := {"m": "sel", "who": bases[cur[me]], "moon": moon[me], "pal": pal[me], "pick": int(moon_pick[me]), "ready": int(net_ready[me]), "stage": stages[stage_i] if not stages.is_empty() else ""}
	if mine != sent:
		sent = mine
		net.send_msg(mine)

func _net_bot(dt: float) -> void:
	bot_t -= dt
	if bot_t > 0.0 or fade > 0.5:
		return
	bot_t = 0.8
	if phase == PH_STAGE:
		_command("accept")
	elif not net_ready[me]:
		if not moon_pick[me]:
			var free := range(bases.size()).filter(func(i): return _open(i))
			cur[me] = free[randi() % free.size()]
			_fix_moon(me)
			_panels()
		_command("accept")

func _process(dt: float) -> void:
	t += dt
	for c in nav.poll(dt):
		if net == null or DisplayServer.window_is_focused():
			_command(c)
	if net != null:
		_net_step(dt)
	for i in 2:
		if _open(cur[i]) and (_cutin(_who(i)) == null and _soft.size() > 0 or _sharpen(cur[i])):
			fig_t[i] = 0.0
		else:
			fig_t[i] = minf(fig_t[i] + dt * 3.0, 1.0)
		var on := _is_done(i)
		ready_t[i] = clampf(ready_t[i] + (dt * 4.0 if on else -dt * 6.0), 0.0, 1.0)
		deny_t[i] = maxf(deny_t[i] - dt * 3.0, 0.0)
		pal_view[i].step(dt)
	_warm_sharp()
	for i in bases.size():
		var want := 1.0 if (cur[0] == i or cur[1] == i) else 0.0
		card_y[i] = lerpf(card_y[i], want, 1.0 - exp(-dt * 14.0))
	if preview != null:
		preview.tick()
		var pan := Vector2(sin(t * 0.25) * 140.0, -40.0)
		preview.place(Vector2(320, 420) + pan, pan, true)
	if exit != null:
		exit.step(dt, music_end_t if music != null and music.playing else -1.0)
	if leaving == "go":
		_skip_bars()
		if music_end_t < 0.0 and _music_ending():
			music_end_t = 0.0
		elif music_end_t >= 0.0:
			music_end_t += dt
		music_wait += dt
		if music_end_t >= END_TAIL or music_wait > 4.0:
			fade = minf(fade + dt * 1.1, 1.0)
		if fade >= 1.0:
			_go()
			leaving = "-"
	elif leaving != "":
		fade = minf(fade + dt * 2.6, 1.0)
		if music != null:
			music.volume_db = lerpf(Settings.MUSIC_BASE_DB, -60.0, fade)
		if fade >= 1.0:
			_go()
			leaving = "-"
	else:
		fade = maxf(fade - dt * 1.8, 0.0)
	queue_redraw()

const PAL_X := [272.0, 372.0]
const PAL_FEET_Y := 233.0

func _pal_count(i: int) -> int:
	if not _open(cur[i]) or not SpriteSkin.exists(_who(i)):
		return 0
	return SpriteSkin.palettes(_who(i))

func _update_pal_views() -> void:
	for i in 2:
		var pv: PalPreview = pal_view[i]
		var on: bool = (_is_done(i) or (_turn(i) and moon_pick[i])) and _open(cur[i]) and SpriteSkin.exists(_who(i))
		if on:
			SpriteSkin.request(_who(i))
			SfxPlayer.preload_dir(SpriteSkin.dir_for(_who(i)) + "se/")
			pv.skin = SpriteSkin.peek(_who(i))
			on = pv.skin != null
			pv.watch(_who(i))
		pv.visible = on
		if not on:
			continue
		pv.row = pal[i]
		pv.modulate = Color(1, 1, 1, (1.0 - fade) * (1.0 if exit == null else 1.0 - exit.k(exit.g, 0.0, 0.2)))
		pv.queue_redraw()

func _draw_pal_label(i: int) -> void:
	var pv: PalPreview = pal_view[i]
	if not pv.visible:
		return
	_tex_at(_soft_dot, Vector2(PAL_X[i], PAL_FEET_Y - 1.0), Vector2(30, 6), Color(0.20, 0.14, 0.42, 0.55))
	var n := _pal_count(i)
	if n <= 0:
		return
	var s := "COLOR %02d / %d" % [pal[i] + 1, n]
	var w := font_num.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var c := Vector2(PAL_X[i], 112.0)
	draw_rect(Rect2(c.x - w / 2 - 6, c.y - 10, w + 12, 14), Color(1, 1, 1, 0.6))
	draw_string(font_num, Vector2(c.x - w / 2, c.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.15, 0.12, 0.28))
	if _turn(i) and moon_pick[i]:
		var a := 0.5 + 0.5 * sin(t * 6.0)
		for sg in [-1, 1]:
			var tip := Vector2(c.x + sg * (w / 2 + 14), c.y - 3)
			draw_colored_polygon(PackedVector2Array([tip, tip - Vector2(sg * 6, 5), tip - Vector2(sg * 6, -5)]), Color(VIOLET, 0.5 + 0.5 * a))

func _draw() -> void:
	_update_pal_views()
	if exit != null:
		if not exit.covered():
			_draw_day()
		lost_view.queue_redraw()
		return
	_draw_day()
	lost_view.queue_redraw()
	if fade > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, ease(fade, 0.6)))

func _draw_day() -> void:
	_draw_sky()
	_draw_stage_banner()
	_draw_figure(1)
	_draw_figure(0)
	_draw_plate(0)
	_draw_plate(1)
	_draw_cards()
	_draw_pal_label(0)
	_draw_pal_label(1)
	_draw_ready(0)
	_draw_ready(1)
	_draw_top()
	_draw_help()

func _draw_lost() -> void:
	if net == null or net.alive() or leaving != "":
		return
	lost_view.draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.04, 0.13, 0.55))
	lost_view.draw_rect(Rect2(140, 196, 360, 84), Color(0.08, 0.06, 0.20, 0.96))
	lost_view.draw_rect(Rect2(140, 196, 360, 84), Color(LILAC, 0.7), false, 1.0)
	lost_view.draw_string(font_reg, Vector2(158, 222), Loc.t("CONNECTION LOST"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
	lost_view.draw_multiline_string(font_reg, Vector2(158, 242), net.why(), HORIZONTAL_ALIGNMENT_LEFT, 324, 11, 2, LILAC)
	lost_view.draw_string(font_light, Vector2(158, 272), Loc.t("Enter: back to the room") if net.room() and net.state != Net.CLOSED else Loc.t("Enter: online menu"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(LILAC, 0.8))

static func _radial(k: Array, cols: Array, px: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(k)
	g.colors = PackedColorArray(cols)
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.width = px
	tx.height = px
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 0.5)
	return tx

const MOON_C := Vector2(322, 152)
const MOON_R := 104.0
var _disc: GradientTexture2D
var _soft_dot: GradientTexture2D

func _tex_at(tx: Texture2D, c: Vector2, half: Vector2, col: Color) -> void:
	draw_texture_rect(tx, Rect2(c - half, half * 2.0), false, col)

func _draw_sky() -> void:
	if _disc == null:
		_disc = _radial([0.0, 0.62, 0.93, 0.985, 1.0], [Color(0.95, 0.94, 1.0), Color(0.93, 0.91, 1.0), Color(0.98, 0.97, 1.0), Color.WHITE, Color(1, 1, 1, 0)], 512)
		_soft_dot = _radial([0.0, 0.35, 0.7, 1.0], [Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)], 128)
	var c0 := Color(0.74, 0.70, 0.95); var c1 := Color(0.96, 0.95, 1.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]), PackedColorArray([c0, c0, c1, c1]))
	var sk := 26.0 / 43.0
	for i in 2:
		var left := i == 0
		var pc: Color = P_COL[i]
		var a := 0.34 if _turn(i) else 0.20
		for w in [[250.0, 0.55], [180.0, 1.0]]:
			var top: float = w[0] + (H * sk / 2.0 if left else -H * sk / 2.0) * 0.5
			var bot: float = w[0] - (H * sk / 2.0 if left else -H * sk / 2.0) * 0.5
			var ce := Color(pc, a * float(w[1])); var ci := Color(pc, 0.05 * float(w[1]))
			draw_polygon(PackedVector2Array([Vector2(_mx(0, left), 0), Vector2(_mx(top, left), 0), Vector2(_mx(bot, left), H), Vector2(_mx(0, left), H)]),
				PackedColorArray([ce, ci, ci, ce]))
			draw_line(Vector2(_mx(top, left), 0), Vector2(_mx(bot, left), H), Color(1, 1, 1, 0.45), 1.0, true)
	_tex_at(_soft_dot, MOON_C, Vector2.ONE * MOON_R * 2.1, Color(1, 1, 1, 0.75))
	_tex_at(_disc, MOON_C, Vector2.ONE * MOON_R, Color(1, 1, 1, 0.92))
	var ring := Color(VIOLET, 0.30)
	draw_arc(MOON_C, MOON_R + 9.0, 0, TAU, 128, Color(VIOLET, 0.22), 1.0, true)
	var ticks := PackedVector2Array()
	for i in 72:
		var d := Vector2.from_angle(TAU * i / 72.0 + t * 0.03)
		ticks.append(MOON_C + d * (MOON_R + 12.0))
		ticks.append(MOON_C + d * (MOON_R + (18.0 if i % 6 == 0 else 14.5)))
	draw_multiline(ticks, ring, 1.0, true)
	for i in 2:
		var a0 := -t * 0.08 + PI * i
		draw_arc(MOON_C, MOON_R + 24.0, a0, a0 + PI * 0.62, 64, Color(1, 1, 1, 0.75), 1.5, true)
	for i in 7:
		var x := fmod(i * 131.0 + t * (5.0 + i % 3 * 2.0), W + 360.0) - 180.0
		_tex_at(_soft_dot, Vector2(x, H - 40.0 + sin(i * 1.7) * 26.0), Vector2(180, 62), Color(1, 1, 1, 0.55))

func _draw_figure(i: int) -> void:
	if bases[cur[i]] == RANDOM:
		_draw_unknown(i)
	else:
		figure_on(self, i)

func figure_mirror(i: int) -> Transform2D:
	var turn: bool = Roster.art(bases[cur[i]], "select").get("flip", false)
	return Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2.ZERO) if (i == 1) != turn else Transform2D.IDENTITY

func figure_on(ci: CanvasItem, i: int, off := Vector2.ZERO) -> void:
	var locked := not _open(cur[i])
	var tex := _locked_cutin(cur[i]) if locked else _cutin(_who(i))
	if tex == null:
		return
	var k := ease(fig_t[i], -2.2)
	var s := 390.0
	var dx := -40.0 * (1.0 - k)
	var y := H - s - 10.0 + sin(t * 0.8 + i) * 2.0
	var fit := Roster.art(bases[cur[i]], "select")
	var r := Rect2(Vector2(-84 + dx + float(fit.get("shift", 0)), y), Vector2(s * tex.get_width() / tex.get_height(), s))
	var a := k * (1.0 if _turn(i) or phase == PH_STAGE or i == 0 else 0.9)
	var mir := Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(W, 0)) if i == 1 else Transform2D.IDENTITY
	if fit.get("flip", false):
		mir = mir * Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(2.0 * r.get_center().x, 0))
	ci.draw_set_transform_matrix(mir.translated(off))
	var cut: Array = _edges.get((_cut_path(cur[i]) if locked else _art_path(_who(i))) + "~", [false, false])
	var mod := Color(0.80, 0.78, 0.90) if locked else Color.WHITE
	if ci == self:
		for o in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			HiArt.draw_faded(ci, tex, Rect2(r.position + o, r.size), Color(1.7, 1.7, 1.9, 0.5 * a), 70.0 / 512.0, cut[0], cut[1])
	else:
		a = 1.0
	HiArt.draw_faded(ci, tex, r, Color(mod, a), 70.0 / 512.0, cut[0], cut[1])
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_unknown(i: int) -> void:
	var k := ease(fig_t[i], -2.2)
	var c := Vector2(_mx(112.0 - 40.0 * (1.0 - k), i == 0), 190.0 + sin(t * 0.8 + i) * 2.0)
	_tex_at(_soft_dot, c, Vector2(130, 130), Color(1, 1, 1, 0.6 * k))
	var fs := 210
	var w := font_serif.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(c.x - w / 2, c.y + 72.0)
	draw_string_outline(font_serif, at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(1, 1, 1, 0.9 * k))
	draw_string(font_serif, at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(P_COL[i].lerp(VIOLET, 0.6), k))

func _spaced(f: Font, s: String, fs: int, sp: float) -> float:
	var w := 0.0
	for ch in s:
		w += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp
	return w - sp

func _draw_spaced(f: Font, pos: Vector2, s: String, fs: int, sp: float, col: Color) -> void:
	var x := pos.x
	for ch in s:
		draw_string(f, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp

func _p2_tag() -> String:
	if net != null: return Loc.t("GUEST")
	if Main.mode != "versus": return "DUMMY"
	return "CPU" if Settings.vs_cpu else "2P"

func _p2_title() -> String:
	if net != null: return net.nick_of(1)
	if Main.mode != "versus": return Loc.t("DUMMY")
	return Loc.t("CPU") if Settings.vs_cpu else Loc.t("PLAYER 2")

func _mx(x: float, left: bool) -> float:
	return x if left else W - x

const BAN := Rect2(214, 250, 216, 82)
const BAN_SK := 26.0
func _ban_edge(y: float, left: bool) -> float:
	var off := BAN_SK - 2.0 * BAN_SK * (y - BAN.position.y) / BAN.size.y
	return (BAN.position.x - 5.0 if left else BAN.end.x + 5.0) + off

func _draw_plate(i: int) -> void:
	var left := i == 0
	var info := _info(cur[i])
	var y := 300.0
	var active := _turn(i)
	var tag := "PLAYER %d" % (i + 1) if i == 0 else "PLAYER 2 · " + _p2_tag()
	var tw := _spaced(font_serif, tag, 9, 4.0)
	var tp := Vector2(_mx(118, left) - tw / 2, y - 6)
	draw_rect(Rect2(tp.x - 10, tp.y - 10, tw + 20, 14), Color(1, 1, 1, 0.55))
	_draw_spaced(font_serif, tp, tag, 9, 4.0, Color(0.15, 0.12, 0.25))
	var x_out := 0.0 if left else W
	var x_in := _ban_edge(y + 32.0, left)
	var x_top := _ban_edge(y, left)
	var c0 := Color(VIOLET.darkened(0.15), 0.92)
	var c1 := Color(0.20, 0.18, 0.30, 0.85)
	var fd := -40.0 if left else 40.0
	var c2 := Color(c1, 0.0)
	draw_polygon(PackedVector2Array([Vector2(x_out, y), Vector2(x_top + fd, y), Vector2(x_in + fd, y + 32), Vector2(x_out, y + 32)]),
		PackedColorArray([c0, c1, c1, c0]))
	draw_polygon(PackedVector2Array([Vector2(x_top + fd, y), Vector2(x_top, y), Vector2(x_in, y + 32), Vector2(x_in + fd, y + 32)]),
		PackedColorArray([c1, c2, c2, c1]))
	if active:
		var glow := 0.35 + 0.25 * sin(t * 5.0)
		draw_rect(Rect2(minf(x_out, x_in), y + 32, absf(x_in - x_out), 2), Color(P_COL[i], glow + 0.3))
	var jp: String = info["jp"]
	var jfs := 22
	while jfs > 12 and font_jp.get_string_size(jp, HORIZONTAL_ALIGNMENT_LEFT, -1, jfs).x > 150:
		jfs -= 1
	var jw := font_jp.get_string_size(jp, HORIZONTAL_ALIGNMENT_LEFT, -1, jfs).x
	var jx := 162.0 - jw if left else 456.0
	draw_string_outline(font_jp, Vector2(jx, y + 25), jp, HORIZONTAL_ALIGNMENT_LEFT, -1, jfs, 3, Color(0.1, 0.08, 0.2, 0.6))
	draw_string(font_jp, Vector2(jx, y + 25), jp, HORIZONTAL_ALIGNMENT_LEFT, -1, jfs, Color.WHITE)
	var by := y + 33.0
	var bw := 214.0
	var bh := 76.0
	var bg := PackedVector2Array([Vector2(x_out, by), Vector2(_mx(bw, left), by), Vector2(_mx(bw - 14, left), by + bh), Vector2(x_out, by + bh)])
	var wa := Color(1, 1, 1, 0.9); var wb := Color(1, 1, 1, 0.45)
	draw_polygon(bg, PackedColorArray([wa, wb, wb, wa]))
	draw_line(Vector2(x_out, by + bh), Vector2(_mx(bw - 14, left), by + bh), Color(INK, 0.35), 1.0)
	var en: String = info["en"]
	var ew := font_reg.get_string_size(en, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var ek := minf(1.0, 92.0 / ew)
	draw_set_transform(Vector2(_mx(200, left) - (ew * ek if left else 0.0), y + 45), 0.0, Vector2(ek, ek))
	draw_string(font_reg, Vector2.ZERO, en, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
	draw_set_transform(Vector2.ZERO)
	_draw_moon(i, Vector2(_mx(19, left), y + 43.5))
	var lines := Loc.lines(Loc.of(info, "desc"), font_reg, 10, 186.0)
	var ly := by + 33.0
	for ln in lines.slice(0, 3):
		var lw := font_reg.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font_reg, Vector2(_mx(10, left) - (0.0 if left else lw), ly), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.12, 0.1, 0.2))
		ly += 12.0
	if bases[cur[i]] == RANDOM:
		return
	if not _open(cur[i]):
		var lx := _mx(10, left) + (0.0 if left else -12.0)
		_draw_lock(Vector2(lx + 5, ly - 3), 1.0, Color(0.36, 0.26, 0.62))
		var ls := Loc.t("LOCKED")
		var lw2 := font_reg.get_string_size(ls, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font_reg, Vector2(lx + 14 if left else lx - 4 - lw2, ly + 1), ls, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 0.28, 0.45))
		return
	var st := Loc.t("Difficulty ") + "★".repeat(int(info["stars"])) + "☆".repeat(5 - int(info["stars"]))
	var note := Loc.t("  · in development") if not Roster.playable(_who(i)) else ""
	var sw := font_reg.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var nw := font_reg.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var sx := _mx(10, left) - (0.0 if left else sw + nw)
	draw_string(font_reg, Vector2(sx, ly + 1), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.36, 0.26, 0.62))
	draw_string(font_reg, Vector2(sx + sw, ly + 1), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 0.28, 0.45))

func _draw_moon(i: int, c: Vector2) -> void:
	var ms := _moons(bases[cur[i]])
	if ms.size() < 2 and moon[i] == 0:
		return
	var m: int = moon[i]
	var left := i == 0
	var sd := 1.0 if left else -1.0
	var nm: String = MOON_NAMES[m] + " MOON"
	var nw := font_reg.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var pick: bool = ms.size() > 1 and _turn(i) and moon_pick[i]
	var a := 0.5 + 0.5 * sin(t * 6.0)
	if pick:
		var x1 := c.x + sd * (nw + 31.0)
		draw_rect(Rect2(minf(c.x, x1), c.y - 8.0, absf(x1 - c.x), 16.0), Color(VIOLET, 0.16 + 0.10 * a))
		for s in [-1, 1]:
			var tip := Vector2(c.x + sd * (nw + 22.0), c.y + s * 6.0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-4, -s * 4.5), tip + Vector2(4, -s * 4.5)]), Color(VIOLET, 0.55 + 0.45 * a))
	draw_circle(c, 9.0, Color(0.16, 0.12, 0.32, 0.95), true, -1.0, true)
	draw_arc(c, 9.0, 0, TAU, 48, Color(LILAC, 0.9), 1.2, true)
	var l: String = MOON_LETTERS[m]
	var lw := font_serif.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font_serif, c + Vector2(-lw / 2, 4.2), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	draw_string(font_reg, Vector2(c.x + 14 if left else c.x - 14 - nw, c.y + 3), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, INK)

func _draw_stage_banner() -> void:
	var x0 := BAN.position.x; var x1 := BAN.end.x; var y0 := BAN.position.y; var y1 := BAN.end.y
	var sk := BAN_SK
	var active := phase == PH_STAGE
	var pts := PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1)])
	var tex := preview_vp.get_texture()
	var uv_y0 := 0.18; var uv_y1 := 0.80
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(Vector2((p.x - (x0 - sk)) / (x1 - x0 + 2 * sk), uv_y0 + (p.y - y0) / (y1 - y0) * (uv_y1 - uv_y0)))
	var tint := Color(1, 1, 1) if active else Color(0.85, 0.84, 0.95)
	draw_polygon(pts, PackedColorArray([tint, tint, tint, tint]), uvs, tex)
	draw_polygon(PackedVector2Array([pts[0], pts[1], Vector2(x1 + sk - 8, y0 + 22), Vector2(x0 + sk - 8, y0 + 22)]),
		PackedColorArray([Color(0.95, 0.94, 1.0, 0.95), Color(0.95, 0.94, 1.0, 0.95), Color(0.95, 0.94, 1.0, 0.7), Color(0.95, 0.94, 1.0, 0.7)]))
	var border := pts.duplicate(); border.append(pts[0])
	draw_polyline(border, Color(1, 1, 1, 0.9) if not active else Color(VIOLET, 0.6 + 0.4 * sin(t * 6.0)), 1.5 if active else 1.0, true)
	var hd := "CHARACTER SELECT" if phase != PH_STAGE else "STAGE SELECT"
	var hw := _spaced(font_serif, hd, 9, 3.5)
	_draw_spaced(font_serif, Vector2(322 - hw / 2, y0 - 4), hd, 9, 3.5, Color(0.25, 0.22, 0.38, 0.8))
	var nm := "%s   %d / %d" % [StageView.title(stages[stage_i]).to_upper(), stage_i + 1, stages.size()] if not stages.is_empty() else Loc.t("no stages")
	var nw := font_reg.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font_reg, Vector2(322 - nw / 2, y0 + 16), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.15, 0.12, 0.28))
	if active:
		var a := 0.5 + 0.5 * sin(t * 6.0)
		for s in [-1, 1]:
			var tip := Vector2(322 + s * (nw / 2 + 16), y0 + 12)
			draw_colored_polygon(PackedVector2Array([tip, tip - Vector2(s * 6, 5), tip - Vector2(s * 6, -5)]), Color(VIOLET, 0.5 + 0.5 * a))

func _cols() -> int:
	return maxi(COLS, ceili(bases.size() / 5.0))

func _draw_cards() -> void:
	var cw := 22.0; var ch := 24.0; var gap := 6.0
	var n := bases.size()
	var cols := mini(n, _cols())
	if ceili(float(n) / cols) > 4:
		cw *= 0.8; ch *= 0.8; gap *= 0.8
	var total := cols * cw + (cols - 1) * gap
	var x0 := 320.0 - total / 2.0
	var y0 := 340.0
	var icons := _texture("res://sprites/select/icons.png")
	var later := []
	for i in n:
		if cur[0] == i or cur[1] == i:
			later.append(i)
		else:
			_draw_card(i, x0, y0, cw, ch, gap, icons)
	for i in later:
		_draw_card(i, x0, y0, cw, ch, gap, icons)

func _draw_card(i: int, x0: float, y0: float, cw: float, ch: float, gap: float, icons: Texture2D) -> void:
	var b: String = bases[i]
	var col_i := i % _cols()
	var row := i / _cols()
	var lift: float = card_y[i] * 3.0
	var shake := 0.0
	for p in 2:
		if cur[p] == i and deny_t[p] > 0.0:
			shake = sin(deny_t[p] * 40.0) * 2.0 * deny_t[p]
	var x := x0 + col_i * (cw + gap) - row * 3.0 + shake
	var y := y0 + row * (ch + gap) - lift
	var sk := 3.0
	var pts := PackedVector2Array([Vector2(x + sk, y), Vector2(x + cw + sk, y), Vector2(x + cw - sk, y + ch), Vector2(x - sk, y + ch)])
	var sh := PackedVector2Array()
	for p in pts: sh.append(p + Vector2(1.5, 2))
	draw_colored_polygon(sh, Color(0.1, 0.08, 0.2, 0.25))
	draw_colored_polygon(pts, Color(0.93, 0.92, 0.99))
	var locked := not _open(i) and b != RANDOM
	var k := ICON_ORDER.find(Roster.info(b)["id"]) if Roster.info(b).has("id") else -1
	if icons != null and k >= 0:
		var ix := 1.0 + 48.0 * (k % 10) + 4.0
		var iy := 261.0 + 64.0 * (k / 10) + 4.0
		var iw := 38.0
		var ih := iw * ch / cw
		var ts := Vector2(icons.get_width(), icons.get_height())
		var uv := PackedVector2Array([Vector2(ix + sk, iy) / ts, Vector2(ix + iw + sk, iy) / ts,
			Vector2(ix + iw - sk, iy + ih) / ts, Vector2(ix - sk, iy + ih) / ts])
		var dim := 1.0 if card_y[i] > 0.5 else 0.86
		var dc := Color(dim, dim, dim + 0.05)
		if locked:
			dc = Color(0.46, 0.44, 0.58) if card_y[i] > 0.5 else Color(0.32, 0.30, 0.44)
		draw_polygon(pts, PackedColorArray([dc, dc, dc, dc]), uv, icons)
	elif b == RANDOM:
		var g0 := Color(0.52, 0.40, 0.94); var g1 := Color(0.24, 0.18, 0.52)
		draw_polygon(pts, PackedColorArray([g0, g0, g1, g1]))
		var qw := font_serif.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		draw_string(font_serif, Vector2(x + (cw - qw) / 2, y + ch / 2 + 6.5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
	else:
		var own := _texture("res://sprites/%s/icon.png" % b)
		if own != null:
			var oc := Color(0.46, 0.44, 0.58) if locked else Color.WHITE
			draw_polygon(pts, PackedColorArray([oc, oc, oc, oc]), PackedVector2Array([Vector2(0.14, 0), Vector2(1, 0), Vector2(0.86, 1), Vector2(0, 1)]), own)
		else:
			var l := Roster.short_name(b).left(1)
			var lw := font_num.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(font_num, Vector2(x + (cw - lw) / 2, y + ch / 2 + 5), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	if locked:
		_draw_lock(Vector2(x + cw / 2, y + ch / 2 + 1), 0.8, Color(1, 1, 1, 0.8))
	var border := pts.duplicate(); border.append(pts[0])
	var sel := [cur[0] == i, cur[1] == i]
	if sel[0] or sel[1]:
		var col: Color = P_COL[0] if sel[0] and (not sel[1] or phase == PH_P1) else P_COL[1]
		var pulse := 0.7 + 0.3 * sin(t * 6.0)
		draw_polyline(border, Color(col, pulse), 2.5, true)
		draw_polyline(border, Color(1, 1, 1, 0.8), 1.0, true)
		for p in 2:
			if sel[p]:
				var lbl := "%dP" % (p + 1)
				var pos := Vector2(x + sk - 3, y + 7) if p == 0 else Vector2(x + cw - 12, y + ch - 1)
				draw_string_outline(font_serif, pos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(P_COL[p], 0.95))
				draw_string(font_serif, pos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
	else:
		draw_polyline(border, Color(1, 1, 1, 0.9), 1.0, true)

func _draw_lock(c: Vector2, s: float, col: Color) -> void:
	draw_arc(c + Vector2(0, -2.5) * s, 3.0 * s, PI, TAU, 16, col, 1.4 * s, true)
	draw_line(c + Vector2(-3, -2.5) * s, c + Vector2(-3, -0.5) * s, col, 1.4 * s, true)
	draw_line(c + Vector2(3, -2.5) * s, c + Vector2(3, -0.5) * s, col, 1.4 * s, true)
	draw_rect(Rect2(c + Vector2(-4.5, -0.5) * s, Vector2(9, 7) * s), col)
	draw_circle(c + Vector2(0, 2.5) * s, 1.0 * s, Color(0.12, 0.10, 0.24, col.a))

func _draw_ready(i: int) -> void:
	var k := ease(ready_t[i], -2.0)
	if k <= 0.01:
		return
	var left := i == 0
	var s := "READY!"
	var fs := 20
	var sp := 14.0
	var len_px := _spaced(font_serif, s, fs, sp)
	var x := _mx(14.0, left) + (-1 if left else 1) * 30.0 * (1.0 - k)
	var y0 := 66.0
	var sx0 := 0.0 if left else W - 36.0
	var ca := Color(P_COL[i].lerp(VIOLET, 0.5), 0.55 * k); var cb := Color(ca, 0.0)
	draw_polygon(PackedVector2Array([Vector2(sx0, 44), Vector2(sx0 + 36, 44), Vector2(sx0 + 36, 290), Vector2(sx0, 290)]),
		PackedColorArray([ca if left else cb, cb if left else ca, cb if left else ca, ca if left else cb]))
	draw_set_transform(Vector2(x + (4 if left else -4), y0), PI / 2, Vector2.ONE)
	_draw_spaced(font_serif, Vector2.ZERO, s, fs, sp, Color(1, 1, 1, 0.95 * k))
	draw_set_transform(Vector2.ZERO)

func _draw_top() -> void:
	for i in 2:
		var s: String = ["P1 · " + (Loc.t("PLAYER") if net == null else net.nick_of(0)), "P2 · " + _p2_title()][i]
		var col := Color(0.2, 0.17, 0.32, 0.85) if _turn(i) else Color(0.2, 0.17, 0.32, 0.45)
		var w := _spaced(font_num, s, 11, 3.0)
		var cx := 120.0 if i == 0 else W - 120.0
		_draw_spaced(font_num, Vector2(cx - w / 2, 22), s, 11, 3.0, col)
		if _turn(i):
			draw_rect(Rect2(cx - w / 2, 27, w, 1.5), Color(P_COL[i], 0.8))

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 22, W, 22), Color(0.82, 0.78, 0.94, 0.85))
	draw_rect(Rect2(0, H - 22, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var ok := ("✕" if Settings.is_playstation() else "A") + " / Enter"
	var no := ("○" if Settings.is_playstation() else "B") + " / Esc"
	var s: String = [Loc.t("←→↑↓ fighter   %s: pick P1   %s: menu"),
		Loc.t("←→↑↓ fighter   %s: pick opponent   %s: back"),
		Loc.t("←→ stage   %s: fight   %s: back")][phase] % [ok, no]
	if net != null and phase == PH_STAGE:
		s = Loc.t("←→ stage   %s: fight   %s: back") % [ok, no] if me == 0 else Loc.t("%s is choosing the stage   %s: back") % [net.nick_of(0), no]
	elif net != null:
		s = Loc.t("←→↑↓ fighter   %s: pick   %s: leave the room") % [ok, no] if not net_ready[me] else Loc.t("Ready, waiting for your opponent   %s: change") % no
	if phase != PH_STAGE and moon_pick[phase]:
		s = Loc.t("↑↓ moon   ←→ color   %s: ready   %s: %s") % [ok, no, Loc.t("roll again") if by_roll[phase] else Loc.t("fighters")]
	draw_string(font_light, Vector2(14, H - 7), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.15, 0.12, 0.28))
	var hint: String = [Loc.t("Choose your fighter"), Loc.t("Choose the dummy") if Main.mode != "versus" else Loc.t("Choose the opponent"), Loc.t("Choose the stage")][phase]
	if net != null:
		hint = Loc.t("%d ms") % roundi(net.rtt)
	var hw := font_reg.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font_reg, Vector2(W - 14 - hw, H - 7), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.3, 0.2, 0.6))
