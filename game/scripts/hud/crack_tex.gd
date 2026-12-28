extends RefCounted

const LIT := Color(1.0, 0.93, 1.0)
const DARK := Color(0.16, 0.02, 0.22)
const MAIN := [
	[Vector2(24, 0), Vector2(20, 2.8), Vector2(21, 4.2), Vector2(14, 7)],
	[Vector2(31, 0), Vector2(37, 3.0), Vector2(36.5, 4.0), Vector2(45, 7)],
	[Vector2(66, 0), Vector2(61, 2.5), Vector2(62, 4.0), Vector2(57, 7)],
	[Vector2(80, 0), Vector2(84, 3.2), Vector2(79, 7)],
	[Vector2(93, 0), Vector2(84.6, 3.2), Vector2(90, 7)],
	[Vector2(121, 0), Vector2(114, 3.4), Vector2(115, 4.5), Vector2(106, 7)],
	[Vector2(129, 0), Vector2(133.5, 3.0), Vector2(132.5, 4.2), Vector2(136, 7)],
]
const BRANCH := [
	[Vector2(84.6, 3.2), Vector2(92, 3.8), Vector2(99, 3.1), Vector2(107, 2.6)],
	[Vector2(84, 3.2), Vector2(76, 3.9), Vector2(70, 3.4), Vector2(62, 4.0)],
	[Vector2(37, 3.0), Vector2(44, 2.2), Vector2(50, 0)],
	[Vector2(20, 2.8), Vector2(14, 2.2), Vector2(9, 2.7)],
	[Vector2(115, 4.5), Vector2(121, 5.2), Vector2(125, 7)],
]
const TONES := [0.0, -0.20, 0.14, -0.10, 0.16, -0.18, 0.10, -0.12]

static func build(length: float, h: float, slant: float, sc: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var w := int((length + slant) * sc)
	var ph := int(h * sc)
	var lit := PackedFloat32Array(); lit.resize(w * ph)
	var dark := PackedFloat32Array(); dark.resize(w * ph)
	var px := func(p: Vector2) -> Vector2: return p * sc
	for k in 2:
		for line: Array in [MAIN, BRANCH][k]:
			var pts := _rough(line, rng)
			for i in pts.size() - 1:
				var t0 := float(i) / (pts.size() - 1)
				var t1 := float(i + 1) / (pts.size() - 1)
				var r0 := (0.24 if k == 0 else lerpf(0.20, 0.09, t0)) * sc
				var r1 := (0.24 if k == 0 else lerpf(0.20, 0.09, t1)) * sc
				var a: Vector2 = px.call(pts[i])
				var b: Vector2 = px.call(pts[i + 1])
				var g := Vector2(0.42, 0.12) * sc
				_stroke(lit, w, ph, a, b, r0, r1, 0.95 if k == 0 else lerpf(0.9, 0.55, t1))
				_stroke(dark, w, ph, a + g, b + g, r0, r1, 0.75)
	var im := Image.create(w, ph, false, Image.FORMAT_RGBA8)
	for y in ph:
		var v := (y + 0.5) / sc
		var cuts := MAIN.map(func(l): return _x_at(l, v))
		for x in w:
			var u := (x + 0.5) / sc
			var c := Color(1, 1, 1, 0)
			if absf(u - slant * (1.0 - v / h) - length * 0.5) < length * 0.5:
				var tone: float = TONES[cuts.filter(func(q): return q < u).size()]
				c = Color(LIT if tone > 0.0 else DARK, absf(tone))
				c = c.blend(Color(DARK, dark[y * w + x])).blend(Color(LIT, lit[y * w + x]))
			im.set_pixel(x, y, c)
	return ImageTexture.create_from_image(im)

static func _rough(line: Array, rng: RandomNumberGenerator) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		out.append(a.lerp(b, rng.randf_range(0.35, 0.65)) + (b - a).orthogonal().normalized() * rng.randf_range(-0.3, 0.3))
		out.append(b)
	return out

static func _x_at(line: Array, y: float) -> float:
	for i in line.size() - 1:
		if y <= line[i + 1].y:
			return lerpf(line[i].x, line[i + 1].x, (y - line[i].y) / (line[i + 1].y - line[i].y))
	return line[-1].x

static func _stroke(buf: PackedFloat32Array, w: int, h: int, a: Vector2, b: Vector2, r0: float, r1: float, k: float) -> void:
	var m := maxf(r0, r1) + 1.0
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 0.0001)
	for y in range(maxi(int(minf(a.y, b.y) - m), 0), mini(int(maxf(a.y, b.y) + m) + 1, h)):
		for x in range(maxi(int(minf(a.x, b.x) - m), 0), mini(int(maxf(a.x, b.x) + m) + 1, w)):
			var p := Vector2(x + 0.5, y + 0.5)
			var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			var v := clampf(lerpf(r0, r1, t) + 0.5 - p.distance_to(a + ab * t), 0.0, 1.0) * k
			if v > buf[y * w + x]:
				buf[y * w + x] = v
