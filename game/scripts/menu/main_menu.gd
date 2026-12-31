extends Control

const W := 640.0
const H := 480.0
const BG_STAGE := "res://stages/bg12/000.png"
const BG_ONLINE := "res://stages/bg42/000.png"
const ONLINE_PORTRAIT := "res://sprites/select/cut_15.png"
const FrameScript := preload("res://scripts/menu/frame.gd")

const INK := Color(0.36, 0.34, 0.52)
const INK_DIM := Color(0.36, 0.34, 0.52, 0.55)
const VIOLET := Color(0.50, 0.38, 0.92)
const LILAC := Color(0.80, 0.72, 1.0)
const NAVY := Color(0.11, 0.15, 0.36, 0.86)

const MUSIC_MENU := "res://ui_music/menu_abyss.ogg"
const MUSIC_MENU_LOOP := 12.3116
const MUSIC_ONLINE := "res://ui_music/online_wanderer.ogg"
const MUSIC_ONLINE_LOOP := 3.4295
const INK_DARK := Color(0.82, 0.80, 0.97)
const BG_DARK := Color(0.05, 0.045, 0.12)

enum {ITEM_TRAINING, ITEM_VERSUS, ITEM_ONLINE, ITEM_OPTIONS, ITEM_MODS, ITEM_EXIT,
	ITEM_QUICK, ITEM_HOST, ITEM_JOIN, ITEM_REPLAYS, ITEM_PROFILE, ITEM_BACK}
var online_items := [
	{"id": ITEM_HOST, "text": "CREATE ROOM",
		"help": "A room for 2 to 8 players over Tailscale, another VPN, a local network or an open port.",
		"say": "Create a room and get its code. Match rules are set here too."},
	{"id": ITEM_JOIN, "text": "JOIN BY CODE",
		"help": "The host sees the 10-character code on their screen.",
		"say": "Join someone's room with its code."},
	{"id": ITEM_QUICK, "text": "BY ADDRESS",
		"help": "The host's IP address, for example from Tailscale. The port is optional.",
		"say": "Connect by IP address if you don't have a code."},
	{"id": ITEM_REPLAYS, "text": "REPLAYS",
		"help": "Watch with pause, rewind and both players' inputs. You can add replays from others.",
		"say": "Recordings of online matches. They are saved automatically."},
	{"id": ITEM_PROFILE, "text": "PROFILE",
		"help": "Opponents see your nickname and icon online.",
		"say": "Icon, nickname and match statistics."},
	{"id": ITEM_BACK, "text": "BACK",
		"help": "Return to the main menu.",
		"say": "Back to the main menu."},
]
var items := [
	{"id": ITEM_TRAINING, "text": "TRAINING",
		"help": "Damage, frame data, hitboxes and dummy behavior. Settings during the fight: Tab or Start.",
		"say": "Free practice with a dummy."},
	{"id": ITEM_VERSUS, "text": "VERSUS",
		"help": "Rounds, time and CPU difficulty are set before the match.",
		"say": "A match against the CPU or a second player on the same device."},
	{"id": ITEM_ONLINE, "text": "ONLINE",
		"help": "Rooms for 2 to 8 players, spectators, replays and profile.",
		"say": "Online matches: a room with a code or a connection by address."},
	{"id": ITEM_OPTIONS, "text": "SETTINGS",
		"help": "Language, display, sound, controls and vibration.",
		"say": "Game settings. They are saved automatically."},
	{"id": ITEM_MODS, "text": "MODS",
		"help": "Turn mods on or off, install new ones, import from Act Cadenza.",
		"say": "Extra characters, stages, music and rules."},
	{"id": ITEM_EXIT, "text": "EXIT",
		"help": "Close the game.",
		"say": "Quit the game."},
]

var sel := 0
var bar_y := 0.0
var t := 0.0
var fade := 1.0
var leaving := ""
var chars: Array = []
var char_idx := 0
var portrait: Texture2D
var portrait_old: Texture2D
var portrait_t := 1.0
var bg_tex: Texture2D
var bg_online: Texture2D
var portrait_main: Texture2D
var say_full := ""
var say_n := 0.0
var sparks := []
var font_light: Font
var font_reg: Font
var rng := RandomNumberGenerator.new()
var nav := MenuNav.new()
var options: Control
var main_items: Array
var online := false
var main_sel := 0
var dark := 0.0
const SPOT_FROM := Vector2(610, 170)
const SPOT_R := 45.0
var spot := SPOT_FROM
var pick_t := 0.0
var title_t := 0.0
var intro_t := 0.0
var font_win: Font
var _dot: GradientTexture2D
var music_menu: AudioStreamPlayer
var music_online: AudioStreamPlayer

