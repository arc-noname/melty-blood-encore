extends Control

const W := 640.0
const H := 480.0
const CS := preload("res://scripts/menu/char_select.gd")
const FrameScript := preload("res://scripts/menu/frame.gd")
const Night := preload("res://scripts/menu/vs_sky.gd")
const MUSIC := "res://ui_music/vs.ogg"

const INK := Color(0.30, 0.28, 0.46)
const VIOLET := Color(0.50, 0.38, 0.92)
const LILAC := Color(0.80, 0.72, 1.0)
const P_COL := [Color(1.0, 0.50, 0.78), Color(0.45, 0.62, 1.0)]
const BG_TOP := Color(0.07, 0.05, 0.15)
const BG_BOT := Color(0.16, 0.08, 0.26)

const T_BG := 0.45
const T_EYES := 0.65
const T_NAMES := 1.0
const T_FLASH := 1.5
const T_SWEEP := 2.35
const T_BANDS := 2.7
const T_OUT := 5.0
const T_END := 5.8

func _face(i: int) -> Vector2:
	if cut_vs[i]:
		return Roster.point(Roster.art(base[i], "vs"), "cut", Vector2(110, 230))
	return Roster.point(Roster.art(base[i], "vs"), "cutin", Vector2(256, 140))

func _duo(i: int) -> Array:
	return Roster.art(base[i], "vs").get("duo", []).map(func(p): return Vector2(p[0], p[1]))

const LORE := [
	"Melty Blood Encore  ·  Crescent Moon  ·  Half Moon  ·  Full Moon",
	"Magic Circuit  ·  Heat  ·  Max  ·  Blood Heat  ·  Circuit Spark",
	"Arc Drive  ·  Another Arc Drive  ·  Last Arc",
	"Shield  ·  EX Guard  ·  Reverse Beat  ·  Throw Escape",
]

var who := ["shiki", "shiki"]
var base := ["shiki", "shiki"]
var info: Array = [{}, {}]
var cmds: Array = [[], []]
var cut: Array = [null, null]
var cut_vs := [false, false]
var fl: Array = [null, null]
var t := 0.0
var done := false
var music: AudioStreamPlayer
var nav := MenuNav.new()
var font_jp: Font
var font_serif: Font
var font_serif_i: Font
var font_reg: Font
var font_num: Font
var rng := RandomNumberGenerator.new()
var sparks: Array = []
var sky: Night
var sky_t := -1.0

func _ready() -> void:
	Settings.ensure()
	if not FrameScript.active():
		var w := get_window()
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_preset(Control.PRESET_FULL_RECT)
	sky = Night.new()
	sky.put("p1", P_COL[0]); sky.put("p2", P_COL[1])
	add_child(sky)
	sky_t = Night.carry_t; Night.carry_t = -1.0
	font_jp = CS._font(["Yu Mincho", "MS Mincho", "Yu Gothic"], 600)
	font_serif = CS._font(["Georgia", "Times New Roman"], 700)
	font_serif_i = CS._font(["Georgia", "Times New Roman"], 400)
	(font_serif_i as SystemFont).font_italic = true
	font_reg = CS._font(["Segoe UI", "Arial"], 600)
	font_num = CS._font(["Bahnschrift", "Segoe UI"], 600)
	who = [Main.menu_p1 if Main.menu_p1 != "" else "shiki", Main.menu_p2 if Main.menu_p2 != "" else "shiki"]
	for w in who + ["effect"]:
		SpriteSkin.request(w)
		SfxPlayer.preload_dir(SpriteSkin.dir_for(w) + "se/")
	SfxPlayer.preload_dir(SfxPlayer.COMMON_DIR)
	for i in 2:
		base[i] = CS._base(who[i])
		info[i] = {"jp": Roster.jp(base[i]), "en": Roster.en(base[i])}
		cmds[i] = _commands(who[i])
		for nm in ["vs_cut.png", "00.png"]:
			var p := "res://sprites/%s/cutin/%s" % [who[i], nm]
			if not Mods.exists(p):
				p = "res://sprites/%s/cutin/%s" % [base[i], nm]
			if Mods.exists(p):
				cut[i] = HiArt.texture(p)
				if cut[i] != null:
					cut_vs[i] = nm == "vs_cut.png"
					break
	for i in 2:
		for d in [who[i], base[i]]:
			var p := "res://sprites/%s/cutin/vs_fl.png" % d
			if Mods.exists(p):
				fl[i] = HiArt.texture(p)
				if fl[i] != null:
					break
	rng.seed = 7
	for k in 70:
		sparks.append([Vector2(rng.randf() * W, rng.randf() * H), rng.randf() * TAU, rng.randf_range(0.6, 1.8)])
	rng.randomize()
	if FrameScript.active():
		FrameScript.current.show_fighters(who[0], who[1])
	var track := UiTrack.open(MUSIC)
	if track != null:
		music = AudioStreamPlayer.new()
		music.stream = track
		music.volume_db = Settings.MUSIC_BASE_DB
		music.bus = &"Music"
		add_child(music)
		music.play()

