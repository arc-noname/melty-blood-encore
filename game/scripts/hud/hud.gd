class_name Hud
extends Node2D

const W := 640.0
const H := 480.0


const HP_Y := 14.0
const HP_H := 11.0
const HP_IN := 70.0
const HP_OUT := 292.0
const SLANT := 6.0

const NUM_X0 := 12.0
const NUM_X1 := 80.0

const MOON_C := Vector2(320, 35)
const MOON_R := 22.0
const ECLIPSE_DIR := Vector2(0.8, -0.6)

var main: Main
var font_name: Font
var font_num: Font
var font_timer: Font
var _faces := {}
var _faces_sc := 0.0
var _hp_shown := {}
var t := 0.0

var part := ""
var _face_layer: Hud
var _timer_layer: Hud
var _face_sig := []
var _timer_sig := []

func _layer(p: String) -> Hud:
	var h := Hud.new()
	h.part = p
	h.main = main
	h.font_name = font_name; h.font_num = font_num; h.font_timer = font_timer
	h._faces = _faces
	h.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(h)
	return h

func _side_who(left: bool) -> String:
	var f: Fighter = main.p1 if left else main.p2
	var who: String = main.p1_who if left else main.p2_who
	return Pair.part(who, f.form) if Pair.tags(f) else who

func _sync_layers() -> void:
	if _face_layer == null:
		_face_layer = _layer("face")
		_timer_layer = _layer("timer")
	var sc := maxf(get_viewport().get_final_transform().get_scale().y, 0.5)
	var sig := [sc, main.p1_who, main.p2_who, _side_who(true), _side_who(false)]
	if sig != _face_sig:
		_face_sig = sig
		_face_layer.queue_redraw()
	sig = [sc, int(main.time_fraction() * 1000.0), main.time_seconds(), _stop_k, _stop_a, _stop_c]
	if _stop_k > 0.0: sig.append(_stop_t)
	if main.versus != null: sig.append_array([main.versus.need, main.versus.wins.duplicate()])
	if sig != _timer_sig:
		_timer_sig = sig
		for n in ["_stop_k", "_stop_a", "_stop_c", "_stop_t"]:
			_timer_layer.set(n, get(n))
		_timer_layer.queue_redraw()

func _ready() -> void:
	if part != "":
		return
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_name = _font(["Bahnschrift", "Segoe UI"], 600, false)
	font_num = _font(["Bahnschrift", "Segoe UI"], 400, false)
	font_timer = _font(["Bahnschrift", "Segoe UI"], 600, false)

static func _font(names: Array, weight: int, italic: bool) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.font_italic = italic
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

func _process(dt: float) -> void:
	if part != "":
		return
	t += dt
	_stop_tick(dt)
	_sync_layers()
	queue_redraw()

func _draw() -> void:
	if part == "timer":
		_draw_timer()
		if main.versus != null:
			_draw_wins()
		return
	if part == "face":
		for left in [true, false]:
			var who: String = main.p1_who if left else main.p2_who
			_draw_portrait(_side_who(left), left)
			_draw_name(who, left)
			_draw_moon(who, left)
		return
	for f: Fighter in [main.p1, main.p2]:
		var left := f == main.p1
		_draw_health(f, left)
		_draw_meter(f, left)
		if f.mate != null and f.data.has("tag_heart"):
			_draw_hearts(f, left)
		if f.data.has("bullets"):
			_draw_bullets(f, left)

func _draw_wins() -> void:
	var v: Versus = main.versus
	var y := HP_Y + HP_H + GUARD_H + 13.0
	for side in 2:
		var left := side == 0
		for i in v.need:
			var c := Vector2(_mx(GUARD_X1 - 6.0 - i * 13.0, left), y)
			var won: bool = i < v.wins[side]
			if won:
				for g in 3:
					draw_circle(c, 6.5 + g * 1.8, Color(0.80, 0.72, 1.0, 0.13), true, -1.0, true)
				_disc(c, 4.6, Color(1.0, 0.99, 0.96), Color(0.76, 0.70, 0.98), 24)
				draw_circle(c + Vector2(-1.4, -1.4), 1.3, Color(1, 1, 1, 0.9), true, -1.0, true)
			else:
				draw_circle(c, 4.6, Color(0.07, 0.05, 0.16, 0.75), true, -1.0, true)
			draw_arc(c, 4.6, 0, TAU, 32, Color(0.90, 0.86, 1.0, 0.85 if won else 0.55), 1.0, true)


