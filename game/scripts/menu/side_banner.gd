class_name SideBanner
extends Control

const W := 160.0
const H := 720.0
const MOVE_DIR := "res://movelist/"
const MOONS := ["", "_f", "_h"]
const MOON_NAMES := ["CRESCENT MOON", "FULL MOON", "HALF MOON"]
const CSEL_DIR := "res://sprites/side/csel/"

const INK := Color(0.86, 0.84, 0.97)
const SOFT := Color(0.66, 0.60, 0.92)
const VIOLET := Color(0.62, 0.50, 1.0)
const LILAC := Color(0.80, 0.72, 1.0)
const DEEP := Color(0.16, 0.12, 0.36)
const GRAD_TOP := Color(0.80, 0.66, 1.0)
const GRAD_BOT := Color(0.40, 0.36, 0.92)
const ARROW := Color(0.90, 0.86, 1.0)
const BTN := {"A": Color(0.96, 0.42, 0.62), "B": Color(0.97, 0.72, 0.22),
	"C": Color(0.30, 0.78, 0.50), "D": Color(0.36, 0.58, 1.0)}
const TAGS := {"空中可": "AIR OK", "空中": "AIR", "ホールド可": "HOLD", "接近": "CLOSE",
	"空中受身可能時": "AIR TECH"}

const GRAD_SHADER := """
shader_type canvas_item;
uniform vec4 c1 : source_color;
uniform vec4 c2 : source_color;
uniform float y0;
uniform float y1;
varying float vy;
void vertex() { vy = VERTEX.y; }
void fragment() {
	float t = clamp((vy - y0) / max(y1 - y0, 1.0), 0.0, 1.0);
	vec4 c = mix(c1, c2, t);
	COLOR = vec4(c.rgb, c.a * texture(TEXTURE, UV).a * COLOR.a);
}
"""

const BUST_SHADER := """
shader_type canvas_item;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool flip = false;
uniform float tint = 0.5;
void fragment() {
	vec2 uv = UV;
	if (flip) { uv.x = 1.0 - uv.x; }
	vec4 c = texture(TEXTURE, region.xy + uv * region.zw);
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 duo = mix(vec3(0.05, 0.04, 0.14), vec3(0.86, 0.80, 1.0), smoothstep(0.0, 0.95, g));
	c.rgb = mix(c.rgb, duo, tint);
	float f = smoothstep(1.0, 0.70, UV.y) * smoothstep(0.0, 0.10, UV.x) * smoothstep(1.0, 0.90, UV.x)
		* smoothstep(0.0, 0.06, UV.y);
	COLOR = vec4(c.rgb, c.a * f);
}
"""

static var _moves_cache := {}

var who := ""
var side := 0
var k := 1.0
var moves: Array = []          # [{name, sub, cmds:[String], tags:[String]}]
var ad: Dictionary = {}
var bust: TextureRect
var fg: Control
var t_blood: GradText
var t_name: GradText
var logo := false
var rot: Control
var t_melty_v: GradText
var t_blood_v: GradText
var border: Control
var f_light: Font
var f_semi: Font
var f_cond: Font
var f_bold: Font
var f_serif: Font
var f_jp: Font

static func has_data(w: String) -> bool:
	return Mods.exists(_move_path(w))

static func _base(w: String) -> String:
	for m in ["_f", "_h"]:
		if w.ends_with(m):
			return w.substr(0, w.length() - 2)
	return w

static func _moon(w: String) -> int:
	return maxi(MOONS.find(w.substr(_base(w).length())), 0)

static func _move_path(w: String) -> String:
	return MOVE_DIR + "%s_%d.txt" % [_base(w), _moon(w)]

