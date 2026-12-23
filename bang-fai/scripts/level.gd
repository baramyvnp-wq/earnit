class_name Level
extends Node3D
## Builds one course from a round recipe (see Story.make_round): start yard, the listed segments, launch field.
## Every peer builds the same course from the same recipe, so nothing here is synced.
## The course always runs towards -Z. `path` is the line carriers should follow.

const W := 8.0                       # half width of the playable corridor
const L_WORLD := 1
const L_BOUNDS := 16

const DIRT := Color("d9a066")
const DIRT2 := Color("c98c52")
const GRASS := Color("8fb347")
const GRASS2 := Color("7a9f3d")
const WOOD := Color("8a5a3b")
const WOOD2 := Color("a8744c")
const BAMBOO := Color("d8bd6a")
const BAMBOO2 := Color("c2a14f")
const GOLD := Color("f5b829")
const RED := Color("c8322e")
const CREAM := Color("fbeed3")
const FLAGS := [Color("e8432e"), Color("f7b32b"), Color("2f9e8f"), Color("fbeed3"), Color("d6478c"), Color("3b6fc4")]

var tier := 0
var rng := RandomNumberGenerator.new()
var kit := MeshKit.new()
var body: StaticBody3D
var bounds: StaticBody3D
var path := PackedVector3Array()
var cum := PackedFloat32Array()
var total := 0.0
var checkpoints: Array[Vector3] = []
var names: Array[String] = []
var muds: Array[AABB] = []
var rivers: Array[AABB] = []
var jars: Array[Vector3] = []
var pots: Array[Dictionary] = []
var planks: Array[Dictionary] = []
var buffalo_spots: Array[Vector3] = []
var cracker_zones: Array[Dictionary] = []
var monkey_zones: Array[Dictionary] = []
var mills: Array[Dictionary] = []        # rotating arms: pos, y, len, arms, speed, phase, node
var night := false
var storm := false
var glow := MeshKit.new()             # lamps and anything else that shines at night
static var _glow_mat: StandardMaterial3D
var cradle := Vector3.ZERO           # where the rocket must be brought
var tower_dir := Vector3(0, 0.96, -0.28).normalized()
var mud_pit := Vector3.ZERO
var brazier := Vector3.ZERO
var crowd_mat: ShaderMaterial
var _z := 0.0
var _rice: Array[Transform3D] = []
var _grass: Array[Transform3D] = []
var _palm_mesh: Array[Mesh] = []
var _palms: Array[Transform3D] = []

func build(rc: Dictionary) -> void:
	tier = rc.tier
	night = rc.night
	storm = rc.storm
	rng.seed = int(rc.seed) * 7919 + tier
	body = StaticBody3D.new()
	body.collision_layer = L_WORLD
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	body.physics_material_override = pm
	add_child(body)
	bounds = StaticBody3D.new()
	bounds.collision_layer = L_BOUNDS
	bounds.collision_mask = 0
	add_child(bounds)
	var list: Array = rc.segs
	_start_yard()
	for s: String in list:
		checkpoints.append(Vector3(0, 0, _z))
		names.append(s)
		call("_seg_" + s)
		_flush()
	checkpoints.append(Vector3(0, 0, _z))
	names.append("launch")
	_launch_field()
	_flush()
	_scenery()
	_clouds()
	_multis()
	cum.append(0.0)
	for i in range(1, path.size()):
		cum.append(cum[i - 1] + path[i].distance_to(path[i - 1]))
	total = cum[cum.size() - 1]

# ---------------------------------------------------------------- queries
func at(s: float) -> Vector3:
	s = clampf(s, 0.0, total)
	for i in range(1, cum.size()):
		if s <= cum[i]:
			return path[i - 1].lerp(path[i], (s - cum[i - 1]) / maxf(0.001, cum[i] - cum[i - 1]))
	return path[path.size() - 1]

func project(p: Vector3) -> float:
	var best := 1e9
	var out := 0.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var ab := path[i] - a
		var k := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
		var d := (a + ab * k).distance_squared_to(p)
		if d < best:
			best = d
			out = cum[i - 1] + ab.length() * k
	return out

func checkpoint_for(p: Vector3) -> Vector3:
	var out := Vector3(0, 0, -6)
	for c in checkpoints:
		if p.z <= c.z + 0.5:
			out = c
	return out

func in_mud(p: Vector3) -> bool:
	if p.y > 0.02:
		return false
	for m in muds:
		if m.has_point(Vector3(p.x, m.position.y + 0.1, p.z)):
			return true
	return false

func on_bridge(z: float) -> bool:
	for r in rivers:
		if z > r.position.z - 0.6 and z < r.end.z + 0.6:
			return true
	return false

func in_river(p: Vector3) -> bool:
	return p.y < -0.9

# ---------------------------------------------------------------- building helpers
func _flush() -> void:
	if not kit.empty():
		var n := kit.node()
		add_child(n)
	kit = MeshKit.new()
	if not glow.empty():
		if _glow_mat == null:
			_glow_mat = MeshKit.material().duplicate()
			_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_glow_mat.disable_fog = true
		var g := glow.node(_glow_mat)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
	glow = MeshKit.new()

func _shape(c: Vector3, s: Vector3, b := Basis.IDENTITY, to: StaticBody3D = null) -> void:
	var sh := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	sh.shape = bs
	sh.transform = Transform3D(b, c)
	(to if to else body).add_child(sh)

func solid(c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	kit.reset()
	kit.box(c, s, col, b)
	_shape(c, s, b)

func _hull(p: Array[Vector3], col: Color, top: Color) -> void:
	kit.reset()
	kit.hull8(p, col, top)
	var sh := CollisionShape3D.new()
	var cs := ConvexPolygonShape3D.new()
	cs.points = PackedVector3Array(p)
	sh.shape = cs
	body.add_child(sh)

func _way(x: float, z: float, y := 0.0) -> void:
	path.append(Vector3(x, y, _z - z))

func _ground(length: float, y := 0.0) -> void:
	var c := _z - length * 0.5
	kit.reset()
	kit.box(Vector3(0, y - 0.5, c), Vector3(W * 2.0, 1.0, length), DIRT)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * (W + 31.0), y - 0.52, c), Vector3(62, 1.0, length), GRASS)
		for i in 5:
			_patch(Vector3(s * rng.randf_range(W + 3, 30), y - 0.015, _z - rng.randf_range(2, length - 2)), rng.randf_range(1.5, 4), GRASS2)
	for i in int(length / 3.5):
		var p := Vector3(rng.randf_range(-W + 1.8, W - 1.8), y + 0.004 + i * 0.0006, _z - rng.randf_range(1.8, length - 1.8))
		_patch(p, rng.randf_range(0.5, 1.6), DIRT2 if i % 2 == 0 else DIRT.lightened(0.12))
	_shape(Vector3(0, y - 0.5, c), Vector3(140, 1.0, length))
	_walls(length)
	for i in int(length * 1.6):
		var gx := rng.randf_range(W + 0.4, 26.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		_grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.5)), Vector3(gx, y, _z - rng.randf() * length)))

func _walls(length: float) -> void:
	for s: float in [-1.0, 1.0]:
		_shape(Vector3(s * (W + 0.5), 5, _z - length * 0.5), Vector3(1, 14, length + 0.2), Basis.IDENTITY, bounds)

func _patch(p: Vector3, r: float, col: Color) -> void:
	var pts: Array = []
	var n := 9
	for i in n:
		var a := TAU * i / n
		pts.append(p + Vector3(cos(a) * r * rng.randf_range(0.7, 1.2), 0, sin(a) * r * rng.randf_range(0.6, 1.1)))
	kit.reset()
	kit.face(pts, p - Vector3.UP, col)