func _face(who: String) -> Array:
	var sc := maxf(get_viewport().get_final_transform().get_scale().y, 0.5)
	if sc != _faces_sc:
		_faces_sc = sc
		_faces.clear()
	if _faces.has(who):
		return _faces[who]
	var res := []
	var p := "res://sprites/%s/cutin/00.png" % who
	if not Mods.exists(p):
		p = "res://sprites/%s/cutin/00.png" % Pair.base(who)
	if Mods.exists(p):
		var img := Image.load_from_file(Mods.file(p))
		if img != null:
			var a := Roster.art(who, "hud")
			var size := float(a.get("size", 134))
			var px := mini(roundi(size * sc), img.get_width())
			img.convert(Image.FORMAT_RGBA8)
			img.fix_alpha_edges()
			img.resize(px, px, Image.INTERPOLATE_LANCZOS)
			var data := img.get_data()
			for i in range(0, data.size(), 4):
				data[i] = 255; data[i + 1] = 255; data[i + 2] = 255
			var sil := Image.create_from_data(px, px, false, Image.FORMAT_RGBA8, data)
			res = [ImageTexture.create_from_image(img), Roster.point(a, "face", Vector2(0.5, 0.3)), size, a.get("flip", false), float(a.get("right", 1.0)), ImageTexture.create_from_image(sil)]
	_faces[who] = res
	return res

func _mx(x: float, left: bool) -> float:
	return x if left else W - x

const FACE_Y0 := 74.0
const FACE_X := HP_IN
const FACE_K := (FACE_Y0 - HP_Y - HP_H) / FACE_X
const FACE_AT := Vector2(38, 25)
const FACE_SHADOW := Color(0.52, 0.36, 0.74, 0.8)
const FACE_SHADOW_AT := Vector2(-3.5, 1.0)
func _face_art(fc: Array, tex: Texture2D, shift: Vector2, col: Color, left: bool) -> void:
	var size: float = fc[2]
	var flip: bool = fc[3]
	var at: Vector2 = fc[1]
	if flip: at.x = 1.0 - at.x
	var o := FACE_AT - at * size + shift
	var area := PackedVector2Array([Vector2(0, 0), Vector2(FACE_Y0 / FACE_K, 0), Vector2(0, FACE_Y0)])
	var rect := PackedVector2Array([o, o + Vector2(size * fc[4], 0), o + Vector2(size * fc[4], size), o + Vector2(0, size)])
	for piece in Geometry2D.intersect_polygons(area, rect):
		var uvs := PackedVector2Array()
		var poly := PackedVector2Array()
		for v in piece:
			var u := (v.x - o.x) / size
			uvs.append(Vector2(1.0 - u if flip else u, (v.y - o.y) / size))
			poly.append(Vector2(_mx(v.x, left), v.y))
		draw_colored_polygon(poly, col, uvs, tex)

func _draw_portrait(who: String, left: bool) -> void:
	var shade := PackedVector2Array([Vector2(_mx(0, left), 0), Vector2(_mx(FACE_X, left), 0),
		Vector2(_mx(FACE_X, left), FACE_Y0 - FACE_X * FACE_K), Vector2(_mx(0, left), FACE_Y0)])
	var dark := Color(0.04, 0.04, 0.12, 0.72)
	draw_polygon(shade, PackedColorArray([dark, Color(dark, 0.0), Color(dark, 0.0), dark]))
	var fc := _face(who)
	if not fc.is_empty():
		_face_art(fc, fc[5], FACE_SHADOW_AT, FACE_SHADOW, left)
		_face_art(fc, fc[0], Vector2.ZERO, Color.WHITE, left)
	var px := sqrt(1.0 + FACE_K * FACE_K)
	var aa := px / _faces_sc
	var dim := Color(0.03, 0.03, 0.10, 0.6)
	_face_band(0.0, 4.0 * px, dim, Color(dim, 0.0), left, FACE_X)
	_face_line(0.0, 0.4 * px, aa, 0.62, left, FACE_X * 1.22)
	_face_line(2.6 * px, 0.15 * px, aa, 0.2, left, FACE_X * 0.8)

func _face_line(d: float, half: float, aa: float, alpha: float, left: bool, end: float) -> void:
	var c := Color(0.84, 0.84, 0.92, alpha); var no := Color(c, 0.0)
	_face_band(-half - aa, -half, no, c, left, end, d)
	_face_band(-half, half, c, c, left, end, d)
	_face_band(half, half + aa, c, no, left, end, d)

