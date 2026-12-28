class_name HiArt
extends RefCounted

const DIR := "res://sprites/hires/"
static var keep := 40

static var _live := []
static var _busy := {}
static var _jobs := {}
static var _stop := false
static var _none := {}

static func on() -> bool:
	return Settings.hi_art and DisplayServer.get_name() != "headless"

static func _need() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	return clampf(tree.root.size.y / 480.0 * 1.15, 1.0, 3.0)

static func texture(path: String) -> ImageTexture:
	var img := Image.load_from_file(Mods.file(path)) if Mods.exists(path) else null
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	upgrade(tex, path, img)
	return tex

static func upgrade(tex: ImageTexture, path: String, low: Image = null) -> void:
	if tex == null or _stop or not on():
		return
	for i in range(_live.size() - 1, -1, -1):
		if _live[i][0].get_ref() == tex:
			if i < _live.size() - 1:
				_live.append(_live.pop_at(i))
			return
	var id := tex.get_instance_id()
	var miss := "%s|%d" % [path, Mods.stamp]
	var k := _need()
	if _busy.has(id) or _none.has(miss) or k < 1.1:
		return
	_busy[id] = Time.get_ticks_msec()
	if low == null:
		low = tex.get_image()
	var file := Mods.file(path)
	var job := [0]
	_jobs[id] = job
	var root := (Engine.get_main_loop() as SceneTree).root
	if not root.tree_exiting.is_connected(_finish):
		root.tree_exiting.connect(_finish)
	var ref: WeakRef = weakref(tex)
	job[0] = WorkerThreadPool.add_task(func():
		var hi: Image = null if _stop else _load(file, low.get_size(), k)
		if _stop: return
		(func(): _done(job, id, ref, low, hi, miss)).call_deferred())

static func _finish() -> void:
	_stop = true
	for id in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[id][0])
	_jobs.clear()
	_busy.clear()

static func _load(file: String, size: Vector2i, k: float) -> Image:
	var p := DIR + FileAccess.get_md5(file) + ".webp"
	var img := Image.load_from_file(Mods.file(p)) if Mods.exists(p) else null
	if img == null or img.get_width() <= size.x or absf(float(img.get_width()) / img.get_height() - float(size.x) / size.y) > 0.01:
		return null
	k = minf(k, float(img.get_width()) / size.x)
	img.convert(Image.FORMAT_RGBA8)
	if k < 2.9:
		img.resize(roundi(size.x * k), roundi(size.y * k), Image.INTERPOLATE_CUBIC)
	return img

static func _done(job: Array, id: int, ref: WeakRef, low: Image, hi: Image, miss: String) -> void:
	if _stop:
		return
	WorkerThreadPool.wait_for_task_completion(job[0])
	_jobs.erase(id)
	_busy.erase(id)
	var tex := ref.get_ref() as ImageTexture
	if hi == null:
		_none[miss] = true
	elif tex != null and on():
		_put(tex, hi, low.get_size())
		_live = _live.filter(func(x): return x[0].get_ref() != null)
		_live.append([ref, low])
		while _live.size() > keep:
			_back(_live.pop_front())

static func _put(tex: ImageTexture, img: Image, size: Vector2i) -> void:
	tex.set_image(img)
	tex.set_size_override(size)

static func _back(x: Array) -> void:
	var tex := x[0].get_ref() as ImageTexture
	if tex != null:
		_put(tex, x[1], x[1].get_size())

static func drop() -> void:
	for x in _live:
		_back(x)
	_live.clear()

static func draw_faded(ci: CanvasItem, tex: Texture2D, r: Rect2, col: Color, band: float, top := false, right := false) -> void:
	var at := PackedFloat32Array()
	for i in 9:
		at.append(band * i / 8.0)
	for i in 9:
		at.append(1.0 - band * (8 - i) / 8.0)
	var n := at.size()
	var ps := PackedVector2Array(); var uv := PackedVector2Array(); var cs := PackedColorArray(); var ix := PackedInt32Array()
	for y in n:
		for x in n:
			var u := Vector2(at[x], at[y])
			var d := minf(u.x, 1.0 - u.y)
			if top: d = minf(d, u.y)
			if right: d = minf(d, 1.0 - u.x)
			ps.append(r.position + r.size * u)
			uv.append(u)
			cs.append(Color(col, col.a * smoothstep(0.0, 1.0, d / band)))
			if x < n - 1 and y < n - 1:
				var k := y * n + x
				ix.append_array([k, k + 1, k + n + 1, k, k + n + 1, k + n])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), ix, ps, cs, uv, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())

static func pending(tex: Texture2D, wait := 700) -> bool:
	return tex != null and _busy.has(tex.get_instance_id()) and Time.get_ticks_msec() - int(_busy[tex.get_instance_id()]) < wait

static func jobs() -> int:
	return _busy.size()

static func is_hi(tex: Texture2D) -> bool:
	return _live.any(func(x): return x[0].get_ref() == tex)
