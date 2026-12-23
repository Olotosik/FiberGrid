extends RefCounted
## Rzut izometryczny: metry (x wschod, y poludnie, h wysokosc) -> jednostki sceny.

const KX := 0.8660254
const KY := 0.5


static func at(v: Vector2, h := 0.0) -> Vector2:
	return Vector2((v.x - v.y) * KX, (v.x + v.y) * KY - h)


static func to_world(s: Vector2) -> Vector2:
	var a := s.x / KX
	var b := s.y / KY
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


static func path(p: PackedVector2Array, h := 0.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	o.resize(p.size())
	for i in p.size():
		o[i] = at(p[i], h)
	return o
