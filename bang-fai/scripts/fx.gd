class_name Fx
extends RefCounted
## CPU particles only, so the effects look the same on old laptops and in a browser.

static func _p(parent: Node3D, pos: Vector3, amount: int, life: float, size: float, cols: Array, mat_add := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	var m := SphereMesh.new()
	m.radius = size
	m.height = size * 2.0
	m.radial_segments = 7
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	if mat_add:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material = mat
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	var off := PackedFloat32Array()
	for i in cols.size():
		off.append(float(i) / maxf(1.0, cols.size() - 1))
	g.offsets = off
	g.colors = PackedColorArray(cols)
	p.color_ramp = g
	parent.add_child(p)
	return p

static func _curve(p: CPUParticles3D, a: float, b: float, c: float) -> void:
	var cv := Curve.new()
	cv.max_value = maxf(1.0, maxf(a, maxf(b, c)))
	cv.add_point(Vector2(0, a))
	cv.add_point(Vector2(0.4, b))
	cv.add_point(Vector2(1, c))
	p.scale_amount_curve = cv

static func sparks(parent: Node3D, pos: Vector3, amount := 46) -> CPUParticles3D:
	var p := _p(parent, pos, amount, 0.55, 0.035, [Color("fff3b0"), Color("ffb02e"), Color("ff5a1f")])
	p.direction = Vector3(0, 0.6, 1)
	p.spread = 50
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -12, 0)
	_curve(p, 1.0, 0.8, 0.0)
	return p

static func flame(parent: Node3D, pos: Vector3, r: float) -> CPUParticles3D:
	var p := _p(parent, pos, 60, 0.3, r * 0.75, [Color("fff7cf"), Color("ffc23d"), Color("ff6a1f"), Color("b3321c")])
	p.direction = Vector3(0, 0, 1)
	p.spread = 9
	p.initial_velocity_min = 9.0
	p.initial_velocity_max = 14.0
	p.gravity = Vector3.ZERO
	_curve(p, 1.0, 0.8, 0.0)
	return p

static func smoke(parent: Node3D, pos: Vector3, r: float) -> CPUParticles3D:
	var p := _p(parent, pos, 90, 1.9, r * 1.1, [Color("ffe9c9"), Color("f3e3d3"), Color("d9cdd0"), Color("c9bfc9")])
	p.direction = Vector3(0, 0, 1)
	p.spread = 24
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, 1.2, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	_curve(p, 0.4, 1.7, 0.0)
	return p

static func steam(parent: Node3D, length: float) -> CPUParticles3D:
	var p := _p(parent, Vector3.ZERO, 40, 1.0, 0.16, [Color.WHITE, Color("e6f4f5")])
	p.one_shot = true
	p.explosiveness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.2, 0.2, length * 0.4)
	p.direction = Vector3.UP
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, 1.0, 0)
	_curve(p, 0.6, 1.4, 0.0)
	return p

static func burst(parent: Node3D, pos: Vector3, cols: Array, amount := 40, speed := 8.0, size := 0.14, life := 0.9, grav := -14.0) -> void:
	var p := _p(parent, Vector3.ZERO, amount, life, size, cols)
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0 if grav > -5.0 else 80.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, grav, 0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	_curve(p, 1.0, 0.9, 0.0)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)

## Rain or wind: thin boxes streaming through a box around the camera.
static func streaks(parent: Node3D, amount: int, size: Vector3, area: Vector3, vel: Vector3, col: Color, life: float) -> CPUParticles3D:
	var p := _p(parent, Vector3.ZERO, amount, life, 0.02, [Color(col, 0.0), col, Color(col, 0.0)])
	var m := BoxMesh.new()
	m.size = size
	var mat: StandardMaterial3D = (p.mesh as SphereMesh).material
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.mesh = m
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = area
	p.direction = vel.normalized()
	p.spread = 0.0
	p.initial_velocity_min = vel.length() * 0.9
	p.initial_velocity_max = vel.length() * 1.1
	p.gravity = Vector3.ZERO
	return p

## Red landing marker for falling things.
static func ring(parent: Node3D, pos: Vector3, r: float) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = 0.02
	m.radial_segments = 24
	m.rings = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.16, 0.1, 0.55)
	mat.disable_fog = true
	m.material = mat
	n.mesh = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	n.position = pos + Vector3(0, 0.03, 0)
	return n