func _fence_side(length: float) -> void:
	kit.reset()
	for s: float in [-1.0, 1.0]:
		var x := s * (W + 0.35)
		var n := int(length / 2.0)
		for i in n + 1:
			var z := _z - i * length / n
			kit.cyl(Vector3(x, 0, z), Vector3(x, 0.95, z), 0.07, 0.06, BAMBOO2, 5)
		for y: float in [0.4, 0.78]:
			kit.cyl(Vector3(x, y, _z), Vector3(x, y, _z - length), 0.045, 0.045, BAMBOO, 5)

## Tall woven bamboo wall: blocks players and an overhead rocket alike.
func _bamboo_wall(x0: float, x1: float, z: float, h := 2.7) -> void:
	kit.reset()
	var w := absf(x1 - x0)
	var n := int(w / 0.42)
	for i in n:
		var x := minf(x0, x1) + (i + 0.5) * w / n
		var hh := h + rng.randf_range(-0.12, 0.12)
		kit.cyl(Vector3(x, 0, z), Vector3(x, hh, z), 0.17, 0.16, BAMBOO if i % 2 == 0 else BAMBOO2, 6)
	for y: float in [0.6, h - 0.5]:
		kit.box(Vector3((x0 + x1) * 0.5, y, z), Vector3(w, 0.12, 0.44), WOOD)
	_shape(Vector3((x0 + x1) * 0.5, h * 0.5 + 1.0, z), Vector3(w, h + 2.0, 0.45))

func _bunting(a: Vector3, b: Vector3, n := 12) -> void:
	kit.reset()
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3.UP * sin(t * PI) * 0.7
		kit.cyl(prev, p, 0.02, 0.02, WOOD, 3)
		var d := (p - prev)
		var col: Color = FLAGS[i % FLAGS.size()]
		for side: float in [-1.0, 1.0]:
			kit.face([prev + d * 0.1, prev + d * 0.9, prev + d * 0.5 - Vector3.UP * 0.5], prev + d * 0.5 + Vector3(0, 0, side), col)
		prev = p

func _pole(p: Vector3, h := 4.6) -> Vector3:
	kit.reset()
	kit.cyl(p, p + Vector3.UP * h, 0.09, 0.07, WOOD, 6)
	kit.ball(p + Vector3.UP * (h + 0.1), Vector3.ONE * 0.16, GOLD, 6, 4)
	return p + Vector3.UP * (h - 0.15)

func _festoon(z: float) -> void:
	var l := _pole(Vector3(-W - 0.7, 0, z))
	var r := _pole(Vector3(W + 0.7, 0, z - 1.0))
	_bunting(l, r, 18)
	if night:
		for i in 5:
			_lantern(l.lerp(r, (i + 0.5) / 5.0) - Vector3.UP * (sin((i + 0.5) / 5.0 * PI) * 0.7 + 0.45))

func _lantern(p: Vector3) -> void:
	glow.ball(p, Vector3(0.24, 0.29, 0.24), Color("ffb347"), 9, 6)
	glow.ball(p, Vector3(0.27, 0.12, 0.27), Color("ffe6a3"), 9, 4)
	kit.reset()
	kit.cyl(p + Vector3(0, 0.27, 0), p + Vector3(0, 0.34, 0), 0.12, 0.08, RED, 7)
	kit.cyl(p - Vector3(0, 0.45, 0), p - Vector3(0, 0.27, 0), 0.02, 0.07, RED, 5)

func _house(p: Vector3, yaw: float, col: Color) -> void:
	kit.at(p, yaw)
	var fl := 1.7
	for x: float in [-2.0, 0.0, 2.0]:
		for z: float in [-2.2, 2.2]:
			kit.cyl(Vector3(x, 0, z), Vector3(x, fl, z), 0.14, 0.14, WOOD, 6)
	kit.box(Vector3(0, fl + 0.1, 0.4), Vector3(5.0, 0.2, 6.2), WOOD2)
	kit.box(Vector3(0, fl + 1.35, -0.3), Vector3(4.3, 2.3, 4.4), col)
	for i in 5:
		kit.box(Vector3(0, fl + 0.45 + i * 0.45, -0.3), Vector3(4.36, 0.04, 4.46), col.darkened(0.16))
	kit.box(Vector3(0.9, fl + 1.1, 1.92), Vector3(1.0, 1.8, 0.1), WOOD)
	for x: float in [-1.0]:
		kit.box(Vector3(x, fl + 1.4, 1.92), Vector3(1.2, 1.0, 0.1), Color("3c5a66"))
		if night:
			glow.at(p, yaw)
			glow.box(Vector3(x, fl + 1.4, 1.98), Vector3(1.05, 0.86, 0.02), Color("ffc76b"))
			glow.reset()
		kit.box(Vector3(x - 0.8, fl + 1.4, 1.97), Vector3(0.5, 1.05, 0.08), Color("3f8f86"))
		kit.box(Vector3(x + 0.8, fl + 1.4, 1.97), Vector3(0.5, 1.05, 0.08), Color("3f8f86"))
	kit.roof(Vector3(0, fl + 2.5, 0.2), 6.4, 2.3, 6.6, Color("a8472f"), Color.TRANSPARENT)
	for i in 6:
		kit.box(Vector3(0.9, fl * (i + 0.5) / 6.0, 3.4 + (6 - i) * 0.26), Vector3(1.1, 0.09, 0.3), WOOD2)
	for z: float in [3.35]:
		kit.box(Vector3(-1.1, fl + 0.65, z), Vector3(2.6, 0.08, 0.08), WOOD)
		for i in 6:
			kit.box(Vector3(-2.3 + i * 0.48, fl + 0.4, z), Vector3(0.06, 0.5, 0.06), WOOD)
	kit.reset()

func _palm(p: Vector3) -> void:
	_palms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.35)), p))

func _jar(p: Vector3) -> void:
	kit.at(p)
	var c := Color("8c4a32")
	kit.cyl(Vector3.ZERO, Vector3(0, 0.35, 0), 0.32, 0.52, c, 10, true)
	kit.cyl(Vector3(0, 0.35, 0), Vector3(0, 0.75, 0), 0.52, 0.5, c, 10, true)
	kit.cyl(Vector3(0, 0.75, 0), Vector3(0, 0.98, 0), 0.5, 0.36, c.lightened(0.08), 10, true)
	kit.cyl(Vector3(0, 0.98, 0), Vector3(0, 1.05, 0), 0.4, 0.4, c.darkened(0.2), 10)
	kit.cyl(Vector3(0, 1.05, 0), Vector3(0, 1.06, 0), 0.33, 0.33, Color("58b6c4"), 10)
	kit.cyl(Vector3(0, 0.5, 0), Vector3(0, 0.58, 0), 0.53, 0.53, GOLD, 10)
	kit.reset()
	_shape(p + Vector3(0, 0.5, 0), Vector3(0.8, 1.0, 0.8))
	jars.append(p)

func _pot_stack(p: Vector3) -> void:
	var k := MeshKit.new()
	var cols := [Color("c96b3c"), Color("b5552f"), Color("dd8a55")]
	var y := 0.0
	for i in 4:
		var r := 0.44 - i * 0.06
		k.cyl(Vector3(0, y, 0), Vector3(0, y + 0.22, 0), r * 0.6, r, cols[i % 3], 9, true)
		k.cyl(Vector3(0, y + 0.22, 0), Vector3(0, y + 0.46, 0), r, r * 0.6, cols[i % 3], 9, true)
		k.cyl(Vector3(0, y + 0.46, 0), Vector3(0, y + 0.52, 0), r * 0.72, r * 0.72, CREAM, 9)
		y += 0.52
	var n := k.node()
	n.position = p
	add_child(n)
	pots.append({"node": n, "pos": p, "broken": false})