const FACE_TAPER := 0.25
func _face_band(d0: float, d1: float, c0: Color, c1: Color, left: bool, end: float, d := 0.0) -> void:
	const N := 12
	if _band_idx.is_empty():
		for i in N:
			var v := i * 2
			_band_idx.append_array([v, v + 2, v + 3, v, v + 3, v + 1])
	var kp := [d0, d1, left, end, d]
	var kc := [c0, c1]
	if not _band_pts.has(kp):
		if _band_pts.size() > 64: _band_pts.clear()
		var pts := PackedVector2Array()
		for i in N + 1:
			var x := float(i) / N * end
			for dd: float in [d0, d1]:
				pts.append(Vector2(_mx(x, left), FACE_Y0 - x * FACE_K + d + dd * lerpf(0.2, 1.0, _band_k(i, N))))
		_band_pts[kp] = pts
	if not _band_cols.has(kc):
		if _band_cols.size() > 64: _band_cols.clear()
		var cols := PackedColorArray()
		for i in N + 1:
			for c: Color in kc:
				cols.append(Color(c, c.a * minf(_band_k(i, N) * 1.5, 1.0)))
		_band_cols[kc] = cols
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _band_idx, _band_pts[kp], _band_cols[kc])

var _band_idx := PackedInt32Array()
var _band_pts := {}
var _band_cols := {}
static func _band_k(i: int, n: int) -> float:
	return 1.0 - clampf((float(i) / n - FACE_TAPER) / (1.0 - FACE_TAPER), 0.0, 1.0)


func _bar(x0: float, x1: float, y: float, h: float, k: float, left: bool, sl := SLANT) -> PackedVector2Array:
	var xe := lerpf(x0, x1, clampf(k, 0.0, 1.0))
	var pts := [Vector2(x0 + sl, y), Vector2(xe + sl, y), Vector2(xe, y + h), Vector2(x0, y + h)]
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(Vector2(_mx(p.x, left), p.y))
	return out

static func _bar_top(p: PackedVector2Array, k: float) -> PackedVector2Array:
	return PackedVector2Array([p[0], p[1], p[1].lerp(p[2], k), p[0].lerp(p[3], k)])

func _draw_health(f: Fighter, left: bool) -> void:
	var k := float(f.hp) / f.max_hp
	var shown: float = _hp_shown.get(f, k)
	shown = k if k > shown else maxf(k, shown - 0.004)
	_hp_shown[f] = shown
	var bg := _bar(HP_IN, HP_OUT, HP_Y, HP_H, 1.0, left)
	var frame := [[HP_IN, HP_OUT, k, HP_Y]]
	_bar_frame(frame, HP_H, SLANT, Color(0.05, 0.06, 0.14), left, 0.7)
	draw_colored_polygon(bg, Color(0.05, 0.06, 0.14, 0.8))
	var rk := clampf(float(maxi(f.red_hp, f.hp)) / f.max_hp, 0.0, 1.0)
	if rk > k:
		var rtop := Color(0.95, 0.25, 0.3)
		var rbot := Color(0.62, 0.06, 0.14)
		draw_polygon(_bar(HP_IN, HP_OUT, HP_Y, HP_H, rk, left), PackedColorArray([rtop, rtop, rbot, rbot]))
	if shown > k:
		draw_colored_polygon(_bar(HP_IN, HP_OUT, HP_Y, HP_H, shown, left), Color(1.0, 0.9, 0.78, 0.75))
	if k > 0.0:
		var hp := _bar(HP_IN, HP_OUT, HP_Y, HP_H, k, left)
		var top := Color(0.93, 0.97, 1.0)
		var bot := Color(0.55, 0.72, 0.98)
		draw_polygon(hp, PackedColorArray([top, top, bot, bot]))
		var hl := _bar_top(_bar(HP_IN, HP_OUT, HP_Y, HP_H, k, left), 3.0 / HP_H)
		draw_colored_polygon(hl, Color(1, 1, 1, 0.55))
		var g := fposmod(t * 0.35, 1.6) - 0.3
		if g > 0.0 and g < k:
			var a := _bar(HP_IN, HP_OUT, HP_Y, HP_H, g, left)
			var b := _bar(HP_IN, HP_OUT, HP_Y, HP_H, minf(g + 0.05, k), left)
			draw_colored_polygon(PackedVector2Array([a[1], b[1], b[2], a[2]]), Color(1, 1, 1, 0.45))
	_bar_frame(frame, HP_H, SLANT, Color.WHITE, left)
	var ly := HP_Y + HP_H + 4.0
	draw_polyline_colors(PackedVector2Array([Vector2(_mx(FACE_X, left), ly), Vector2(_mx(FACE_X + 24, left), ly), Vector2(_mx(GUARD_X0 - 6, left), ly)]),
		PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.35)]), 1.0, true)
	_draw_guard(f, left)