static func _font(names: Array, weight: int, stretch := 100) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.font_stretch = stretch
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	f_light = _font(["Bahnschrift", "Segoe UI Light", "Segoe UI"], 300)
	f_semi = _font(["Bahnschrift", "Segoe UI"], 600)
	f_cond = _font(["Bahnschrift", "Segoe UI"], 600, 87)
	f_bold = _font(["Bahnschrift", "Segoe UI"], 700)
	f_serif = _font(["Georgia", "Times New Roman"], 400)
	f_jp = _font(["Yu Mincho", "MS Mincho", "Yu Gothic"], 600)
	bust = TextureRect.new()
	bust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bust.stretch_mode = TextureRect.STRETCH_SCALE
	bust.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bm := ShaderMaterial.new()
	bm.shader = Shader.new()
	bm.shader.code = BUST_SHADER
	bust.material = bm
	add_child(bust)
	fg = Control.new()
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.draw.connect(_draw_fg)
	add_child(fg)
	t_blood = GradText.new(f_light, 30.0, 3.4)
	t_blood.text = "BLOOD"
	add_child(t_blood)
	t_name = GradText.new(f_cond, 19.0, 1.2)
	add_child(t_name)
	rot = Control.new()
	rot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rot.draw.connect(_draw_rot)
	add_child(rot)
	t_melty_v = GradText.new(f_light, 50.0, 9.0)
	t_melty_v.text = "MELTY"
	rot.add_child(t_melty_v)
	t_blood_v = GradText.new(f_light, 50.0, 9.0)
	t_blood_v.text = "BLOOD"
	rot.add_child(t_blood_v)
	border = Control.new()
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.draw.connect(_draw_border)
	add_child(border)
	resized.connect(_layout)

func set_logo(s: int) -> void:
	logo = true
	who = ""
	side = s
	moves = []
	ad = {}
	bust.texture = null
	_layout()

func set_who(w: String, s: int) -> void:
	logo = false
	who = w
	side = s
	_load_moves()
	var base := _base(w)
	t_name.text = Roster.banner_name(w)
	bust.texture = null
	var p := CSEL_DIR + base + ".png"
	if not Roster.art(base, "banner").has("frame") or not Mods.exists(p):
		p = "res://sprites/%s/cutin/00.png" % w
	if not Mods.exists(p):
		p = "res://sprites/%s/cutin/00.png" % base
	if Mods.exists(p):
		bust.texture = HiArt.texture(p)
	_layout()


func _load_moves() -> void:
	var path := _move_path(who)
	if not _moves_cache.has(path):
		_moves_cache[path] = parse_moves(path)
	var r: Dictionary = _moves_cache[path]
	moves = r["moves"]
	ad = r["ad"]

static func parse_moves(path: String) -> Dictionary:
	var out := {"moves": [], "ad": {}}
	var f := FileAccess.open(Mods.file(path), FileAccess.READ)
	if f == null:
		return out
	var entries := []
	var cur = null
	for raw in f.get_as_text().split("\n"):
		var ln := raw.strip_edges()
		if ln.begins_with("//") or ln == "":
			continue
		if ln.begins_with("[cm_"):
			cur = {"name": "", "type": -1, "cmd": "", "sub": [], "child": 0}
			entries.append(cur)
			continue
		if cur == null or not "=" in ln:
			continue
		var kv := ln.split("=", true, 1)
		var key := kv[0].strip_edges()
		var val := kv[1].strip_edges()
		match key:
			"Name": cur["name"] = val
			"Type": cur["type"] = int(val)
			"Cmd": cur["cmd"] = val.replace("#", "")
			"CmdSub": if val != "": cur["sub"].append(val)
			"Child": cur["child"] = int(val)
	var skip := 0
	var by_name := {}
	var part := ""
	for e in entries:
		if e["type"] == 2:
			part = String(e["name"]).trim_prefix("Using ").to_upper()
			skip = 0
			continue
		if skip > 0:
			skip = maxi(skip - 1, e["child"])
			continue
		skip = e["child"]
		if e["cmd"] == "":
			continue
		var nm: String = e["name"]
		var main := nm
		var sub := ""
		var i := nm.find(" (")
		if i > 0 and nm.ends_with(")"):
			main = nm.substr(0, i)
			sub = nm.substr(i + 2, nm.length() - i - 3)
		var tags := []
		for s in e["sub"]:
			if TAGS.has(s) and not TAGS[s] in tags:
				tags.append(TAGS[s])
		if e["type"] == 10 and out["ad"].is_empty():
			out["ad"] = {"name": main, "sub": sub, "cmds": [e["cmd"]], "tags": []}
		elif e["type"] == 0:
			if by_name.has(nm):
				var m: Dictionary = by_name[nm]
				_merge_cmd(m["cmds"], e["cmd"])
				for t in tags:
					if not t in m["tags"]:
						m["tags"].append(t)
			else:
				var m := {"name": main, "sub": sub, "cmds": [e["cmd"]], "tags": tags, "part": part}
				by_name[nm] = m
				out["moves"].append(m)
	return out

