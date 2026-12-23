class_name MeshKit
extends RefCounted
## Builds low-poly geometry in code. Everything added to one kit becomes a single
## mesh with vertex colours, so a whole street costs one draw call.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var xf := Transform3D.IDENTITY
static var _mat: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 1.0
		_mat.metallic_specular = 0.15
	return _mat

func at(p: Vector3, yaw := 0.0) -> MeshKit:
	xf = Transform3D(Basis(Vector3.UP, yaw), p)
	return self

func reset() -> void:
	xf = Transform3D.IDENTITY

## Convex face; winding is fixed so that it always faces away from `inside`.
func face(pts: Array, inside: Vector3, col: Color) -> void:
	var a: Vector3 = xf * (pts[0] as Vector3)
	var ins := xf * inside
	for i in range(1, pts.size() - 1):
		var b: Vector3 = xf * (pts[i] as Vector3)
		var d: Vector3 = xf * (pts[i + 1] as Vector3)
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1e-12:
			continue
		nn = nn.normalized()
		if nn.dot(a - ins) < 0.0:
			nn = -nn
			_v.append_array([a, b, d])
		else:
			_v.append_array([a, d, b])
		_n.append_array([nn, nn, nn])
		_c.append_array([col, col, col])

func box(c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	var h := s * 0.5
	var p: Array[Vector3] = []
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]:
				p.append(c + b * Vector3(h.x * x, h.y * y, h.z * z))
	hull8(p, col)

## 8 points ordered x,y,z = (-,-,-) (-,-,+) (-,+,-) (-,+,+) (+,-,-) ...
func hull8(p: Array[Vector3], col: Color, top := Color.TRANSPARENT) -> void:
	var c := Vector3.ZERO
	for q in p:
		c += q / 8.0
	face([p[0], p[1], p[3], p[2]], c, col)
	face([p[4], p[5], p[7], p[6]], c, col)
	face([p[0], p[1], p[5], p[4]], c, col)
	face([p[2], p[3], p[7], p[6]], c, top if top.a > 0.0 else col)
	face([p[0], p[2], p[6], p[4]], c, col)
	face([p[1], p[3], p[7], p[5]], c, col)

func cyl(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, sides := 8, smooth := false) -> void:
	var d := (b - a)
	if d.length() < 1e-5:
		return
	d = d.normalized()
	var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP).normalized()
	var w := d.cross(u)
	var mid := (a + b) * 0.5
	var ca: Array = []
	var cb: Array = []
	for i in sides:
		var t := TAU * i / sides
		var dir := u * cos(t) + w * sin(t)
		ca.append(a + dir * r0)
		cb.append(b + dir * r1)
	for i in sides:
		var j := (i + 1) % sides
		var from := _n.size()
		if r1 < 0.001:
			face([ca[i], ca[j], b], mid, col)
		elif r0 < 0.001:
			face([a, cb[j], cb[i]], mid, col)
		else:
			face([ca[i], ca[j], cb[j], cb[i]], mid, col)
		if smooth:
			for k in range(from, _n.size()):
				var q: Vector3 = xf.affine_inverse() * _v[k] - a
				q -= d * q.dot(d)
				if q.length() > 1e-4:
					_n[k] = (xf.basis * q).normalized()
	if r0 > 0.001:
		face(ca, mid, col)
	if r1 > 0.001:
		face(cb, mid, col)

func ball(c: Vector3, s: Vector3, col: Color, seg := 10, rings := 6, smooth := true) -> void:
	for i in rings:
		var p0 := PI * i / rings
		var p1 := PI * (i + 1) / rings
		for j in seg:
			var t0 := TAU * j / seg
			var t1 := TAU * (j + 1) / seg
			var q: Array = []
			for pr: Vector2 in [Vector2(p0, t0), Vector2(p0, t1), Vector2(p1, t1), Vector2(p1, t0)]:
				q.append(c + Vector3(sin(pr.x) * cos(pr.y), cos(pr.x), sin(pr.x) * sin(pr.y)) * s)
			if i == 0:
				q.remove_at(1)
			elif i == rings - 1:
				q.remove_at(2)
			var from := _n.size()
			face(q, c, col)
			if smooth:
				for k in range(from, _n.size()):
					var o: Vector3 = (xf.affine_inverse() * _v[k] - c) / s
					_n[k] = (xf.basis * (o / s)).normalized()

## Gable roof, ridge along z, eaves curve outwards a little like a temple roof.
func roof(c: Vector3, w: float, h: float, d: float, col: Color, trim := Color.TRANSPARENT, flare := 0.0) -> void:
	var th := 0.12
	for s: float in [-1.0, 1.0]:
		var prof: Array[Vector2] = [Vector2(0, h), Vector2(s * w * 0.27, h * 0.42), Vector2(s * w * 0.5, 0.0)]
		if flare > 0.0:
			prof.append(Vector2(s * w * 0.6, -flare * 0.12))
		for i in prof.size() - 1:
			var a := prof[i]
			var b := prof[i + 1]
			var p: Array[Vector3] = []
			for q: Vector2 in [a, b]:
				for y: float in [0.0, th]:
					for z: float in [-d * 0.5, d * 0.5]:
						p.append(c + Vector3(q.x, q.y + y, z))
			hull8(p, col)
			if trim.a > 0.0:
				for z: float in [-d * 0.5, d * 0.5]:
					cyl(c + Vector3(a.x, a.y + th, z), c + Vector3(b.x, b.y + th, z), 0.09, 0.09, trim, 4)
	if trim.a > 0.0:
		for z: float in [-d * 0.5, d * 0.5]:
			var o := signf(z)
			cyl(c + Vector3(0, h + th, z), c + Vector3(0, h + 0.75, z + o * 0.35), 0.1, 0.02, trim, 4)
	for z: float in [-d * 0.48, d * 0.48]:
		face([c + Vector3(-w * 0.27, h * 0.42, z), c + Vector3(0, h, z), c + Vector3(w * 0.27, h * 0.42, z)], c, col.darkened(0.25))
		face([c + Vector3(-w * 0.5, 0, z), c + Vector3(-w * 0.27, h * 0.42, z), c + Vector3(w * 0.27, h * 0.42, z), c + Vector3(w * 0.5, 0, z)], c, col.darkened(0.25))

func empty() -> bool:
	return _v.is_empty()

func mesh(mat: Material = null) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat if mat else material())
	return m

func node(mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(mat)
	return mi
