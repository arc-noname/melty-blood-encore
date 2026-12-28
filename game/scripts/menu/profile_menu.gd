class_name ProfileMenu
extends Control

signal closed

const W := 640.0
const H := 480.0
const INK := Color(0.82, 0.80, 0.97)
const VIOLET := Color(0.62, 0.50, 1.0)
const LILAC := Color(0.80, 0.72, 1.0)
const ITEMS := [["ICON", "Choose a profile icon."], ["NICKNAME", "The name your opponents will see."], ["BACK", "Return to the online menu."]]
const COLS := 8
const ROWS := 5
const CELL := Vector2(46, 60)
const GRID := Vector2(250, 112)
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_ АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"

enum {MODE_ITEMS, MODE_ICONS, MODE_NICK}
var nav := MenuNav.new()
var mode := MODE_ITEMS
var sel := 0
var icons: Array = []
var pick := 0
var top_row := 0
var edit := ""
var cooldown := 0.15
var t := 0.0
var appear := 0.0
var font_light: Font
var font_reg: Font
var font_num: Font

func _ready() -> void:
	Profile.ensure()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	font_num = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 600)
	icons = Profile.avatars()
	_to_current()

func _to_current() -> void:
	pick = 0
	for i in icons.size():
		if icons[i]["id"] == Profile.avatar:
			pick = i
	_scroll()

func _scroll() -> void:
	var r := pick / COLS
	var last := maxi((icons.size() - 1) / COLS - ROWS + 1, 0)
	top_row = clampi(top_row, maxi(r - ROWS + 1, 0), mini(r, last))


func _input(e: InputEvent) -> void:
	if mode != MODE_NICK or cooldown > 0.0:
		return
	if e is InputEventKey and e.pressed:
		if e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_end_nick(true)
		elif e.keycode == KEY_ESCAPE:
			_end_nick(false)
		elif e.keycode == KEY_BACKSPACE:
			edit = "" if e.ctrl_pressed else edit.left(-1)
		elif e.ctrl_pressed and e.physical_keycode == KEY_V:
			for c in DisplayServer.clipboard_get().left(64):
				_type(c)
		elif e.unicode >= 32 and not e.ctrl_pressed:
			_type(char(e.unicode))
		get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_A, JOY_BUTTON_START: _end_nick(true)
			JOY_BUTTON_B: _end_nick(false)
			JOY_BUTTON_DPAD_LEFT: edit = edit.left(-1)
			JOY_BUTTON_DPAD_RIGHT: _type(("А" if Loc.lang == "ru" else "A"))
			JOY_BUTTON_DPAD_UP: _spin(-1)
			JOY_BUTTON_DPAD_DOWN: _spin(1)

func _type(c: String) -> void:
	if edit.length() < Profile.NICK_MAX and c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
		edit += c

func _spin(d: int) -> void:
	if edit == "":
		edit = ("А" if Loc.lang == "ru" else "A")
		return
	var up := edit.right(1).to_upper()
	edit = edit.left(-1) + LETTERS[posmod(maxi(LETTERS.find(up), 0) + d, LETTERS.length())]

func _end_nick(ok: bool) -> void:
	if ok:
		Profile.set_nick(edit)
	mode = MODE_ITEMS
	cooldown = 0.2

func _process(dt: float) -> void:
	t += dt
	appear = minf(appear + dt * 6.0, 1.0)
	queue_redraw()
	var cmds := nav.poll(dt)
	if cooldown > 0.0:
		cooldown -= dt
		return
	for c in cmds:
		command(c)

