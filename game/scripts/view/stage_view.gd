class_name StageView
extends Node2D

const DIR := "res://stages/"
const SEED := 1
const MAX_OBJECTS := 2000

var foreground := false
var stage_name := ""
var _objs := {}
var _slots: Array = []
var _tex := {}
var _pool: Array[Sprite2D] = []
var _rng := RandomNumberGenerator.new()
var _layers: Array[Layer] = []
var _t := 0
var _cam := Vector2.ZERO
var _mats: Array = [null, null, _blend(CanvasItemMaterial.BLEND_MODE_ADD), _blend(CanvasItemMaterial.BLEND_MODE_SUB)]

class Step:
	var file := ""
	var at := Vector2.ZERO
	var fx: Dictionary
	var dur := 1
	var blend := 0
	var alpha := 255.0
	var next := 0
	var to := 0
	var out := 0
	var loops := 0
	var smooth := false
	var move: Array = []
	var ifs: Array = []
	var efs: Array = []

class Kind:
	var frames: Array[Step] = []
	var par := 1.0
	var z := 0
	var auto := true
	var mine := true

class Obj:
	var kind: Kind
	var frames: Array[Step]
	var par := 1.0
	var frame := 0
	var time := 0
	var loops := 0
	var started := false
	var moved := false
	var acted := false
	var pos := Vector2i.ZERO  # 1/128 px
	var vel := Vector2i.ZERO
	var acc := Vector2i.ZERO
	var base := Vector2.ZERO
	var sprite: Sprite2D
	var jump := true

class Layer:
	var sprite: Sprite2D
	var at := Vector2.ZERO
	var scale := 1.0
	var par := Vector2.ONE
	var par_y := Vector2.ONE
	var scroll := Vector2.ZERO
	var alpha := 1.0
	var pulse := Vector2.ZERO

static func _blend(mode: CanvasItemMaterial.BlendMode) -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = mode
	return m

static func list() -> Array:
	var d = Mods.json(DIR + "stages.json")
	var out: Array = d["stages"].duplicate() if d is Dictionary else []
	for n in Mods.dirs(DIR):
		if not n in out and Mods.exists(DIR + n + "/stage.json"):
			out.append(n)
	return out

static func vanilla(nm: String) -> bool:
	return FileAccess.file_exists(DIR + nm + "/stage.json")

static var _info := {}
static var _info_stamp := -1

static func info(nm: String) -> Dictionary:
	if _info_stamp != Mods.stamp:
		_info_stamp = Mods.stamp
		_info.clear()
	if not _info.has(nm):
		var d = Mods.json(DIR + nm + "/stage.json") if not vanilla(nm) or Mods.replaced(DIR + nm + "/stage.json") else null
		_info[nm] = {}
		if d is Dictionary:
			for k: String in d:
				if k == "music" or k.begins_with("title"):
					_info[nm][k] = d[k]
	return _info[nm]

static func title(nm: String) -> String:
	var t = info(nm).get("title")
	return Loc.of(info(nm), "title").left(40) if t != null else Loc.t("stage ") + nm.trim_prefix("bg")

static func by_name(s: String) -> String:
	return "bg%02d" % int(s) if s.is_valid_int() else s

func load_stage(name: String) -> bool:
	for c in get_children():
		c.queue_free()
	_slots.clear()
	_objs.clear()
	_tex.clear()
	_pool.clear()
	_layers.clear()
	stage_name = ""
	var path := DIR + name + "/stage.json"
	if not Mods.exists(path):
		return false
	var v = Mods.json(path)
	if not v is Dictionary:
		return false
	var d: Dictionary = v
	stage_name = name
	_rng.seed = SEED
	var mine := false
	_add_layers(d.get("layers", []))
	for o in d.get("objects", []):
		var k := _kind(o, d)
		_objs[int(o["slot"])] = k
		mine = mine or k.mine
	if not mine:
		_objs.clear()
	for no: int in _objs:
		if _objs[no].auto:
			_add(no, no)
	for k: Kind in _objs.values():
		if k.mine:
			for f in k.frames:
				_texture(f.file)
	return true