func _ready() -> void:
	Settings.ensure()
	Profile.ensure()
	var args := OS.get_cmdline_user_args()
	var net_args := Array(args).any(func(a): return a.begins_with("--net-"))
	if not args.is_empty() and not net_args and not Array(args).any(func(a): return a.begins_with("--out=")):
		_go_training.call_deferred()
		set_process(false)
		hide()
		return
	if FrameScript.active():
		FrameScript.current.show_banners()
	else:
		var w := get_window()
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_preset(Control.PRESET_FULL_RECT)
	font_light = _font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = _font(["Segoe UI", "Arial"], 400)
	var wf := SystemFont.new()
	wf.font_names = PackedStringArray(["Georgia", "Times New Roman"])
	wf.font_weight = 700
	wf.font_italic = true
	wf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font_win = wf
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	_dot = GradientTexture2D.new()
	_dot.gradient = g
	_dot.width = 128
	_dot.height = 128
	_dot.fill = GradientTexture2D.FILL_RADIAL
	_dot.fill_from = Vector2(0.5, 0.5)
	_dot.fill_to = Vector2(1.0, 0.5)
	ModCode.sync()
	bg_tex = _tex(BG_STAGE)
	bg_online = _tex(BG_ONLINE)
	chars = _char_list()
	var last: String = Main.menu_p1 if Main.menu_p1 != "" else "shiki"
	char_idx = maxi(chars.find(last), 0)
	_load_portrait(false)
	for i in 46:
		sparks.append(_new_spark(true))
	bar_y = _item_y(sel)
	main_items = items
	_set_say()
	music_menu = _music(MUSIC_MENU, MUSIC_MENU_LOOP)
	music_online = _music(MUSIC_ONLINE, MUSIC_ONLINE_LOOP)
	if net_args and not Net.args_done:
		Net.args_done = true
		_enter_online()
		_net_args.call_deferred(Array(args))
	elif Net.back_online:
		_enter_online()
	elif music_menu != null:
		music_menu.play()
	Replay.cur = null
	get_window().files_dropped.connect(_dropped)
	if Replay.back and online:
		sel = items.find_custom(func(it): return it["id"] == ITEM_REPLAYS)
		_moved()
		_open_replays()
	Replay.back = false
	if online:
		dark = 1.0
		portrait_t = 1.0
		if music_menu != null:
			music_menu.play()
	Net.back_online = false

func _music(p: String, loop_at: float) -> AudioStreamPlayer:
	var o := UiTrack.open(p, loop_at)
	if o == null:
		return null
	var m := AudioStreamPlayer.new()
	m.stream = o
	m.bus = &"Music"
	m.volume_db = Settings.MUSIC_BASE_DB
	add_child(m)
	return m

func _enter_online() -> void:
	online = true
	main_sel = sel
	items = online_items
	sel = 0
	title_t = 0.0
	_moved()
	if music_online != null:
		music_online.play()
	portrait_main = portrait
	_swap_portrait(_tex(ONLINE_PORTRAIT))

func _leave_online() -> void:
	online = false
	items = main_items
	sel = main_sel
	title_t = 0.0
	_moved()
	_swap_portrait(portrait_main)

func _swap_portrait(tex: Texture2D) -> void:
	if tex == null:
		return
	portrait_old = portrait
	portrait = tex
	portrait_t = 0.0

