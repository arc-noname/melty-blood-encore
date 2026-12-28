class_name MoonIcon

const N := 48

static func shape(m: int, c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if m == 1:
		for i in N:
			out.append(c + Vector2.from_angle(TAU * i / N) * r)
		return out
	if m == 2:
		var a := Vector2(-0.31, -0.95).normalized()
		var b := Vector2(0.41, 0.91).normalized()
		_arc(out, c, r, a.angle(), b.angle() - TAU if b.angle() > a.angle() else b.angle())
		var mid := (a + b) / 2.0 + (b - a).orthogonal().normalized() * 0.44
		for i in range(1, 16):
			var k := i / 16.0
			out.append(c + (b * (1.0 - k) * (1.0 - k) + mid * 2.0 * k * (1.0 - k) + a * k * k) * r)
		return out
	var sr := 0.86
	var d := 0.30
	var dir := Vector2(-0.6, -0.8)
	var ca := (1.0 + d * d - sr * sr) / (2.0 * d)
	var a1 := acos(clampf(ca, -1.0, 1.0))
	var a2 := acos(clampf((ca - d) / sr, -1.0, 1.0))
	var base := dir.angle()
	_arc(out, c, r, base + a1, base + TAU - a1)
	var inner := PackedVector2Array()
	_arc(inner, c + dir * d * r, sr * r, base + TAU - a2, base + a2)
	for i in range(1, inner.size() - 1):
		out.append(inner[i])
	return out

static func _arc(out: PackedVector2Array, c: Vector2, r: float, a0: float, a1: float) -> void:
	for i in N + 1:
		out.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / N)) * r)

static func draw(ci: CanvasItem, m: int, c: Vector2, r: float, col: Color, edge := Color.TRANSPARENT, w := 0.0) -> void:
	var p := shape(m, c, r)
	var line := p.duplicate()
	line.append(line[0])
	line.append(line[1])
	if w > 0.0:
		ci.draw_polyline(line, edge, w * 2.0, true)
	ci.draw_colored_polygon(p, col)
	ci.draw_polyline(line, col, maxf(r * 0.08, 0.5), true)