func _add_layers(list: Array) -> void:
	_t = 0
	for i in list.size():
		var d: Dictionary = list[i]
		if bool(d.get("fg", false)) != foreground:
			continue
		var tex := _texture(str(d.get("file", "")), true)
		if tex == null:
			push_error("%s: image \"%s\" is missing" % [stage_name, d.get("file", "")])
			continue
		var l := Layer.new()
		var at: Array = d.get("at", [0, 0])
		l.at = Vector2(at[0], at[1])
		l.scale = float(d.get("scale", 1.0))
		var p = d.get("parallax", 1.0)
		l.par = Vector2(p[0], p[1]) if p is Array else Vector2(p, p)
		p = d.get("parallax_y", p)
		l.par_y = Vector2(p[0], p[1]) if p is Array else Vector2(p, p)
		var sc: Array = d.get("scroll", [0, 0])
		l.scroll = Vector2(sc[0], sc[1])
		l.alpha = float(d.get("alpha", 1.0))
		var pu: Array = d.get("pulse", [0, 0])
		l.pulse = Vector2(pu[0], pu[1])
		var s := Sprite2D.new()
		s.centered = false
		s.texture = tex
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if d.get("smooth", true) else CanvasItem.TEXTURE_FILTER_NEAREST
		s.material = {"add": _mats[2], "sub": _mats[3]}.get(str(d.get("blend", "")))
		s.modulate.a = l.alpha
		if l.scroll != Vector2.ZERO:
			s.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			s.region_enabled = true
			s.region_rect = Rect2(Vector2.ZERO, tex.get_size())
		s.set_meta("order", -MAX_OBJECTS + i)
		add_child(s)
		l.sprite = s
		_layers.append(l)

func _tick_layers() -> void:
	_t += 1
	for l in _layers:
		if l.scroll != Vector2.ZERO:
			var sz := l.sprite.texture.get_size()
			l.sprite.region_rect.position = (-l.scroll * _t / l.scale).posmodv(sz)
		if l.pulse.y > 0.0:
			l.sprite.modulate.a = lerpf(l.alpha, l.pulse.x, 0.5 - 0.5 * cos(TAU * _t / l.pulse.y))

func _place_layers(pivot: Vector2, cam: Vector2) -> void:
	for l in _layers:
		var h := l.sprite.texture.get_height()
		l.sprite.transform = Transform2D(Vector2(l.scale, 0), Vector2(-cam.x * (l.par.y - l.par.x), -cam.y * (l.par_y.y - l.par_y.x)) / h + Vector2(0, l.scale),
			pivot + l.at - cam * Vector2(l.par.x, l.par_y.x))

func _kind(o: Dictionary, d: Dictionary) -> Kind:
	var k := Kind.new()
	k.par = float(o["parallax"]) / 256.0
	k.z = int(o["z"])
	k.auto = o["auto"]
	k.mine = bool(o["fg"]) == foreground
	for fr: Dictionary in o["frames"]:
		var f := Step.new()
		f.at = Vector2(fr["x"], fr["y"])
		if fr.has("fx"):
			f.fx = d["effects"][str(int(fr["fx"]))]
			f.file = "fx%03d.png" % int(fr["fx"])
			f.at += Vector2(f.fx["pos"][0], f.fx["pos"][1])
		elif fr.has("img"):
			var b: Array = d["images"][str(int(fr["img"]))]
			f.file = "%03d.png" % int(fr["img"])
			f.at += Vector2(b[0], b[1]) - Vector2(d["origin"][0], d["origin"][1])
		f.dur = int(fr["dur"])
		f.blend = int(fr["blend"])
		f.alpha = float(fr["alpha"])
		f.next = int(fr["next"])
		f.to = int(fr["to"])
		f.out = int(fr.get("exit", 0))
		f.loops = int(fr.get("loops", 0))
		f.smooth = fr.has("smooth")
		f.move = fr.get("move", [])
		f.ifs = fr.get("if", [])
		f.efs = fr.get("ef", [])
		k.frames.append(f)
	return k