static func _merge_cmd(cmds: Array, c: String) -> void:
	var mv := _motion(c)
	for i in cmds.size():
		if _motion(cmds[i]) == mv and mv != "":
			var btn: String = cmds[i].substr(mv.length())
			for b in c.substr(mv.length()).split("o"):
				if b != "" and not b in btn.split("o"):
					btn += "o" + b
			var order := []
			for b in btn.split("o"):
				order.append(b)
			order.sort()
			cmds[i] = mv + "o".join(order)
			return
	cmds.append(c)

static func _motion(c: String) -> String:
	var i := 0
	while i < c.length() and (c[i].is_valid_int() or c[i] == "o"):
		i += 1
	return c.substr(0, i)


func _layout() -> void:
	k = size.x / W if size.x > 0 else 1.0
	fg.position = Vector2.ZERO
	fg.size = size
	border.size = size
	border.queue_redraw()
	for n in [bust, fg, t_blood, t_name]:
		n.visible = not logo
	rot.visible = logo
	if logo:
		_layout_logo()
		return
	var base := _base(who)
	var art := Roster.art(base, "banner")
	var fc := Roster.point(art, "face", Vector2(0.5, 0.3))
	var bw := 0.66
	var bh := bw * 236.0 / W
	var rx := clampf(fc.x - bw * (0.52 if side == 0 else 0.48), 0.0, 1.0 - bw)
	var ry := clampf(fc.y - bh * 0.26, 0.0, 1.0 - bh)
	var bm: ShaderMaterial = bust.material
	var csel: bool = art.has("frame") and Mods.exists(CSEL_DIR + base + ".png")
	if csel:
		var r: Array = art["frame"]
		bw = r[2] / 512.0
		bh = bw * 236.0 / W
		rx = r[0] / 512.0
		ry = r[1] / 512.0
	bm.set_shader_parameter("tint", 0.28 if csel else 0.5)
	bm.set_shader_parameter("region", Vector4(rx, ry, bw, bh))
	bm.set_shader_parameter("flip", side == 1)
	bust.position = Vector2(0, 92) * k
	bust.size = Vector2(W, 236) * k
	t_blood.place(k, Vector2(W / 2, 62), GRAD_TOP, GRAD_BOT)
	t_name.fs = 19.0
	t_name.fit(k, W - 18)
	t_name.place(k, Vector2(W / 2, 335), Color(0.92, 0.88, 1.0), Color(0.62, 0.52, 1.0))
	queue_redraw()
	fg.queue_redraw()

func _layout_logo() -> void:
	rot.size = Vector2(H, W) * k
	if side == 0:
		rot.rotation = -PI / 2
		rot.position = Vector2(0, H * k)
	else:
		rot.rotation = PI / 2
		rot.position = Vector2(W * k, 0)
	var wm := _width(f_light, "MELTY", 50.0, 9.0)
	var wb := _width(f_light, "BLOOD", 50.0, 9.0)
	var gap := 20.0
	var x0 := H / 2 - (wm + gap + wb) / 2
	t_melty_v.place(k, Vector2(x0 + wm / 2, 92), Color(0.95, 0.94, 1.0), Color(0.80, 0.78, 0.92))
	t_blood_v.place(k, Vector2(x0 + wm + gap + wb / 2, 92), GRAD_TOP, GRAD_BOT)
	queue_redraw()
	rot.queue_redraw()

func _draw_rot() -> void:
	var c := rot
	var y := 118.0
	var sub := "/ENCORE/"
	var hw := _width(f_semi, sub, 11.0, 5.0) / 2 + 9.0
	var lc := Color(SOFT, 0.6)
	var lw := maxf(1.0, 0.6 * k)
	c.draw_line(_p(Vector2(84, y - 3.6)), _p(Vector2(H / 2 - hw, y - 3.6)), lc, lw, true)
	c.draw_line(_p(Vector2(H / 2 + hw, y - 3.6)), _p(Vector2(H - 84, y - 3.6)), lc, lw, true)
	_tracked(c, f_semi, Vector2(H / 2, y), sub, 11.0, SOFT, 5.0)