# ---------------------------------------------------------------- start & finish
func _start_yard() -> void:
	_z = 14.0
	_ground(32.0)
	_fence_side(32.0)
	kit.reset()
	# back wall so nobody wanders off
	_shape(Vector3(0, 5, 14.5), Vector3(20, 14, 1), Basis.IDENTITY, bounds)
	# workshop pavilion
	for x: float in [-5.4, 5.4]:
		for z: float in [8.2, 13.2]:
			kit.cyl(Vector3(x, 0, z), Vector3(x, 4.4, z), 0.18, 0.18, WOOD, 7)
			_shape(Vector3(x, 2.2, z), Vector3(0.36, 4.4, 0.36))
	kit.roof(Vector3(0, 4.4, 10.8), 13.4, 2.8, 7.0, Color("b8923e"), WOOD, 0.8)
	kit.box(Vector3(0, 0.02, 10.8), Vector3(11.6, 0.05, 6.0), Color("b9824f"))
	# trestles holding the rocket (only the rocket collides with them, carriers walk through)
	var stand := StaticBody3D.new()
	stand.collision_layer = 32
	stand.collision_mask = 0
	add_child(stand)
	for z: float in [-1.15, 1.15]:
		for s: float in [-1.0, 1.0]:
			kit.cyl(Vector3(s * 0.75, 0, z), Vector3(-s * 0.35, 1.0, z), 0.07, 0.07, WOOD2, 5)
		_shape(Vector3(0, 0.3, z), Vector3(0.9, 0.6, 0.16), Basis.IDENTITY, stand)
	# spare bamboo, powder sacks, paint pots
	for i in 7:
		kit.cyl(Vector3(-6.6 + (i % 4) * 0.28, 0.14 + (i / 4) * 0.25, 3.0), Vector3(-6.5 + (i % 4) * 0.28, 0.14 + (i / 4) * 0.25, -3.4), 0.12, 0.12, BAMBOO if i % 2 == 0 else BAMBOO2, 6)
	_shape(Vector3(-6.1, 0.3, -0.2), Vector3(1.3, 0.6, 6.4))
	for i in 4:
		kit.ball(Vector3(6.3 + (i % 2) * 0.7, 0.35, 2.2 - (i / 2) * 0.8), Vector3(0.42, 0.42, 0.36), CREAM.darkened(0.12), 8, 5)
		kit.cyl(Vector3(6.3 + (i % 2) * 0.7, 0.7, 2.2 - (i / 2) * 0.8), Vector3(6.3 + (i % 2) * 0.7, 0.86, 2.2 - (i / 2) * 0.8), 0.1, 0.16, RED, 6)
	_shape(Vector3(6.7, 0.4, 1.8), Vector3(1.4, 0.8, 1.6))
	_jar(Vector3(4.4, 0, -7.5))
	_house(Vector3(-14, 0, 2), PI * 0.5, Color("c78d57"))
	_house(Vector3(14.5, 0, -6), -PI * 0.5, Color("d3a26b"))
	_festoon(-8.0)
	_festoon(-15.0)
	for i in 6:
		_palm(Vector3((11 + rng.randf() * 14) * (1 if i % 2 == 0 else -1), 0, 12 - i * 4.5))
	path.append(Vector3(0, 0, 8))
	path.append(Vector3(0, 0, 0))
	_z = -18.0
	checkpoints.append(Vector3(0, 0, 0))
	names.append("start")
	_flush()

func _launch_field() -> void:
	var length := 60.0
	_ground(length)
	_shape(Vector3(0, 5, _z - 44.0), Vector3(20, 14, 1), Basis.IDENTITY, bounds)
	var tz := _z - 27.0
	cradle = Vector3(0, 1.4, tz + 1.6)
	_way(0, 0)
	_way(0, 12)
	path.append(Vector3(0, 0, tz + 1.8))
	kit.reset()
	# launch tower: two leaning bamboo rails on a braced frame
	var base := Vector3(0, 0.3, tz)
	var top := base + tower_dir * 15.0
	for s: float in [-0.55, 0.55]:
		kit.cyl(base + Vector3(s, 0, 0), top + Vector3(s, 0, 0), 0.14, 0.1, BAMBOO, 7)
	for i in 14:
		var p := base + tower_dir * (0.6 + i * 1.05)
		kit.cyl(p + Vector3(-0.8, 0, -0.1), p + Vector3(0.8, 0, -0.1), 0.06, 0.06, BAMBOO2, 5)
	for s: float in [-1.0, 1.0]:
		for h: float in [6.0, 11.0]:
			kit.cyl(base + tower_dir * h, Vector3(s * (1.6 + h * 0.22), 0, tz - 2.5 - h * 0.25), 0.1, 0.1, BAMBOO2, 6)
	_shape(base + Vector3(0, 2.0, -1.2), Vector3(1.6, 4.0, 0.8))
	for i in 5:
		kit.box(base + tower_dir * (13.6 + i * 0.32) + Vector3(0, 0, 0.1), Vector3(1.5 - i * 0.2, 0.1, 0.05), FLAGS[i])
	kit.box(Vector3(0, 0.03, tz + 1.2), Vector3(5.0, 0.06, 7.0), Color("b9824f"))
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 2.4, 0.07, tz + 1.2), Vector3(0.18, 0.1, 7.0), RED)
		kit.box(Vector3(0, 0.07, tz + 1.2 + s * 3.4), Vector3(5.0, 0.1, 0.18), RED)
	# brazier with burning torches
	brazier = Vector3(3.8, 0, tz + 3.5)
	kit.at(brazier)
	for i in 3:
		var a := TAU * i / 3.0
		kit.cyl(Vector3(cos(a) * 0.5, 0, sin(a) * 0.5), Vector3(cos(a) * 0.25, 0.9, sin(a) * 0.25), 0.05, 0.05, Color("3a3540"), 5)
	kit.cyl(Vector3(0, 0.8, 0), Vector3(0, 1.1, 0), 0.3, 0.48, Color("3a3540"), 8)
	kit.ball(Vector3(0, 1.1, 0), Vector3(0.36, 0.14, 0.36), Color("ff7b2e"), 8, 4)
	kit.reset()
	# mud pit for the losing team
	mud_pit = Vector3(-5.0, 0, tz + 9.5)
	_patch(mud_pit + Vector3(0, 0.03, 0), 2.7, Color("6b4530"))
	_patch(mud_pit + Vector3(0.1, 0.045, 0), 2.1, Color("7d5239"))
	for i in 14:
		var a := TAU * i / 14.0
		kit.ball(mud_pit + Vector3(cos(a) * 2.7, 0, sin(a) * 2.5), Vector3(0.45, 0.2, 0.4), Color("5c3a28"), 7, 4)
	_crowd(tz)
	# rival team's tower in the distance
	var rb := Vector3(30, 0, tz - 14)
	kit.cyl(rb, rb + tower_dir * 13.0, 0.3, 0.2, BAMBOO2, 6)
	for s: float in [-1.0, 1.0]:
		kit.cyl(rb + tower_dir * 8.0, rb + Vector3(s * 4.0, 0, -5), 0.12, 0.12, BAMBOO2, 5)
	_jar(Vector3(-3.6, 0, tz + 14.5))
	for z: float in [-3.0, -10.0]:
		_festoon(_z + z)
	for i in 8:
		_palm(Vector3((20 + rng.randf() * 18) * (1 if i % 2 == 0 else -1), 0, _z - 4 - i * 6.5))

