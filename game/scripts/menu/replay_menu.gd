class_name ReplayMenu
extends Control

signal closed
signal play(r: Replay)

const W := 640.0
const H := 480.0
const CS := preload("res://scripts/menu/char_select.gd")
const INK := Color(0.82, 0.80, 0.97)
const VIOLET := Color(0.62, 0.50, 1.0)
const LILAC := Color(0.80, 0.72, 1.0)
const GREEN := Color(0.55, 0.95, 0.72)
const RED := Color(1.0, 0.62, 0.66)
const P_COL := [Color(1.0, 0.50, 0.78), Color(0.45, 0.62, 1.0)]
const ROWS := 8
const ROW_H := 38.0
enum {ACT_LOAD, ACT_DIR, ACT_BACK}
enum {DO_PLAY, DO_SHOW, DO_DEL}

var nav := MenuNav.new()
var list: Array = []
var sel := 0
var top_row := 0
var in_row := false
var act := 0
var ask_del := false
var cooldown := 0.15
var appear := 0.0
var note := ""
var note_bad := false
var icons: Texture2D
var font_light: Font
var font_reg: Font
var font_num: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	font_num = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 600)
	var p := "res://sprites/select/icons.png"
	if Mods.exists(p):
		var img := Image.load_from_file(Mods.file(p))
		if img != null:
			icons = ImageTexture.create_from_image(img)
	_reload(Replay.last_path)
	get_window().files_dropped.connect(_dropped)

func _exit_tree() -> void:
	if get_window().files_dropped.is_connected(_dropped):
		get_window().files_dropped.disconnect(_dropped)

func _reload(at := "") -> void:
	list = Replay.list()
	for i in list.size():
		if list[i].path == at:
			sel = i
	sel = clampi(sel, 0, _count() - 1)
	in_row = false
	_scroll()

func _scroll() -> void:
	if sel < list.size():
		top_row = clampi(top_row, maxi(sel - ROWS + 1, 0), sel)
	top_row = clampi(top_row, 0, maxi(list.size() - ROWS, 0))

func _dropped(paths: PackedStringArray) -> void:
	add_files(paths)

func add_files(paths: PackedStringArray) -> void:
	var done := 0
	for p in paths:
		var why := Replay.install(p)
		if why != "":
			_reload(Replay.last_path)
			_say(why, true)
			return
		done += 1
	if done == 0:
		return
	_reload(Replay.last_path)
	_say(Loc.t("Replays added: %d.") % done)

func _say(s: String, bad := false) -> void:
	note = s
	note_bad = bad

func _count() -> int:
	return list.size() + 3

func _process(dt: float) -> void:
	appear = minf(appear + dt * 6.0, 1.0)
	queue_redraw()
	var cmds := nav.poll(dt)
	if cooldown > 0.0:
		cooldown -= dt
		return
	for c in cmds:
		command(c)

func command(c: String) -> void:
	if in_row:
		_row_command(c)
		return
	match c:
		"up", "down":
			sel = posmod(sel + (1 if c == "down" else -1), _count())
			_say("")
		"prev", "next":
			if sel < list.size():
				sel = clampi(sel + (ROWS if c == "next" else -ROWS), 0, list.size() - 1)
		"cancel": _close()
		"right", "accept":
			if sel < list.size():
				in_row = true
				act = DO_PLAY
				ask_del = false
				_say("")
			elif c == "accept":
				match sel - list.size():
					ACT_LOAD: _pick_file()
					ACT_DIR:
						DirAccess.make_dir_recursive_absolute(Replay.dir())
						OS.shell_open(Replay.dir())
					ACT_BACK: _close()
	_scroll()

func _row_command(c: String) -> void:
	match c:
		"up", "down":
			act = posmod(act + (1 if c == "down" else -1), 3)
			ask_del = false
			_say("")
		"cancel", "left":
			in_row = false
			_say("")
		"accept":
			var r: Replay = list[sel]
			match act:
				DO_PLAY:
					var why := r.blocked()
					var full := Replay.open(r.path) if why == "" else null
					if full == null:
						_say(why if why != "" else Replay.why, true)
						return
					play.emit(full)
				DO_SHOW: OS.shell_show_in_file_manager(r.path)
				DO_DEL:
					if not ask_del:
						ask_del = true
						_say(Loc.t("Move this replay to the recycle bin? Press again to confirm."), true)
						return
					var e := OS.move_to_trash(r.path)
					_reload()
					_say(Loc.t("Moved to the recycle bin.") if e == OK else Loc.t("Couldn't delete the file."), e != OK)