func _p(v: Vector2) -> Vector2:
	return v * k


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var top := Color(0.075, 0.065, 0.16)
	var bot := Color(0.035, 0.03, 0.085)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]),
		PackedColorArray([top, top, bot, bot]))
	if logo:
		var u := 1.0 if side == 0 else -1.0
		draw_circle(_p(Vector2(W / 2 + 28 * u, 96)), 84 * k, Color(VIOLET, 0.10), true, -1.0, true)
		draw_circle(_p(Vector2(W / 2 - 34 * u, 640)), 66 * k, Color(VIOLET, 0.09), true, -1.0, true)
		draw_circle(_p(Vector2(W / 2 - 4 * u, 590)), 24 * k, Color(VIOLET, 0.07), true, -1.0, true)
		var my := 690.0 if side == 0 else 30.0
		for i in 3:
			var mx := W / 2 + (i - 1) * 18.0
			var ctr := _p(Vector2(mx, my))
			draw_circle(ctr, 6.5 * k, Color(0.30, 0.22, 0.62) if i == 0 else Color(0.18, 0.14, 0.38), true, -1.0, true)
			draw_arc(ctr, 6.5 * k, 0, TAU, 40, Color(LILAC, 0.9), maxf(1.0, 0.6 * k), true)
			MoonIcon.draw(self, i, ctr, 3.9 * k, Color.WHITE)
	else:
		var mc := _p(Vector2(W * (0.62 if side == 0 else 0.38), 205))
		draw_circle(mc, 74 * k, Color(VIOLET, 0.13), true, -1.0, true)
		draw_circle(mc + _p(Vector2(26 if side == 0 else -26, 34)), 30 * k, Color(VIOLET, 0.09), true, -1.0, true)

func _draw_border() -> void:
	var lw := maxf(1.0, roundf(0.75 * k))
	for i in 2:
		var d := roundf((2.0 + 4.0 * i) * k) + lw / 2
		var r := Rect2(Vector2(d, d), size - Vector2(d, d) * 2)
		border.draw_rect(r, Color(VIOLET, 0.55) if i == 0 else Color(VIOLET, 0.22), false, lw)

func _draw_fg() -> void:
	var c := fg
	_draw_logo(c)
	_draw_name(c)
	_draw_moves(c)

func _draw_logo(c: CanvasItem) -> void:
	_tracked(c, f_light, Vector2(W / 2, 34), "MELTY", 22.0, Color(0.93, 0.92, 0.99), 4.4)
	var y := 74.0
	var sub := "/ENCORE/"
	var hw := _width(f_semi, sub, 7.0, 2.6) / 2 + 5.0
	var lc := Color(SOFT, 0.6)
	var lw := maxf(1.0, 0.5 * k)
	c.draw_line(_p(Vector2(12, y - 2.2)), _p(Vector2(W / 2 - hw, y - 2.2)), lc, lw, true)
	c.draw_line(_p(Vector2(W / 2 + hw, y - 2.2)), _p(Vector2(W - 12, y - 2.2)), lc, lw, true)
	_tracked(c, f_semi, Vector2(W / 2, y), sub, 7.0, SOFT, 2.6)

func _draw_name(c: CanvasItem) -> void:
	var jp := Roster.jp(who)
	var y0 := 300.0
	var band := Rect2(_p(Vector2(0, y0)), _p(Vector2(W, 48)))
	var a := Color(0.04, 0.035, 0.10, 0.0)
	var b := Color(0.04, 0.035, 0.10, 0.88)
	c.draw_polygon(PackedVector2Array([band.position, Vector2(band.end.x, band.position.y),
		Vector2(band.end.x, band.position.y + band.size.y * 0.35), Vector2(0, band.position.y + band.size.y * 0.35)]),
		PackedColorArray([a, a, b, b]))
	c.draw_rect(Rect2(_p(Vector2(0, y0 + 48 * 0.35)), _p(Vector2(W, 48 * 0.65))), b)
	if jp != "":
		_tracked(c, f_jp, Vector2(W / 2, 318), jp, 10.5, Color(INK, 0.85), 3.0)
	var m := _moon(who)
	var cy := 352.0
	var label: String = MOON_NAMES[m] + " STYLE"
	var cx := W / 2 - (13.0 + 3.5 + _width(f_semi, label, 6.6, 1.1)) / 2 + 6.5
	c.draw_circle(_p(Vector2(cx, cy)), 6.5 * k, Color(0.30, 0.22, 0.62), true, -1.0, true)
	c.draw_arc(_p(Vector2(cx, cy)), 6.5 * k, 0, TAU, 40, Color(LILAC, 0.9), maxf(1.0, 0.7 * k), true)
	MoonIcon.draw(c, m, _p(Vector2(cx, cy)), 3.9 * k, Color.WHITE)
	_text(c, f_semi, Vector2(cx + 10, cy + 2.4), label, 6.6, INK, 1.1)
	c.draw_line(_p(Vector2(12, 364)), _p(Vector2(W - 12, 364)), Color(VIOLET, 0.30), maxf(1.0, 0.5 * k), true)