func command(c: String) -> void:
	match mode:
		MODE_ITEMS:
			match c:
				"up": sel = posmod(sel - 1, ITEMS.size())
				"down": sel = posmod(sel + 1, ITEMS.size())
				"cancel": _close()
				"accept", "right":
					if sel == 0 and not icons.is_empty():
						mode = MODE_ICONS
						_to_current()
					elif sel == 1 and c == "accept":
						mode = MODE_NICK
						edit = Profile.nick
						cooldown = 0.1
					elif sel == 2 and c == "accept":
						_close()
		MODE_ICONS:
			var n := icons.size()
			match c:
				"left": pick = posmod(pick - 1, n)
				"right": pick = posmod(pick + 1, n)
				"up": pick = pick - COLS if pick >= COLS else pick
				"down": pick = mini(pick + COLS, n - 1) if pick / COLS < (n - 1) / COLS else pick
				"prev", "next": _jump(-1 if c == "prev" else 1)
				"accept":
					Profile.set_avatar(icons[pick]["id"])
					mode = MODE_ITEMS
				"cancel": mode = MODE_ITEMS; _to_current()
			_scroll()

func _jump(d: int) -> void:
	var firsts := []
	for i in icons.size():
		if i == 0 or icons[i]["char"] != icons[i - 1]["char"]:
			firsts.append(i)
	var at := 0
	for i in firsts.size():
		if firsts[i] <= pick:
			at = i
	pick = firsts[posmod(at + d, firsts.size())]