static func _font(names: Array, weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

static func _tex(p: String) -> Texture2D:
	if not Mods.exists(p):
		return null
	var img := Image.load_from_file(Mods.file(p))
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	HiArt.upgrade(tex, p, img)
	return tex

func _char_list() -> Array:
	var out := []
	for n in Main.char_list():
		if Roster.has(n):
			out.append(n)
	out.sort_custom(func(a, b): return Main.char_key(a) < Main.char_key(b) if Roster.playable(a) == Roster.playable(b) else Roster.playable(a))
	if out.is_empty():
		out = ["proto"]
	return out

func _cur_char() -> String:
	return chars[char_idx]

func _load_portrait(animate: bool) -> void:
	portrait_old = portrait if animate else null
	var p := "res://sprites/%s/cutin/00.png" % _cur_char()
	portrait = _tex(p)
	portrait_t = 0.0 if animate else 1.0

func _set_say() -> void:
	var it: Dictionary = items[sel]
	var s: String = Loc.t(it["say"])
	if s != say_full:
		say_full = s
		say_n = 0.0

func _spot_goal() -> Vector2:
	var w := font_win.get_string_size(Loc.t(items[sel]["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, PICK_FS).x
	return Vector2(40.0 + w / 2.0, _item_y(sel) - 1.0)

func _item_y(i: int) -> float:
	return 118.0 + i * 38.0


func _handle_nav(dt: float) -> void:
	var cmds := nav.poll(dt)
	if options != null or leaving != "" or fade > 0.6:
		return
	for c in cmds:
		match c:
			"down": sel = (sel + 1) % items.size(); _moved()
			"up": sel = (sel - 1 + items.size()) % items.size(); _moved()
			"accept":
				match items[sel]["id"]:
					ITEM_TRAINING:
						Main.mode = "training"
						leaving = "train"
					ITEM_VERSUS: _open_versus()
					ITEM_ONLINE: _enter_online()
					ITEM_EXIT: leaving = "exit"
					ITEM_OPTIONS: _open_options()
					ITEM_MODS: _open_mods()
					ITEM_PROFILE: _open_profile()
					ITEM_HOST: _open_net(NetMenu.HOST)
					ITEM_JOIN: _open_net(NetMenu.CODE)
					ITEM_QUICK: _open_net(NetMenu.ADDR)
					ITEM_BACK: _leave_online()
					ITEM_REPLAYS: _open_replays()
			"cancel":
				if online:
					_leave_online()
				elif sel == items.size() - 1:
					leaving = "exit"
				else:
					sel = items.size() - 1; _moved()

func _open_options() -> void:
	var o := OptionsMenu.new()
	o.closed.connect(func(): options = null; _set_say())
	options = o
	add_child(o)

func _open_mods() -> void:
	var o := ModsMenu.new()
	o.closed.connect(func(changed: bool):
		options = null
		if changed:
			ModCode.refresh()
			FrameScript.change_scene(self, "res://scenes/menu.tscn"))
	options = o
	add_child(o)

func _open_profile() -> void:
	var o := ProfileMenu.new()
	o.closed.connect(func(): options = null)
	options = o
	add_child(o)

func _exit_tree() -> void:
	if is_inside_tree() and get_window().files_dropped.is_connected(_dropped):
		get_window().files_dropped.disconnect(_dropped)

func _dropped(paths: PackedStringArray) -> void:
	var mine := Array(paths).filter(func(p: String): return p.get_extension().to_lower() == Replay.EXT)
	if options != null or leaving != "" or mine.is_empty():
		return
	if not online:
		_enter_online()
	sel = items.find_custom(func(it): return it["id"] == ITEM_REPLAYS)
	_moved()
	_open_replays()
	(options as ReplayMenu).add_files(PackedStringArray(mine))

func _open_replays() -> void:
	var o := ReplayMenu.new()
	o.closed.connect(func(): options = null)
	o.play.connect(func(r: Replay):
		r.start()
		o.queue_free()
		options = null
		leaving = "replay")
	options = o
	add_child(o)

func _open_net(mode: int, auto := "", seats := -1) -> void:
	var o := NetMenu.new()
	o.mode = mode
	o.auto = auto
	o.seats = seats
	o.closed.connect(func(): options = null)
	options = o
	add_child(o)

func _net_args(args: Array) -> void:
	for a: String in args:
		var v := a.get_slice("=", 1)
		if a == "--net-mute": 
			Settings.force_mute = true
			Settings.apply_audio()
		elif a == "--net-bot": Net.bot_plays = true
		elif a.begins_with("--nick="):
			Profile.test_path = "user://profile_second.cfg"
			Profile.load_file()
			Profile.nick = Profile.clean_nick(v)
			Profile.avatar = "20_0"
		elif a.begins_with("--net-win="):
			var w := get_window()
			var room := DisplayServer.screen_get_usable_rect(w.current_screen)
			w.mode = Window.MODE_WINDOWED
			w.size = Vector2i(room.size.x / 2 - 8, (room.size.x / 2 - 8) * 9 / 16)
			w.position = room.position + Vector2i(room.size.x / 2 * int(v) + 4, (room.size.y - w.size.y) / 2)
	for a: String in args:
		if a == "--net-host":
			var n := 2
			for b: String in args:
				if b.begins_with("--net-seats="): n = int(b.get_slice("=", 1))
			_open_net(NetMenu.HOST, "", n)
		elif a.begins_with("--net-join="): _open_net(NetMenu.ADDR, a.get_slice("=", 1))

func _open_versus() -> void:
	var v := VersusSetup.new()
	v.closed.connect(func(): options = null)
	v.start.connect(func():
		Main.mode = "versus"
		leaving = "train")
	options = v
	add_child(v)

func _moved() -> void:
	pick_t = 0.0
	_set_say()

func _go_training(from_menu := false) -> void:
	Main.menu_p1 = _cur_char() if not chars.is_empty() else Main.menu_p1
	if not FrameScript.active():
		var w := get_window()
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	FrameScript.change_scene(self, "res://scenes/select.tscn" if from_menu else "res://scenes/main.tscn")


func _process(dt: float) -> void:
	t += dt
	_handle_nav(dt)
	bar_y = lerpf(bar_y, _item_y(sel), 1.0 - exp(-dt * 18.0))
	if fade < 0.6 and options == null:
		pick_t += dt
		title_t += dt
		intro_t += dt
		spot = spot.lerp(_spot_goal(), 1.0 - exp(-dt * 6.5))
	if portrait_t > 0.0 or not HiArt.pending(portrait):
		portrait_t = minf(portrait_t + dt * 3.2, 1.0)
	say_n = minf(say_n + dt * 45.0, say_full.length())
	dark = move_toward(dark, 1.0 if online else 0.0, dt * 1.6)
	_mix_music()
	if leaving != "":
		fade = minf(fade + dt * 2.6, 1.0)
		if fade >= 1.0:
			if leaving == "train":
				_go_training(true)
			elif leaving == "replay":
				FrameScript.change_scene(self, "res://scenes/vs.tscn")
			else:
				get_tree().quit()
			leaving = "-"
	else:
		fade = maxf(fade - dt * 1.6, 0.0)
	for s in sparks:
		s["p"] += s["v"] * dt
		s["life"] -= dt
		if s["life"] <= 0.0 or s["p"].y < -10:
			s.merge(_new_spark(false), true)
	queue_redraw()

func _mix_music() -> void:
	var out := 1.0 - fade if leaving != "" else 1.0
	var k := smoothstep(0.0, 1.0, dark)
	if music_menu != null:
		music_menu.volume_db = Settings.MUSIC_BASE_DB + linear_to_db(maxf((1.0 - k) * out, 0.0001))
	if music_online != null:
		music_online.volume_db = Settings.MUSIC_BASE_DB + linear_to_db(maxf(k * out, 0.0001))
		if not online and dark <= 0.0 and music_online.playing:
			music_online.stop()

func _dk(light: Color, dk: Color) -> Color:
	return light.lerp(dk, smoothstep(0.0, 1.0, dark))

func _new_spark(anywhere: bool) -> Dictionary:
	var p := Vector2(rng.randf_range(180, W), rng.randf_range(0, H) if anywhere else H + 5)
	return {"p": p, "v": Vector2(rng.randf_range(-6, 4), -rng.randf_range(8, 26)),
		"life": rng.randf_range(4.0, 11.0), "ph": rng.randf() * TAU, "sz": rng.randf_range(0.8, 2.2)}

func _draw() -> void:
	_draw_background()
	_draw_portrait()
	if options != null:
		return
	_draw_left_panel()
	_draw_spot()
	_draw_title()
	_draw_menu()
	_draw_dialogue()
	_draw_help()
	if fade > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, ease(fade, 0.6)))

func _draw_background() -> void:
	draw_rect(Rect2(0, 0, W, H), _dk(Color(0.93, 0.92, 0.99), BG_DARK))
	var k := smoothstep(0.0, 1.0, dark)
	if bg_tex != null and k < 1.0:
		_draw_stage_bg(bg_tex, Color(0.86, 0.84, 1.0, 1.0).lerp(Color(0.34, 0.30, 0.62), k) * Color(1, 1, 1, 1.0 - k * (1.0 if bg_online != null else 0.0)))
	if bg_online != null and k > 0.0:
		_draw_stage_bg(bg_online, Color(0.80, 0.76, 1.0, k))
	if bg_tex != null or bg_online != null:
		draw_rect(Rect2(0, 0, W, H), _dk(Color(0.90, 0.86, 1.0, 0.52), Color(0.05, 0.04, 0.14, 0.45)))
	_quad(Vector2(260, 0), Vector2(360, 0), Vector2(120, H), Vector2(60, H), _dk(Color(1, 1, 1, 0.16), Color(0.55, 0.45, 1.0, 0.07)))
	_quad(Vector2(470, 0), Vector2(520, 0), Vector2(330, H), Vector2(300, H), _dk(Color(1, 1, 1, 0.10), Color(0.55, 0.45, 1.0, 0.05)))
	var sway := sin(t * 0.4) * 6.0
	_quad(Vector2(330 + sway, 0), Vector2(470 + sway, 0), Vector2(380 + sway, H), Vector2(240 + sway, H), Color(0.62, 0.48, 0.98, 0.20))
	_quad(Vector2(560 - sway, 0), Vector2(640, 0), Vector2(640, H), Vector2(500 - sway, H), Color(0.70, 0.55, 1.0, 0.16))
	for s in sparks:
		var a: float = clampf(s["life"], 0.0, 1.0) * (0.45 + 0.55 * sin(t * 3.0 + s["ph"]) ** 2)
		var p: Vector2 = s["p"]
		var r: float = s["sz"]
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 2), p + Vector2(r, 0), p + Vector2(0, r * 2), p + Vector2(-r, 0)]),
			_dk(Color(1, 1, 1, a * 0.9), Color(0.78, 0.70, 1.0, a * 0.85)))

