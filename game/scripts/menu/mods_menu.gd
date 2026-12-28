class_name ModsMenu
extends Control

signal closed(changed: bool)

const W := 640.0
const H := 480.0
const INK := Color(0.82, 0.80, 0.97)
const VIOLET := Color(0.62, 0.50, 1.0)
const LILAC := Color(0.80, 0.72, 1.0)
const GREEN := Color(0.55, 0.95, 0.72)
const RED := Color(1.0, 0.62, 0.66)
const ROWS := 7
const HEAD := 2
const LIST_Y := 106.0
const ROW_H := 38.0
const ACTS := [["OPEN FOLDER", "The mods folder next to the game: each mod goes there in its own folder."],
	["REFRESH LIST", "Re-read the folder if mods were added or changed."],
	["IMPORT FROM ACT CADENZA", "Menu music, announcer and profile icons from your own copy. Pick its folder or drop it onto the window."],
	["BACK", "Return to the menu. Changes will be applied."]]

var nav := MenuNav.new()
var sel := HEAD
var view: Array[Mods.Mod] = []
var top_row := 0
var cooldown := 0.15
var t := 0.0
var appear := 0.0
var stamp := 0
var note := ""
var note_bad := false
var ask := ""
var importing: CadenzaImport
var font_light: Font
var font_reg: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	stamp = Mods.stamp
	Mods.scan()
	ModCode.sync()
	_refresh()
	get_window().files_dropped.connect(_dropped)

func _exit_tree() -> void:
	if get_window().files_dropped.is_connected(_dropped):
		get_window().files_dropped.disconnect(_dropped)
	if importing != null:
		importing.finish()

func _refresh() -> void:
	view = Mods.view(Mods.view_cat, Mods.view_sort)
	sel = clampi(sel, 0, _count() - 1)
	top_row = clampi(top_row, 0, maxi(view.size() - ROWS, 0))

func _cats() -> Array:
	return [""] + Mods.CATS.keys().filter(func(k): return Mods.list.any(func(m): return m.category == k))

func _turn(row: int, step: int) -> void:
	if row == 0:
		var c := _cats()
		Mods.view_cat = c[posmod(c.find(Mods.view_cat) + step, c.size())]
	else:
		Mods.view_sort = Mods.SORTS[posmod(Mods.SORTS.find(Mods.view_sort) + step, Mods.SORTS.size())]
	Mods.save()
	top_row = 0
	_refresh()

