extends RefCounted

const ZOOM_MIN := 0.8398950099945068     # [0x53D740]
const ZOOM_FAR_X := 0xE100
const ZOOM_FAR_Y := 0x8C00
const ZOOM_NEAR_X := 0xD700
const ZOOM_NEAR_Y := 0x7300
const ZOOM_RATE := 0.16010498687664043
const ZOOM_OUT_X := 0.029999999329447746
const ZOOM_OUT_Y := 0.009999999776482582
const ZOOM_IN_WAIT := 30
const ZOOM_IN_MIN := 0.0020000000949949026
const FOLLOW_WIDE := 0xB400
const DEAD_ZONE := 0x5A00
const EDGE_X := 0x10800
const TOP_Y := -0xAA00
const RISE_Y := 0x2800
const STEP_MIN := 0x100
const STEP_MAX := 0x1000

var x := 0
var y := 0
var zoom := 1.0
var view_zoom := 1.0
var _zoom_to := 1.0
var _still_t := 0
var _edge := 0

var _to_x := 0
var _to_y := 0
var snapped := false
var _snap := 0
var _locked := false
var _solo := -1
var _skip := [false, false]
var _punch := {}

func command(who: int, no: int, p0: int, p1: int, p2: int, p3: int, p11: int) -> void:
	match no:
		12:
			reset()
			_snap = 1
		17:
			if p11 == 0:
				if p0 == 0: _solo = -1
				elif p0 == 1: _solo = who
			elif p11 == 1:
				if p0 == 0: _locked = false
				elif p0 == 1: _locked = true
				if p1 == 1 or p1 == 2:
					_set_zoom(1.0 if p1 == 1 else ZOOM_MIN)
					_snap = 1
		18:
			if p0 == 0 or p0 == 1:
				_skip[who] = p0 == 1
		21:
			if p0 == 0 or p0 == 1:
				_set_zoom(1.0 if p0 == 0 else ZOOM_MIN)
				_snap = 1
			else:
				_snap = 2
		50:
			_punch = {} if p0 == 0 and p1 == 0 and p2 == 0 \
				else {"t": 0, "in": p0, "hold": p1, "out": p2, "zoom": p3 / 10000.0}

func _set_zoom(z: float) -> void:
	zoom = _f32(z)
	_zoom_to = zoom

func reset() -> void:
	x = 0; y = 0; zoom = 1.0; view_zoom = 1.0
	_to_x = 0; _to_y = 0; _snap = 0; _locked = false; _solo = -1; _skip = [false, false]; _punch = {}
	_zoom_to = 1.0; _still_t = 0; _edge = 0

func step(ax: int, ay: int, bx: int, by: int, held_a := false, held_b := false) -> void:
	var use_a: bool = not _skip[0] and _solo != 1 and not held_a
	var use_b: bool = not _skip[1] and _solo != 0 and not held_b
	if not use_a and not use_b:
		return
	if held_a:
		ax = bx; ay = by
	elif held_b:
		bx = ax; by = ay
	var zax := ax if use_a else bx
	var zay := ay if use_a else by
	var zbx := bx if use_b else ax
	var zby := by if use_b else ay
	var aim := not _locked and _snap != 2
	if aim or _snap != 0:
		_step_zoom(absi(zax - zbx), absi(zay - zby))
		_step_punch()
	if aim:
		_to_y = _target_y(mini(zay, zby), maxi(zay, zby))
		_to_x = _target_x(mini(ax, bx), maxi(ax, bx))
	snapped = _snap != 0
	if snapped:
		x = _to_x; y = _to_y
		_snap = 0
	else:
		x = _ease(x, _to_x)
		y = _ease(y, _to_y)

func _step_punch() -> void:
	var w := 0.0
	if not _punch.is_empty():
		_punch["t"] += 1
		var t: int = _punch["t"]
		var k: int = t - int(_punch["in"]) - int(_punch["hold"])
		if t < int(_punch["in"]):
			w = t / float(_punch["in"])
		elif k < 0:
			w = 1.0
		elif k < int(_punch["out"]):
			w = 1.0 - k / float(_punch["out"])
		elif k > int(_punch["out"]):
			_punch = {}
	view_zoom = zoom if _punch.is_empty() else lerpf(zoom, float(_punch["zoom"]), w)

func _step_zoom(dx: int, dy: int) -> void:
	var t := _still_t
	if dx >= ZOOM_FAR_X:
		_zoom_to = _f32(1.0 - _f32(_f32((dx - ZOOM_FAR_X) * ZOOM_RATE) / 35840.0))
		if zoom <= _zoom_to:
			_zoom_to = _limit(_zoom_to)
			if zoom == _zoom_to:
				t = 0
		else:
			zoom = _limit(maxf(_f32(zoom - ZOOM_OUT_X), _zoom_to))
			_zoom_to = zoom
			t = 0
	if dy >= ZOOM_FAR_Y:
		var want := _f32(35840.0 / dy)
		if want < zoom:
			zoom = maxf(_f32(zoom - ZOOM_OUT_Y), want)
		zoom = _limit(zoom)
		_zoom_to = zoom
		t = 0
	if zoom < 1.0 and dx < ZOOM_NEAR_X and dy < ZOOM_NEAR_Y:
		_zoom_to = 1.0
	if t > ZOOM_IN_WAIT and zoom < _zoom_to:
		zoom = minf(1.0, _f32(zoom + maxf(ZOOM_IN_MIN, _f32((_zoom_to - zoom) * 0.0625))))
	_still_t = t + 1

func _target_y(top: int, bottom: int) -> int:
	var to := top + RISE_Y
	if to < 0:
		to = (top + bottom) / 2 + RISE_Y
	var limit := TOP_Y - int(_f32(_f32(_f32(1.0 / zoom) - 1.0) * -61440.0))
	return mini(maxi(to, limit), 0)

func _target_x(lo: int, hi: int) -> int:
	var to := x
	if hi - lo > FOLLOW_WIDE:
		to = (lo + hi) / 2
	else:
		var far := lo if absi(x - lo) > absi(x - hi) else hi
		var over := absi(x - far) - DEAD_ZONE
		if over > 0:
			to = x + over * signi(far - x)
	var lim := EDGE_X - int(_f32(_f32(1.0 / zoom) * 40960.0))
	var edge := 0
	if to <= -lim:
		edge = 1; to = -lim
	elif to >= lim:
		edge = 2; to = lim
	x = clampi(x, -lim, lim)
	if edge != 0 and _edge == edge:
		x = to
	_edge = edge if x == to else 0
	return to

static func _ease(from: int, to: int) -> int:
	var d := absi(to - from)
	return from + mini(d, clampi(d >> 2, STEP_MIN, STEP_MAX)) * signi(to - from)

static func _limit(z: float) -> float:
	return clampf(z, ZOOM_MIN, 1.0)

static func _f32(v: float) -> float:
	return Vector2(v, 0.0).x