func _draw_moves(c: CanvasItem) -> void:
	var y := 372.0
	_header(c, y, "SPECIAL MOVES", Color(0.36, 0.26, 0.74), Color(0.14, 0.12, 0.36))
	y += 17.0
	var bottom := H - 66.0 if not ad.is_empty() else H - 8.0
	var n := moves.size()
	if moves.any(func(m): return m.get("part", "") != ""):
		_draw_pair_moves(c, y, bottom)
		n = 0
	var each := 42.0 if moves.any(func(m): return m["sub"] != "") else 33.0
	var fit := maxi(1, int((bottom - y) / each))
	if n > fit:
		n = fit
	var step := minf(48.0, (bottom - y) / maxf(n, 1))
	for i in n:
		_move(c, moves[i], y, Color(INK, 1.0))
		y += step
	if not ad.is_empty():
		var ay := H - 62.0
		_header(c, ay, "ARC DRIVE", Color(0.66, 0.16, 0.42), Color(0.26, 0.08, 0.34))
		_move(c, ad, ay + 18.0, Color(1.0, 0.70, 0.86))

func _draw_pair_moves(c: CanvasItem, y: float, bottom: float) -> void:
	var heads := 0
	var last := ""
	for m in moves:
		if m["part"] != last: heads += 1
		last = m["part"]
	y -= 1.0
	var step := minf(30.0, (bottom - y - heads * 10.0) / maxf(moves.size(), 1))
	last = ""
	for m in moves:
		if m["part"] != last:
			last = m["part"]
			var hw := _width(f_semi, last, 6.4, 1.6) / 2 + 5.0
			var lw := maxf(1.0, 0.5 * k)
			c.draw_line(_p(Vector2(9, y + 4.6)), _p(Vector2(W / 2 - hw, y + 4.6)), Color(LILAC, 0.45), lw, true)
			c.draw_line(_p(Vector2(W / 2 + hw, y + 4.6)), _p(Vector2(W - 9, y + 4.6)), Color(LILAC, 0.45), lw, true)
			_tracked(c, f_semi, Vector2(W / 2, y + 7.0), last, 6.4, LILAC, 1.6)
			y += 10.0
		_move(c, m, y, Color(INK, 1.0), true)
		y += step

func _header(c: CanvasItem, y: float, s: String, c1: Color, c2: Color) -> void:
	var r := Rect2(_p(Vector2(0, y)), _p(Vector2(W, 12)))
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c1, c2, c2, c1]) if side == 0 else PackedColorArray([c2, c1, c1, c2]))
	_tracked(c, f_serif, Vector2(W / 2, y + 8.7), s, 7.2, Color.WHITE, 2.6)