const GUARD_X0 := 176.0
const GUARD_X1 := 283.0
const GUARD_H := 4.0
func _draw_guard(f: Fighter, left: bool) -> void:
	var y := HP_Y + HP_H + 3.0
	var mx: float = f.guard_moon()["max"]
	var k := clampf(f.guard_gauge / mx, 0.0, 1.0)
	var bg := _bar(GUARD_X0, GUARD_X1, y, GUARD_H, 1.0, left)
	var sl := SLANT / GUARD_H
	var frame := [[GUARD_X0 - sl - sqrt(1.0 + sl * sl), GUARD_X1 - sl, k, y - 1.0]]
	_bar_frame(frame, GUARD_H + 2.0, sl * (GUARD_H + 2.0), Color(0.05, 0.06, 0.14), left, 0.7)
	draw_colored_polygon(bg, Color(0.05, 0.06, 0.14, 0.8))
	var c := Color(0.45, 0.85, 1.0)
	if f.guard_state != Fighter.GUARD_STATE_OK:
		c = Color(0.95, 0.25, 0.25)
	elif f.guard_low():
		c = c.lerp(Color(1.0, 0.95, 0.5), 0.5 + 0.5 * sin(t * 14.0))
	if k > 0.0:
		var fill := _bar(GUARD_X0, GUARD_X1, y, GUARD_H, k, left)
		draw_polygon(fill, PackedColorArray([c.lightened(0.3), c.lightened(0.3), c, c]))
	_bar_frame(frame, GUARD_H + 2.0, sl * (GUARD_H + 2.0), Color.WHITE, left)
	var lw := font_name.get_string_size("GUARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
	var lp := Vector2(_mx(GUARD_X0 - 4, left) - (lw if left else 0.0), y + GUARD_H + 1)
	draw_string_outline(font_name, lp, "GUARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, 3, Color(0.05, 0.05, 0.15, 0.7))
	draw_string(font_name, lp, "GUARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(1, 1, 1, 0.85))

const HEART_R := 5.4
const HEART_STEP := 13.5
static var _heart := PackedVector2Array()
func _draw_hearts(f: Fighter, left: bool) -> void:
	if _heart.is_empty():
		for i in 48:
			var a := TAU * i / 48.0
			_heart.append(Vector2(pow(sin(a), 3.0) * 16.0, -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a)) - 2.0) / 16.0)
	var n := Pair.hearts(f)
	var out := Pair.fainted(f)
	for i in Pair.HEARTS:
		var c := Vector2(_mx(ROW_X + LOGO_R * 2.0 + 11.0 + i * HEART_STEP, left), ROW_Y)
		var on := i < n
		if on:
			for g in 3:
				draw_polygon(_heart_at(c, HEART_R + 1.1 + g * 0.8), PackedColorArray([Color(1.0, 0.55, 0.80, 0.13)]))
		var cols := PackedColorArray()
		for v in _heart:
			cols.append(Color(1.0, 0.97, 0.98).lerp(Color(1.0, 0.50, 0.74), clampf(v.y * 0.75 + 0.45, 0.0, 1.0)) if on else Color(0.10, 0.08, 0.20))
		var line := Color(1.0, 0.92, 0.98, 0.9) if on else Color(0.52, 0.48, 0.66)
		if out:
			line = line.lerp(Color(1.0, 0.45, 0.66), 0.5 + 0.5 * sin(t * 9.0))
		draw_polygon(_heart_at(c, HEART_R + 0.35), PackedColorArray([Color(line, 0.4)]))
		draw_polygon(_heart_at(c, HEART_R), PackedColorArray([line]))
		draw_polygon(_heart_at(c, HEART_R - 0.75), cols)

static func _heart_at(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for v in _heart: pts.append(c + v * r)
	return pts

func bullets_left(f: Fighter) -> int:
	var b: Dictionary = f.data["bullets"]
	return maxi(int(b["max"]) - int(f.vars.get(int(b["var"]), 0)), 0)

const ALU_LIT := Color(0.96, 0.98, 1.0)
const ALU_EDGE := Color(0.50, 0.55, 0.63)
const ALU_TIP := Color(0.78, 0.83, 0.90)
const ALU_OFF := Color(0.25, 0.26, 0.34)
const ALU_PLATE := Color(0.06, 0.06, 0.14)
func _draw_bullets(f: Fighter, left: bool) -> void:
	var n := bullets_left(f)
	var total := int(f.data["bullets"]["max"])
	var y := ROW_Y - 4.5
	var x := ROW_X + LOGO_R * 2.0 + 24.0
	var low := n <= 3
	var col := Color(1.0, 0.45, 0.4) if n == 0 else (Color(1.0, 0.74, 0.72) if low else Color.WHITE)
	var s := "%02d" % n
	var w := font_num.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var at := Vector2(_mx(x - 4, left) - (w if left else 0.0), y + 8.5)
	draw_string_outline(font_num, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.05, 0.05, 0.15, 0.8))
	draw_string(font_num, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
	var x0 := _mx(x - 0.6, left)
	var x1 := _mx(x + 6.0 * total + 0.6, left)
	var plate := Rect2(minf(x0, x1), y - 1.2, absf(x1 - x0), 11.4)
	draw_rect(plate.grow(0.6), Color(0.62, 0.67, 0.76))
	draw_rect(plate, ALU_PLATE)
	for i in total:
		var cx := _mx(x + 3.0 + i * 6.0, left)
		var on := i < n
		var lit := ALU_LIT if on else ALU_OFF
		var edge := ALU_EDGE if on else ALU_OFF.darkened(0.25)
		var tip := ALU_TIP if on else ALU_OFF.lightened(0.08)
		for seg: Array in [[-1.4, -0.4, edge.lerp(lit, 0.45), lit], [-0.4, 1.4, lit, edge]]:
			draw_polygon(PackedVector2Array([Vector2(cx + seg[0], y + 3.4), Vector2(cx + seg[1], y + 3.4), Vector2(cx + seg[1], y + 9.0), Vector2(cx + seg[0], y + 9.0)]),
				PackedColorArray([seg[2], seg[3], seg[3], seg[2]]))
		draw_rect(Rect2(cx - 1.4, y + 7.6, 2.8, 0.5), Color(edge.darkened(0.35), edge.a))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 1.4, y + 3.4), Vector2(cx - 0.9, y + 1.0), Vector2(cx, y), Vector2(cx + 0.9, y + 1.0), Vector2(cx + 1.4, y + 3.4)]), tip)

