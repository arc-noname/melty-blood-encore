class_name ReplayView
extends CanvasLayer

const W := 640.0
const H := 480.0
const LILAC := Color(0.85, 0.80, 1.0)
const VIOLET := Color(0.50, 0.38, 0.92)
const P_COL := [Color(1.0, 0.50, 0.78), Color(0.45, 0.62, 1.0)]
const BTN := [["A", 1, Color(1.0, 0.45, 0.52)], ["B", 2, Color(1.0, 0.80, 0.35)], ["C", 4, Color(0.42, 0.88, 0.55)], ["D", 8, Color(0.45, 0.68, 1.0)]]
const SPEEDS := [0.25, 0.5, 1.0, 2.0, 4.0]
const SNAP := 120
const JUMP := 300
const BUDGET_US := 11000
const SEEK_US := 45000
const LINES := 15
const SHOW_T := 3.0

var m: Main
var r: Replay
var frame := 0
var goal := -1
var speed := 2
var acc := 0.0
var paused := false
var finished := false
var bad_at := -1
var snaps := {}
var shown := 0
var idle := 0.0
var end_sel := 0
var end_t := 0
var leave := false
var nav := MenuNav.new()
var view: Control
var font_reg: Font
var font_num: Font

func attach(main: Main, rep: Replay) -> void:
	m = main
	r = rep
	var k := 0
	for g: RandomNumberGenerator in NetState._rngs(m):
		g.seed = int(r.cfg["seed"]) + k
		k += 1
	snaps[0] = NetState.save(m)

func _ready() -> void:
	layer = 6
	view = Control.new()
	view.size = Vector2(W, H)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.draw.connect(_draw_view)
	add_child(view)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 600)
	font_num = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 600)


func frame_step() -> void:
	if leave:
		return
	idle += 1.0 / 60.0
	_input_step()
	if leave:
		return
	var from := frame
	if goal >= 0:
		_run_to_goal()
	elif not paused and not finished:
		acc += SPEEDS[speed]
		var t0 := Time.get_ticks_usec()
		while acc >= 1.0:
			acc -= 1.0
			_step()
			if finished:
				acc = 0.0
				break
			if Time.get_ticks_usec() - t0 > BUDGET_US:
				acc = minf(acc, 1.0)
				break
	if finished:
		end_t += 1
	if frame != from or finished:
		m.stage_back.tick()
		m.stage_front.tick()
	m._show_frame()
	view.queue_redraw()

func _step() -> void:
	if frame % SNAP == 0 and not snaps.has(frame):
		snaps[frame] = NetState.save(m)
		_check(snaps[frame])
	var on := frame < r.ticks()
	m.p1.net_input = r.a[frame] if on else 5
	m.p2.net_input = r.b[frame] if on else 5
	m.sim_step()
	frame += 1
	if frame >= r.ticks() and (m.versus.state == Versus.RESULT and m.versus.t > 30 or r.winner < 0 or frame > r.ticks() + 900):
		finished = true
		end_t = 0
		end_sel = 0

func _check(s: Array) -> void:
	var k := frame / Replay.SUM_EVERY - 1
	if bad_at < 0 and k >= 0 and k < r.sums.size() and r.sums[k] >= 0 and NetState.checksum(s) != r.sums[k]:
		bad_at = frame

func seek(to: int) -> void:
	to = clampi(to, 0, r.ticks())
	var best := -1
	for f: int in snaps:
		if f <= to and f > best:
			best = f
	if to < frame or best > frame:
		NetState.load_into(m, snaps[best])
		frame = best
	finished = false
	goal = to
	acc = 0.0

func _run_to_goal() -> void:
	var snd := m.sfx.enabled
	m.sfx.enabled = false
	m.resim = true
	for p in m.sfx._players:
		p.stop()
	var t0 := Time.get_ticks_usec()
	while frame < goal and not finished and Time.get_ticks_usec() - t0 < SEEK_US:
		_step()
	m.resim = false
	m.sfx.enabled = snd
	m.snap_interp = true
	if frame >= goal or finished:
		goal = -1
		m.versus.sync_music()

func round_jump(dir: int) -> void:
	if dir > 0:
		for f: int in r.marks:
			if f > frame + 5:
				seek(f)
				return
		seek(r.ticks())
		return
	var to := 0
	for f: int in r.marks:
		if f < frame - 90:
			to = f
	seek(to)

func _input_step() -> void:
	var cmds := nav.poll(1.0 / 60.0)
	if Input.is_action_just_pressed("menu"):
		shown = (shown + 1) % 3
		idle = 0.0
	if Input.is_action_just_pressed("pause") and not cmds.has("cancel"):
		cmds.append("cancel")
	for c in cmds:
		command(c)
		if leave:
			return