func _move(c: CanvasItem, m: Dictionary, y: float, col: Color, tight := false) -> void:
	var x := 9.0
	var fs := 7.4 if tight else 8.2
	var w := W - 2 * x
	var nm: String = Loc.t(m["name"])
	var sub: String = Loc.t(m["sub"])
	var cut := -1 if tight else nm.find(" - ")
	if sub == "" and cut > 0 and _drawn(f_cond, nm, 6.0, 0.2) > w:
		sub = nm.substr(cut + 3)
		nm = nm.substr(0, cut)
	cut = nm.find(": ")
	if sub == "" and cut > 0 and _drawn(f_cond, nm, 7.0, 0.2) > w:
		sub = nm.substr(cut + 2)
		nm = nm.substr(0, cut)
	if tight:
		sub = ""
	while fs > 5.0 and _drawn(f_cond, nm, fs, 0.2) > w:
		fs -= 0.2
	_text(c, f_cond, Vector2(x, y + 8.0), nm, fs, col, 0.2)
	var ly := y + 9.5
	if sub != "":
		var ss := 6.2
		while ss > 4.6 and _drawn(f_semi, sub, ss, 0.3) > w:
			ss -= 0.2
		_text(c, f_semi, Vector2(x, y + 15.5), sub, ss, Color(SOFT, 0.9), 0.3)
		ly = y + 17.0
	var cx := x + 2.0
	var cmds: Array = m["cmds"]
	var z := minf(1.0, (W - 9.0 - cx) / _cmds_width(cmds))
	if z < 1.0:
		var o := _p(Vector2(cx, ly + 7.5))
		c.draw_set_transform(o * (1.0 - z), 0.0, Vector2(z, z))
	var cx0 := cx
	for i in cmds.size():
		if i > 0:
			cx += 2.0
			_text(c, f_semi, Vector2(cx, ly + 10.5), "/", 7.0, Color(INK, 0.6), 0.0)
			cx += 6.0
		cx = _cmd(c, cmds[i], Vector2(cx, ly + 1.5))
	if z < 1.0:
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		cx = cx0 + (cx - cx0) * z
	var tx := W - 9.0
	for t in m["tags"]:
		var tw := _width(f_semi, t, 5.2, 0.6) + 5.0
		if tx - tw < cx + 2.0:
			if ly == y or tx - tw < x + _drawn(f_cond, nm, fs, 0.2) + 2.0:
				break
			ly = y - 2.0
			cx = 0.0
			tx = W - 9.0
		var r := Rect2(_p(Vector2(tx - tw, ly + 4.0)), _p(Vector2(tw, 8.0)))
		c.draw_rect(r, Color(VIOLET, 0.16))
		c.draw_rect(r, Color(VIOLET, 0.55), false, maxf(1.0, 0.5 * k))
		_text(c, f_semi, Vector2(tx - tw + 2.5, ly + 10.0), t, 5.2, Color(VIOLET, 0.95), 0.6)
		tx -= tw + 3.0

static func _cmds_width(cmds: Array) -> float:
	var w := 8.0 * maxi(cmds.size() - 1, 0)
	for s: String in cmds:
		var chain := s.split(".")
		if chain.size() > 1 and Array(chain).all(func(p): return _motion(p) != ""):
			for p in chain: w += _cmds_width([p]) + 3.0
			continue
		var mv := _motion(s)
		var btn := s.substr(mv.length())
		var parts := mv.split("o", false)
		for p in parts:
			for ch in p:
				if ch.is_valid_int() and int(ch) != 5: w += STEP
			w += 1.5
		w += 7.0 * maxi(parts.size() - 1, 0)
		if mv != "" and btn != "": w += 7.5
		w += 13.6 * btn.replace(".", "o").split("o", false).size()
	return maxf(w, 1.0)

func _cmd(c: CanvasItem, s: String, at: Vector2) -> float:
	var chain := s.split(".")
	if chain.size() > 1 and Array(chain).all(func(p): return _motion(p) != ""):
		var cx := at.x
		for p in chain:
			cx = _cmd(c, p, Vector2(cx, at.y)) + 3.0
		return cx
	var mv := _motion(s)
	var btn := s.substr(mv.length())
	var x := at.x
	var h := 12.0
	var parts := mv.split("o", false)
	for i in parts.size():
		if i > 0:
			_text(c, f_semi, Vector2(x + 0.5, at.y + 8.5), "or", 5.0, Color(INK, 0.7), 0.0)
			x += 7.0
		x = _motion_glyph(c, parts[i], Vector2(x, at.y), h) + 1.5
	if mv != "" and btn != "":
		_tracked(c, f_bold, Vector2(x + 3.0, at.y + 9.5), "+", 9.0, Color(INK, 0.8), 0.0)
		x += 7.5
	var bs := btn.replace(".", "o").split("o", false)
	for i in bs.size():
		if i > 0:
			x += 1.0
		x = _button(c, bs[i], Vector2(x + 6.0, at.y + h / 2)) + 1.0
	return x

func _button(c: CanvasItem, b: String, ctr: Vector2) -> float:
	var col: Color = BTN.get(b, VIOLET)
	var r := 5.6
	c.draw_circle(_p(ctr + Vector2(0, 0.6)), r * k, Color(0, 0, 0, 0.45), true, -1.0, true)
	c.draw_circle(_p(ctr), r * k, col, true, -1.0, true)
	c.draw_circle(_p(ctr + Vector2(-1.2, -1.6)), r * 0.55 * k, Color(1, 1, 1, 0.22), true, -1.0, true)
	c.draw_arc(_p(ctr), r * k, 0, TAU, 32, Color(1, 1, 1, 0.85), maxf(1.0, 0.8 * k), true)
	_tracked(c, f_bold, ctr + Vector2(0, 2.6), b, 7.4, Color.WHITE, 0.0)
	return ctr.x + r

