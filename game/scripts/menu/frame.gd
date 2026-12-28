class_name Frame
extends Control
##

const GAME := Vector2(640, 480)
const PANEL := Vector2(160, 720)
const SIDE_DIR := "res://sprites/side/"
const Banner = preload("res://scripts/menu/side_banner.gd")
const START_SCENE := "res://scenes/menu.tscn"
const TITLE_H := 40

static var current = null

var box: SubViewportContainer
var view: SubViewport
var left: TextureRect
var right: TextureRect
var left_b: Control
var right_b: Control
var fps: Label
var _fps_t := 0.0
var _cache := {}

static func active() -> bool:
	return current != null and is_instance_valid(current)

static func change_scene(from: Node, path: String) -> void:
	if active():
		current.go(path)
	else:
		from.get_tree().change_scene_to_file(path)

func _ready() -> void:
	current = self
	var w := get_window()
	DisplayServer.window_set_title.call_deferred(String(ProjectSettings.get_setting("application/config/name")))
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	left = _panel()
	right = _panel()
	left_b = Banner.new()
	right_b = Banner.new()
	left_b.visible = false
	right_b.visible = false
	add_child(left_b)
	add_child(right_b)
	box = SubViewportContainer.new()
	box.stretch = true
	add_child(box)
	view = SubViewport.new()
	view.size_2d_override = Vector2i(GAME)
	view.size_2d_override_stretch = true
	view.canvas_item_default_texture_filter = ProjectSettings.get_setting(
		"rendering/textures/canvas_textures/default_texture_filter", 0)
	box.add_child(view)
	w.size_changed.connect(_layout)
	show_banners()
	fps = Label.new()
	fps.position = Vector2(8, 4)
	fps.add_theme_font_size_override("font_size", 16)
	fps.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.15))
	fps.add_theme_constant_override("outline_size", 6)
	fps.z_index = 100
	fps.visible = false
	add_child(fps)
	Settings.ensure()
	Settings.apply_frames()
	apply_window(Settings.screen_index())
	go(START_SCENE)

func _process(dt: float) -> void:
	fps.visible = Settings.show_fps
	_fps_t -= dt
	if fps.visible and _fps_t <= 0.0:
		_fps_t = 0.25
		fps.text = "%d FPS" % Engine.get_frames_per_second()

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo \
			and (e.keycode == KEY_F11 or (e.alt_pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER])):
		Settings.toggle_fullscreen()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		Settings.focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
		if not Settings.bg_sound:
			Settings.apply_audio()

func _panel() -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t

func go(path: String) -> void:
	_go.call_deferred(path)

func _go(path: String) -> void:
	for c in view.get_children():
		view.remove_child(c)
		c.queue_free()
	view.add_child(load(path).instantiate())


func show_banners() -> void:
	left.texture = _side("banner_l")
	right.texture = _side("banner_r")
	left_b.set_logo(0)
	right_b.set_logo(1)
	left_b.set_meta("on", true)
	right_b.set_meta("on", true)
	_layout()

func show_fighters(p1: String, p2: String) -> void:
	var a := _side(p1)
	var b := _side(p2)
	left.texture = a if a != null else _side("banner_l")
	right.texture = b if b != null else _side("banner_r")
	left_b.set_meta("on", true)
	right_b.set_meta("on", true)
	if Banner.has_data(p1):
		left_b.set_who(p1, 0)
	else:
		left_b.set_logo(0)
	if Banner.has_data(p2):
		right_b.set_who(p2, 1)
	else:
		right_b.set_logo(1)
	_layout()

func _side(n: String) -> Texture2D:
	if _cache.has(n):
		return _cache[n]
	var t: Texture2D = null
	var p := SIDE_DIR + n + ".png"
	if Mods.exists(p):
		var img := Image.load_from_file(Mods.file(p))
		if img != null:
			t = ImageTexture.create_from_image(img)
	_cache[n] = t
	return t


static func win_size(h: int) -> Vector2i:
	return Vector2i(h * 16 / 9 if Settings.panels else h * 4 / 3, h)

func win_heights(scr := -1) -> Array:
	var room := DisplayServer.screen_get_usable_rect(scr if scr >= 0 else get_window().current_screen).size
	return Settings.WIN_HEIGHTS.filter(func(h): return h + TITLE_H <= room.y and win_size(h).x <= room.x)

func apply_window(scr := -1) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := get_window()
	var cur := w.current_screen
	if scr < 0:
		scr = cur
	if Settings.win_mode == 0 or scr != cur:
		w.mode = Window.MODE_WINDOWED
		var room := DisplayServer.screen_get_usable_rect(scr)
		var want := win_size(Settings.win_h)
		var k := minf(1.0, minf(float(room.size.y - TITLE_H) / want.y, float(room.size.x) / want.x))
		if k < 1.0:
			want = Vector2i(Vector2(want) * k)
		w.size = want
		w.position = room.position + (room.size - want) / 2 + Vector2i(0, TITLE_H / 4)
	if Settings.win_mode > 0:
		w.mode = Window.MODE_FULLSCREEN if Settings.win_mode == 1 else Window.MODE_EXCLUSIVE_FULLSCREEN
	_layout.call_deferred()

func _layout() -> void:
	var ws := Vector2(get_window().size)
	var s := minf(ws.y / GAME.y, ws.x / GAME.x)
	if Settings.pixel and floorf(s) >= 2.0:
		s = floorf(s)
	var g := (GAME * s).floor()
	var gp := ((ws - g) / 2.0).floor()
	box.position = gp
	box.size = g
	var room := gp.x
	var ph := g.y
	var pw := ph * PANEL.x / PANEL.y
	if pw > room:
		pw = room
		ph = pw * PANEL.y / PANEL.x
	var py := gp.y + (g.y - ph) / 2.0
	var show := room >= 8.0 and Settings.panels
	left.visible = show
	right.visible = show
	left.position = Vector2(gp.x - pw, py)
	left.size = Vector2(pw, ph)
	right.position = Vector2(gp.x + g.x, py)
	right.size = Vector2(pw, ph)
	for i in 2:
		var bn: Control = [left_b, right_b][i]
		var t: TextureRect = [left, right][i]
		bn.position = t.position
		bn.size = t.size
		var on: bool = bn.get_meta("on", false)
		bn.visible = show and on
		t.visible = show and not on