const ROW_X := HP_IN + 8.0
const ROW_Y := HP_Y + HP_H + 25.0
const LOGO_R := 6.0
func _draw_moon(who: String, left: bool) -> void:
	var moon := 2 if who.ends_with("_h") else (1 if who.ends_with("_f") else 0)
	MoonIcon.draw(self, moon, Vector2(_mx(ROW_X + LOGO_R, left), ROW_Y), LOGO_R, Color(0.96, 0.94, 1.0), Color(0.08, 0.07, 0.2, 0.85), 1.4)

func _draw_name(who: String, left: bool) -> void:
	var s := Roster.hud_name(who)
	var fs := 10
	var w := font_name.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while w > 68.0 and fs > 7:
		fs -= 1
		w = font_name.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(HP_IN + 8 if left else W - HP_IN - 8 - w, HP_Y + HP_H + 14)
	draw_string_outline(font_name, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0.08, 0.07, 0.2, 0.85))
	draw_string(font_name, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.97, 0.96, 1.0))

# ---------------------------------------------------------------- Magic Circuit

const BREAK_C := Color8(190, 100, 200)
const LEVEL_C := [Color8(255, 58, 84), Color8(255, 208, 40), Color8(52, 226, 116)]
const MODE_C := {Fighter.CIRCUIT_HEAT: Color8(92, 122, 255), Fighter.CIRCUIT_MAX: Color8(255, 156, 20),
	Fighter.CIRCUIT_BLOOD_HEAT: Color8(196, 206, 226)}
const METER_LEN := 140.0
const METER_H := 9.0
const CrackTex := preload("res://scripts/hud/crack_tex.gd")
var _cracks: ImageTexture
var _cracks_sc := 0

const SPLIT_STEP := 6.0
const SPLIT_LEN := 168.0
const SPLIT_H := 11.0
func _meter_parts(x0: float, x1: float, y: float, segs: int, k: float) -> Array:
	if not Settings.meter_split:
		return [[x0, x1, k, y]]
	var w := (x1 - x0 - SPLIT_STEP * (segs - 1)) / segs
	var out := []
	for i in segs:
		var x := x0 + i * (w + SPLIT_STEP)
		var part := clampf(k * segs - i, 0.0, 1.0)
		out.append([x, x + w, part, y - i * SPLIT_STEP])
	return out

func _bar_frame(parts: Array, bh: float, sl: float, col: Color, left: bool, d := 0.0) -> void:
	var k := sl / bh
	var lw := sqrt(1.0 + k * k)
	_q_on = true
	for i in parts.size():
		var x0: float = parts[i][0]; var x1: float = parts[i][1]; var y: float = parts[i][3]
		_slant_quad(x0 + sl - k, x1 + sl - k + lw, y, y + 1.0, k, col, left, d)
		_slant_quad(x0, x1 + lw, y + bh - 1.0, y + bh, k, col, left, d)
		if i == 0:
			_slant_quad(x0, x0 + lw, y, y + bh, k, col, left, d)
		var top := y if i == parts.size() - 1 else y - SPLIT_STEP
		_slant_quad(x1, x1 + lw, top, y + bh, k, col, left, d)
	_q_on = false
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _q_idx, _q_pts, PackedColorArray([col]))
	_q_idx = PackedInt32Array(); _q_pts = PackedVector2Array()