func _draw_stage_bg(tex: Texture2D, mod: Color) -> void:
	var sc := maxf(W / tex.get_width(), H / tex.get_height()) * 1.08
	var sz := Vector2(tex.get_width(), tex.get_height()) * sc
	var ox := -(sz.x - W) * (0.5 + 0.35 * sin(t * 0.05))
	draw_texture_rect(tex, Rect2(Vector2(ox, H - sz.y), sz), false, mod)

func _draw_portrait() -> void:
	var k := ease(portrait_t, -2.2)
	if portrait_old != null and k < 1.0:
		_portrait(portrait_old, 1.0 - k, 30.0 * k)
	if portrait != null:
		_portrait(portrait, k, -30.0 * (1.0 - k))

func _portrait(tex: Texture2D, a: float, dx: float) -> void:
	var s := 430.0
	var r := Rect2(Vector2(W - s + 30 + dx, H - s + 20 + sin(t * 0.8) * 2.0), Vector2(s, s))
	for o in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
		HiArt.draw_faded(self, tex, Rect2(r.position + o, r.size), _dk(Color(1.6, 1.6, 1.8, 0.55 * a), Color(0.9, 0.8, 1.8, 0.45 * a)), 90.0 / 512.0)
	HiArt.draw_faded(self, tex, r, _dk(Color(1, 1, 1, a), Color(0.86, 0.84, 0.96, a)), 90.0 / 512.0)