func _crowd(tz: float) -> void:
	var k := MeshKit.new()
	var skin := Color("c98a5c")
	k.cyl(Vector3(0, 0, 0), Vector3(0, 0.62, 0), 0.3, 0.24, Color("5b3a63"), 8, true)
	k.ball(Vector3(0, 0.85, 0), Vector3(0.3, 0.36, 0.24), Color(1, 0, 1, 0), 8, 6)
	k.ball(Vector3(0, 1.32, 0), Vector3(0.23, 0.24, 0.23), skin, 8, 6)
	k.ball(Vector3(0, 1.4, 0.05), Vector3(0.25, 0.22, 0.24), Color("2a2028"), 8, 5)
	for s: float in [-1.0, 1.0]:
		k.cyl(Vector3(s * 0.26, 0.98, 0), Vector3(s * 0.5, 1.5, -0.1), 0.08, 0.07, skin, 5, true)
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = load("res://shaders/crowd.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = k.mesh(crowd_mat)
	var spots: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		for row in 4:
			for i in 17:
				var p := Vector3(s * (W + 1.4 + row * 1.15 + rng.randf() * 0.3), row * 0.32, tz + 15 - i * 1.55 + rng.randf() * 0.5)
				spots.append(Transform3D(Basis(Vector3.UP, atan2(p.x, 0.01) + rng.randf_range(-0.4, 0.4)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.15)), p))
		for row in 4:
			kit.box(Vector3(s * (W + 1.5 + row * 1.15), row * 0.32 - 0.16, tz + 2.5), Vector3(1.15, 0.33, 28), WOOD2 if row % 2 == 0 else WOOD)
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, Color.WHITE)
		var c: Color = FLAGS[rng.randi() % FLAGS.size()]
		mm.set_instance_custom_data(i, Color(c.r, c.g, c.b, rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)

# ---------------------------------------------------------------- segments
func _seg_village() -> void:
	var length := 36.0
	_ground(length)
	_fence_side(length)
	var f := 1.0 if rng.randf() < 0.5 else -1.0
	_bamboo_wall(-f * W, f * 1.2, _z - 10.5)
	_bamboo_wall(f * W, -f * 1.2, _z - 25.0)
	_way(0, 0)
	_way(f * 4.4, 8.0)
	_way(f * 4.4, 13.0)
	_way(-f * 4.4, 22.0)
	_way(-f * 4.4, 28.0)
	_way(0, 36.0)
	var cols := [Color("c78d57"), Color("d9b27c"), Color("b67a4a"), Color("8fa88a")]
	for i in 3:
		for s: float in [-1.0, 1.0]:
			_house(Vector3(s * (13.5 + rng.randf() * 2), 0, _z - 5.5 - i * 12.0), -s * PI * 0.5 + rng.randf_range(-0.2, 0.2), cols[rng.randi() % 4])
			_palm(Vector3(s * (19 + rng.randf() * 8), 0, _z - 10 - i * 12.0))
	_jar(Vector3(-f * 3.0, 0, _z - 8.8))
	# washing line: harmless, but it is right where you want to look
	kit.reset()
	var a := _pole(Vector3(-f * 7.0, 0, _z - 13.5), 3.4)
	var b := _pole(Vector3(-f * 1.2, 0, _z - 13.5), 3.4)
	kit.cyl(a, b, 0.02, 0.02, CREAM, 3)
	for i in 5:
		var p := a.lerp(b, 0.12 + i * 0.19)
		kit.box(p - Vector3(0, 0.45, 0), Vector3(0.75, 0.85, 0.04), FLAGS[(i * 2 + 1) % 6])
	# parked scooter
	kit.at(Vector3(f * 6.6, 0, _z - 20.5), 0.4)
	for z: float in [-0.6, 0.6]:
		kit.cyl(Vector3(-0.07, 0.3, z), Vector3(0.07, 0.3, z), 0.3, 0.3, Color("2d2a33"), 10)
	kit.box(Vector3(0, 0.45, 0), Vector3(0.28, 0.18, 0.9), Color("d6478c"))
	kit.box(Vector3(0, 0.72, 0.3), Vector3(0.3, 0.14, 0.7), Color("2d2a33"))
	kit.box(Vector3(0, 0.75, -0.5), Vector3(0.3, 0.6, 0.14), Color("d6478c"))
	kit.cyl(Vector3(-0.35, 1.08, -0.48), Vector3(0.35, 1.08, -0.48), 0.04, 0.04, Color("2d2a33"), 5)
	kit.reset()
	_shape(Vector3(f * 6.6, 0.5, _z - 20.5), Vector3(0.7, 1.0, 1.8))
	_festoon(_z - 17.5)
	_z -= length

func _seg_market() -> void:
	var length := 36.0
	_ground(length)
	var tops := [Color("e8432e"), Color("2f9e8f"), Color("f7b32b"), Color("3b6fc4")]
	for i in 5:
		for s: float in [-1.0, 1.0]:
			var p := Vector3(s * 5.4, 0, _z - 5.0 - i * 6.6)
			var c: Color = tops[rng.randi() % 4]
			kit.at(p)
			for x: float in [-1.6, 1.6]:
				for z: float in [-2.2, 2.2]:
					kit.cyl(Vector3(x, 0, z), Vector3(x, 3.1 if x * s < 0 else 2.6, z), 0.06, 0.06, WOOD, 5)
			for j in 6:
				var z0 := -2.5 + j * 0.834
				var hi := 3.1
				var lo := 2.6
				var q: Array[Vector3] = []
				for xx: float in [-1.0, 1.0]:
					for y: float in [0.0, 0.07]:
						for zz: float in [z0, z0 + 0.834]:
							q.append(Vector3(xx * 1.9, (hi if xx * s < 0 else lo) + y, zz))
				kit.hull8(q, c if j % 2 == 0 else CREAM)
			kit.box(Vector3(0, 0.45, 0), Vector3(2.6, 0.9, 4.0), WOOD2)
			kit.box(Vector3(0, 0.93, 0), Vector3(2.8, 0.08, 4.2), CREAM)
			for j in 14:
				var fc: Color = [Color("e8432e"), Color("f7b32b"), Color("7fb03a"), Color("d6478c"), Color("ff8f3f")][(j + i) % 5]
				kit.ball(Vector3(-1.0 + (j % 4) * 0.62, 1.1, -1.6 + (j / 4) * 0.95), Vector3.ONE * rng.randf_range(0.17, 0.26), fc, 6, 4)
			kit.reset()
			_shape(p + Vector3(0, 0.5, 0), Vector3(2.8, 1.0, 4.2))
			_shape(p + Vector3(0, 3.6, 0), Vector3(3.6, 1.6, 4.8), Basis.IDENTITY)
			if night:
				_lantern(p + Vector3(-s * 1.75, 2.45, 0))
	# pots crowd the lane from alternating sides
	_way(0, 0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	for i in 6:
		var z := 4.5 + i * 5.2
		_pot_stack(Vector3(side * 1.25, 0, _z - z))
		_pot_stack(Vector3(side * 2.15, 0, _z - z - 0.7))
		if tier > 0 or night:
			_pot_stack(Vector3(-side * 3.0, 0, _z - z - 1.4))
		_way(-side * 0.75, z)
		side = -side
	_way(0, 36.0)
	_jar(Vector3(3.3, 0, _z - 35.0))
	for i in 4:
		_palm(Vector3((12 + rng.randf() * 12) * (1 if i % 2 == 0 else -1), 0, _z - 4 - i * 8))
	_z -= length

func _seg_river() -> void:
	var bank := 5.0
	var span := 20.0
	_ground(bank)
	_way(0, 0)
	_way(0, 4.5)
	_z -= bank
	# water and river bed
	var wm := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(150, span + 0.4)
	wm.mesh = pl
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/water.gdshader")
	wm.material_override = sm
	wm.position = Vector3(0, -0.85, _z - span * 0.5)
	add_child(wm)
	rivers.append(AABB(Vector3(-75, -6, _z - span), Vector3(150, 5.2, span)))
	_shape(Vector3(0, -3.5, _z - span * 0.5), Vector3(150, 1, span))
	_walls(span)
	for s: float in [0.0, 1.0]:
		for i in 26:
			var x := rng.randf_range(-40, 40)
			if absf(x) < 3.0:
				continue
			kit.ball(Vector3(x, -0.75, _z - s * span + (s * 2.0 - 1.0) * rng.randf_range(0.1, 0.7)), Vector3.ONE * rng.randf_range(0.3, 0.8), Color("8d8794").lightened(rng.randf() * 0.15), 6, 4, false)
	# bridge: planks in two halves; pale ones are rotten
	var n := int(span / 0.5)
	var last_bad := -5
	for i in n:
		var z := _z - (i + 0.5) * span / n
		var bad := -1
		if i > 3 and i < n - 4 and i - last_bad > (5 if tier == 0 else 3) and rng.randf() < 0.32 + tier * 0.11:
			bad = rng.randi() % 2
			last_bad = i
		for h in 2:
			var c := Vector3(-0.92 if h == 0 else 0.92, -0.06, z)
			var col := WOOD2.lerp(WOOD, rng.randf() * 0.6)
			if h == bad:
				_rotten_plank(c)
			else:
				kit.box(c, Vector3(1.82, 0.12, 0.46), col, Basis(Vector3.UP, rng.randf_range(-0.03, 0.03)))
				_shape(c - Vector3(0, 0.1, 0), Vector3(1.84, 0.32, span / n + 0.01))
	kit.reset()
	for s: float in [-1.0, 1.0]:
		kit.cyl(Vector3(s * 0.9, -0.22, _z + 0.3), Vector3(s * 0.9, -0.22, _z - span - 0.3), 0.12, 0.12, WOOD, 6)
		for i in 9:
			var z := _z - i * span / 8.0
			kit.cyl(Vector3(s * 1.95, -3, z), Vector3(s * 1.95, 1.0, z), 0.1, 0.09, BAMBOO2, 6)
			if i < 8:
				var z2 := z - span / 8.0
				var mid := Vector3(s * 1.95, 0.55, (z + z2) * 0.5)
				kit.cyl(Vector3(s * 1.95, 0.85, z), mid, 0.035, 0.035, CREAM, 4)
				kit.cyl(mid, Vector3(s * 1.95, 0.85, z2), 0.035, 0.035, CREAM, 4)
	_way(0, 0)
	_way(0, span)
	_z -= span
	_ground(bank)
	_way(0, bank)
	_jar(Vector3(3.4, 0, _z - 2.2))
	_z -= bank

func _rotten_plank(c: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = L_WORLD
	b.collision_mask = 0
	b.position = c
	var k := MeshKit.new()
	k.box(Vector3.ZERO, Vector3(1.8, 0.1, 0.42), Color("e6d9a8"))
	k.box(Vector3(0.2, 0.055, 0), Vector3(0.08, 0.012, 0.4), Color("6b5a3a"), Basis(Vector3.UP, 0.7))
	k.box(Vector3(-0.35, 0.055, 0), Vector3(0.06, 0.012, 0.36), Color("6b5a3a"), Basis(Vector3.UP, -0.5))
	b.add_child(k.node())
	var sh := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.82, 0.2, 0.5)
	sh.shape = bs
	sh.position.y = -0.05
	b.add_child(sh)
	add_child(b)
	planks.append({"node": b, "pos": c, "t": -1.0, "shape": sh})

func _dike(a: Vector3, b: Vector3) -> void:
	var d := (b - a)
	d.y = 0
	d = d.normalized()
	var r := Vector3(-d.z, 0, d.x)
	a -= d * 0.7
	b += d * 0.7
	var tw := 0.95
	var bw := 1.55
	var p: Array[Vector3] = [
		a - r * bw + Vector3(0, -0.6, 0), b - r * bw + Vector3(0, -0.6, 0), a - r * tw, b - r * tw,
		a + r * bw + Vector3(0, -0.6, 0), b + r * bw + Vector3(0, -0.6, 0), a + r * tw, b + r * tw]
	_hull(p, Color("a5713f"), Color("a9b84f"))

func _seg_paddy() -> void:
	var length := 38.0
	var f := 1.0 if rng.randf() < 0.5 else -1.0
	# sunken wet field
	kit.box(Vector3(0, -0.9, _z - length * 0.5), Vector3(140, 1.0, length), Color("6d5a3c"))
	_shape(Vector3(0, -0.9, _z - length * 0.5), Vector3(140, 1.0, length))
	for i in 26:
		_patch(Vector3(rng.randf_range(-24, 24), -0.392 + i * 0.0005, _z - rng.randf_range(2, length - 2)), rng.randf_range(0.8, 2.4), Color("7fa6a3") if i % 2 == 0 else Color("5e7f80"))
	muds.append(AABB(Vector3(-70, -0.6, _z - length), Vector3(140, 0.5, length)))
	_walls(length)
	var pts: Array[Vector3] = []
	for q: Vector2 in [Vector2(0, 0), Vector2(0, 4), Vector2(f * 4.2, 11), Vector2(f * 4.2, 17), Vector2(-f * 4.2, 26), Vector2(-f * 4.2, 31), Vector2(0, 36), Vector2(0, 38)]:
		pts.append(Vector3(q.x, 0, _z - q.y))
		path.append(pts[pts.size() - 1])
	for i in pts.size() - 1:
		_dike(pts[i], pts[i + 1])
	for s: float in [-1.0, 1.0]:
		_dike(Vector3(s * 8.6, 0, _z), Vector3(s * 8.6, 0, _z - length))
		for zz: float in [12.0, 26.0]:
			_dike(Vector3(s * 9, 0, _z - zz), Vector3(s * 50, 0, _z - zz))
	for x in range(-24, 25):
		for j in range(1, int(length / 1.1)):
			var p := Vector3(x * 1.05 + rng.randf_range(-0.15, 0.15), -0.42, _z - j * 1.1)
			var near := false
			for i in pts.size() - 1:
				if Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0, p.z), pts[i], pts[i + 1]).distance_to(Vector3(p.x, 0, p.z)) < 1.6:
					near = true
			if not near and absf(absf(p.x) - 8.6) > 1.5:
				_rice.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)), p))
	# scarecrow
	kit.at(Vector3(-f * 5.2, -0.4, _z - 12.0))
	kit.cyl(Vector3.ZERO, Vector3(0, 2.2, 0), 0.06, 0.06, WOOD, 5)
	kit.cyl(Vector3(-0.9, 1.5, 0), Vector3(0.9, 1.5, 0), 0.05, 0.05, WOOD, 5)
	kit.box(Vector3(0, 1.25, 0), Vector3(0.7, 0.8, 0.2), RED)
	kit.ball(Vector3(0, 1.95, 0), Vector3.ONE * 0.26, CREAM, 8, 6)
	kit.cyl(Vector3(0, 2.05, 0), Vector3(0, 2.5, 0), 0.6, 0.0, BAMBOO, 9)
	kit.reset()
	for i in 5:
		_palm(Vector3((26 + rng.randf() * 14) * (1 if i % 2 == 0 else -1), -0.4, _z - 4 - i * 7))
	_z -= length