func _texture(file: String, mipmaps := false) -> Texture2D:
	if file == "":
		return null
	if not _tex.has(file):
		var p := DIR + stage_name + "/" + file
		var im := Image.load_from_file(Mods.file(p)) if Mods.exists(p) else null
		if im and mipmaps:
			im.generate_mipmaps()
		_tex[file] = ImageTexture.create_from_image(im) if im else null
	return _tex[file]

func _add(no: int, at: int) -> Obj:
	var o := Obj.new()
	o.kind = _objs[no]
	o.frames = o.kind.frames
	while _slots.size() <= at:
		_slots.append(null)
	_slots[at] = o
	if o.kind.mine:
		var order := o.kind.z * MAX_OBJECTS + at
		var s: Sprite2D
		if _pool.is_empty():
			s = Sprite2D.new()
			s.centered = false
			add_child(s)
		else:
			s = _pool.pop_back()
		s.set_meta("order", order)
		move_child(s, -1)
		var lo := 0
		var hi := get_child_count() - 1
		while lo < hi:
			var mid := (lo + hi) / 2
			if int(get_child(mid).get_meta("order")) <= order:
				lo = mid + 1
			else:
				hi = mid
		move_child(s, lo)
		o.sprite = s
	_enter(o, 0)
	return o

func _remove(at: int) -> void:
	var o: Obj = _slots[at]
	if o.sprite != null:
		o.sprite.visible = false
		_pool.append(o.sprite)
	_slots[at] = null

func _enter(o: Obj, frame: int) -> void:
	o.frame = frame
	o.time = 0
	o.moved = false
	o.acted = false
	var f := o.frames[frame]
	if f.loops > 0:
		o.loops = f.loops
	if o.sprite == null:
		return
	var s := o.sprite
	s.texture = _texture(f.file)
	s.visible = s.texture != null
	if f.fx.is_empty():
		s.material = _mats[f.blend]
		s.modulate = Color.WHITE
		s.scale = Vector2.ONE
		s.offset = Vector2.ZERO
		s.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	else:
		var c: Array = f.fx["color"]
		s.material = _mats[2] if f.fx["add"] else null
		s.modulate = Color8(int(c[0]), int(c[1]), int(c[2]), int(c[3]))
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	o.jump = o.jump or o.base != f.at
	o.base = f.at
	_shade(o)

func _shade(o: Obj) -> void:
	var f := o.frames[o.frame]
	var s := o.sprite
	if s.texture == null:
		return
	var nx := f
	var k := 0.0
	if f.smooth:
		nx = o.frames[mini(_next(o, f), o.frames.size() - 1)]
		k = float(o.time) / f.dur
	if f.fx.is_empty():
		s.modulate.a = lerpf(f.alpha, nx.alpha, k) / 255.0
		s.visible = s.modulate.a > 0.0
		return
	var box: Array = f.fx["box"]
	var sc := Vector2(f.fx["scale"][0], f.fx["scale"][1])
	if k > 0.0 and not nx.fx.is_empty():
		sc = sc.lerp(Vector2(nx.fx["scale"][0], nx.fx["scale"][1]), k)
	var unit := Vector2(box[2], box[3]) / s.texture.get_size()
	s.scale = sc * unit
	s.offset = Vector2(box[0], box[1]) / unit

func _next(o: Obj, f: Step) -> int:
	match f.next:
		0: return o.frame
		1, 3: return o.frame + 1
		5: return f.out if o.loops < 2 else f.to
	return f.to