func _draw_left_panel() -> void:
	var v := 0.55 * (1.0 - smoothstep(0.35, 1.2, intro_t))
	if v > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0.04, 0.02, 0.10, v))
	_quad(Vector2(0, 0), Vector2(250, 0), Vector2(175, H), Vector2(0, H), _dk(Color(0.17, 0.12, 0.36, 0.74), Color(0.03, 0.025, 0.08, 0.72)))
	_quad(Vector2(250, 0), Vector2(262, 0), Vector2(187, H), Vector2(175, H), Color(0.72, 0.6, 1.0, 0.55))
	_quad(Vector2(268, 0), Vector2(271, 0), Vector2(196, H), Vector2(193, H), Color(0.72, 0.6, 1.0, 0.35))
	if dark > 0.01:
		_draw_profile()

func _light(c: Vector2, half: Vector2, col: Color) -> void:
	draw_texture_rect(_dot, Rect2(c - half, half * 2.0), false, col)

static func _eo(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)

func _sweep(x0: float, x1: float, y: float, k: float, a: float) -> void:
	if k <= 0.0:
		return
	var x := lerpf(x0, x1, k)
	var c0 := Color(1, 1, 1, 0.85 * a)
	var c1 := Color(1, 1, 1, (1.0 - k) * 0.85 * a + 0.10 * a)
	draw_polyline_colors(PackedVector2Array([Vector2(x0, y), Vector2(x, y)]), PackedColorArray([c0, c1]), 1.3, true)
	draw_polyline_colors(PackedVector2Array([Vector2(x0, y), Vector2(x, y)]), PackedColorArray([Color(0.7, 0.62, 1.0, 0.35 * a), Color(0.7, 0.62, 1.0, 0.0)]), 6.0)
	var h := 1.0 - k
	if h > 0.0:
		_light(Vector2(x, y), Vector2(34, 9) * (0.4 + h), Color(1, 1, 1, minf(h * 2.0, 1.0) * a))
		_light(Vector2(x, y), Vector2.ONE * (5.0 + 9.0 * h), Color(1, 1, 1, minf(h * 3.0, 1.0) * a))