func _seg_buffalo() -> void:
	var length := 38.0
	_ground(length)
	_fence_side(length)
	_way(0, 0)
	_way(2.5, 12)
	_way(-2.5, 25)
	_way(0, 38)
	kit.reset()
	for i in 5:
		var p := Vector3([5.6, -5.8, 5.2, -5.2, 6.0][i], 0, _z - 5.0 - i * 6.8)
		kit.cyl(p, p + Vector3(0, 1.3, 0), 1.1, 1.15, Color("e8c565"), 10)
		kit.cyl(p + Vector3(0, 1.3, 0), p + Vector3(0, 2.1, 0), 1.15, 0.1, Color("d9ae4a"), 10)
		_shape(p + Vector3(0, 0.8, 0), Vector3(1.9, 1.6, 1.9))
	for i in mini(1 + tier, 3):
		buffalo_spots.append(Vector3(4.5 if i % 2 == 0 else -4.5, 0, _z - 14.0 - i * 7.0))
	_jar(Vector3(-3.0, 0, _z - 2.0))
	for i in 5:
		_palm(Vector3((12 + rng.randf() * 16) * (1 if i % 2 == 0 else -1), 0, _z - 3 - i * 7.5))
	_z -= length

func _temple_wall(z: float, gap_x: float) -> void:
	var g := 1.75 if tier < 2 else 2.2
	var h := 3.3
	for s: float in [-1.0, 1.0]:
		var edge := gap_x + s * g
		var far := s * (W + 1.0)
		var w := absf(far - edge)
		if w < 0.3:
			continue
		var c := (edge + far) * 0.5
		solid(Vector3(c, h * 0.5, z), Vector3(w, h, 0.6), CREAM)
		kit.box(Vector3(c, 0.2, z), Vector3(w + 0.05, 0.4, 0.75), RED)
		kit.box(Vector3(c, h + 0.08, z), Vector3(w + 0.1, 0.22, 0.9), Color("a8472f"))
		kit.box(Vector3(c, h + 0.24, z), Vector3(w + 0.1, 0.1, 0.3), GOLD)
		kit.box(Vector3(edge, h * 0.5 + 0.2, z), Vector3(0.5, h + 0.4, 0.85), GOLD)
		_shape(Vector3(c, h + 2.0, z), Vector3(w, 4.0, 0.6))
	# gate roof, high enough for a rocket carried overhead
	for i in 3:
		kit.at(Vector3(gap_x, h + 0.7 + i * 0.75, z), PI * 0.5)
		kit.roof(Vector3.ZERO, 2.6 - i * 0.6, 1.2, 5.6 - i * 1.5, Color("b8402c") if i % 2 == 0 else Color("2f7d5f"), GOLD, 0.8)
	kit.at(Vector3(gap_x, 0, z))
	kit.box(Vector3(0, h + 0.5, 0), Vector3(4.0, 0.35, 0.6), GOLD)
	kit.reset()
	_shape(Vector3(gap_x, h + 2.2, z), Vector3(4.0, 3.6, 0.6))

