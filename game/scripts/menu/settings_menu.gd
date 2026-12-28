class_name SettingsMenu
extends CanvasLayer

const W := 640.0
const H := 480.0
const INK := Color(0.30, 0.28, 0.46)
const VIOLET := Color(0.50, 0.38, 0.92)
const PANEL_W := 318.0
const ROW_H := 15.0
const SEC_H := 16.0
const ATTACK_EVERY := [15, 30, 60, 90, 120, 180, 300]
const TOP := 70.0

signal shut
signal leave(quit: bool)

var main: Node
var view: Control
var rows: Array = []        # {sec} | {name, help, opts: Callable → Array, get, set} | {name, help, act}
var sel := 0
var bar_y := 0.0
var t := 0.0
var appear := 0.0
var cooldown := 0.0
var closed_ms := -1000
var nav := MenuNav.new()
var options: OptionsMenu
var font_light: Font
var font_reg: Font

func _ready() -> void:
	layer = 10
	view = Control.new()
	view.size = Vector2(W, H)
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.draw.connect(_draw_view)
	add_child(view)
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	if Net.in_match():
		var net := Net.cur
		var play := net.me() >= 0
		_sec("Online match")
		_act("Resume", "The fight resumes when both players continue." if play else "Keep watching.", func(): close())
		_act("Settings…", "Language, display, sound, controls and vibration.", func(): _open_options())
		if net.room():
			_act("To the room", "End the match and give up your place in the queue." if play else "Stop watching this match.", func(): leave.emit(false))
		_act("Main menu", "Leave the match and close the connection.", func(): leave.emit(true))
		visible = false
		return
	if main.mode == "versus":
		_sec("Match")
		_act("Resume", "Return to the fight (Tab / Start).", func(): close())
		_act("Settings…", "Language, display, sound, controls and vibration.", func(): _open_options())
		_act("Character select", "Abandon the match and pick fighters again.", func(): main.to_char_select())
		_act("Main menu", "Abandon the match.", func(): main.to_main_menu())
		visible = false
		return
	var chars: Array = main.char_list()
	_sec("Characters")
	_row("Player 1", "P1 fighter (with moon). Changing it resets positions.",
		func(): return chars.map(func(c): return Roster.title(c)),
		func(): return chars.find(main.p1_who),
		func(i): main.set_char(1, chars[i]))
	_row("Player 2", "P2 fighter, the dummy.",
		func(): return chars.map(func(c): return Roster.title(c)),
		func(): return chars.find(main.p2_who),
		func(i): main.set_char(2, chars[i]))
	_sec("Fight")
	_row("Hitstop", "The freeze when a hit lands.", func(): return ["off", "short", "full"],
		func(): return Fighter.hitstop_mode,
		func(i): Fighter.hitstop_mode = i)
	_row("Magic Circuit", "Infinite magic: always 300%.", func(): return ["normal", "infinite"],
		func(): return 1 if Fighter.meter_infinite else 0,
		func(i): Fighter.set_meter_infinite(i == 1, [main.p1, main.p2]))
	_row("Health", "Restore health after a combo.", func(): return ["restore", "don't restore"],
		func(): return 0 if main.hp_refill else 1,
		func(i): main.hp_refill = i == 0)
	_row("Round timer", "Whether the round timer runs.", func(): return ["running", "stopped"],
		func(): return 0 if main.timer_on else 1,
		func(i): main.timer_on = i == 0)
	_row("Hitboxes and debug", "Boxes, pattern frames, stun, advantage and input (F1).", func(): return ["show", "hide"],
		func(): return 0 if main.show_debug else 1,
		func(i): main.show_debug = i == 0)
	_sec("Dummy")
	_row("Control", "The dummy acts on its own or is controlled by player 2.", func(): return ["dummy", "player 2"],
		func(): return 1 if main.p2.controlled else 0,
		func(i): main.p2.controlled = i == 1)
	_row("Action", "What the dummy does on its own.", func(): return ["stand", "crouch", "jump"],
		func(): return [5, 2, 8].find(main.p2.dummy_dir),
		func(i): main.p2.dummy_dir = [5, 2, 8][i])
	_row("Attack", "The dummy attacks whenever it can: good for practicing shield, block and punishes.",
		func(): return ["none", "5A", "5B", "5C", "2A", "2B", "2C", "jump A", "jump B", "jump C", "throw", "236B", "214B", "623B", "random"],
		func(): return Fighter.DUMMY_ATTACKS.find(main.p2.auto_attack),
		func(i): main.p2.auto_attack = Fighter.DUMMY_ATTACKS[i])
	_row("Attack interval", "How long the dummy waits between its attacks.",
		func(): return ATTACK_EVERY.map(_seconds),
		func(): return ATTACK_EVERY.find(main.p2.auto_every),
		func(i): main.p2.auto_every = ATTACK_EVERY[i])
	_row("Block", "Whether the dummy blocks hits.", func(): return ["none", "all", "after first hit"],
		func(): return main.p2.guard_mode,
		func(i): main.p2.guard_mode = i)
	_row("Throw tech", "The dummy techs throws.", func(): return ["off", "on"],
		func(): return 1 if main.p2.auto_tech else 0,
		func(i): main.p2.auto_tech = i == 1)
	_row("Tech", "The dummy techs on its own. For you: a button in the air, 8 / 6 / 4 on the ground.",
		func(): return ["none", "in place", "forward", "back"],
		func(): return main.p2.gtech_mode,
		func(i): main.p2.gtech_mode = i)
	_sec("Stage")
	if not main.stages.is_empty():
		_row("Stage", "The fight's background.", func(): return main.stages.map(StageView.title),
			func(): return main.stage_idx,
			func(i): main._set_stage(i))
	_act("Reset position", "Fighters back to their starting spots, timer restarted.", func(): main._reset(); close())
	_act("Settings…", "Language, display, sound, controls and vibration.", func(): _open_options())
	_act("Main menu", "Leave training.", func(): main.to_main_menu())
	_act("Resume", "Close the menu (Tab / Start).", func(): close())
	visible = false

