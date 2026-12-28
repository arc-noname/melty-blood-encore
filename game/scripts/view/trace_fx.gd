class_name TraceFx
extends Node2D

const DIR := "res://sprites/tracefx/"

const HITS := {"hit_s": [9, 16], "hit_m": [10, 20], "hit_l": [12, 28]}
const HIT_A := 200.0 / 255.0
const HIT_SRC := Rect2(64, 64, 64, 64)
const SLASH_LIFE := 14
const SLASH_N := 20
const SLASH_A := 0.8
const SLASH_SRC := Rect2(128, 64, 64, 64)
const LEN := {"hit_s": 19, "hit_m": 19, "hit_l": 19, "slash": 16, "shield": 10, "exflash": 25}
const EX_LAYERS := [
	[Rect2(32, 0, 128, 136), Vector2.ZERO, [[0, 256, 272, 180, 0.863], [4, 205, 218, 180, 0.737], [7, 154, 163, 180, 0.643],
		[8, 108, 114, 180, 0.612], [10, 82, 87, 180, 0.549], [11, 77, 82, 180, 0.345], [13, 56, 60, 180, 0.302], [15, 31, 33, 180, 0.31]]],
	[Rect2(32, 0, 128, 136), Vector2.ZERO, [[16, 205, 190, 180, 0.361], [17, 179, 177, 175, 0.329], [18, 141, 150, 175, 0.298],
		[19, 141, 150, 175, 0.267], [20, 128, 136, 175, 0.165], [21, 102, 109, 175, 0.059], [22, 51, 54, 175, 0.051]]],
	[Rect2(288, 0, 112, 112), Vector2(0, -4), [[4, 269, 269, 180, 0.055], [8, 228, 228, 180, 0.165], [11, 175, 175, 180, 0.243],
		[13, 134, 134, 180, 0.176], [14, 105, 105, 180, 0.165], [15, 56, 56, 180, 0.392]]],
	[Rect2(400, 0, 48, 48), Vector2(-1, -2), [[9, 10, 10, 180, 0.114], [11, 19, 19, 180, 0.251], [12, 23, 23, 180, 0.227],
		[13, 77, 77, 180, 0.125], [14, 67, 67, 180, 0.11], [15, 192, 192, 180, 0.063], [17, 240, 240, 180, 0.035], [18, 240, 240, 180, 0.024]]],
	[Rect2(160, 0, 128, 128), Vector2(0, -4), [[13, 36, 36, 180, 0.106], [14, 36, 36, 180, 0.098], [15, 64, 64, 180, 0.09],
		[16, 77, 77, 180, 0.361], [17, 115, 115, 180, 0.227], [19, 161, 161, 180, 0.149], [22, 230, 230, 180, 0.035], [24, 256, 256, 180, 0.008]]],
	[BEAM, Vector2(2, -2), [[10, 13, 89, 74, 0.114], [11, 12, 109, 68, 0.161], [12, 15, 159, 82, 0.227], [13, 15, 218, 96, 0.212],
		[14, 22, 273, 104, 0.196], [15, 28, 362, 116, 0.231], [16, 28, 398, 124, 0.129], [17, 28, 290, 138, 0.086], [18, 33, 290, 158, 0.055],
		[19, 14, 217, 166, 0.024], [20, 14, 217, 176, 0.02]]],
	[BEAM, Vector2(0, -1), [[11, 6, 50, 114, 0.18], [12, 6, 109, 114, 0.169], [13, 6, 149, 96, 0.157], [14, 13, 179, 89, 0.149],
		[15, 23, 290, 78, 0.137], [16, 28, 298, 68, 0.333], [17, 33, 238, 60, 0.278], [18, 33, 238, 34, 0.216], [19, 14, 217, 71, 0.094],
		[21, 14, 217, 100, 0.047], [22, 14, 217, 104, 0.024]]],
	[BEAM, Vector2.ZERO, [[15, 13, 145, 152, 0.102], [16, 13, 217, 175, 0.2], [17, 13, 217, 193, 0.098], [18, 5, 217, 206, 0.09]]],
]
const BEAM := Rect2(0, 8, 32, 248)