func _fly(font: Font, text: String, pos: Vector2, fs: int, kt: float, stagger: float, scatter: float, col: Color, edge: Color) -> void:
	var x := pos.x
	var its := []
	for i in text.length():
		var cw := font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var k := clampf((kt - i * stagger) / 0.22, 0.0, 1.0)
		if k > 0.0 and text[i] != " ":
			var e := _eo(k)
			var sc := lerpf(1.7, 1.0, e)
			var off := Vector2(sin(i * 12.9 + 1.0), sin(i * 78.2 + 2.0) * 0.6) * scatter * (1.0 - e)
			var c := Vector2(x + cw / 2.0, pos.y - fs * 0.36) + off
			its.append([text[i], Vector2(c.x - cw * sc / 2.0, c.y + fs * 0.36 * sc), sc, pow(k, 0.6)])
		x += cw
	for ps in 2:
		if ps == 0 and edge.a <= 0.0:
			continue
		for it in its:
			draw_set_transform(it[1], 0.0, Vector2.ONE * float(it[2]))
			if ps == 0:
				draw_string_outline(font, Vector2.ZERO, it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4,
					 Color(edge, edge.a * float(it[3])))
			else:
				draw_string(font, Vector2.ZERO, it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, col.a * float(it[3])))
	draw_set_transform(Vector2.ZERO)

func _draw_spot() -> void:
	var way := clampf(spot.distance_to(_spot_goal()) / 200.0, 0.0, 1.0)
	var c := spot + Vector2(sin(t * 0.7) * 2.5, sin(t * 1.1) * 1.2)
	var rad := SPOT_R + 34.0 * way + sin(t * 1.6) * 1.2
	var src := Vector2(330, -120)
	var dir := (c - src).normalized()
	var side := dir.orthogonal()
	var top := src + dir * (85.0 / maxf(dir.y, 0.2))
	var bc := Color(0.86, 0.80, 1.0, 0.20 + 0.10 * way)
	var be := Color(bc, 0.02)
	draw_polygon(PackedVector2Array([top - side * 7.0, top + side * 7.0, c + side * rad, c - side * rad]),
		PackedColorArray([bc, bc, be, be]))
	_light(c, Vector2.ONE * rad * 1.9, Color(0.72, 0.62, 1.0, 0.55))
	draw_circle(c, rad, Color(0.85, 0.80, 1.0, 0.13 + 0.07 * way), true, -1.0, true)
	draw_arc(c, rad, 0, TAU, 96, Color(1, 1, 1, 0.26 + 0.40 * way), 1.2, true)
	for i in 2:
		var a0 := t * 0.35 + PI * i
		draw_arc(c, rad + 5.0, a0, a0 + PI * 0.45, 40, Color(LILAC, 0.30 + 0.30 * way), 1.0, true)

func _draw_title() -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(26, 50), Vector2(31, 54), Vector2(26, 58)]), INK_DARK)
	_fly(font_light, Loc.t("ONLINE") if online else Loc.t("MAIN MENU"), Vector2(38, 62), 22, title_t, 0.03, 60.0, INK_DARK, Color(0, 0, 0, 0))
	_sweep(26, 214, 72, _eo((title_t - 0.15) / 0.6), 0.6)

const PICK_FS := 21