func _pick_cadenza() -> void:
	DisplayServer.file_dialog_show(Loc.t("Act Cadenza folder"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
		func(ok: bool, paths: PackedStringArray, _f: int):
			if ok and not paths.is_empty() and is_inside_tree():
				_import(paths[0], true))

func _import(path: String, loud := false) -> bool:
	var d := CadenzaImport.find_dir(path)
	if d == "" or importing != null:
		if loud and importing == null:
			_say(Loc.t("No Act Cadenza archives here: 01.p, 04.p and 10.p are needed."), true)
		return false
	importing = CadenzaImport.new()
	importing.start(d, Mods.root)
	return true

func _import_step() -> void:
	if importing == null:
		return
	_say(Loc.t("Importing from Act Cadenza: %d%%") % int(importing.progress * 100.0))
	if not importing.done:
		return
	importing.finish()
	var why := importing.error
	var n := importing.count
	importing = null
	Mods.scan()
	Profile.forget_icons()
	_refresh()
	if why != "":
		_say(why, true)
	else:
		_say(Loc.t("Done: %d files. The Act Cadenza mod is on.") % n)

func _dropped(paths: PackedStringArray) -> void:
	if paths.size() > 0 and _import(paths[0]):
		return
	var done := 0
	for p in paths:
		var why := Mods.install(p)
		if why != "":
			_say(why, true)
			return
		done += 1
	Mods.scan()
	ModCode.sync()
	_refresh()
	_say(Loc.t("Mods added: %d.") % done)

func _say(s: String, bad := false) -> void:
	note = s
	note_bad = bad

func _count() -> int:
	return HEAD + view.size() + ACTS.size()

func _process(dt: float) -> void:
	t += dt
	appear = minf(appear + dt * 6.0, 1.0)
	queue_redraw()
	_import_step()
	var cmds := nav.poll(dt)
	if cooldown > 0.0:
		cooldown -= dt
		return
	if importing != null:
		return
	for c in cmds:
		command(c)

func command(c: String) -> void:
	var n := HEAD + view.size()
	match c:
		"up", "down":
			sel = posmod(sel + (1 if c == "down" else -1), _count())
			ask = ""
			_say("")
		"cancel": _close()
		"left", "right":
			if sel < n:
				ask = ""
				_say("")
				_turn(1 if sel == 1 else 0, 1 if c == "right" else -1)
				if sel >= HEAD:
					sel = HEAD
		"accept":
			if sel < HEAD:
				_turn(sel, 1)
			elif sel < n:
				_toggle(view[sel - HEAD])
			else:
				match sel - n:
					0:
						DirAccess.make_dir_recursive_absolute(Mods.root)
						OS.shell_open(Mods.root)
					1:
						Mods.scan()
						ModCode.sync()
						_refresh()
						sel = HEAD + view.size() + 1
						_say(Loc.t("Mods in the folder: %d.") % Mods.list.size())
					2: _pick_cadenza()
					3: _close()
	var i := sel - HEAD
	if i >= 0 and i < view.size():
		top_row = clampi(top_row, maxi(i - ROWS + 1, 0), i)

func _toggle(m: Mods.Mod) -> void:
	if not m.on and m.script_file != "" and ask != m.id:
		ask = m.id
		_say(Loc.t("This mod contains code with the same rights as any program. Turn it on only if you trust the author. Press again to turn on."), true)
		return
	ask = ""
	var why := m.error
	Mods.set_on(m.id, not m.on)
	ModCode.sync()
	if m.on:
		_say(Loc.t("Turned on."))
	elif m.error != "":
		_say(m.error, true)
	else:
		_say(Loc.t("Turned off.") if why == "" else why, why != "")

func _close() -> void:
	closed.emit(Mods.stamp != stamp)
	queue_free()


func _draw() -> void:
	var a := ease(appear, 0.5)
	draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.04, 0.13, 0.84 * a))
	_quad(Vector2(0, 0), Vector2(300, 0), Vector2(246, H), Vector2(0, H), Color(0.12, 0.09, 0.27, 0.75 * a))
	_quad(Vector2(300, 0), Vector2(306, 0), Vector2(252, H), Vector2(246, H), Color(0.72, 0.6, 1.0, 0.5 * a))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 38), Vector2(31, 42), Vector2(26, 46)]), INK)
	draw_string(font_light, Vector2(38, 50), Loc.t("MODS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_line(Vector2(26, 60), Vector2(262, 60), Color(INK, 0.35), 1.0)
	_head(0, Loc.t("Category"), "%s · %d" % [Loc.t("All") if Mods.view_cat == "" else cat_title(Mods.view_cat), view.size()])
	_head(1, Loc.t("Order"), {"cat": Loc.t("by category"), "name": Loc.t("by name"), "on": Loc.t("enabled first")}[Mods.view_sort])
	var n := view.size()
	if Mods.list.is_empty():
		draw_multiline_string(font_light, Vector2(30, LIST_Y + 18), Loc.t("No mods yet.\nDrop a mod folder or a .zip onto this window, or put it in the mods folder."),
			HORIZONTAL_ALIGNMENT_LEFT, 220, 12, 6, INK)
	for i in range(top_row, mini(top_row + ROWS, n)):
		_draw_row(view[i], LIST_Y + (i - top_row) * ROW_H, i == sel - HEAD)
	if n > ROWS:
		var hh := ROWS * ROW_H - 6.0
		draw_rect(Rect2(5, LIST_Y, 3, hh), Color(INK, 0.15))
		draw_rect(Rect2(5, LIST_Y + hh * top_row / n, 3, hh * ROWS / n), Color(LILAC, 0.8))
	for i in ACTS.size():
		var y := 380.0 + i * 19.0
		var on := sel == HEAD + n + i
		if on:
			_bar(y - 12, 18, 216)
		draw_string(font_reg if on else font_light, Vector2(30, y + 2), Loc.t(ACTS[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE if on else INK)
	if sel >= HEAD and sel < HEAD + n:
		_draw_info(view[sel - HEAD])
	_draw_help()

static func cat_title(k: String) -> String:
	return Loc.t(Mods.CATS[k][0])

func _head(row: int, label: String, value: String) -> void:
	var y := 78.0 + row * 17.0
	var on := sel == row
	if on:
		_bar(y - 12, 16, 262)
	draw_string(font_light, Vector2(30, y), label, HORIZONTAL_ALIGNMENT_LEFT, 74, 11, Color(INK, 0.95 if on else 0.65))
	draw_string(font_reg, Vector2(106, y), "‹ %s ›" % value if on else value, HORIZONTAL_ALIGNMENT_LEFT, 150, 12, Color.WHITE if on else LILAC)

func _bar(y: float, h: float, w: float) -> void:
	draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(w - 30, y), Vector2(w, y + h), Vector2(0, y + h)]),
		PackedColorArray([Color(VIOLET, 0.85), Color(VIOLET, 0.5), Color(VIOLET, 0.0), Color(VIOLET, 0.85)]))
	draw_rect(Rect2(0, y, 4, h), Color(1, 1, 1, 0.9))

func _draw_row(m: Mods.Mod, y: float, on: bool) -> void:
	if on:
		_bar(y, ROW_H - 6, 262)
	var dim := 1.0 if m.on else 0.55
	var r := Rect2(18, y + 10, 22, 11)
	draw_rect(r, Color(GREEN, 0.35) if m.on else Color(INK, 0.15))
	draw_rect(r, Color(RED if m.error != "" else (GREEN if m.on else INK), 0.8), false, 1.0)
	draw_rect(Rect2(r.position + Vector2(12.0 if m.on else 2.0, 2), Vector2(8, 7)), Color(GREEN if m.on else INK, 0.95))
	draw_string(font_reg, Vector2(50, y + 14), m.title(), HORIZONTAL_ALIGNMENT_LEFT, 196, 13, Color(Color.WHITE if on else INK, dim))
	var sub := Loc.t("not working") if m.error != "" else cat_title(m.category) + "  ·  " + m.version + ("  ·  " + m.author if m.author != "" else "")
	draw_string(font_light, Vector2(50, y + 27), sub, HORIZONTAL_ALIGNMENT_LEFT, 190, 10, Color(RED if m.error != "" else INK, 0.8))

func _draw_info(m: Mods.Mod) -> void:
	var x := 318.0
	var w := 300.0
	draw_string(font_reg, Vector2(x, 50), m.title(), HORIZONTAL_ALIGNMENT_LEFT, w, 18, Color.WHITE)
	draw_string(font_light, Vector2(x, 70), Loc.t("version %s%s") % [m.version, "  ·  " + m.author if m.author != "" else ""], HORIZONTAL_ALIGNMENT_LEFT, w, 11, Color(INK, 0.8))
	var y := 96.0
	if m.about() != "":
		y = _text(m.about(), x, y, w, 12, INK, 6) + 8
	for l: Array in _parts(m):
		draw_string(font_light, Vector2(x, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, 70, 11, Color(INK, 0.6))
		y = _text(l[1], x + 72, y, w - 72, 11, Color.WHITE, 3) + 3
	y += 8
	if m.error != "":
		y = _text(m.error, x, y, w, 12, RED, 5) + 4
	else:
		_text(_online(m), x, y, w, 11, Color(LILAC, 0.9), 4)

func _text(s: String, x: float, y: float, w: float, fs: int, col: Color, lines: int) -> float:
	draw_multiline_string(font_light, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, w, fs, lines, col)
	var one := font_light.get_height(fs)
	return y + minf(font_light.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y, one * lines)

func _parts(m: Mods.Mod) -> Array:
	var out := []
	if not m.fighters.is_empty():
		out.append([Loc.t("Fighters"), ", ".join(m.fighters.map(func(b): return Roster.plain(b)))])
	if not m.stages.is_empty():
		out.append([Loc.t("Stages"), ", ".join(m.stages.map(func(s): return StageView.title(s) if m.on else s))])
	var music := m.files.keys().filter(func(k): return k.ends_with(".ogg") or k.begins_with("ui_music/") and k.ends_with(".wav")).size()
	if music > 0:
		out.append([Loc.t("Music"), "%d" % music])
	if m.script_file != "":
		out.append([Loc.t("Code"), Loc.t("changes gameplay") if m.rules else Loc.t("visuals only")])
	out.append([Loc.t("Files"), str(m.files.size())])
	return out

func _online(m: Mods.Mod) -> String:
	if m.script_file != "" and m.rules or m.files.has("sprites/effect/char.json") or m.files.has("sprites/effect/char.patch.json"):
		return Loc.t("Online: your opponent needs the same mod, or the room won't open.")
	if not m.fighters.is_empty() or not m.stages.is_empty():
		return Loc.t("Online: the mod's fighters and stages are available if both players have it. Without it you can still play, they are just locked.")
	return Loc.t("Online: only you see it. Your opponent doesn't need the mod.")

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 34, W, 34), Color(0.03, 0.025, 0.08, 0.85))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var n := HEAD + view.size()
	var help: String = note
	if help == "":
		if sel < HEAD:
			help = Loc.t("Which mods to show.") if sel == 0 else Loc.t("List order only. It does not change which mod overrides which.")
		elif sel < n:
			help = Loc.t("Enter: turn on or off, ← →: category. You can drop a new mod onto the window.")
		else:
			help = Loc.t(ACTS[sel - n][1])
	draw_string(font_light, Vector2(14, H - 19), help, HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, RED if note != "" and note_bad else INK)
	draw_string(font_light, Vector2(14, H - 6), Settings.keys_hint(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