func _close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	var a := ease(appear, 0.5)
	draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.04, 0.13, 0.80 * a))
	_quad(Vector2(0, 0), Vector2(236, 0), Vector2(182, H), Vector2(0, H), Color(0.12, 0.09, 0.27, 0.75 * a))
	_quad(Vector2(236, 0), Vector2(242, 0), Vector2(188, H), Vector2(182, H), Color(0.72, 0.6, 1.0, 0.5 * a))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 38), Vector2(31, 42), Vector2(26, 46)]), INK)
	draw_string(font_light, Vector2(38, 50), Loc.t("PROFILE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_line(Vector2(26, 60), Vector2(200, 60), Color(INK, 0.35), 1.0)
	_draw_card()
	_draw_items()
	_draw_grid()
	_draw_help()

func _draw_card() -> void:
	var id: String = icons[pick]["id"] if mode == MODE_ICONS else Profile.avatar
	Profile.draw_avatar(self, Rect2(26, 74, 91, 117), id, font_reg)
	var nm := Profile.nick
	if mode == MODE_NICK:
		nm = edit + ("|" if fmod(t, 0.9) < 0.5 else " ")
		draw_rect(Rect2(22, 198, 176, 26), Color(VIOLET, 0.28))
		draw_rect(Rect2(22, 198, 176, 26), Color(LILAC, 0.8), false, 1.0)
		draw_string(font_num, Vector2(150, 234), "%d / %d" % [edit.length(), Profile.NICK_MAX], HORIZONTAL_ALIGNMENT_RIGHT, 48, 9, Color(INK, 0.7))
	var fs := 18
	while fs > 10 and font_reg.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 168.0:
		fs -= 1
	draw_string(font_reg, Vector2(26, 218), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var s := Profile.total()
	_stat(Vector2(128, 92), Loc.t("matches"), str(s["matches"]))
	_stat(Vector2(128, 128), Loc.t("wins"), "%d · %s" % [s["wins"], Profile.percent(s["wins"], s["matches"])])
	_stat(Vector2(128, 164), Loc.t("rounds"), Loc.t("%d of %d") % [s["rounds_won"], s["rounds"]])
	var y := 244.0
	draw_string(font_light, Vector2(128, y), Loc.t("matches|label"), HORIZONTAL_ALIGNMENT_LEFT, 34, 9 if Loc.lang in ["en", "ru"] else 8, Color(INK, 0.6))
	draw_string(font_light, Vector2(164, y), Loc.t("wins|label"), HORIZONTAL_ALIGNMENT_LEFT, 40, 9 if Loc.lang in ["en", "ru"] else 8, Color(INK, 0.6))
	for k in Profile.KINDS:
		y += 16.0
		var v: Dictionary = Profile.stats[k]
		draw_line(Vector2(26, y - 12), Vector2(196, y - 12), Color(INK, 0.12), 1.0)
		draw_string(font_light, Vector2(26, y), Loc.t(Profile.KINDS[k]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
		draw_string(font_num, Vector2(128, y), str(v["matches"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
		draw_string(font_num, Vector2(164, y), str(v["wins"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)

func _stat(p: Vector2, cap: String, v: String) -> void:
	draw_string(font_light, p, cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(INK, 0.65))
	draw_string(font_num, p + Vector2(0, 16), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

func _draw_items() -> void:
	for i in ITEMS.size():
		var y := 332.0 + i * 30.0
		var on := i == sel
		if on:
			var ca := VIOLET if mode == MODE_ITEMS else Color(VIOLET, 0.35)
			draw_polygon(PackedVector2Array([Vector2(0, y - 15), Vector2(140, y - 15), Vector2(180, y + 9), Vector2(0, y + 9)]),
				PackedColorArray([Color(ca, ca.a * 0.85), Color(ca, ca.a * 0.6), Color(ca, 0.0), Color(ca, ca.a * 0.85)]))
			draw_rect(Rect2(0, y - 15, 4, 24), Color(1, 1, 1, 0.9))
		draw_string(font_reg if on else font_light, Vector2(35.0 if on else 30.0, y + 3), Loc.t(ITEMS[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE if on else INK)

func _draw_grid() -> void:
	var on := mode == MODE_ICONS
	var x1 := GRID.x + COLS * CELL.x
	draw_string(font_light, Vector2(GRID.x, 88), Loc.t("ICONS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	if icons.is_empty():
		draw_string(font_light, GRID + Vector2(0, 20), Loc.t("No icons. You can import them from Act Cadenza in the Mods menu."), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
		return
	var nm: String = Loc.t(icons[pick]["name"])
	draw_string(font_reg, Vector2(GRID.x, 88), nm, HORIZONTAL_ALIGNMENT_RIGHT, COLS * CELL.x - 4, 13, Color(LILAC, 1.0 if on else 0.6))
	draw_line(Vector2(GRID.x, 97), Vector2(x1 - 4, 97), Color(INK, 0.3), 1.0)
	for i in range(top_row * COLS, mini((top_row + ROWS) * COLS, icons.size())):
		var r := Rect2(GRID + Vector2(i % COLS, i / COLS - top_row) * CELL, CELL - Vector2(4, 6))
		var cur: bool = icons[i]["id"] == Profile.avatar
		Profile.draw_avatar(self, r, icons[i]["id"], font_reg, 1.0 if on else 0.75, Color(LILAC, 0.35))
		if cur:
			draw_rect(r.grow(1.0), VIOLET, false, 2.0)
			draw_colored_polygon(PackedVector2Array([r.end - Vector2(12, 0), r.end - Vector2(0, 12), r.end]), VIOLET)
		if on and i == pick:
			draw_rect(r.grow(2.0), Color(1, 1, 1, 0.75 + 0.25 * sin(t * 6.0)), false, 2.0)
	var rows := (icons.size() - 1) / COLS + 1
	if rows > ROWS:
		var hh := ROWS * CELL.y - 6.0
		draw_rect(Rect2(x1 + 2, GRID.y, 3, hh), Color(INK, 0.15))
		draw_rect(Rect2(x1 + 2, GRID.y + hh * top_row / rows, 3, hh * ROWS / rows), Color(LILAC, 0.8))

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 34, W, 34), Color(0.03, 0.025, 0.08, 0.85))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var help: String = Loc.t(ITEMS[sel][1])
	var keys := Settings.keys_hint()
	match mode:
		MODE_ICONS:
			help = Loc.t("The icon changes once you confirm.")
			keys = Settings.keys_hint("←→ ").replace(Loc.t("↑↓ select   ←→ "), Loc.t("↑↓←→ select   ")) + "   " + Settings.page_hint().replace(Loc.t("section"), Loc.t("another character"))
		MODE_NICK:
			help = Loc.t("Type a nickname, up to %d characters. Enter: done, Esc: cancel.") % Profile.NICK_MAX
			keys = Loc.t("Gamepad: ↑↓ letter   → add   ← erase")
	draw_string(font_light, Vector2(14, H - 19), help, HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, INK)
	draw_string(font_light, Vector2(14, H - 6), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