func _slant_quad(xa: float, xb: float, y0: float, y1: float, k: float, col: Color, left: bool, d := 0.0) -> void:
	var up := (y1 - y0 + d) * k
	var q := PackedVector2Array([Vector2(_mx(xa + up - d, left), y0 - d), Vector2(_mx(xb + up + d, left), y0 - d),
		Vector2(_mx(xb - d * k + d, left), y1 + d), Vector2(_mx(xa - d * k - d, left), y1 + d)])
	if not _q_on:
		draw_colored_polygon(q, col)
		return
	var n := _q_pts.size()
	_q_pts.append_array(q)
	_q_idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])

var _q_on := false
var _q_pts := PackedVector2Array()
var _q_idx := PackedInt32Array()

func _draw_cracks(poly: PackedVector2Array, k0: float, k1: float) -> void:
	var sc := maxi(ceili(get_viewport().get_final_transform().get_scale().y - 0.01), 1)
	if sc != _cracks_sc:
		_cracks_sc = sc
		_cracks = CrackTex.build(METER_LEN, METER_H, SLANT, sc)
	var tw := METER_LEN + SLANT
	var uv := PackedVector2Array([Vector2((k0 * METER_LEN + SLANT) / tw, 0), Vector2((k1 * METER_LEN + SLANT) / tw, 0),
		Vector2(k1 * METER_LEN / tw, 1), Vector2(k0 * METER_LEN / tw, 1)])
	draw_polygon(poly, PackedColorArray([Color.WHITE]), uv, _cracks)