func _pick_file() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		_say(Loc.t("Drop a replay file onto this window."))
		return
	DisplayServer.file_dialog_show(Loc.t("Load a replay"), OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES,
		PackedStringArray(["*.%s;%s" % [Replay.EXT, Loc.t("Replays")]]), func(ok: bool, paths: PackedStringArray, _i: int):
			if ok and is_inside_tree():
				add_files(paths))

func _close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	var a := ease(appear, 0.5)
	draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.04, 0.13, 0.84 * a))
	_quad(Vector2(0, 0), Vector2(340, 0), Vector2(286, H), Vector2(0, H), Color(0.12, 0.09, 0.27, 0.75 * a))
	_quad(Vector2(340, 0), Vector2(346, 0), Vector2(292, H), Vector2(286, H), Color(0.72, 0.6, 1.0, 0.5 * a))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 38), Vector2(31, 42), Vector2(26, 46)]), INK)
	draw_string(font_light, Vector2(38, 50), Loc.t("REPLAYS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_line(Vector2(26, 60), Vector2(300, 60), Color(INK, 0.35), 1.0)
	var n := list.size()
	if n == 0:
		draw_multiline_string(font_light, Vector2(30, 92), Loc.t("No replays yet.\nOnline matches are saved automatically. Drop someone else's replay onto this window to add it."),
			HORIZONTAL_ALIGNMENT_LEFT, 250, 12, 6, INK)
	for i in range(top_row, mini(top_row + ROWS, n)):
		_draw_row(list[i], 72.0 + (i - top_row) * ROW_H, i == sel)
	if n > ROWS:
		var hh := ROWS * ROW_H - 6.0
		draw_rect(Rect2(5, 72, 3, hh), Color(INK, 0.15))
		draw_rect(Rect2(5, 72 + hh * top_row / n, 3, hh * ROWS / n), Color(LILAC, 0.8))
	var acts := [Loc.t("LOAD FILE"), Loc.t("OPEN FOLDER"), Loc.t("BACK")]
	for i in 3:
		var y := 388.0 + i * 22.0
		var on := sel == n + i
		if on:
			_bar(0, y - 13, 20, 206)
		draw_string(font_reg if on else font_light, Vector2(30, y + 2), acts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE if on else INK)
	if sel < n:
		_draw_info(list[sel])
	_draw_help()

func _bar(x: float, y: float, h: float, w: float) -> void:
	draw_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + w - 30, y), Vector2(x + w, y + h), Vector2(x, y + h)]),
		PackedColorArray([Color(VIOLET, 0.85), Color(VIOLET, 0.5), Color(VIOLET, 0.0), Color(VIOLET, 0.85)]))
	draw_rect(Rect2(x, y, 4, h), Color(1, 1, 1, 0.9))

func _face(who: String, r: Rect2, col: Color) -> void:
	var b := Roster.base(who)
	draw_rect(r.grow(1), Color(col, 0.9))
	draw_rect(r, Color(0.12, 0.09, 0.24))
	var k := CS.ICON_ORDER.find(Roster.info(b)["id"]) if Roster.info(b).has("id") else -1
	if icons != null and k >= 0:
		draw_texture_rect_region(icons, r, Rect2(5.0 + 48.0 * (k % 10), 265.0 + 64.0 * (k / 10), 38.0, 38.0 * r.size.y / r.size.x))
		return
	var own := _own_icon(b)
	if own != null:
		draw_texture_rect(own, r, false)
	else:
		draw_string(font_num, r.position + Vector2(0, r.size.y * 0.75), Roster.short_name(b).left(1), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, INK)

var _own := {}
func _own_icon(b: String) -> Texture2D:
	if not _own.has(b):
		var p := "res://sprites/%s/icon.png" % b
		var img := Image.load_from_file(Mods.file(p)) if Mods.exists(p) else null
		_own[b] = ImageTexture.create_from_image(img) if img != null else null
	return _own[b]