const STEP := 10.4
func _motion_glyph(c: CanvasItem, m: String, at: Vector2, h: float) -> float:
	var x := at.x
	for ch in m:
		if ch.is_valid_int() and int(ch) != 5:
			_arrow(c, Vector2(x + STEP / 2, at.y + h / 2), _dir(int(ch)), ARROW)
			x += STEP
	return x

static func _dir(d: int) -> Vector2:
	return Vector2((d - 1) % 3 - 1, 1 - (d - 1) / 3).normalized()

func _arrow(c: CanvasItem, ctr: Vector2, dv: Vector2, col: Color) -> void:
	var nv := Vector2(-dv.y, dv.x)
	var tip := ctr + dv * 4.1
	var neck := ctr + dv * 0.4
	var tail := ctr - dv * 3.8
	var pts := PackedVector2Array([tip, neck + nv * 3.2, neck + nv * 0.8, tail + nv * 0.8,
		tail - nv * 0.8, neck - nv * 0.8, neck - nv * 3.2])
	for i in pts.size():
		pts[i] = _p(pts[i])
	c.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, col, maxf(1.0, 0.35 * k), true)


func _fs(fs: float) -> int:
	return maxi(1, roundi(fs * k))

func _width(f: Font, s: String, fs: float, track: float) -> float:
	return (f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(fs)).x + track * k * maxf(s.length() - 1, 0)) / k

func _drawn(f: Font, s: String, fs: float, track: float) -> float:
	var x := 0.0
	for ch in s:
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(fs)).x + track * k
	return x / k

func _text(c: CanvasItem, f: Font, at: Vector2, s: String, fs: float, col: Color, track: float) -> void:
	draw_tracked(c, f, _p(at), s, _fs(fs), col, track * k, false)

func _tracked(c: CanvasItem, f: Font, at: Vector2, s: String, fs: float, col: Color, track: float) -> void:
	draw_tracked(c, f, _p(at), s, _fs(fs), col, track * k, true)

static func draw_tracked(c: CanvasItem, f: Font, at: Vector2, s: String, fs: int, col: Color, track: float, center: bool) -> void:
	var x := at.x
	if center:
		var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + track * maxf(s.length() - 1, 0)
		x -= tw / 2.0
	if track == 0.0:
		c.draw_string(f, Vector2(roundf(x), roundf(at.y)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		return
	for ch in s:
		c.draw_string(f, Vector2(roundf(x), roundf(at.y)), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + track

class GradText extends Control:
	var text := ""
	var font: Font
	var fs := 20.0
	var track := 0.0
	var k := 1.0
	var mat: ShaderMaterial

	func _init(f: Font, size_: float, tr: float) -> void:
		font = f
		fs = size_
		track = tr
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mat = ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = GRAD_SHADER
		material = mat

	func _wide(px: int, tr: float) -> float:
		var x := -tr
		for ch in text:
			x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + tr
		return maxf(x, 0.0)

	func fit(k_: float, w: float) -> void:
		while fs > 8.0 and _wide(maxi(1, roundi(fs * k_)), track * k_) / k_ > w:
			fs -= 0.5

	func place(k_: float, at: Vector2, c1: Color, c2: Color) -> void:
		k = k_
		var px := maxi(1, roundi(fs * k))
		var asc := font.get_ascent(px)
		position = Vector2.ZERO
		size = get_parent().size
		mat.set_shader_parameter("c1", c1)
		mat.set_shader_parameter("c2", c2)
		mat.set_shader_parameter("y0", at.y * k - asc * 0.8)
		mat.set_shader_parameter("y1", at.y * k)
		set_meta("at", at * k)
		queue_redraw()

	func _draw() -> void:
		if not has_meta("at"):
			return
		var px := maxi(1, roundi(fs * k))
		var at: Vector2 = get_meta("at")
		var tr := track * k
		var x := at.x - _wide(px, tr) / 2.0
		for ch in text:
			draw_string(font, Vector2(roundf(x), roundf(at.y)), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
			x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + tr