var items: Array = []
var particles: Array = []
var _dot: Texture2D
var puffs: Array = []
var _flame: Texture2D
var _cloud: Texture2D
var _flash: Texture2D
var _rng := RandomNumberGenerator.new()
var dusts: Array = []
var _dust_node: Node2D
const DUST_A := 200.0 / 255.0
const DUST_COL := [[Color8(180, 150, 100), Color8(210, 200, 180)], [Color8(100, 100, 100), Color.BLACK], [Color8(255, 150, 255), Color.WHITE]]
const DOT_SRC := Rect2(0, 128, 16, 16)
const DOT_SIZE := 32.0
const BURST_N := 80

func _ready() -> void:
	z_index = 3
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	_dust_node = Node2D.new()
	_dust_node.draw.connect(_draw_dust)
	add_child(_dust_node)
	_dot = _load_tex("eff00.png")
	_flame = _load_tex("ef21.png")
	_cloud = _load_tex("eff01.png")
	_flash = _load_tex("../effect/pat_0.png")

func _load_tex(f: String) -> Texture2D:
	if not Mods.exists(DIR + f):
		return null
	var img := Image.load_from_file(Mods.file(DIR + f))
	return ImageTexture.create_from_image(img) if img != null else null

func puff(kind: String, x: int, y: int) -> void:
	if kind == "flame":
		puffs.append({"k": 0, "x": float(x), "y": float(y), "vx": float(_rng.randi() % 256 - 256), "vy": -float(_rng.randi() % 512),
			"ay": -5.0, "life": 13, "max": 13})
	else:
		puffs.append({"k": 1, "x": float(x), "y": float(y), "vx": float(_rng.randi() % 256 - 128), "vy": -64.0 - float(_rng.randi() % 256),
			"ay": 15.0, "life": 45, "max": 45})
	queue_redraw()

func dust(x: int, y: int, f: int, d: Dictionary) -> void:
	for i in int(d["n"]):
		var life: int = _rng.randi() % int(d["life"]) + int(d["life"])
		var vx := float(_rng.randi() % int(d["vx"]))
		vx = -vx * f if d["back"] else vx - int(d["vx"]) / 2.0
		var vy := float(int(d.get("vyc", 0))) - float(_rng.randi() % int(d["vy"]))
		var still: bool = d.get("still", false)
		dusts.append({"x": float(x), "y": float(y), "vx": vx, "vy": vy, "ax": -vx / life, "ay": -vy / life if d.get("brake", false) else 0.0,
			"life": life, "max": life, "size": float(d["size"]), "grow": 0.0 if still else 1.0,
			"rot": (_rng.randi() % 360 / 10000.0 if still else _rng.randf()) * TAU, "w": (_rng.randi() % 8 - 4 if still else _rng.randi() % 100 - 50) / 10000.0 * TAU,
			"col": DUST_COL[clampi(int(d["col"]), 0, 2)][i % 2]})

func _draw_dust() -> void:
	if _cloud == null:
		return
	for p in dusts:
		var k := 1.0 - float(p["life"]) / float(p["max"])
		var s: float = p["size"] * (1.0 + k * p["grow"])
		var a := 1.0 if k <= 0.7 else 1.0 - (k - 0.7) / 0.3
		_dust_node.draw_set_transform((Vector2(p["x"], p["y"]) / float(Fighter.UNITS)).round(), p["rot"])
		_dust_node.draw_texture_rect_region(_cloud, Rect2(-s / 2.0, -s / 2.0, s, s), Rect2(0, 0, 64, 64), Color(p["col"], a * DUST_A))
	_dust_node.draw_set_transform(Vector2.ZERO)

func _tex(clip: String) -> Texture2D:
	return _flash if clip == "shield" or clip == "exflash" else _cloud

func spawn(name: String, x: int, y: int, facing: int, follow: Node = null, red := false) -> void:
	if not LEN.has(name) or _tex(name) == null:
		return
	items.append({"red": red, "clip": name, "f": 0, "x": x, "y": y, "facing": facing, "follow": follow, "new": true, "p": _roll(name)})
	queue_redraw()