static func _commands(w: String) -> Array:
	var d := SpriteSkin.char_data(w)
	if d.is_empty():
		return []
	var order := []
	var btns := {}
	var arc := ""
	for c in d.get("commands", []):
		var m: String = c.get("motion", "")
		if m.length() < 3:
			continue
		if c.get("kind", "") == "ex" and m == "41236":
			arc = m
			continue
		if c.get("kind", "") != "special" or c.get("cont", false) or not c.get("stand", false):
			continue
		if not btns.has(m):
			btns[m] = []
			order.append(m)
		var b: String = c.get("btn", "")
		if b != "" and not b in btns[m]:
			btns[m].append(b)
	var out := []
	for m in order.slice(0, 4):
		var bs: Array = btns[m]
		bs.sort()
		out.append([_arrows(m), "/".join(PackedStringArray(bs)), ""])
	if arc != "":
		out.append([_arrows(arc), "C", "ARC DRIVE"])
	return out

static func _arrows(m: String) -> String:
	const A := {"1": "↙", "2": "↓", "3": "↘", "4": "←", "6": "→", "7": "↖", "8": "↑", "9": "↗"}
	var s := ""
	for ch in m:
		s += A.get(ch, "")
	return s

func _process(dt: float) -> void:
	if done:
		return
	t += dt
	for c in nav.poll(dt):
		if c == "accept" or c == "cancel":
			t = maxf(t, T_END - 0.25)
	if t >= T_END - 0.3 and (SpriteSkin.loading(who[0]) or SpriteSkin.loading(who[1]) or SpriteSkin.loading("effect")):
		t = T_END - 0.3
	if t >= T_END:
		_go()
	queue_redraw()

func _go() -> void:
	done = true
	if not FrameScript.active():
		var w := get_window()
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	FrameScript.change_scene(self, "res://scenes/main.tscn")


static func _k(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)

func _draw() -> void:
	sky.visible = t < T_BANDS + 0.1
	if sky.visible:
		_draw_moon_bg()
	else:
		draw_rect(Rect2(0, 0, W, H), Color.BLACK)
	if t >= T_BG and t < T_FLASH + 0.1:
		_draw_eyes(0, T_BG)
		if t >= T_EYES:
			_draw_eyes(1, T_EYES)
	if t >= T_NAMES and t < T_SWEEP + 0.35:
		_draw_names()
	if t >= T_FLASH and t < T_BANDS + 0.2:
		_draw_sphere()
	if t >= T_SWEEP - 0.05 and t < T_BANDS + 0.3:
		_draw_sweep()
	if t >= T_BANDS:
		_draw_bands()
	var a_in := pow(1.0 - _k(t, 0.0, 0.42), 1.6) if sky_t < 0.0 else 0.0
	if a_in > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, a_in))
	var a_out := _k(t, T_OUT, T_END - 0.1)
	if a_out > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, ease(a_out, 0.8)))

func _vgrad(r: Rect2, top: Color, bot: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bot, bot]))

