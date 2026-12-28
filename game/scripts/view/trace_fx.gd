class_name TraceFx
extends Node2D

const DIR := "res://sprites/tracefx/"

var clips: Dictionary = {}
var textures: Dictionary = {}
var items: Array = []
var particles: Array = []
var _dot: Texture2D
var puffs: Array = []
var _flame: Texture2D
var _cloud: Texture2D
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
	var path := DIR + "clips.json"
	var dp := Mods.file(DIR + "eff00.png")
	var dimg := Image.load_from_file(dp) if Mods.exists(DIR + "eff00.png") else null
	if dimg != null:
		_dot = ImageTexture.create_from_image(dimg)
	_flame = _load_tex("ef21.png")
	_cloud = _load_tex("eff01.png")
	if not Mods.exists(path):
		return
	clips = Mods.json(path)
	for c in clips.values():
		var t := int(c["tex"])
		if textures.has(t):
			continue
		var img := Image.load_from_file(Mods.file(DIR + "tex%d.png" % t))
		if img != null:
			textures[t] = ImageTexture.create_from_image(img)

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

func has_clip(name: String) -> bool:
	return clips.has(name) and textures.has(int(clips[name]["tex"]))

func spawn(name: String, x: int, y: int, facing: int, follow: Node = null, red := false) -> void:
	if not has_clip(name):
		return
	items.append({"red": red, "clip": name, "f": 0, "x": x, "y": y, "facing": facing, "follow": follow, "new": true})
	queue_redraw()

var _reds: Dictionary = {}
func _red(clip: String) -> Texture2D:
	if _reds.has(clip):
		return _reds[clip]
	var img := (textures[int(clips[clip]["tex"])] as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	var r := Rect2i()
	for fr in clips[clip]["frames"]:
		for q in fr:
			var b := Rect2i(int(q[0]), int(q[1]), int(q[2]) - int(q[0]), int(q[3]) - int(q[1])).abs()
			r = b if r.size == Vector2i.ZERO else r.merge(b)
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(maxf(c.r, c.b), minf(c.r, c.g) * 0.45, minf(c.r, c.g) * 0.55, c.a))
	_reds[clip] = ImageTexture.create_from_image(img)
	return _reds[clip]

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
		if e["f"] < (clips[e["clip"]]["frames"] as Array).size():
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

func _draw() -> void:
	for e in items:
		var c: Dictionary = clips[e["clip"]]
		var tex: Texture2D = _red(e["clip"]) if e["red"] else textures[int(c["tex"])]
		var base := Transform2D(0.0, Vector2(float(e["facing"]), 1.0), 0.0, _origin(e))
		for q in c["frames"][e["f"]]:
			var w := float(q[6]); var h := float(q[7])
			var t := base * Transform2D(deg_to_rad(float(q[8])), Vector2(float(q[4]), float(q[5])))
			draw_set_transform_matrix(t)
			var src := Rect2(float(q[0]), float(q[1]), float(q[2]) - float(q[0]), float(q[3]) - float(q[1]))
			draw_texture_rect_region(tex, Rect2(-w / 2.0, -h / 2.0, w, h), src, Color(1, 1, 1, float(q[9])))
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