func _draw_row(r: Replay, y: float, on: bool) -> void:
	if on:
		_bar(0, y, ROW_H - 6, 306)
	_face(r.cfg["p1"], Rect2(18, y + 3, 24, 26), P_COL[0])
	_face(r.cfg["p2"], Rect2(268, y + 3, 24, 26), P_COL[1])
	var c := Color.WHITE if on else INK
	draw_string(font_reg, Vector2(48, y + 14), r.nick[0], HORIZONTAL_ALIGNMENT_LEFT, 84, 12, c)
	draw_string(font_reg, Vector2(178, y + 14), r.nick[1], HORIZONTAL_ALIGNMENT_RIGHT, 84, 12, c)
	draw_string(font_num, Vector2(130, y + 14), "%d : %d" % r.wins, HORIZONTAL_ALIGNMENT_CENTER, 50, 13, c)
	draw_string(font_light, Vector2(48, y + 27), r.when(), HORIZONTAL_ALIGNMENT_LEFT, 214, 10, Color(INK, 0.8))
	var res := _result(r)
	draw_string(font_reg, Vector2(150, y + 27), res[0], HORIZONTAL_ALIGNMENT_RIGHT, 112, 10, res[1])

func _result(r: Replay) -> Array:
	if r.winner < 0:
		return [Loc.t("interrupted"), Color(INK, 0.6)]
	if r.winner == 2:
		return [Loc.t("draw"), INK]
	if r.me < 0:
		return ["", INK]
	return [Loc.t("win"), GREEN] if r.winner == r.me else [Loc.t("loss"), RED]

func _draw_info(r: Replay) -> void:
	var x := 358.0
	var w := 262.0
	for i in 2:
		var ax := x if i == 0 else x + w - 56.0
		Profile.draw_avatar(self, Rect2(ax, 40, 56, 72), r.avatar[i], font_reg, 1.0, P_COL[i], r.nick[i])
		var al := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		draw_string(font_reg, Vector2(x if i == 0 else x + w - 128.0, 130), r.nick[i], al, 128, 13, Color.WHITE)
		var who: String = r.cfg["p1"] if i == 0 else r.cfg["p2"]
		var nm := Roster.short_name(who).capitalize() if Roster.has(Roster.base(who)) else who
		draw_string(font_light, Vector2(x if i == 0 else x + w - 128.0, 145), nm + " · " + {"_h": "H", "_f": "F"}.get(who.substr(Roster.base(who).length()), "C"), al, 128, 11, P_COL[i].lerp(Color.WHITE, 0.4))
	draw_string(font_num, Vector2(x, 84), "%d : %d" % r.wins, HORIZONTAL_ALIGNMENT_CENTER, w, 26, Color.WHITE)
	var y := 172.0
	for l in [[Loc.t("Date"), r.when()], [Loc.t("Stage"), StageView.title(r.cfg["stage"]) if StageView.list().has(r.cfg["stage"]) else "—"],
			[Loc.t("Length"), "%d:%02d" % [r.seconds() / 60, r.seconds() % 60]], [Loc.t("First to"), str(r.cfg["rounds"])]]:
		draw_string(font_light, Vector2(x, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, 80, 11, Color(INK, 0.6))
		draw_string(font_reg, Vector2(x + 84, y), l[1], HORIZONTAL_ALIGNMENT_LEFT, w - 84, 11, Color.WHITE)
		y += 17.0
	var why := r.blocked()
	if why != "" or r.doubtful():
		draw_multiline_string(font_light, Vector2(x, y + 8), why if why != "" else Loc.t("Recorded with another version of the game or its data: the fight may play out differently."),
			HORIZONTAL_ALIGNMENT_LEFT, w, 11, 3, RED if why != "" else Color(1.0, 0.86, 0.6))
	var rows := [Loc.t("WATCH"), Loc.t("SHOW FILE"), Loc.t("DELETE")]
	for i in 3:
		var yy := 322.0 + i * 24.0
		var on := in_row and act == i
		if on:
			_bar(x - 14, yy - 14, 20, 200)
		var dim := 0.45 if i == DO_PLAY and why != "" else (1.0 if in_row else 0.75)
		draw_string(font_reg if on else font_light, Vector2(x + 2, yy + 1), rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Color.WHITE if on else INK, dim))

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 34, W, 34), Color(0.03, 0.025, 0.08, 0.85))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var help := note
	if help == "":
		if sel < list.size():
			help = Loc.t("Shows both players' inputs; pause, frame step, speed, rewind.") if in_row else Loc.t("Enter: open the replay.")
		else:
			help = [Loc.t("A replay file, *.encore. You can also drop it onto the window."), Loc.t("Open the replay folder."),
				Loc.t("Return to the menu.")][sel - list.size()]
	draw_string(font_light, Vector2(14, H - 19), help, HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, RED if note != "" and note_bad else INK)
	draw_string(font_light, Vector2(14, H - 6), Settings.keys_hint(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))

func _quad(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), col)