func _roll(clip: String) -> PackedFloat32Array:
	var p := PackedFloat32Array()
	if HITS.has(clip) or clip == "slash":
		var cut := clip == "slash"
		p.append(deg_to_rad(_rng.randi() % 360))
		for i in (SLASH_N if cut else int(HITS[clip][1])):
			p.append(_rng.randi() % 10 + (7 if cut else 10))
			p.append(deg_to_rad(_rng.randi() % 360))
			p.append(float(_rng.randi() % 2500) / Fighter.UNITS)
			p.append(_rng.randi() % 7 + 1)
	return p

var _red_tex: Texture2D
func _red(clip: String) -> Texture2D:
	if _tex(clip) != _cloud:
		return _flash
	if _red_tex == null:
		var img := _cloud.get_image()
		img.convert(Image.FORMAT_RGBA8)
		for y in range(64, 128):
			for x in range(64, 192):
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(maxf(c.r, c.b), minf(c.r, c.g) * 0.45, minf(c.r, c.g) * 0.55, c.a))
		_red_tex = ImageTexture.create_from_image(img)
	return _red_tex

func clear() -> void:
	items.clear()
	particles.clear()
	puffs.clear()
	dusts.clear()
	queue_redraw()

func burst(x: int, y: int, n := BURST_N, span := [10, 21], speed := 3000) -> void:
	for i in n:
		var life: int = _rng.randi() % int(span[1]) + int(span[0])
		var ang := deg_to_rad(float(_rng.randi() % 360))
		var sp := float(_rng.randi() % speed)
		particles.append({"x": float(x), "y": float(y), "vx": cos(ang) * sp, "vy": sin(ang) * sp,
			"life": life, "max": life})
	queue_redraw()

func tick() -> void:
	var keep := []
	for e in items:
		if e.get("new", false):
			e.erase("new")
		else:
			e["f"] += 1
		if e["f"] < int(LEN[e["clip"]]):
			keep.append(e)
	items = keep
	var pk := []
	for p in particles:
		p["life"] -= 1
		if p["life"] < 1:
			continue
		p["x"] += p["vx"]; p["y"] += p["vy"]
		pk.append(p)
	particles = pk
	var fk := []
	for p in puffs:
		p["life"] -= 1
		if p["life"] < 1:
			continue
		p["x"] += p["vx"]; p["y"] += p["vy"]; p["vy"] += p["ay"]
		fk.append(p)
	puffs = fk
	var dk := []
	for p in dusts:
		p["life"] -= 1
		if p["life"] < 1:
			continue
		p["x"] += p["vx"]; p["y"] += p["vy"]; p["vx"] += p["ax"]; p["vy"] += p["ay"]; p["rot"] += p["w"]
		dk.append(p)
	if not dusts.is_empty():
		_dust_node.queue_redraw()
	dusts = dk
	queue_redraw()

func _origin(e: Dictionary) -> Vector2:
	var x := float(e["x"]); var y := float(e["y"])
	var fo = e["follow"]
	if fo != null and is_instance_valid(fo):
		x += fo.pos_x; y += fo.pos_y
	return (Vector2(x, y) / float(Fighter.UNITS)).round()

static func quads(clip: String, f: int, p: PackedFloat32Array) -> Array:
	var out := []
	match clip:
		"shield": _shield(f, out)
		"exflash": _ex(f, out)
		"slash": _slash(f, p, out)
		_: _hit(f, int(HITS[clip][0]), p, out)
	return out

static func _hit(f: int, life: int, p: PackedFloat32Array, out: Array) -> void:
	if f < life:
		out.append([HIT_SRC, Vector2.ZERO, Vector2(160.0 * (1.0 - float(f) / life), 160.0 + 80.0 * f), p[0], HIT_A])
	for i in range(1, p.size(), 4):
		if f < p[i]:
			var s := 32.0 * (1.0 - f / p[i])
			out.append([HIT_SRC, Vector2.from_angle(p[i + 1]) * p[i + 2] * f, Vector2(s, s), 0.0, HIT_A])