func _seg_temple() -> void:
	var length := 36.0
	_ground(length)
	var f := 1.0 if rng.randf() < 0.5 else -1.0
	_temple_wall(_z - 8.0, f * 3.6)
	_temple_wall(_z - 26.0, -f * 3.6)
	_way(0, 0)
	_way(f * 3.6, 5.0)
	_way(f * 3.6, 12.0)
	_way(-f * 3.6, 21.5)
	_way(-f * 3.6, 30.0)
	_way(0, 36.0)
	# the sim (ordination hall) beside the courtyard
	kit.at(Vector3(-17, 0, _z - 17.0), PI * 0.5)
	kit.box(Vector3(0, 0.5, 0), Vector3(9, 1.0, 14), CREAM.darkened(0.08))
	kit.box(Vector3(0, 2.6, -0.4), Vector3(6.6, 3.4, 10.5), CREAM)
	for x: float in [-3.4, -1.2, 1.2, 3.4]:
		kit.cyl(Vector3(x, 1, 6.1), Vector3(x, 4.6, 6.1), 0.24, 0.2, GOLD, 8, true)
	kit.box(Vector3(0, 2.4, 4.9), Vector3(1.6, 2.8, 0.2), RED)
	for i in 3:
		kit.roof(Vector3(0, 4.3 + i * 1.15, 0.2), 10.4 - i * 2.4, 3.2 - i * 0.2, 14.0 - i * 2.6, Color("b8402c") if i != 1 else Color("2f7d5f"), GOLD, 1.0)
	kit.reset()
	# stupa on the other side
	kit.at(Vector3(15, 0, _z - 16.0))
	for i in 3:
		kit.box(Vector3(0, 0.35 + i * 0.7, 0), Vector3(5.4 - i * 1.2, 0.7, 5.4 - i * 1.2), CREAM if i < 2 else GOLD)
	kit.cyl(Vector3(0, 2.1, 0), Vector3(0, 3.6, 0), 1.1, 1.3, GOLD, 10, true)
	kit.cyl(Vector3(0, 3.6, 0), Vector3(0, 7.6, 0), 1.3, 0.05, GOLD, 10, true)
	kit.reset()
	# naga guardians along the walls
	for s: float in [-1.0, 1.0]:
		var prev := Vector3(s * 6.9, 0.3, _z - 11.0)
		for i in 14:
			var p := Vector3(s * 6.9, 0.55 + sin(i * 0.9) * 0.3, _z - 11.0 - (i + 1) * 0.85)
			kit.cyl(prev, p, 0.26, 0.26, Color("2f9e6b") if i % 2 == 0 else GOLD, 7, true)
			prev = p
		kit.cyl(prev, prev + Vector3(0, 1.0, -0.2), 0.26, 0.3, Color("2f9e6b"), 7, true)
		kit.ball(prev + Vector3(0, 1.15, -0.4), Vector3(0.3, 0.3, 0.5), Color("2f9e6b"), 8, 5)
		kit.cyl(prev + Vector3(0, 1.3, -0.2), prev + Vector3(0, 2.0, 0.1), 0.16, 0.01, GOLD, 5)
	_shape(Vector3(-6.9, 0.6, _z - 17.0), Vector3(0.6, 1.2, 12.5))
	_shape(Vector3(6.9, 0.6, _z - 17.0), Vector3(0.6, 1.2, 12.5))
	_jar(Vector3(-f * 2.0, 0, _z - 10.0))
	_z -= length

func _seg_hill() -> void:
	var up := 13.0
	var flat := 9.0
	var down := 14.0
	var h := 3.4
	var length := up + flat + down + 2.0
	_ground(length)
	var prof: Array[Vector2] = [Vector2(1, 0), Vector2(1 + up, h), Vector2(1 + up + flat, h), Vector2(1 + up + flat + down, 0)]
	for i in 3:
		var a := prof[i]
		var b := prof[i + 1]
		var p: Array[Vector3] = []
		for x: float in [-30.0, 30.0]:
			for y in 2:
				for q: Vector2 in [a, b]:
					p.append(Vector3(x, (q.y if y == 1 else -0.4), _z - q.x))
		_hull(p, Color("b87b45"), Color("a3b34c"))
		var q0: Array[Vector3] = []
		for x: float in [-3.2, 3.2]:
			for y: float in [-0.2, 0.012]:
				for q: Vector2 in [a, b]:
					q0.append(Vector3(x + rng.randf_range(-0.4, 0.4), q.y + y, _z - q.x))
		kit.hull8(q0, DIRT)
	_way(0, 0)
	_way(0, 1)
	_way(0, 1 + up, h)
	_way(0, 1 + up + flat, h)
	_way(0, 1 + up + flat + down)
	_way(0, length)
	# kids with firecrackers on both shoulders of the hill top
	kit.reset()
	var ctr := _z - 1 - up - flat * 0.5
	for s: float in [-1.0, 1.0]:
		for i in 3:
			_kid(Vector3(s * (W + 1.0), h, ctr - 2.5 + i * 2.5), -s * PI * 0.5)
	cracker_zones.append({"z0": ctr + 7.0, "z1": ctr - 9.0, "y": h, "x": W + 1.0, "z": ctr})
	for i in 5:
		var s := 1.0 if i % 2 == 0 else -1.0
		_shape(Vector3(s * 5.4, h * 0.5 + 0.6, _z - 2.5 - i * 1.0), Vector3(0.1, 0.1, 0.1))
	for i in 6:
		_palm(Vector3((11 + rng.randf() * 14) * (1 if i % 2 == 0 else -1), h * 0.5, _z - 9 - i * 4.0))
	_z -= length