static func _seconds(n: int) -> String:
	var s := ("%.2f" % (n / 60.0)).trim_suffix("0")
	return Loc.t("%s s") % (s.replace(".", ",") if Loc.lang == "ru" else s)

func _sec(text: String) -> void:
	rows.append({"sec": text})

func _row(text: String, help: String, opts: Callable, getter: Callable, setter: Callable) -> void:
	rows.append({"name": text, "help": help, "opts": opts, "get": getter, "set": setter})

func _act(text: String, help: String, cb: Callable) -> void:
	rows.append({"name": text, "help": help, "act": cb})

func is_open() -> bool:
	return visible

func open(wait := 0.15) -> void:
	visible = true
	appear = 0.0
	cooldown = wait
	if sel == 0 or rows[sel].has("sec"):
		sel = _next(-1, 1)
	bar_y = _row_y(sel)

func close() -> void:
	if options != null:
		options.queue_free()
		options = null
	visible = false
	closed_ms = Time.get_ticks_msec()
	shut.emit()
	if Net.in_match():
		return
	for f in [main.p1, main.p2]:
		for i in InputBuffer.SIZE:
			f.buffer.poll()

func just_closed() -> bool:
	return Time.get_ticks_msec() - closed_ms < 150

func _open_options() -> void:
	options = OptionsMenu.new()
	options.closed.connect(func(): options = null; cooldown = 0.15)
	add_child(options)

func _next(from: int, d: int) -> int:
	var i := from
	for _k in rows.size():
		i = posmod(i + d, rows.size())
		if not rows[i].has("sec"):
			return i
	return from

func _row_y(i: int) -> float:
	var y := TOP
	for k in i + 1:
		var r: Dictionary = rows[k]
		if r.has("sec"):
			y += SEC_H + (4.0 if k > 0 else 0.0)
		elif r.has("act") and k > 0 and not rows[k - 1].has("act"):
			y += ROW_H + 10.0
		else:
			y += ROW_H
	return y

func _process(dt: float) -> void:
	if not visible:
		return
	t += dt
	appear = minf(appear + dt * 7.0, 1.0)
	bar_y = lerpf(bar_y, _row_y(sel), 1.0 - exp(-dt * 20.0))
	view.queue_redraw()
	var cmds := nav.poll(dt)
	if options != null:
		return
	if cooldown > 0.0:
		cooldown -= dt
		return
	for c in cmds:
		var r: Dictionary = rows[sel]
		match c:
			"up": sel = _next(sel, -1)
			"down": sel = _next(sel, 1)
			"cancel": close(); return
			"left", "right", "accept":
				if r.has("act"):
					if c == "accept": r["act"].call()
				else:
					var n: int = r["opts"].call().size()
					var d := -1 if c == "left" else 1
					r["set"].call(posmod(int(r["get"].call()) + d, n))