static func _slash(f: int, p: PackedFloat32Array, out: Array) -> void:
	for i in range(1, p.size(), 4):
		if f < p[i]:
			var k := 1.0 - (f + 1) / p[i]
			var c := p[i + 3]
			out.append([SLASH_SRC, Vector2.DOWN.rotated(p[i + 1]) * (16.0 + 17.0 * c + p[i + 2] * f),
				Vector2(3.2 + 12.8 * k, 32.0 * (1.0 + c * k)), p[i + 1], SLASH_A])
	if f < SLASH_LIFE:
		var k := 1.0 - float(f) / SLASH_LIFE
		out.append([SLASH_SRC, Vector2.ZERO, Vector2(1152.0 - 640.0 * k * k, 64.0 * k), p[0], SLASH_A])

static func _shield(f: int, out: Array) -> void:
	if f < 6:
		out.append([Rect2(32, 320, 192, 192), Vector2.ZERO, Vector2(230.4, 230.4), 0.0, 0.502 * (1.0 - f / 6.0)])
	if f < 9:
		var s := lerpf(64.0, 115.2, f / 3.0) if f < 3 else lerpf(115.2, 128.0, minf((f - 3) / 3.0, 1.0))
		out.append([Rect2(160, 0, 128, 128), Vector2.ZERO, Vector2(s, s), deg_to_rad(1.2 * f), 0.376 * minf(1.0, (9 - f) / 6.0)])
	if f >= 1 and f <= 7:
		var s := minf(54.0 + 6.0 * f, 78.0)
		out.append([Rect2(400, 0, 48, 48), Vector2.ZERO, Vector2(s, s), deg_to_rad(124.8), 0.502])
	if f >= 7:
		var s := maxf(60.0, 6.0 * f + 12.0)
		out.append([Rect2(400, 0, 48, 48), Vector2.ZERO, Vector2(s, s), deg_to_rad(127.0), 0.502])

static func _ex(f: int, out: Array) -> void:
	for l: Array in EX_LAYERS:
		var ks: Array = l[2]
		if f < ks[0][0] or f > ks[-1][0]:
			continue
		var n := 0
		while n < ks.size() - 2 and f >= ks[n + 1][0]:
			n += 1
		var a: Array = ks[n]
		var b: Array = ks[n + 1]
		var t := float(f - a[0]) / float(b[0] - a[0])
		out.append([l[0], l[1], Vector2(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t)), deg_to_rad(lerpf(a[3], b[3], t)), lerpf(a[4], b[4], t)])

func _draw() -> void:
	for e in items:
		var tex: Texture2D = _red(e["clip"]) if e["red"] else _tex(e["clip"])
		var base := Transform2D(0.0, Vector2(float(e["facing"]), 1.0), 0.0, _origin(e))
		for q in quads(e["clip"], int(e["f"]), e["p"]):
			draw_set_transform_matrix(base * Transform2D(q[3], q[1]))
			draw_texture_rect_region(tex, Rect2(-q[2] / 2.0, q[2]), q[0], Color(1, 1, 1, q[4]))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for p in puffs:
		var at := (Vector2(p["x"], p["y"]) / float(Fighter.UNITS)).round()
		var age := int(p["max"]) - int(p["life"])
		if p["k"] == 0 and _flame != null:
			var n := age + 1
			@warning_ignore("integer_division")
			draw_texture_rect_region(_flame, Rect2(at - Vector2(20, 20), Vector2(40, 40)),
				Rect2(n % 7 * 32 + 1, n / 7 % 2 * 32 + 1, 30, 30), Color(1, 1, 1, 100.0 / 255.0))
		elif p["k"] == 1 and _cloud != null:
			var s := float(age + 6)
			draw_texture_rect_region(_cloud, Rect2(at - Vector2(s / 2.0, s / 2.0 + 16.0), Vector2(s, s)), Rect2(0, 0, 64, 64),
				Color(1, 1, 1, float(int(p["life"]) - 1) / float(int(p["max"]) * 2)))
	if _dot != null:
		for p in particles:
			var k := float(int(p["life"]) - 1) / float(p["max"])
			var sz := DOT_SIZE * k
			if sz <= 0.0:
				continue
			var c := (Vector2(p["x"], p["y"]) / float(Fighter.UNITS)).round()
			draw_texture_rect_region(_dot, Rect2(c.x - sz / 2.0, c.y - sz / 2.0, sz, sz), DOT_SRC)