func _draw_meter(f: Fighter, left: bool) -> void:
	var cap := f.meter_cap()            # C/F 300%, H 200%
	var segs := cap / 10000
	var mk := float(f.meter) / cap
	var steps := [0.5, 0.75] if f.is_half() else [1.0 / 3.0, 2.0 / 3.0]   # 0x4253C0
	var lv := 0 if mk < steps[0] - 1e-6 else (1 if mk < steps[1] - 1e-6 else 2)
	var mc: Color = LEVEL_C[lv]
	var label := "MAGIC CIRCUIT"
	var status := ""
	if f.circuit != Fighter.CIRCUIT_NORMAL:
		mk = clampf(float(f.heat_left) / maxi(f.heat_total, 1), 0.0, 1.0)
		mc = MODE_C[f.circuit]
		status = ["", "HEAT", "MAX", "BLOOD HEAT"][f.circuit]
	if f.circuit_broken():
		mk = float(f.break_t) / maxi(f.break_total, 1)
		mc = BREAK_C
		status = "BREAK"
	var y := H - 12.0
	var outline := Color(0.05, 0.05, 0.15, 0.7)
	var box_x := _mx(NUM_X1, left)
	if status != "":
		var fs := 22
		var sw := font_name.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if sw > NUM_X1 - NUM_X0:
			fs = int(fs * (NUM_X1 - NUM_X0) / sw)
			sw = font_name.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sp := Vector2(box_x - sw if left else box_x, y - (22 - fs) * 0.3)
		var glow := Color(mc, 0.35 + 0.25 * sin(t * 6.0))
		draw_string_outline(font_name, sp, status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, glow)
		draw_string_outline(font_name, sp, status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, outline)
		draw_string(font_name, sp, status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, mc.lightened(0.3))
	else:
		var pct := "%03d" % (f.meter / 100)
		var lead := 0
		while lead < 2 and pct[lead] == "0":
			lead += 1
		var fs := 22
		var num_w := font_num.get_string_size(pct, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pc_w := font_num.get_string_size("%", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var nx := box_x - num_w - pc_w - 1 if left else box_x
		var dim := font_num.get_string_size(pct.substr(0, lead), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font_num, Vector2(nx, y), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, outline)
		draw_string(font_num, Vector2(nx, y), pct.substr(0, lead), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.45))
		draw_string(font_num, Vector2(nx + dim, y), pct.substr(lead), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
		draw_string_outline(font_num, Vector2(nx + num_w + 1, y), "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, outline)
		draw_string(font_num, Vector2(nx + num_w + 1, y), "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1))
	var bx0 := NUM_X1 + 6.0
	var split := Settings.meter_split
	var bx1 := bx0 + (SPLIT_LEN if split else METER_LEN)
	var bh := SPLIT_H if split else METER_H
	var by := y - bh if split else y - 14.0
	var sl := bh if split else SLANT
	var broken := f.circuit_broken()
	if f.circuit != Fighter.CIRCUIT_NORMAL:
		mc = mc.lerp(Color.WHITE, 0.12 + 0.12 * sin(t * 6.0))
	var run := fposmod(t * 0.35 + 0.5, 1.6) - 0.3
	var parts := _meter_parts(bx0, bx1, by, segs, mk)
	_bar_frame(parts, bh, sl, Color(0.05, 0.06, 0.14), left, 0.7)
	for i in parts.size():
		var x0: float = parts[i][0]; var x1: float = parts[i][1]
		var k: float = parts[i][2]
		var py: float = parts[i][3]
		var bg := _bar(x0, x1, py, bh, 1.0, left, sl)
		draw_colored_polygon(bg, Color(0.27, 0.11, 0.33, 0.9) if broken else Color(0.05, 0.06, 0.14, 0.8))
		if k > 0.0:
			var fill := _bar(x0, x1, py, bh, k, left, sl)
			var top := mc.lerp(Color.WHITE, 0.38)
			draw_polygon(fill, PackedColorArray([top, top, mc, mc]))
			draw_colored_polygon(_bar_top(fill, 3.5 / bh), Color(1, 1, 1, 0.42))
			var r := run * parts.size() - i
			if r > 0.0 and r < k:
				var a := _bar(x0, x1, py, bh, r, left, sl)
				var b := _bar(x0, x1, py, bh, minf(r + 0.06 * parts.size(), k), left, sl)
				draw_colored_polygon(PackedVector2Array([a[1], b[1], b[2], a[2]]), Color(1, 1, 1, 0.45))
		if not split and not broken:
			for j in range(1, segs):
				var tx := lerpf(x0, x1, float(j) / segs)
				_slant_quad(tx - 0.5, tx + 1.5, py + 1.0, py + bh - 1.0, sl / bh, Color(0.05, 0.06, 0.14), left)
		if broken:
			_draw_cracks(bg, float(i) / parts.size(), float(i + 1) / parts.size())
	_bar_frame(parts, bh, sl, Color(0.94, 0.76, 0.98) if broken else Color.WHITE, left)
	var lw := font_name.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var lp := Vector2(_mx(bx1, left) - (lw if left else 0.0), by + bh + (3.0 if split else 10.0))
	draw_string_outline(font_name, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color(0.05, 0.05, 0.15, 0.7))
	draw_string(font_name, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.9))


const STOP_C := {Fighter.CIRCUIT_HEAT: Color8(92, 122, 255), Fighter.CIRCUIT_BLOOD_HEAT: Color8(255, 58, 84)}
var _stop_k := 0.0
var _stop_c: Color = STOP_C[Fighter.CIRCUIT_HEAT]
var _stop_t := 0.0
var _stop_a := 0.0

func _stop_tick(dt: float) -> void:
	var on: bool = main.timer_on and main.time_seconds() >= 0 and main.timer_stopped()
	if on:
		var blood: bool = main.p1.circuit == Fighter.CIRCUIT_BLOOD_HEAT or main.p2.circuit == Fighter.CIRCUIT_BLOOD_HEAT
		_stop_c = STOP_C[Fighter.CIRCUIT_BLOOD_HEAT if blood else Fighter.CIRCUIT_HEAT]
	_stop_k = move_toward(_stop_k, 1.0 if on else 0.0, dt * 6.0)
	_stop_t = _stop_t + dt if _stop_k > 0.0 else 0.0
	_stop_a = fmod(_stop_a + dt * 0.5, PI / 2) if on else (0.0 if _stop_a == 0.0 or _stop_a + dt * 3.0 >= PI / 2 else _stop_a + dt * 3.0)

func _draw_timer() -> void:
	var k := main.time_fraction()
	var c := MOON_C
	var sk := _stop_k
	var sc := _stop_c
	var pulse := 0.5 + 0.5 * sin(_stop_t * 4.0)
	if sk > 0.0:
		for i in 7:
			draw_circle(c, MOON_R + 4.0 + i * 2.4, Color(sc, (0.06 + 0.04 * pulse) * sk), true, -1.0, true)
	var dir := ECLIPSE_DIR.normalized()
	for i in 6:
		draw_circle(c, MOON_R + 3.0 + i * 2.2, Color(0.74, 0.68, 1.0, 0.045 * (0.35 + 0.65 * k)), true, -1.0, true)
	draw_circle(c, MOON_R + 4.0, Color(0.07, 0.05, 0.16, 0.88), true, -1.0, true)
	draw_arc(c, MOON_R + 4.0, 0, TAU, 96, Color(0.80, 0.72, 1.0, 0.28), 1.0, true)
	if k > 0.0:
		draw_arc(c, MOON_R + 4.0, -PI / 2, -PI / 2 + TAU * k, 96, Color(0.93, 0.90, 1.0, 0.9).lerp(sc.lightened(0.25), sk), 1.6 + 0.8 * sk, true)
	for i in 12:
		var a := TAU * i / 12.0 + _stop_a
		var r0 := MOON_R + 6.5
		draw_line(c + Vector2.from_angle(a) * r0, c + Vector2.from_angle(a) * (r0 + (2.5 if i % 3 == 0 else 1.2)), Color(0.85, 0.80, 1.0, 0.45).lerp(Color(sc.lightened(0.35), 0.95), sk), 1.0 + 0.4 * sk, true)
	_disc(c, MOON_R, Color(0.24, 0.19, 0.38, 0.95), Color(0.11, 0.08, 0.21, 0.95))
	var d := 2.0 * MOON_R * k
	if d > 0.01:
		for j in 4:
			var pen := _crescent(c, MOON_R, minf(d + 1.0 + j * 1.6, 2.0 * MOON_R), dir)
			if pen.size() >= 3:
				draw_colored_polygon(pen, Color(0.80, 0.76, 0.95, 0.10))
		var lit := _crescent(c, MOON_R, d, dir)
		if lit.size() >= 3:
			var cols := PackedColorArray()
			for p in lit:
				var v := clampf(0.5 - (p - c).dot(dir) / (2.0 * MOON_R), 0.0, 1.0)
				cols.append(Color(0.80, 0.77, 0.95).lerp(Color(1.0, 0.99, 0.96), v).lerp(sc.darkened(0.25).lerp(sc.lightened(0.45), v), sk * 0.85))
			draw_polygon(lit, cols)
			for m in [[Vector2(-7, -4), 5.5], [Vector2(4, 5), 4.0], [Vector2(-1, 10), 3.0], [Vector2(7, -8), 2.5]]:
				var mc: Vector2 = c + m[0]
				if (mc - c - dir * d).length() > MOON_R + float(m[1]):
					for q in 3:
						draw_circle(mc, float(m[1]) * (1.0 - q * 0.28), Color(0.62, 0.58, 0.80, 0.12), true, -1.0, true)
	draw_arc(c, MOON_R, 0, TAU, 96, Color(0.95, 0.93, 1.0, 0.35), 1.0, true)
	var secs := main.time_seconds()
	var ts := "STOP" if sk > 0.5 else "TIME"
	var tw := font_name.get_string_size(ts, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x + 3 * 2.0
	var tx := c.x - tw / 2
	for ch in ts:
		draw_string_outline(font_name, Vector2(tx, c.y - MOON_R - 7), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, 3, Color(0.07, 0.05, 0.16, 0.85))
		draw_string(font_name, Vector2(tx, c.y - MOON_R - 7), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.88, 0.84, 1.0).lerp(sc.lightened(0.5), sk))
		tx += font_name.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x + 2.0
	if secs < 0:
		var inf := "∞"
		var iw := font_timer.get_string_size(inf, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		draw_string_outline(font_timer, Vector2(c.x - iw / 2, c.y + 9), inf, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 5, Color(0.12, 0.08, 0.3, 0.9))
		draw_string(font_timer, Vector2(c.x - iw / 2, c.y + 9), inf, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
		return
	var s := "%02d" % secs
	var fs := 22
	var cell := _digit_cell(fs)
	var x0 := c.x - cell * s.length() / 2.0
	var y := c.y + 8.0
	var warn := secs <= 10
	var col := Color(1.0, 0.72, 0.78) if warn else Color(1, 1, 1)
	var outline := Color(0.07, 0.05, 0.18, 0.88)
	for i in s.length():
		var ch := s[i]
		var cw := font_timer.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := Vector2(round(x0 + cell * i + (cell - cw) / 2.0), y)
		draw_string_outline(font_timer, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, outline)
		var lead := i == 0 and ch == "0" and s.length() > 1
		draw_string(font_timer, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, 0.45) if lead else col)

func _disc(c: Vector2, r: float, inner: Color, outer: Color, n := 48) -> void:
	var pts := PackedVector2Array([c]); var cols := PackedColorArray([inner]); var idx := PackedInt32Array()
	for i in n:
		pts.append(c + Vector2.from_angle(TAU * i / n) * r)
		cols.append(outer)
		idx.append_array([0, i + 1, (i + 1) % n + 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)

var _cell_cache := {}
func _digit_cell(fs: int) -> float:
	if not _cell_cache.has(fs):
		var w := 0.0
		for d in 10:
			w = maxf(w, font_timer.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		_cell_cache[fs] = w
	return _cell_cache[fs]

func _crescent(c: Vector2, r: float, d: float, dir: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if d <= 0.01:
		return out
	var base := dir.angle()
	if d >= 2.0 * r:
		for i in 96:
			out.append(c + Vector2.from_angle(TAU * i / 96.0) * r)
		return out
	var a1 := acos(clampf(d / (2.0 * r), -1.0, 1.0))
	var n := 64
	for i in n + 1:
		var a := lerpf(a1, TAU - a1, float(i) / n)
		out.append(c + Vector2.from_angle(base + a) * r)
	var sc := c + dir * d
	for i in range(1, n):
		var a := lerpf(PI + a1, PI - a1, float(i) / n)
		out.append(sc + Vector2.from_angle(base + a) * r)
	return out