func _disc(c: Vector2, r: float, inner: Color, outer: Color, n := 64) -> void:
	var pts := PackedVector2Array([c]); var cols := PackedColorArray([inner])
	for i in n + 1:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r); cols.append(outer)
	for i in n:
		draw_polygon(PackedVector2Array([pts[0], pts[i + 1], pts[i + 2]]), PackedColorArray([cols[0], cols[i + 1], cols[i + 2]]))

func _pulse(at: float, len := 0.25) -> float:
	var x := t - at
	return 0.0 if x < 0.0 or x > len else 1.0 - x / len

func _eclipse() -> float:
	return 0.10 * _k(t, 0.0, T_BG) + 0.22 * ease(_k(t, T_BG, T_EYES), 0.35) + 0.26 * ease(_k(t, T_EYES, T_NAMES), 0.45) + 0.42 * ease(_k(t, T_NAMES, T_FLASH - 0.12), 0.7)

func _moon_r() -> float:
	var hit := maxf(_pulse(T_BG), maxf(_pulse(T_EYES), _pulse(T_NAMES)))
	return 190.0 - 78.0 * ease(_k(t, 0.0, 0.5), 0.28) + 9.0 * hit + 24.0 * _k(t, T_BG, T_FLASH) - 22.0 * ease(_k(t, T_FLASH - 0.18, T_FLASH), 2.0)

func _draw_moon_bg() -> void:
	var hit := maxf(_pulse(T_BG), maxf(_pulse(T_EYES), _pulse(T_NAMES)))
	var r := _moon_r()
	var c := Vector2(320, 240)
	sky.put("t", t + maxf(sky_t, 3.0))
	sky.put("ecl", _eclipse())
	sky.put("rad", r)
	sky.put("hit", hit)
	sky.put("dim", 0.45 * _k(t, T_FLASH, T_FLASH + 0.25))
	var a := ease(_k(t, T_BG, T_BG + 0.25), 0.5) * (1.0 - _k(t, T_FLASH, T_FLASH + 0.3))
	if a > 0.0:
		var open_k := ease(_k(t, T_BG, T_NAMES), 0.35)
		var r1 := r + 16.0 + 14.0 * open_k
		var ticks := PackedVector2Array()
		for i in 72:
			var d := Vector2.from_angle(TAU * i / 72.0 + t * 0.5)
			ticks.append(c + d * r1)
			ticks.append(c + d * (r1 + (8.0 if i % 6 == 0 else 3.5)))
		draw_multiline(ticks, Color(LILAC, (0.45 + 0.4 * hit) * a), 1.0, true)
		for i in 2:
			var a0 := -t * 1.1 + PI * i + PI * 0.5
			draw_arc(c, r1 + 15.0, a0, a0 + PI * 0.66 * open_k, 64, Color(P_COL[i], (0.75 + 0.25 * hit) * a), 1.8, true)
			var b0 := t * 0.7 + PI * i
			draw_arc(c, r1 + 44.0, b0, b0 + PI * 0.4 * open_k, 64, Color(LILAC, 0.4 * a), 1.0, true)
	for at: float in [T_BG, T_EYES, T_NAMES]:
		var x := (t - at) / 0.5
		if x > 0.0 and x < 1.0:
			var e := 1.0 - pow(1.0 - x, 3.0)
			draw_arc(c, r + 330.0 * e, 0, TAU, 128, Color(1, 1, 1, 0.55 * (1.0 - x)), 1.0 + 3.0 * (1.0 - x), true)
	for sp in sparks:
		var tw := 0.5 + 0.5 * sin(t * 4.0 + float(sp[1]))
		var q: Vector2 = sp[0] + Vector2(0, -t * 26.0 * float(sp[2]))
		q.y = fposmod(q.y, H)
		var sr := float(sp[2]) * 1.1
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -sr * 2.0), q + Vector2(sr, 0), q + Vector2(0, sr * 2.0), q + Vector2(-sr, 0)]),
			Color(LILAC, 0.55 * tw * _k(t, 0.2, 0.6) * (1.0 - _k(t, T_SWEEP, T_BANDS))))