func tick() -> void:
	_tick_layers()
	for i in _slots.size():
		var o: Obj = _slots[i]
		if o == null:
			continue
		o.time += 1
		o.started = true
		var f := o.frames[o.frame]
		if o.time >= f.dur:
			if not _advance(i, o, f):
				continue
		elif f.smooth and o.sprite != null:
			_shade(o)
		if o.moved:
			o.pos += o.vel
			o.vel += o.acc
		else:
			_push(o)
	for i in _slots.size():
		var o: Obj = _slots[i]
		if o == null or not o.started:
			continue
		var f := o.frames[o.frame]
		if not o.acted:
			o.acted = true
			for ef: Array in f.efs:
				_act(o, ef)
		if not f.ifs.is_empty():
			_check(i, o, f)

func _advance(i: int, o: Obj, f: Step) -> bool:
	var to := o.frame
	match f.next:
		0:
			to = o.frames.size()
		1, 3:
			to += 1
		2, 4:
			o.loops = maxi(0, o.loops - 1)
			to = f.to
		5:
			o.loops = maxi(0, o.loops - 1)
			to = f.to if o.loops > 0 else f.out
	if to >= o.frames.size():
		_remove(i)
		return false
	_enter(o, to)
	return true

func _push(o: Obj) -> void:
	o.moved = true
	var m: Array = o.frames[o.frame].move
	if m.is_empty():
		return
	if m[0] or m[2]:
		o.vel.x = int(m[4]) if m[2] else 0
		o.acc.x = int(m[6]) if m[2] else 0
	if m[1] or m[3]:
		o.vel.y = int(m[5]) if m[3] else 0
		o.acc.y = int(m[7]) if m[3] else 0

func _act(o: Obj, ef: Array) -> void:   # 0x4B8CD0
	match int(ef[0]):
		1:
			_spawn(o, int(ef[1]), int(ef[2]), int(ef[3]))
		2:
			var no := int(ef[1]) + _rng.randi_range(0, maxi(1, int(ef[6])) - 1)
			_spawn(o, no, _rng.randi_range(int(ef[2]), int(ef[4])), _rng.randi_range(int(ef[3]), int(ef[5])))
		100:
			var v := _rand(int(ef[2]), int(ef[3]))
			var a := _rand(int(ef[4]), int(ef[5]))
			if int(ef[6]) == 0:
				o.vel.x = v
				o.acc.x = a
			else:
				o.vel.y = v
				o.acc.y = a

func _rand(from: int, to: int) -> int:
	return from if to <= from else _rng.randi_range(from, to - 1)

func _spawn(parent: Obj, no: int, x: int, y: int) -> void:
	if not _objs.has(no):
		return
	var at := _slots.find(null)
	if at < 0:
		at = _slots.size()
	if at >= MAX_OBJECTS:
		return
	var o := _add(no, at)
	o.pos = Vector2i(Vector2(x, y) * 128.0 + Vector2(parent.pos) * parent.kind.par + _cam * 128.0 * (o.kind.par - parent.kind.par))

func _check(i: int, o: Obj, f: Step) -> void:   # 0x4B8DF0
	for c: Array in f.ifs:
		if int(c[0]) != 1:
			continue
		var p := o.pos.x if int(c[4]) == 0 else o.pos.y
		if (p > int(c[3])) if int(c[5]) == 0 else (p < int(c[3])):
			if int(c[2]) < 0 or int(c[2]) >= o.frames.size():
				_remove(i)
				return
			_enter(o, int(c[2]))
			return

func place(pivot: Vector2, cam: Vector2, snap: bool) -> void:
	_cam = cam
	_place_layers(pivot, cam)
	for o: Obj in _slots:
		if o == null or o.sprite == null or not o.sprite.visible:
			continue
		var pos := pivot + o.base + Vector2(o.pos) / 128.0 - cam * o.kind.par
		o.sprite.position = pos.round() if snap else pos
		if o.jump:
			o.jump = false
			o.sprite.reset_physics_interpolation()