func command(c: String) -> void:
	idle = 0.0
	if c == "cancel":
		_leave()
		return
	if finished:
		match c:
			"up", "down": end_sel = 1 - end_sel
			"accept":
				if end_t < 20:
					return
				if end_sel == 1:
					_leave()
				else:
					paused = false
					seek(0)
			"left": seek(frame - JUMP)
			"prev": round_jump(-1)
		return
	match c:
		"accept": paused = not paused
		"up": speed = mini(speed + 1, SPEEDS.size() - 1)
		"down": speed = maxi(speed - 1, 0)
		"prev": round_jump(-1)
		"next": round_jump(1)
		"left": seek((goal if goal >= 0 else frame) - (1 if paused else JUMP))
		"right": seek((goal if goal >= 0 else frame) + (1 if paused else JUMP))

func _leave() -> void:
	leave = true
	Net.back_online = true
	Replay.back = true
	Replay.cur = null
	m.to_main_menu()

func _exit_tree() -> void:
	if Replay.cur == r:
		Replay.cur = null


func _text(p: Vector2, s: String, fs: int, col: Color, f: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	f = f if f != null else font_reg
	view.draw_string_outline(f, p, s, align, w, fs, 3, Color(0.06, 0.05, 0.16, 0.8 * col.a))
	view.draw_string(f, p, s, align, w, fs, col)

func _draw_view() -> void:
	if leave:
		return
	if m.versus.state < Versus.MATCH_END or m.versus.state == Versus.OPENING:
		_text(Vector2(5, 88), r.nick[0], 10, Color.WHITE)
		_text(Vector2(W - 205, 88), r.nick[1], 10, Color.WHITE, null, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	if shown < 2:
		_draw_inputs(0, r.a)
		_draw_inputs(1, r.b)
	var a := 1.0 if paused or finished or goal >= 0 else clampf((SHOW_T - idle) / 0.4, 0.0, 1.0)
	if a > 0.0:
		_draw_bar(a * (1.0 if shown == 0 or idle < SHOW_T or paused else 0.0))
	if bad_at >= 0:
		_text(Vector2(0, 104), Loc.t("From %s the fight differs from the recording: another version of the game or its data") % clock(bad_at), 9, Color(1.0, 0.75, 0.6), null, HORIZONTAL_ALIGNMENT_CENTER, W)
	if finished and end_t > 8:
		_draw_end()

static func clock(f: int) -> String:
	return "%d:%02d" % [f / 3600, f / 60 % 60]

func _draw_inputs(i: int, src: PackedByteArray) -> void:
	var left := i == 0
	var x := 8.0 if left else W - 74.0
	var y := 122.0
	var now := src[mini(frame - 1, src.size() - 1)] if frame > 0 else 5
	view.draw_rect(Rect2(x - 4, y - 14, 74, 30), Color(0.05, 0.04, 0.14, 0.55))
	view.draw_rect(Rect2(x - 4 if left else x + 69, y - 14, 1, 30), Color(P_COL[i], 0.9))
	var c := Vector2(x + 11, y + 1)
	var gate := PackedVector2Array()
	for k in 9:
		gate.append(c + Vector2.from_angle(TAU * (k + 0.5) / 8.0) * 10.0)
	view.draw_polyline(gate, Color(LILAC, 0.55), 1.0, true)
	var d := (now & 15) - 1
	var st := Vector2(d % 3 - 1, 1 - d / 3)
	view.draw_line(c, c + st.normalized() * 7.0, Color(1, 1, 1, 0.5), 1.5, true)
	view.draw_circle(c + st.normalized() * 7.0, 3.4, Color.WHITE, true, -1.0, true)
	for k in 4:
		_button(Vector2(x + 30 + k * 11, y + 1), k, (now >> 4) & int(BTN[k][1]) != 0, 4.8)
	var sh := Color(0.05, 0.04, 0.14, 0.5); var sh0 := Color(sh, 0.0)
	view.draw_polygon(PackedVector2Array([Vector2(x - 4, y + 17), Vector2(x + 70, y + 17), Vector2(x + 70, y + 215), Vector2(x - 4, y + 215)]),
		PackedColorArray([sh, sh, sh0, sh0]))
	var f := mini(frame, src.size()) - 1
	var yy := y + 28.0
	for n in LINES:
		if f < 0:
			break
		var v := src[f]
		var cnt := 0
		while f >= 0 and src[f] == v and cnt < 999:
			f -= 1
			cnt += 1
		var a := 1.0 - 0.05 * n
		_text(Vector2(x - 2, yy + 3.5), str(mini(cnt, 99)), 8, Color(LILAC, 0.75 * a), font_num, HORIZONTAL_ALIGNMENT_RIGHT, 13)
		_arrow(Vector2(x + 21, yy), v & 15, a)
		var bx := x + 34.0
		for k in 4:
			if (v >> 4) & int(BTN[k][1]):
				_button(Vector2(bx, yy), k, true, 4.4, a)
				bx += 10.0
		yy += 12.5

func _button(c: Vector2, k: int, on: bool, rad: float, a := 1.0) -> void:
	var col: Color = BTN[k][2]
	view.draw_circle(c, rad + 0.8, Color(0.05, 0.04, 0.14, 0.75 * a), true, -1.0, true)
	view.draw_circle(c, rad, Color(col, a) if on else Color(col, 0.18 * a), true, -1.0, true)
	var w := font_num.get_string_size(BTN[k][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
	view.draw_string(font_num, c + Vector2(-w / 2.0, 2.6), BTN[k][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.06, 0.04, 0.16, a) if on else Color(1, 1, 1, 0.45 * a))

func _arrow(c: Vector2, d: int, a: float) -> void:
	if d == 5:
		view.draw_circle(c, 1.6, Color(1, 1, 1, 0.45 * a), true, -1.0, true)
		return
	var v := Vector2((d - 1) % 3 - 1, 1 - (d - 1) / 3).normalized()
	var n := v.orthogonal()
	for ps in 2:
		var col := Color(0.05, 0.04, 0.14, 0.8 * a) if ps == 0 else Color(1, 1, 1, a)
		var g := 1.0 if ps == 0 else 0.0
		view.draw_line(c - v * (4.6 + g), c + v * 1.0, col, 1.8 + g * 2.0, true)
		view.draw_colored_polygon(PackedVector2Array([c + v * (5.2 + g * 1.6), c - v * g + n * (3.4 + g * 1.4), c - v * g - n * (3.4 + g * 1.4)]), col)

func _draw_bar(a: float) -> void:
	if a <= 0.0:
		return
	var y := 424.0
	var n := maxi(r.ticks(), 1)
	view.draw_rect(Rect2(96, y - 16, 448, 50), Color(0.05, 0.04, 0.14, 0.82 * a))
	view.draw_rect(Rect2(96, y - 16, 448, 1), Color(LILAC, 0.6 * a))
	var c := Vector2(112, y)
	var w1 := Color(1, 1, 1, a)
	if goal >= 0:
		for k in 2:
			view.draw_colored_polygon(PackedVector2Array([c + Vector2(-5 + k * 6, -5), c + Vector2(1 + k * 6, 0), c + Vector2(-5 + k * 6, 5)]), w1)
	elif paused or finished:
		view.draw_rect(Rect2(c + Vector2(-4, -5), Vector2(3, 10)), w1)
		view.draw_rect(Rect2(c + Vector2(2, -5), Vector2(3, 10)), w1)
	else:
		view.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -5.5), c + Vector2(5, 0), c + Vector2(-4, 5.5)]), w1)
	var x0 := 132.0; var x1 := 420.0
	var k := clampf(float(frame) / n, 0.0, 1.0)
	view.draw_rect(Rect2(x0, y - 1.5, x1 - x0, 3), Color(LILAC, 0.28 * a))
	view.draw_rect(Rect2(x0, y - 1.5, (x1 - x0) * k, 3), Color(LILAC, 0.95 * a))
	for i in r.marks.size():
		var mx := lerpf(x0, x1, float(r.marks[i]) / n)
		view.draw_rect(Rect2(mx - 0.5, y - 5, 1.5, 10), Color(1, 1, 1, 0.75 * a))
		_text(Vector2(mx + 3, y - 5), str(i + 1), 7, Color(LILAC, 0.8 * a), font_num)
	view.draw_circle(Vector2(lerpf(x0, x1, k), y), 4.0, w1, true, -1.0, true)
	_text(Vector2(428, y + 3.5), "%s / %s" % [clock(mini(frame, n)), clock(n)], 10, w1, font_num)
	_text(Vector2(500, y + 3.5), "×%s" % str(SPEEDS[speed]).trim_suffix(".0"), 10, Color(LILAC, a), font_num, HORIZONTAL_ALIGNMENT_RIGHT, 38)
	var s := Loc.t("Enter: play   ←→ frame   ↑↓ speed   %s round   %s view   Esc: exit") if paused else Loc.t("Enter: pause   ←→ 5 s   ↑↓ speed   %s round   %s view   Esc: exit")
	_text(Vector2(96, y + 24), s % ["PgUp/PgDn", "Tab"], 9, Color(LILAC, 0.9 * a), null, HORIZONTAL_ALIGNMENT_CENTER, 448)

func _draw_end() -> void:
	var rr := Rect2(230, 176, 180, 88)
	view.draw_rect(rr, Color(0.05, 0.04, 0.14, 0.94))
	view.draw_rect(rr, Color(LILAC, 0.5), false, 1.0)
	_text(rr.position + Vector2(0, 24), Loc.t("END OF REPLAY") if r.winner >= 0 else Loc.t("MATCH CUT SHORT"), 13, Color.WHITE, null, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x)
	for i in 2:
		var y := rr.position.y + 50 + i * 22
		if i == end_sel:
			view.draw_polygon(PackedVector2Array([Vector2(rr.position.x + 10, y - 14), Vector2(rr.end.x - 10, y - 14), Vector2(rr.end.x - 10, y + 6), Vector2(rr.position.x + 10, y + 6)]),
				PackedColorArray([Color(VIOLET, 0.8), Color(VIOLET, 0.0), Color(VIOLET, 0.0), Color(VIOLET, 0.8)]))
		_text(Vector2(rr.position.x + 20, y), [Loc.t("Watch again"), Loc.t("Replay list")][i], 12, Color.WHITE if i == end_sel else Color(0.65, 0.62, 0.80))