## Palm grove: a slalom between trunks, with monkeys overhead who disapprove.
func _seg_grove() -> void:
	var length := 38.0
	_ground(length)
	_way(0, 0)
	var f := 1.0 if rng.randf() < 0.5 else -1.0
	var perches: Array[Vector3] = []
	for i in 5:
		var z := 5.0 + i * 6.8
		var p := Vector3(f * 1.7, 0, _z - z)
		_palms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
		_shape(p + Vector3(0, 3, 0), Vector3(0.6, 6.0, 0.6))
		var q := Vector3(-f * 6.4, 0, _z - z + 2.0)
		_palms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 1.1), q))
		_shape(q + Vector3(0, 3, 0), Vector3(0.6, 6.0, 0.6))
		_monkey(p + Vector3(0, 4.6, 0), 0.0 if i % 2 == 0 else PI)
		perches.append(p + Vector3(0, 5.2, 0))
		_way(-f * 1.5, z)
		f = -f
	_way(0, length)
	monkey_zones.append({"z0": _z - 1.0, "z1": _z - length + 2.0, "perches": perches})
	kit.reset()
	for i in 12:
		var x := rng.randf_range(3.6, 7.4) * (1.0 if i % 2 == 0 else -1.0)
		kit.ball(Vector3(x, 0.14, _z - 2 - i * 2.9), Vector3.ONE * 0.18, Color("7a5230") if i % 3 else Color("7a9a3a"), 7, 5)
	for i in 14:
		var s := 1.0 if i % 2 == 0 else -1.0
		_palm(Vector3(s * (W + 1.5 + rng.randf() * 15), 0, _z - 1.5 - i * 2.6))
	_jar(Vector3(-3.4 * f, 0, _z - 1.6))
	_z -= length

func _monkey(p: Vector3, yaw: float) -> void:
	kit.at(p, yaw)
	var c := Color("7a5236")
	var face_c := Color("e0b48a")
	kit.ball(Vector3(0, 0, -0.38), Vector3(0.24, 0.3, 0.22), c, 9, 6)
	kit.ball(Vector3(0, -0.02, -0.52), Vector3(0.15, 0.2, 0.12), face_c, 8, 5)
	kit.ball(Vector3(0, 0.42, -0.42), Vector3(0.23, 0.22, 0.21), c, 9, 6)
	kit.ball(Vector3(0, 0.38, -0.57), Vector3(0.16, 0.15, 0.1), face_c, 8, 5)
	for s: float in [-1.0, 1.0]:
		kit.ball(Vector3(s * 0.24, 0.44, -0.4), Vector3(0.06, 0.09, 0.08), face_c, 6, 4)
		kit.ball(Vector3(s * 0.07, 0.45, -0.65), Vector3.ONE * 0.05, Color.WHITE, 6, 4)
		kit.ball(Vector3(s * 0.07, 0.45, -0.69), Vector3.ONE * 0.028, Color("17121a"), 5, 4)
		kit.cyl(Vector3(s * 0.2, -0.15, -0.35), Vector3(s * 0.16, -0.3, 0.05), 0.07, 0.06, c, 5)
	kit.cyl(Vector3(-0.2, 0.15, -0.4), Vector3(-0.18, 0.05, 0.0), 0.06, 0.05, c, 5)
	kit.cyl(Vector3(0.2, 0.15, -0.4), Vector3(0.42, 0.6, -0.5), 0.06, 0.05, c, 5)
	kit.ball(Vector3(0.45, 0.72, -0.52), Vector3.ONE * 0.16, Color("7a9a3a"), 7, 5)
	kit.cyl(Vector3(0, -0.2, -0.2), Vector3(0.3, -0.75, -0.25), 0.04, 0.03, c, 5)
	kit.reset()

## Two buffalo-less rice mills. The low arm sweeps ankles, the high one sweeps rockets.
func _seg_mill() -> void:
	var length := 42.0
	_ground(length)
	_fence_side(length)
	var f := 1.0 if rng.randf() < 0.5 else -1.0
	_way(0, 0)
	_way(-f * 0.6, 11.0)
	_way(f * 0.6, 30.0)
	_way(0, length)
	_mill(Vector3(f * 5.6, 0, _z - 11.0), 0.3, 7.4, 2, f * 0.95)
	_mill(Vector3(-f * 5.6, 0, _z - 30.0), 2.12, 7.4, 1, -f * 0.7)
	kit.reset()
	# rice stacks close off the far side, so nobody just walks around the arm
	for q: Array in [[-f, 11.0], [f, 30.0]]:
		for i in 3:
			var p := Vector3(q[0] * 5.4, 0, _z - q[1] + (i - 1) * 3.0)
			kit.box(p + Vector3(0, 0.55, 0), Vector3(4.6, 1.1, 2.7), Color("e8c565") if i % 2 == 0 else Color("dcb552"))
			kit.box(p + Vector3(0, 1.4, 0), Vector3(3.6, 0.7, 2.1), Color("d9ae4a"))
			_shape(p + Vector3(0, 1.2, 0), Vector3(4.6, 2.4, 2.9))
	_jar(Vector3(f * 3.2, 0, _z - 20.5))
	for i in 5:
		_palm(Vector3((12 + rng.randf() * 16) * (1 if i % 2 == 0 else -1), 0, _z - 3 - i * 8.5))
	_z -= length

func _mill(p: Vector3, y: float, l: float, arms: int, speed: float) -> void:
	kit.at(p)
	kit.cyl(Vector3.ZERO, Vector3(0, 0.22, 0), 1.25, 1.2, Color("8d8794"), 12)
	kit.cyl(Vector3(0, 0.2, 0), Vector3(0, 3.0, 0), 0.2, 0.16, WOOD, 8, true)
	kit.cyl(Vector3(0, 2.75, 0), Vector3(0, 4.2, 0), 1.9, 0.05, Color("b8923e"), 10, true)
	kit.ball(Vector3(0, 4.2, 0), Vector3.ONE * 0.16, GOLD, 6, 4)
	kit.reset()
	_shape(p + Vector3(0, 1.5, 0), Vector3(0.9, 3.0, 0.9))
	var k := MeshKit.new()
	for a in arms:
		var d := Vector3(cos(TAU * a / arms), 0, sin(TAU * a / arms))
		var n := 8
		for i in n:
			k.cyl(d * l * i / n, d * l * (i + 1) / n, 0.13, 0.13, Color("e8432e") if i % 2 == 0 else CREAM, 8, true)
		k.ball(d * l, Vector3.ONE * 0.2, GOLD, 8, 5)
	var nd := k.node()
	nd.position = p + Vector3(0, y, 0)
	add_child(nd)
	mills.append({"pos": p, "y": y, "len": l, "arms": arms, "speed": speed, "phase": rng.randf() * TAU, "node": nd})

## Practice yard: a gentle bend, a few pots to respect, a jar, then the launch field.
func _seg_train() -> void:
	var length := 34.0
	_ground(length)
	_fence_side(length)
	_way(0, 0)
	_way(2.2, 9)
	_way(-2.2, 19)
	_way(0, 28)
	_way(0, length)
	for i in 4:
		_pot_stack(Vector3([-1.6, -2.4, 1.6, 2.4][i], 0, _z - [9.0, 9.6, 19.0, 19.6][i]))
	_jar(Vector3(3.4, 0, _z - 25.0))
	_festoon(_z - 14.0)
	for i in 3:
		for s: float in [-1.0, 1.0]:
			_palm(Vector3(s * (11 + rng.randf() * 8), 0, _z - 4 - i * 10.0))
	_z -= length