const EYE_Y := [118.0, 362.0]
const EYE_H := 70.0
func _draw_eyes(i: int, at: float) -> void:
	var left := i == 0
	var sg := 1.0 if left else -1.0
	var k := 1.0 - pow(1.0 - _k(t, at, at + 0.22), 3.0)
	var shut := ease(_k(t, T_FLASH - 0.16, T_FLASH), 2.2)
	var h := EYE_H * (0.12 + 0.88 * k) * (1.0 - shut)
	var y: float = EYE_Y[i]
	var x0 := 0.0 if left else W
	var x1 := x0 + sg * 470.0 * k
	var sk := 0.30 * h
	var pts := PackedVector2Array([Vector2(x0, y - h / 2), Vector2(x1 + sg * sk, y - h / 2), Vector2(x1 - sg * sk, y + h / 2), Vector2(x0, y + h / 2)])
	var c0 := Color(P_COL[i].lerp(BG_TOP, 0.62), 0.92); var c1 := Color(P_COL[i].lerp(VIOLET, 0.4), 0.0)
	var thin := h <= 1.0 or absf(x1 - x0) < 2.0 + sk
	if not thin:
		draw_polygon(pts, PackedColorArray([c0, c1, c1, c0]))
		var tex: Texture2D = fl[i] if fl[i] != null else cut[i]
		if tex != null:
			var va := Roster.art(base[i], "vs")
			var face: Vector2 = Roster.point(va, "eyes" if va.has("eyes") else "flash", Vector2(150, 240)) if fl[i] != null else _face(i)
			var z := 1.02 + 0.10 * (t - at)
			var fx := x0 + sg * (214.0 + 34.0 * (t - at) - 150.0 * (1.0 - k))
			var ts := tex.get_size()
			var hw := minf(150.0, minf(face.x, ts.x - face.x) * z)
			var hh := minf(h / 2.0, minf(face.y, ts.y - face.y) * z)
			if hw > 4.0 and hh > 0.5:
				var ps := PackedVector2Array(); var uv := PackedVector2Array(); var cs := PackedColorArray()
				var tint := P_COL[i].lerp(Color.WHITE, 0.62) as Color
				for n in 5:
					var u := -1.0 + 0.5 * n
					for v: float in [-1.0, 1.0]:
						ps.append(Vector2(fx + u * hw - v * 0.30 * hh * sg, y + v * hh))
						uv.append((face + Vector2(u * hw * sg, v * hh) / z) / ts)
						cs.append(Color(tint, 0.0 if n == 0 or n == 4 else 1.0))
				for n in 4:
					var ix := [n * 2, n * 2 + 2, n * 2 + 3, n * 2 + 1]
					draw_polygon(PackedVector2Array(ix.map(func(j): return ps[j])), PackedColorArray(ix.map(func(j): return cs[j])), PackedVector2Array(ix.map(func(j): return uv[j])), tex)
	var ca := Color(P_COL[i].lerp(Color.WHITE, 0.55), 1.0)
	for e: float in [-1.0, 1.0]:
		var ey := y + e * h / 2.0
		draw_polyline_colors(PackedVector2Array([Vector2(x0, ey), Vector2(x1 - e * sg * sk, ey)]), PackedColorArray([ca, Color(ca, 0.0)]), 1.6 + 2.0 * shut, true)
	var f := _pulse(at, 0.22)
	if f > 0.0 and not thin:
		draw_polygon(pts, PackedColorArray([Color(1, 1, 1, 0.75 * f), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.75 * f)]))
		_flare(Vector2(x1 - sg * 60.0, y), f, 1.1)