func _draw_menu() -> void:
	for i in items.size():
		if i != sel:
			draw_string(font_light, Vector2(40, _item_y(i) + 6), Loc.t(items[i]["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(INK_DARK, 0.86))
	var y := _item_y(sel)
	var x := 40.0
	draw_rect(Rect2(0, bar_y - 14, 4, 26), Color(1, 1, 1, 0.9))
	_sweep(4, 236 - y * 0.16, y + 12.0, _eo((pick_t - 0.05) / 0.45), 1.0)
	_fly(font_win, Loc.t(items[sel]["text"]), Vector2(x, y + 7), PICK_FS, pick_t + 0.1, 0.016, 26.0, Color.WHITE, Color(0.13, 0.07, 0.32, 0.85))

func _draw_dialogue() -> void:
	if say_full == "":
		return
	var x0 := 236.0; var x1 := 616.0; var y0 := 336.0; var y1 := 404.0
	var sk := 10.0
	var pts := PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1)])
	draw_colored_polygon(PackedVector2Array([Vector2(300, y0 + 1), Vector2(318, y0 + 1), Vector2(322, y0 - 16)]), NAVY)
	draw_colored_polygon(pts, NAVY)
	var border := pts.duplicate(); border.append(pts[0])
	draw_polyline(border, Color(0.78, 0.82, 1.0, 0.75), 1.0, true)
	draw_line(Vector2(x0 + sk + 4, y0 + 3), Vector2(x0 + sk + 70, y0 + 3), Color(LILAC, 0.8), 1.0)
	var shown := say_full.substr(0, int(say_n))
	_text_wrapped(shown, Vector2(x0 + 18, y0 + 24), x1 - x0 - 40, 13, Color(0.95, 0.96, 1.0))

func _text_wrapped(s: String, pos: Vector2, width: float, fs: int, col: Color) -> void:
	var y := pos.y
	for line in Loc.lines(s, font_light, fs, width):
		draw_string(font_light, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		y += fs + 7

func _draw_help() -> void:
	var ink := _dk(INK, INK_DARK)
	draw_rect(Rect2(0, H - 26, W, 26), _dk(Color(1, 1, 1, 0.72), Color(0.03, 0.025, 0.08, 0.82)))
	draw_rect(Rect2(0, H - 26, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var keys := Settings.keys_hint()
	var kw := font_light.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var help: String = Loc.t(items[sel]["help"])
	var hfs := 11
	while hfs > 8 and font_light.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, hfs).x > W - kw - 44.0:
		hfs -= 1
	draw_string(font_light, Vector2(14, H - 9), help, HORIZONTAL_ALIGNMENT_LEFT, -1, hfs, ink)
	draw_string(font_light, Vector2(W - 14 - kw, H - 9), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ink, 0.8))

func _draw_profile() -> void:
	var a := smoothstep(0.0, 1.0, dark)
	var y := 338.0 + 22.0 * (1.0 - a)
	_quad(Vector2(14, y), Vector2(194, y), Vector2(178, y + 104), Vector2(14, y + 104), Color(0.10, 0.08, 0.24, 0.78 * a))
	draw_line(Vector2(14, y), Vector2(194, y), Color(0.62, 0.50, 1.0, 0.8 * a), 1.0)
	Profile.draw_avatar(self, Rect2(20, y + 8, 56, 72), Profile.avatar, font_reg, a)
	var fs := 15
	while fs > 9 and font_reg.get_string_size(Profile.nick, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 104.0:
		fs -= 1
	draw_string(font_reg, Vector2(84, y + 22), Profile.nick, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	var s := Profile.total()
	var rows := [[Loc.t("matches"), str(s["matches"])], [Loc.t("wins"), "%d · %s" % [s["wins"], Profile.percent(s["wins"], s["matches"])]],
		[Loc.t("rounds"), Loc.t("%d of %d") % [s["rounds_won"], s["rounds"]]]]
	var vx := 126.0
	for r in rows: vx = maxf(vx, 84.0 + font_light.get_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0)
	for i in rows.size():
		var yy := y + 42.0 + i * 17.0
		draw_string(font_light, Vector2(84, yy), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(INK_DARK, 0.7 * a))
		draw_string(font_reg, Vector2(vx, yy), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK_DARK, a))
	draw_string(font_light, Vector2(20, y + 96), Loc.t("online: %d of %d") % [Profile.stats["online"]["wins"], Profile.stats["online"]["matches"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK_DARK, 0.5 * a))

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