func _kid(p: Vector3, yaw: float) -> void:
	kit.at(p, yaw)
	var skin := Color("c98a5c")
	kit.cyl(Vector3.ZERO, Vector3(0, 0.4, 0), 0.2, 0.18, Color("3b6fc4"), 7, true)
	kit.ball(Vector3(0, 0.6, 0), Vector3(0.22, 0.27, 0.2), FLAGS[rng.randi() % 6], 8, 5)
	kit.ball(Vector3(0, 1.0, 0), Vector3.ONE * 0.24, skin, 8, 6)
	kit.ball(Vector3(0, 1.08, 0.04), Vector3(0.25, 0.2, 0.24), Color("2a2028"), 8, 5)
	kit.cyl(Vector3(0.2, 0.75, 0), Vector3(0.4, 1.25, -0.1), 0.06, 0.05, skin, 5)
	kit.cyl(Vector3(0.4, 1.2, -0.1), Vector3(0.42, 1.5, -0.12), 0.05, 0.05, RED, 5)
	kit.reset()

# ---------------------------------------------------------------- backdrop
func _scenery() -> void:
	# limestone karsts, like the ones around Vang Vieng
	kit = MeshKit.new()
	for i in 34:
		var s := 1.0 if i % 2 == 0 else -1.0
		var z := 30.0 + _z * 0.5 * 0.0 - i * absf(_z - 110.0) / 32.0
		var x := s * rng.randf_range(85, 135)
		_karst(Vector3(x, -2, z), rng.randf_range(24, 58), rng.randf_range(10, 20))
	for i in 9:
		_karst(Vector3(-120 + i * 30 + rng.randf_range(-8, 8), -2, _z - 175 - rng.randf() * 30), rng.randf_range(35, 75), rng.randf_range(15, 25))
	for i in 7:
		_karst(Vector3(-105 + i * 35 + rng.randf_range(-8, 8), -2, 110 + rng.randf() * 20), rng.randf_range(35, 60), rng.randf_range(15, 25))
	kit.reset()
	kit.box(Vector3(0, -7.0, _z * 0.5), Vector3(1400, 8.0, absf(_z) + 1300), Color("86a848"))
	_flush()

func _clouds() -> void:
	var k := MeshKit.new()
	for b: Array in [[Vector3.ZERO, Vector3(5, 2.6, 3.6)], [Vector3(4.6, -0.5, 0.6), Vector3(3.6, 1.9, 2.8)], [Vector3(-4.8, -0.6, -0.4), Vector3(3.8, 1.8, 2.8)], [Vector3(1.4, 1.5, 0.3), Vector3(3.2, 2.1, 2.6)]]:
		k.ball(b[0], b[1], Color("fffaf2"), 10, 7)
	var list: Array[Transform3D] = []
	for i in 22:
		var a := i * 2.4
		var r := rng.randf_range(34, 120)
		list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 2.0)), Vector3(cos(a) * r, rng.randf_range(42, 150), cradle.z - 10 + sin(a) * r)))
	var m: StandardMaterial3D = MeshKit.material().duplicate()
	m.emission_enabled = true
	m.emission = Color("fff3e6")
	m.emission_energy_multiplier = 0.34
	if night or storm:
		m.albedo_color = Color("5f6a8c") if night else Color("9aa1b0")
		m.emission_energy_multiplier = 0.03 if night else 0.12
	_multi(k.mesh(m), list)

func _karst(p: Vector3, h: float, r: float) -> void:
	kit.reset()
	var n := 9
	var prev: Array[Vector3] = []
	var levels := [[0.0, 1.0], [0.35, 0.92], [0.7, 0.74], [0.9, 0.45], [1.0, 0.12]]
	for li in levels.size():
		var ring: Array[Vector3] = []
		for i in n:
			var a := TAU * i / n
			var rr: float = r * float(levels[li][1]) * rng.randf_range(0.82, 1.15)
			ring.append(p + Vector3(cos(a) * rr, h * float(levels[li][0]) + rng.randf_range(-1, 1) * (0.0 if li == 0 else 1.2), sin(a) * rr))
		if li > 0:
			for i in n:
				var j := (i + 1) % n
				var rock := rng.randf() < 0.35 and li < 3
				var col := Color("8f8d9c") if rock else Color("4a7558").lerp(Color("659066"), rng.randf())
				kit.face([prev[i], prev[j], ring[j]], p + Vector3(0, h * 0.4, 0), col)
				kit.face([prev[i], ring[j], ring[i]], p + Vector3(0, h * 0.4, 0), col)
		prev = ring
	var cap: Array = []
	cap.append_array(prev)
	kit.face(cap, p, Color("659066"))

func _multi(mesh: Mesh, list: Array[Transform3D], shadows := false) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _multis() -> void:
	var sway := ShaderMaterial.new()
	sway.shader = load("res://shaders/sway.gdshader")
	var k := MeshKit.new()
	for i in 7:
		var a := TAU * i / 7.0
		var d := Vector3(cos(a), 0, sin(a))
		var r := Vector3(-d.z, 0, d.x) * 0.05
		var tip := d * (0.18 + 0.1 * (i % 3)) + Vector3(0, 0.75 + 0.15 * (i % 2), 0)
		k.face([d * 0.04 - r, d * 0.04 + r, tip], Vector3(0, 0.2, 0) - d, Color("9dbb3f") if i % 2 == 0 else Color("c4cc52"))
	_multi(k.mesh(sway), _rice)
	k = MeshKit.new()
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		var r := Vector3(-d.z, 0, d.x) * 0.045
		k.face([d * 0.05 - r, d * 0.05 + r, d * 0.24 + Vector3(0, 0.42, 0)], Vector3(0, 0.1, 0) - d, Color("6d9437") if i % 2 == 0 else Color("a5c255"))
	_multi(k.mesh(sway), _grass)
	k = MeshKit.new()
	var prev := Vector3.ZERO
	for i in 7:
		var y := (i + 1) * 0.95
		var p := Vector3(sin(y * 0.25) * 0.55, y, 0)
		k.cyl(prev, p, 0.24 - i * 0.015, 0.2 - i * 0.015, Color("9c7650") if i % 2 == 0 else Color("8a6644"), 7)
		prev = p
	for i in 9:
		var a := TAU * i / 9.0
		var d := Vector3(cos(a), 0, sin(a))
		var r := Vector3(-d.z, 0, d.x)
		var last := prev
		for j in 4:
			var t := (j + 1) / 4.0
			var q := prev + d * 2.7 * t + Vector3(0, 0.9 * sin(t * 2.6) - 1.3 * t * t, 0)
			var w0 := 0.42 * sin(PI * (0.15 + 0.8 * (t - 0.25)))
			var w1 := 0.42 * sin(PI * minf(1.0, 0.15 + 0.85 * t)) + 0.01
			var cc := Color("4f8f3a") if i % 2 == 0 else Color("68a742")
			k.face([last - r * w0, last + r * w0, q + r * w1, q - r * w1], last - Vector3.UP * 3, cc)
			k.face([last - r * w0, last + r * w0, q + r * w1, q - r * w1], last + Vector3.UP * 3, cc.darkened(0.2))
			last = q
	for i in 4:
		k.ball(prev + Vector3(cos(i * 1.6) * 0.28, -0.2, sin(i * 1.6) * 0.28), Vector3.ONE * 0.18, Color("7a9a3a"), 6, 4)
	_multi(k.mesh(), _palms, true)