func _draw_view() -> void:
	var a := ease(appear, 0.5)
	view.draw_rect(Rect2(0, 0, W, H), Color(0.16, 0.12, 0.30, 0.5 * a))
	if options != null:
		return
	var dx := -30.0 * (1.0 - a)
	_quad(Vector2(dx, 0), Vector2(PANEL_W + 40 + dx, 0), Vector2(PANEL_W + dx, H), Vector2(dx, H), Color(0.95, 0.94, 1.0, 0.92 * a))
	_quad(Vector2(PANEL_W + 40 + dx, 0), Vector2(PANEL_W + 50 + dx, 0), Vector2(PANEL_W + 10 + dx, H), Vector2(PANEL_W + dx, H), Color(0.72, 0.6, 1.0, 0.6 * a))
	_quad(Vector2(PANEL_W + 56 + dx, 0), Vector2(PANEL_W + 59 + dx, 0), Vector2(PANEL_W + 19 + dx, H), Vector2(PANEL_W + 16 + dx, H), Color(0.72, 0.6, 1.0, 0.35 * a))
	view.draw_colored_polygon(PackedVector2Array([Vector2(24 + dx, 38), Vector2(29 + dx, 42), Vector2(24 + dx, 46)]), INK)
	view.draw_string(font_light, Vector2(36 + dx, 50), Loc.t("PAUSE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	var pw := font_light.get_string_size(Loc.t("PAUSE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	view.draw_string(font_light, Vector2(44 + pw + dx, 50), Loc.t("· online") if Net.in_match() else Loc.t("· versus") if main.mode == "versus" else Loc.t("· training"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.7))
	view.draw_line(Vector2(24 + dx, 60), Vector2(260 + dx, 60), Color(INK, 0.35), 1.0)
	var y := bar_y
	var c0 := Color(VIOLET, 0.95 * a)
	view.draw_polygon(PackedVector2Array([Vector2(dx, y - 12), Vector2(PANEL_W - 10 + dx, y - 12), Vector2(PANEL_W + 20 + dx, y + 5), Vector2(dx, y + 5)]),
		PackedColorArray([c0, Color(c0, 0.8 * a), Color(c0, 0.0), c0]))
	view.draw_rect(Rect2(dx, y - 12, 4, 17), Color(1, 1, 1, 0.9 * a))
	var gx := fmod(t * 170.0, PANEL_W + 120.0) - 60.0 + dx
	_quad(Vector2(gx, y - 12), Vector2(gx + 14, y - 12), Vector2(gx + 8, y + 5), Vector2(gx - 6, y + 5), Color(1, 1, 1, 0.16 * a))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var ry := _row_y(i)
		if r.has("sec"):
			var s: String = Loc.t(r["sec"]).to_upper()
			_spaced(Vector2(24 + dx, ry), s, 9, 2.5, Color(0.50, 0.38, 0.92, 0.9 * a))
			continue
		var on := i == sel
		var col := Color(1, 1, 1, a) if on else Color(INK, a)
		view.draw_string(font_reg if on else font_light, Vector2(30.0 + (4.0 if on else 0.0) + dx, ry), Loc.t(r["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		if r.has("opts"):
			var opts: Array = r["opts"].call()
			var v := "‹ %s ›" % Loc.t(str(opts[clampi(int(r["get"].call()), 0, opts.size() - 1)]))
			var vw := font_reg.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			view.draw_string(font_reg, Vector2(PANEL_W - 22 - vw + dx, ry), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
				Color(1, 1, 1, a) if on else Color(0.36, 0.26, 0.62, a))
	view.draw_rect(Rect2(0, H - 24, W, 24), Color(1, 1, 1, 0.82 * a))
	view.draw_rect(Rect2(0, H - 24, W, 1), Color(0.72, 0.6, 1.0, 0.7 * a))
	var keys := Settings.keys_hint(Loc.t("←→ value   "))
	var kw := font_light.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	view.draw_string(font_light, Vector2(14, H - 8), Loc.t(rows[sel].get("help", "")), HORIZONTAL_ALIGNMENT_LEFT, W - 34 - kw, 11, Color(INK, a))
	view.draw_string(font_light, Vector2(W - 12 - kw, H - 8), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.8 * a))

func _spaced(pos: Vector2, s: String, fs: int, sp: float, col: Color) -> void:
	var x := pos.x
	for ch in s:
		view.draw_string(font_reg, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += font_reg.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	view.draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