func _draw_names() -> void:
	var k := ease(_k(t, T_NAMES, T_NAMES + 0.35), -2.5)
	var fade := 1.0 - _k(t, T_SWEEP, T_SWEEP + 0.35)
	var dim := 1.0 - 0.45 * _k(t, T_FLASH, T_FLASH + 0.2)
	for i in 2:
		var fs := 92
		var s := Roster.short_name(base[i])
		var len_px := font_serif.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if len_px > H - 20.0:
			fs = int(fs * (H - 20.0) / len_px); len_px = H - 20.0
		var col := Color(1, 1, 1, 0.95 * fade * dim)
		var oc := Color(P_COL[i].lerp(VIOLET, 0.4), 0.9 * fade * dim)
		if i == 0:
			var y0 := H + 20.0 + (1.0 - k) * 300.0 - t * 18.0
			draw_set_transform(Vector2(88, y0), -PI / 2, Vector2.ONE)
		else:
			var y1 := -20.0 - (1.0 - k) * 300.0 + t * 18.0
			draw_set_transform(Vector2(W - 88, y1), PI / 2, Vector2.ONE)
		draw_string_outline(font_serif, Vector2.ZERO, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, oc)
		draw_string(font_serif, Vector2.ZERO, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_line(Vector2(0, 12), Vector2(len_px, 12), Color(P_COL[i], 0.7 * fade * dim), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _cut_in_circle(tex: Texture2D, i: int, c: Vector2, r: float, rect: Rect2, tint: Color, flip: bool) -> void:
	if tex == null:
		return
	var pts := PackedVector2Array(); var uvs := PackedVector2Array(); var cols := PackedColorArray()
	var a0 := PI / 2 if i == 0 else -PI / 2
	for k in 49:
		var a := a0 + PI * k / 48.0
		var p := c + Vector2(cos(a), sin(a)) * r
		var u := (p - rect.position) / rect.size
		if flip:
			u.x = 1.0 - u.x
		if u.x < 0.0 or u.x > 1.0 or u.y < 0.0 or u.y > 1.0:
			u = u.clamp(Vector2.ZERO, Vector2.ONE)
		pts.append(p); uvs.append(u); cols.append(tint)
	draw_polygon(pts, cols, uvs, tex)

func _draw_sphere() -> void:
	var c := Vector2(320, 240)
	var x := t - T_FLASH
	var out := _k(t, T_SWEEP, T_SWEEP + 0.3)
	var r := lerpf(118.0, 200.0, ease(_k(x, 0.0, 0.26), 0.4)) * (1.0 + 0.6 * out)
	var a := 1.0 - out
	if r > 1.0:
		_disc(c, r, Color(0.04, 0.03, 0.09, a), Color(0.30, 0.24, 0.48, a))
		_disc(c, r * 0.97, Color(0.02, 0.02, 0.05, a), Color(0.10, 0.08, 0.18, a * 0.5))
		var zoom := 1.0 + 0.08 * _k(x, 0.0, 0.9)
		for i in 2:
			var tex: Texture2D = fl[i] if fl[i] != null else cut[i]
			if tex == null:
				continue
			var face: Vector2 = Roster.point(Roster.art(base[i], "vs"), "flash", Vector2(150, 240)) if fl[i] != null else _face(i)
			var k := (0.8 if _duo(i).is_empty() else 0.92) if fl[i] != null else (1.0 if cut_vs[i] else 0.84)
			var sz: Vector2 = tex.get_size() * (r / 200.0 * zoom * k)
			var fc: Vector2 = face / tex.get_size() * sz
			if i == 1:
				fc.x = sz.x - fc.x
			var at := c + Vector2((-0.45 if i == 0 else 0.45) * r, -0.05 * r)
			var tint := Color(P_COL[i].lerp(Color.WHITE, 0.55), 0.92 * a)
			if fl[i] == null and cut_vs[i]:
				tint = Color(1, 1, 1, a)
			_cut_in_circle(tex, i, c, r * 0.96, Rect2(at - fc, sz), tint, i == 1)
		draw_line(c - Vector2(0, r * 0.96), c + Vector2(0, r * 0.96), Color(LILAC, 0.5 * a), 1.0)
		_disc(c, r * 0.5, Color(0.02, 0.02, 0.05, 0.75 * a), Color(0.02, 0.02, 0.05, 0.0))
		draw_arc(c, r, 0, TAU, 96, Color(LILAC, 0.8 * a), 1.5, true)
		var vs := "VS"
		var fs := 64
		var vw := font_serif.get_string_size(vs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_line(Vector2(0, c.y), Vector2(W, c.y), Color(1, 1, 1, 0.75 * a), 1.0)
		draw_string(font_serif, Vector2(c.x - vw / 2, c.y + 22), vs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	var f := 1.0 - _k(x, 0.0, 0.35)
	if f > 0.0:
		var h := 70.0 * f
		for k in 3:
			var hh := h * (1.0 - k * 0.3)
			var col := Color(1, 1, 1, f * (0.35 + k * 0.25))
			var tr := Color(1, 1, 1, 0.0)
			draw_polygon(PackedVector2Array([Vector2(0, c.y), Vector2(W * 0.5, c.y - hh), Vector2(W, c.y), Vector2(W * 0.5, c.y + hh)]),
				PackedColorArray([tr, col, tr, col]))
		_disc(c, 60.0 * f + 20.0, Color(1, 1, 1, f), Color(1, 1, 1, 0.0))

func _ticker(y: float, s: String, col: Color, speed: float, fs := 9) -> void:
	var unit := s + "   "
	var uw := font_reg.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var off := fposmod(t * speed, uw)
	var x := -uw + off if speed > 0 else -off
	while x < W:
		draw_string(font_reg, Vector2(x, y), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += uw

func _flare(p: Vector2, a: float, size := 1.0) -> void:
	_disc(p, 26.0 * size, Color(1, 1, 1, 0.6 * a), Color(LILAC, 0.0), 32)
	draw_line(p - Vector2(90 * size, 0), p + Vector2(90 * size, 0), Color(1, 1, 1, 0.7 * a), 1.5, true)
	draw_circle(p, 3.0 * size, Color(1, 1, 1, a), true, -1.0, true)

func _p_tags() -> Array:
	if Net.in_match():
		return [Net.cur.nick_of(0), Net.cur.nick_of(1)]
	if Replay.cur != null:
		return Replay.cur.nick
	var p2 := "Player 2"
	if Main.mode != "versus":
		p2 = "Dummy"
	elif Settings.vs_cpu:
		p2 = "CPU"
	return ["Player 1", p2]

func _draw_sweep() -> void:
	var k := _k(t, T_SWEEP - 0.05, T_SWEEP + 0.25)
	var out := _k(t, T_BANDS, T_BANDS + 0.3)
	var a := k * (1.0 - out)
	_vgrad(Rect2(0, 0, W, H), Color(0.20, 0.10, 0.34, a * 0.85), Color(0.08, 0.05, 0.16, a * 0.85))
	var tags := _p_tags()
	_ticker(108, tags[0], Color(P_COL[0], a), 60.0)
	_ticker(392, tags[1], Color(P_COL[1], a), -60.0)
	var sx := lerpf(-40.0, W + 40.0, _k(t, T_SWEEP, T_BANDS + 0.1))
	draw_line(Vector2(0, 96), Vector2(W, 96), Color(1, 1, 1, 0.5 * a), 1.0)
	draw_line(Vector2(0, 380), Vector2(W, 380), Color(1, 1, 1, 0.5 * a), 1.0)
	_flare(Vector2(sx, 96), a)
	_flare(Vector2(W - sx, 380), a)

const BAND_TOP := Rect2(0, 18, 640, 140)
const BAND_MID := Rect2(0, 158, 640, 164)
const BAND_BOT := Rect2(0, 322, 640, 140)

func _draw_bands() -> void:
	var k := ease(_k(t, T_BANDS, T_BANDS + 0.3), -2.2)
	_vgrad(Rect2(0, 0, W, H), Color(0.06, 0.04, 0.12), Color(0.06, 0.04, 0.12))
	var mid := BAND_MID
	_vgrad(Rect2(mid.position, Vector2(W, mid.size.y / 2)), Color(0.16, 0.08, 0.30), Color(0.44, 0.22, 0.66))
	_vgrad(Rect2(mid.position + Vector2(0, mid.size.y / 2), Vector2(W, mid.size.y / 2)), Color(0.44, 0.22, 0.66), Color(0.16, 0.08, 0.30))
	for li in 6:
		var s: String = LORE[li % LORE.size()]
		var dir := 1.0 if li % 2 == 0 else -1.0
		var y := mid.position.y + 20 + li * 25
		var sw := font_serif_i.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var x := fposmod(t * 30.0 * dir + li * 137.0, sw + 80.0) - sw - 80.0
		while x < W:
			draw_string(font_serif_i, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(LILAC, 0.22))
			x += sw + 80.0
	_draw_title(mid)
	for i in 2:
		var r: Rect2 = BAND_TOP if i == 0 else BAND_BOT
		var dx := (-1.0 if i == 0 else 1.0) * W * (1.0 - k)
		_draw_face_band(i, Rect2(r.position + Vector2(dx, 0), r.size))
	var tags := _p_tags()
	_ticker(14, tags[0], Color(P_COL[0], 0.9), 40.0)
	_ticker(474, tags[1], Color(P_COL[1], 0.9), -40.0)
	draw_line(Vector2(0, 17), Vector2(W, 17), Color(P_COL[0], 0.8), 1.0)
	draw_line(Vector2(0, 463), Vector2(W, 463), Color(P_COL[1], 0.8), 1.0)
	var fx := lerpf(-80.0, W + 80.0, fposmod((t - T_BANDS) * 0.45, 1.0))
	_flare(Vector2(fx, mid.position.y + 28), 0.6, 0.8)

func _draw_title(mid: Rect2) -> void:
	var s := "Encore"
	var fs := 40
	var sw := font_serif_i.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(320 - sw / 2, mid.get_center().y + 13)
	var x := t - T_BANDS
	var glitch := 0.0
	for g in [0.05, 0.7, 1.25, 1.9]:
		glitch = maxf(glitch, 1.0 - absf(x - g) / 0.18)
	glitch = clampf(glitch, 0.0, 1.0)
	_disc(mid.get_center(), 190.0, Color(1, 0.85, 1.0, 0.16), Color(1, 1, 1, 0.0))
	if glitch > 0.0:
		for k in 5:
			var off := Vector2(rng.randf_range(-30, 30) * glitch, rng.randf_range(-3, 3) * glitch)
			draw_string(font_serif_i, p + off, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.25 * glitch))
	var a := 1.0 - 0.6 * glitch
	draw_string_outline(font_serif_i, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(VIOLET.lightened(0.2), 0.6 * a))
	draw_string(font_serif_i, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	var sub := "TRAINING" if Main.mode != "versus" else "VERSUS"
	var bw := _spaced_w(sub, 9, 6.0)
	_draw_spaced(Vector2(320 - bw / 2, p.y + 22), sub, 9, 6.0, Color(LILAC, 0.8))

func _spaced_w(s: String, fs: int, sp: float) -> float:
	var w := 0.0
	for ch in s:
		w += font_num.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp
	return w - sp

func _draw_spaced(pos: Vector2, s: String, fs: int, sp: float, col: Color) -> void:
	var x := pos.x
	for ch in s:
		draw_string(font_num, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += font_num.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp

const DUO_W := 170.0
const DUO_SLANT := 18.0
func _draw_duo(tex: Texture2D, duo: Array, r: Rect2, left: bool) -> float:
	var zoom := 0.80 + 0.05 * _k(t, T_BANDS, T_OUT)
	var ts := tex.get_size()
	for j in 2:
		var fc: Vector2 = duo[j]
		var half := (DUO_W * 0.5 + DUO_SLANT) / zoom
		fc.x = clampf(fc.x, DUO_W * 0.5 / zoom if j == 0 else half, ts.x - (half if j == 0 else DUO_W * 0.5 / zoom))
		fc.y = clampf(fc.y, r.size.y * 0.5 / zoom, ts.y - r.size.y * 0.5 / zoom)
		var x0 := DUO_W * j
		var cx := x0 + DUO_W * 0.5
		var pts := PackedVector2Array(); var uvs := PackedVector2Array()
		for q: Vector2 in [Vector2(x0 + (DUO_SLANT if j == 1 else 0.0), 0), Vector2(x0 + DUO_W + (DUO_SLANT if j == 0 else 0.0), 0),
				Vector2(x0 + DUO_W - (DUO_SLANT if j == 0 else 0.0), r.size.y), Vector2(x0 - (DUO_SLANT if j == 1 else 0.0), r.size.y)]:
			pts.append(r.position + Vector2(q.x if left else r.size.x - q.x, q.y))
			uvs.append((fc + Vector2(q.x - cx, q.y - r.size.y * 0.5) / zoom) / ts)
		draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, tex)
	var s0 := DUO_W + DUO_SLANT; var s1 := DUO_W - DUO_SLANT
	draw_line(r.position + Vector2(s0 if left else r.size.x - s0, 0), r.position + Vector2(s1 if left else r.size.x - s1, r.size.y), Color(LILAC, 0.75), 1.5, true)
	return DUO_W * 2.0 + 60.0

func _draw_face_band(i: int, r: Rect2) -> void:
	var left := i == 0
	draw_rect(r, Color(0.05, 0.03, 0.10))
	var tex: Texture2D = cut[i]
	if tex != null:
		var fc := _face(i)
		var zoom := (0.95 if cut_vs[i] else 2.3) + 0.08 * _k(t, T_BANDS, T_OUT)
		var fw := minf(340.0, tex.get_width() * zoom)
		var src_h := r.size.y / zoom
		var src_w := fw / zoom
		var src := Rect2(clampf(fc.x - src_w * 0.5, 0.0, tex.get_width() - src_w), fc.y - src_h * 0.4, src_w, src_h)
		var dst := Rect2(r.position + Vector2(0 if left else r.size.x - fw, 0), Vector2(fw, r.size.y))
		var duo: Array = _duo(i) if cut_vs[i] else []
		if not duo.is_empty():
			fw = _draw_duo(tex, duo, r, left)
			dst = Rect2(r.position + Vector2(0 if left else r.size.x - fw, 0), Vector2(fw, r.size.y))
		elif not left:
			draw_set_transform(Vector2(dst.position.x * 2 + dst.size.x, 0), 0.0, Vector2(-1, 1))
		if duo.is_empty():
			draw_texture_rect_region(tex, dst, src)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var e0 := dst.end.x if left else dst.position.x
		var e1 := e0 + (-120.0 if left else 120.0)
		var dark := Color(0.05, 0.03, 0.10)
		draw_polygon(PackedVector2Array([Vector2(e1, r.position.y), Vector2(e0, r.position.y), Vector2(e0, r.end.y), Vector2(e1, r.end.y)]),
			PackedColorArray([Color(dark, 0.0), dark, dark, Color(dark, 0.0)]))
	draw_rect(Rect2(r.position.x, r.end.y - 2 if left else r.position.y, r.size.x, 2), Color(P_COL[i], 0.85))
	var en: String = String(info[i]["en"]).capitalize()
	var fs := 26
	var nw := font_serif_i.get_string_size(en, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var nx := r.end.x - 16 - nw if left else r.position.x + 16
	var ny := r.position.y + 30 if left else r.end.y - 12
	draw_string_outline(font_serif_i, Vector2(nx, ny), en, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(P_COL[i].lerp(VIOLET, 0.5), 0.7))
	draw_string(font_serif_i, Vector2(nx, ny), en, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var jp: String = info[i].get("jp", "")
	if jp != "":
		var jw := font_jp.get_string_size(jp, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var jx := nx - jw - 10 if left else nx + nw + 10
		draw_string(font_jp, Vector2(jx, ny - 2), jp, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(LILAC, 0.85))
	var cl: Array = cmds[i]
	var y := r.position.y + 50 if left else r.position.y + 20
	for c in cl:
		var line: String = String(c[0]) + "  +  " + String(c[1])
		var lw := font_reg.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var lx := r.end.x - 20 - lw if left else r.position.x + 20
		if String(c[2]) != "":
			var tag: String = c[2]
			var tw := font_num.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			var tx := lx - tw - 8 if left else lx + lw + 8
			draw_string(font_num, Vector2(tx, y - 1), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(P_COL[i], 0.95))
		draw_string_outline(font_reg, Vector2(lx, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.6))
		draw_string(font_reg, Vector2(lx, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.92))
		y += 15
