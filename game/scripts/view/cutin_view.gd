class_name CutinView
extends Node2D

const LEN := 60
const BLACK_STEP := 31
const FLARE_FROM := 8
const PORTRAIT_LEN := 64
const RAY_SPEED := [0.5, 1.0, 0.7, 1.3, 0.1, 1.25, 0.6, 1.8, 0.4, 0.9]
const LIGHT_Y := 128

static var flare_tex: Texture2D
static var _tex := {}

var c := -1
var bare := false
var dir := 1
var portrait: Texture2D
var _add := CanvasItemMaterial.new()
var _flare: Node2D
var _pic: Node2D

func _ready() -> void:
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flare = Node2D.new()
	_flare.material = _add
	_flare.draw.connect(_draw_flare)
	add_child(_flare)
	_pic = Node2D.new()
	_pic.z_index = 6
	_pic.draw.connect(_draw_portrait)
	add_child(_pic)
	if flare_tex == null:
		var img := Image.load_from_file(Mods.file("res://sprites/common/flare00.png"))
		if img != null:
			flare_tex = ImageTexture.create_from_image(img)

static func warm(dir: String) -> void:
	for n in ["00", "01"]:
		var p := "%scutin/%s.png" % [dir, n]
		if Mods.exists(p) and HiArt.on():
			if not _tex.has(p):
				_tex[p] = ImageTexture.create_from_image(Image.load_from_file(Mods.file(p)))
			HiArt.upgrade(_tex[p], p)

func start(img_path: String, facing: int, only_portrait := false) -> void:
	c = 0
	bare = only_portrait
	dir = 1 if facing >= 0 else -1
	portrait = null
	if not _tex.has(img_path):
		var img: Image = null
		if Mods.exists(img_path):
			img = Image.load_from_file(Mods.file(img_path))
		_tex[img_path] = ImageTexture.create_from_image(img) if img != null else null
	portrait = _tex[img_path]
	HiArt.upgrade(portrait, img_path)

static func forget() -> void:
	_tex.clear()
	flare_tex = null

func stop() -> void:
	c = -1
	queue_redraw_all()

func black() -> int:
	if bare or c < 1 or c >= LEN:
		return 0
	return BLACK_STEP * c if c < FLARE_FROM else 255

func tick() -> void:
	if c < 0:
		return
	c += 1
	if c > PORTRAIT_LEN:
		c = -1
	queue_redraw_all()

func queue_redraw_all() -> void:
	if _flare != null:
		_flare.queue_redraw()
		_pic.queue_redraw()

static func flare_alpha(t: int) -> int:
	if t < 45:
		return mini(16 * t, 255)
	return maxi(975 - 16 * t, 0)

static func portrait_at(k: int, d: int) -> Array:
	var base := -32 if d > 0 else 672
	var x: int
	var a: int
	if k < 0 or k >= PORTRAIT_LEN:
		return []
	if k < 15:
		var g := (k + 1) / 16.0
		var th := int(g * 90.0)
		var off := 512 - int(sin(deg_to_rad(float(th))) * 512.0)
		x = base - off * d
		a = int(255.0 * g)
	else:
		var j := mini(k - 14, 34)
		x = (base * 128 + d * 117 * j) >> 7
		if k < 49:
			a = mini(255, 128 + int(254.0 * (49 - k) / 35.0))
		else:
			a = 8 * (64 - k)
	return [x + 256 * d, a]

func _draw_portrait() -> void:
	if portrait == null:
		return
	var p := portrait_at(c - 1, dir)
	if p.is_empty():
		return
	var cx: float = p[0]
	var col := Color(1, 1, 1, p[1] / 255.0)
	_pic.draw_set_transform(Vector2(cx, 256), 0.0, Vector2(dir, 1))
	_pic.draw_texture_rect(portrait, Rect2(-256, -256, 512, 512), false, col)
	_pic.draw_set_transform(Vector2.ZERO)

func _draw_flare() -> void:
	if bare or flare_tex == null or c < FLARE_FROM or c >= LEN:
		return
	var t := c - FLARE_FROM
	var col := Color(1, 1, 1, flare_alpha(t) / 255.0)
	var base := Transform2D.IDENTITY if dir > 0 else Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(640, 0))
	var L := Vector2(512, LIGHT_Y)
	_flare.draw_set_transform_matrix(base)
	_flare.draw_texture_rect_region(flare_tex, Rect2(64, 0, 576, 384), Rect2(0, 0, 288, 192), col)
	for i in 10:
		var v := int(t * RAY_SPEED[i] * 0.5 + 43 * i)
		var th := 359 - (v % 360)
		_flare.draw_set_transform_matrix(base * Transform2D(deg_to_rad(th), L))
		_flare.draw_texture_rect_region(flare_tex, Rect2(-16, 0, 32, 384), Rect2(480, 32, 32, 256), col)
	_flare.draw_set_transform_matrix(base)
	var s := int((t * 0.8 + 0.5) * 144.0)
	_flare.draw_texture_rect_region(flare_tex, Rect2(L - Vector2(s, s) / 2.0, Vector2(s, s)), Rect2(0, 208, 144, 144), col)
	var pieces := [[80, Rect2(288, 192, 80, 80)], [32, Rect2(480, 0, 32, 32)],
		[192, Rect2(288, 0, 192, 192)], [288, Rect2(144, 208, 144, 144)]]
	for m in range(1, 5):
		var d := int(t * 0.5 * m + 32 * m)
		var pc := Vector2(512 - int(d * 1.3), LIGHT_Y + d)
		var sz: int = pieces[m - 1][0]
		_flare.draw_texture_rect_region(flare_tex, Rect2(pc - Vector2(sz, sz) / 2.0, Vector2(sz, sz)), pieces[m - 1][1], col)
	_flare.draw_set_transform(Vector2.ZERO)
