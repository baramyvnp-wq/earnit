class_name Rocket
extends RigidBody3D
## The bang fai. Host simulates; clients are shown an interpolated copy.
## heat: 0..100, goes up with bumps. At 100 it fizzes, then takes off with whoever is holding on.
## powder: 0..100, what is left for the real launch.

enum { IDLE, FIZZ, FLY, MOUNTED, COUNTDOWN, LAUNCHED }

const TIERS := [
	{"name": "Bang Fai Kilo", "length": 3.6, "radius": 0.19, "mass": 30.0, "vol": 1.1, "max": 320.0, "rival": 0.56},
	{"name": "Bang Fai Muen", "length": 5.0, "radius": 0.27, "mass": 55.0, "vol": 1.0, "max": 900.0, "rival": 0.62},
	{"name": "Bang Fai Saen", "length": 6.6, "radius": 0.36, "mass": 90.0, "vol": 1.0, "max": 2400.0, "rival": 0.66},
	{"name": "Bang Fai Lan", "length": 7.8, "radius": 0.42, "mass": 122.0, "vol": 0.95, "max": 6000.0, "rival": 0.6},
]
const JOLT_OK := 9.0
const GRIP := 700.0                  # most force one villager can put into the rocket

var game: Node3D
var tier := 0
var length := 3.6
var radius := 0.2
var state := IDLE
var heat := 0.0
var powder := 100.0
var holders: Dictionary = {}         # slot -> position along the rocket (local z)
var state_t := 0.0
var _bump_cd := 0.0
var _calm := 0.0
var _fly_time := 0.0
var _wob := Vector3.ZERO
var _pending := 0.0
var _pending_at := Vector3.ZERO
var _wet := 0.0
var _jam := 0.0                        # how long the team has been pushing without getting anywhere
var jolt := 0.0                       # how roughly it is being shaken right now
var _pv := Vector3.ZERO
var _pw := Vector3.ZERO
var _net_xf := Transform3D.IDENTITY
var _net_v := Vector3.ZERO
var _net_t := 0.0
var sparks: CPUParticles3D
var drips: CPUParticles3D
var flame: CPUParticles3D
var smoke: CPUParticles3D
var steam: CPUParticles3D
var lamp: OmniLight3D
var fuse_snd: AudioStreamPlayer3D
var roar_snd: AudioStreamPlayer3D
var body_mesh: MeshInstance3D
var hot_mat: StandardMaterial3D

func setup(g: Node3D, t: int) -> void:
	game = g
	tier = t
	var c: Dictionary = TIERS[t]
	length = c.length
	radius = c.radius
	mass = c.mass
	gravity_scale = 1.6
	collision_layer = 4
	collision_mask = 1 | 8 | 16 | 32
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = true
	can_sleep = false
	linear_damp = 0.25
	angular_damp = 1.6
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0, -length * 0.1)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.55
	pm.bounce = 0.25
	physics_material_override = pm
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = not Net.is_host()
	_cyl_shape(radius, length * 0.58, -length * 0.21)
	_cyl_shape(radius * 0.42, length * 0.44, length * 0.28)
	_build_mesh()

func _cyl_shape(r: float, l: float, z: float) -> void:
	var sh := CollisionShape3D.new()
	var cs := CapsuleShape3D.new()
	cs.radius = r
	cs.height = l
	sh.shape = cs
	sh.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, z))
	add_child(sh)

func _build_mesh() -> void:
	var k := MeshKit.new()
	var L := length
	var R := radius
	var a := -L * 0.36
	var b := L * 0.08
	var cols: Array = [[Color("2f5fb3"), Color("fbeed3")], [Color("c8322e"), Color("f5b829")], [Color("7a2f8f"), Color("f5b829")], [Color("d61f3a"), Color("fff3d0")]][tier]
	var n := 10
	for i in n:
		var z0 := lerpf(a, b, float(i) / n)
		var z1 := lerpf(a, b, float(i + 1) / n)
		k.cyl(Vector3(0, 0, z0), Vector3(0, 0, z1), R, R, cols[i % 2], 14, true)
	for z: float in [a, lerpf(a, b, 0.5), b]:
		k.cyl(Vector3(0, 0, z - 0.05), Vector3(0, 0, z + 0.05), R * 1.12, R * 1.12, Color("f5b829"), 14, true)
	# bamboo tail
	k.cyl(Vector3(0, 0, b), Vector3(0, 0, L * 0.5), R * 0.4, R * 0.22, Color("d8bd6a"), 8, true)
	for i in 5:
		var z := lerpf(b, L * 0.5, (i + 0.5) / 5.0)
		k.cyl(Vector3(0, 0, z), Vector3(0, 0, z + 0.03), R * 0.42, R * 0.42, Color("a08340"), 8)
	for i in 4:
		var an := TAU * i / 4.0
		var d := Vector3(cos(an), sin(an), 0)
		k.cyl(d * R * 0.9 + Vector3(0, 0, b - 0.3), d * R * 0.35 + Vector3(0, 0, b + L * 0.12), R * 0.22, R * 0.12, Color("d8bd6a"), 6)
	# naga head
	var g := Color("2f9e6b")
	var gd := Color("f5b829")
	var h := a - R * 0.4
	k.cyl(Vector3(0, 0, a), Vector3(0, R * 0.25, h - R * 0.9), R * 1.05, R * 1.2, g, 12, true)
	k.ball(Vector3(0, R * 0.35, h - R * 1.3), Vector3(R * 1.25, R * 1.15, R * 1.3), g, 12, 8)
	k.ball(Vector3(0, R * 0.15, h - R * 2.5), Vector3(R * 0.95, R * 0.42, R * 1.25), g, 10, 6)
	k.ball(Vector3(0, -R * 0.55, h - R * 2.2), Vector3(R * 0.75, R * 0.25, R * 1.1), Color("257d55"), 10, 6)
	k.box(Vector3(0, -R * 0.25, h - R * 3.1), Vector3(R * 0.35, R * 0.08, R * 1.4), Color("e8432e"))
	for s: float in [-1.0, 1.0]:
		k.ball(Vector3(s * R * 0.72, R * 1.0, h - R * 1.9), Vector3.ONE * R * 0.42, Color.WHITE, 9, 6)
		k.ball(Vector3(s * R * 0.84, R * 1.08, h - R * 2.22), Vector3.ONE * R * 0.2, Color("17121a"), 7, 5)
		k.cyl(Vector3(s * R * 0.5, -R * 0.05, h - R * 3.4), Vector3(s * R * 0.5, -R * 0.65, h - R * 3.5), R * 0.12, 0.0, Color.WHITE, 5)
		k.cyl(Vector3(s * R * 0.95, R * 0.6, h - R * 0.8), Vector3(s * R * 1.9, R * 1.3, h + R * 0.6), R * 0.35, 0.0, gd, 5)
	k.cyl(Vector3(0, R * 1.2, h - R * 1.4), Vector3(0, R * 2.7, h - R * 0.2), R * 0.5, 0.0, gd, 6)
	k.cyl(Vector3(0, R * 1.0, h - R * 0.5), Vector3(0, R * 2.0, h + R * 0.9), R * 0.42, 0.0, Color("e8432e"), 6)
	body_mesh = k.node()
	hot_mat = MeshKit.material().duplicate()
	hot_mat.emission_enabled = true
	hot_mat.emission = Color("ff4a1c")
	hot_mat.emission_energy_multiplier = 0.0
	body_mesh.material_override = hot_mat
	add_child(body_mesh)
	sparks = Fx.sparks(self, Vector3(0, 0, b + 0.05))
	drips = Fx.sparks(self, Vector3(0, 0, b + 0.05), 12)
	flame = Fx.flame(self, Vector3(0, 0, b + 0.1), radius)
	smoke = Fx.smoke(self, Vector3(0, 0, b + 0.3), radius)
	steam = Fx.steam(self, length)
	if game.rc.night:
		lamp = OmniLight3D.new()
		lamp.light_color = Color("ffbe6b")
		lamp.light_energy = 2.2
		lamp.omni_range = 15.0
		lamp.omni_attenuation = 1.1
		lamp.position = Vector3(0, 1.1, -L * 0.25)
		add_child(lamp)
	fuse_snd = Sfx.loop3d("fuse", self, -4.0)
	roar_snd = Sfx.loop3d("roar", self, 2.0)

# ---------------------------------------------------------------- geometry
func grab_point(t: float) -> Vector3:
	return global_transform * Vector3(0, 0, t)

func nearest_t(p: Vector3) -> float:
	return clampf((global_transform.affine_inverse() * p).z, -length * 0.4, length * 0.46)

## Horizontal reach only: you can always bend down for it.
func reach(p: Vector3) -> float:
	var d := grab_point(nearest_t(p)) - p
	if d.y > 1.4 or d.y < -2.6:
		return 99.0
	d.y = 0
	return d.length()

func weight() -> float:
	return mass * 9.8 * gravity_scale

## Small teams get a lighter rocket, so two friends without bots can still lift the big ones.
func fit_team(n: int) -> void:
	mass = float(TIERS[tier].mass) * clampf(0.28 + n * 0.18, 0.4, 1.0)

func share() -> float:
	return weight() / maxf(1.0, holders.size()) / GRIP

# ---------------------------------------------------------------- host simulation
func _physics_process(dt: float) -> void:
	state_t += dt
	if Net.is_host():
		_host(dt)
	else:
		_net_t += dt
		var tgt := _net_xf.origin + _net_v * minf(_net_t, 0.1)
		if global_position.distance_to(tgt) > 8.0:
			global_transform = _net_xf
		else:
			var k := 1.0 - exp(-dt * 18.0)
			global_transform = Transform3D(Basis(global_basis.get_rotation_quaternion().slerp(_net_xf.basis.get_rotation_quaternion(), k)), global_position.lerp(tgt, k))
		linear_velocity = _net_v
	_fx()

func _host(dt: float) -> void:
	_bump_cd -= dt
	_calm += dt
	if state == IDLE:
		_carry(dt)
		if _calm > 2.0:
			heat = maxf(0.0, heat - (2.6 + (1.2 if game.rc.storm else 0.0)) * game.d("cool") * dt)
		# rough handling: jerky starts, hard turns and hopping all warm the powder
		var j := (linear_velocity - _pv).length() / dt + (angular_velocity - _pw).length() / dt * length * 0.3
		jolt = lerpf(jolt, minf(j, 40.0), 1.0 - exp(-dt * 7.0))
		if jolt > JOLT_OK and holders.size() > 0:
			heat += minf(jolt - JOLT_OK, 14.0) * 1.5 * float(TIERS[tier].vol) * game.d("heat") * dt
			_calm = minf(_calm, 1.2)
		if _pending > 0.0 and _bump_cd <= 0.0:
			_bump_cd = 0.18
			_calm = 0.0
			var add := minf(_pending * 4.6 * float(TIERS[tier].vol) * game.d("heat"), 38.0)
			heat += add
			game.on_bump(add, _pending_at)
		_pending = 0.0
		if heat >= 100.0:
			game.set_rocket_state.rpc(FIZZ)
	elif state == FIZZ:
		_carry(dt)
		if state_t > 2.4:
			_fly_time = 1.7 + powder * 0.012 + randf() * 0.5
			_wob = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0)
			game.set_rocket_state.rpc(FLY)
			game.misfires += 1
	elif state == FLY:
		_fly(dt)
	_pv = linear_velocity
	_pw = angular_velocity
	if state in [IDLE, FIZZ]:
		if game.wind != Vector3.ZERO:
			apply_central_force(game.wind * weight() * (0.16 if holders.size() > 0 else 0.3))
		if game.rc.storm and state_t > 0.0:
			powder = maxf(0.0, powder - 0.05 * dt)       # damp weather, damp powder
	if state in [IDLE, FIZZ, FLY]:
		var p := global_position
		if game.level.in_river(p) or p.y < -8.0 or absf(p.x) > Level.W + 4.0 or not p.is_finite():
			_wet += dt
			linear_velocity *= 0.94
			if _wet > (1.0 if absf(p.x) < Level.W + 4.0 else 0.0):
				_wet = 0.0
				rescue(12.0)
		else:
			_wet = 0.0

func _carry(dt: float) -> void:
	var n := holders.size()
	angular_damp = 4.0 if n > 0 else 1.2
	physics_material_override.friction = 0.08 if n > 0 else 0.55      # slide along walls, do not wedge
	var com := global_transform * center_of_mass
	for s: int in holders.keys():
		var p: Player = game.players.get(s)
		if p == null:
			holders.erase(s)
			continue
		var t: float = holders[s]
		var gp := grab_point(t)
		var hand := p.hand_pos() + p.velocity * 0.03
		var err := hand - gp
		if Vector2(err.x, err.z).length() > 2.2 or absf(err.y) > 3.2:
			game.drop_holder(s, true)
			continue
		var pv := linear_velocity + angular_velocity.cross(gp - com)
		var f := err * 2200.0 * (mass / 40.0) - (pv - p.velocity) * 250.0 * (mass / 40.0)
		f.y += minf(weight() / n, GRIP * 0.85)
		apply_force(f.limit_length(GRIP * 1.15), gp - global_position)
	var pushing := false
	for s: int in holders:
		pushing = pushing or game.players[s].want.length() > 0.5
	_jam = _jam + dt if n >= 2 and pushing and linear_velocity.length() < 0.45 else maxf(0.0, _jam - dt * 1.5)
	if _jam > 4.0:
		# wedged in a gate or a corner: ease it back towards the road until it moves again
		var sc: float = game.level.project(global_position)
		var road: Vector3 = game.level.at(sc + 2.0) - game.level.at(sc - 2.0)
		var turn := Vector3(-global_basis.z.x, 0, -global_basis.z.z).signed_angle_to(Vector3(road.x, 0, road.z), Vector3.UP)
		apply_torque(Vector3.UP * clampf(turn * 1.5, -1.0, 1.0) * weight() * length * 0.3)
		var c: Vector3 = game.level.at(sc) - global_position
		c.y = 0.0
		apply_central_force(c.limit_length(1.0) * weight() * 0.5)
	if n >= 2:
		# two or more carriers naturally level it out; stops it ending up planted nose-down
		var z := global_basis.z
		var flat := Vector3(z.x, 0, z.z)
		if flat.length() > 0.05:
			apply_torque(z.cross(flat.normalized()) * weight() * length * 0.13 * mini(n, 3))

func _fly(dt: float) -> void:
	var nose := -global_basis.z
	_wob = _wob.lerp(Vector3(randf_range(-1, 1), randf_range(-1, 1), 0), dt * 2.5)
	apply_central_force(nose * mass * 42.0)
	apply_torque((global_basis.x * _wob.x * 1.6 + Vector3.UP * _wob.y * 2.2) * mass * length * 0.55)
	# keep it low enough to be funny, high enough to be scary
	var lift := 0.0
	if nose.y < 0.12:
		lift = 0.9
	elif nose.y > 0.55 or global_position.y > 7.0:
		lift = -1.6
	apply_torque(global_basis.x * lift * mass * length * 0.6)
	if global_position.y > 8.0:
		apply_central_force(Vector3.DOWN * mass * 40.0)
	linear_velocity = linear_velocity.limit_length(15.0)
	angular_damp = 2.5
	for s: int in holders.keys():
		var p: Player = game.players.get(s)
		if p == null or p.hand_pos().distance_to(grab_point(holders[s])) > 4.5:
			game.drop_holder(s, true)
		else:
			game.add_stat(s, "air", dt)
	if state_t > _fly_time:
		powder = maxf(0.0, powder - 18.0)
		heat = 20.0
		linear_velocity *= 0.45
		game.set_rocket_state.rpc(IDLE)
		game.fx_event.rpc("boom", global_position)

func rescue(cost: float) -> void:
	powder = maxf(0.0, powder - cost)
	heat = 0.0
	for s: int in holders.keys():
		game.drop_holder(s, false)
	var c: Vector3 = game.level.checkpoint_for(global_position)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = Transform3D(Basis.IDENTITY, c + Vector3(0, 1.2, -length * 0.1 + 1.0))
	reset_physics_interpolation()
	if state != IDLE:
		game.set_rocket_state.rpc(IDLE)
	game.fx_event.rpc("rescue", global_position)

func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if state != IDLE:
		return
	for i in st.get_contact_count():
		var dv := st.get_contact_impulse(i).length() / mass
		if dv > 1.3 and dv - 1.3 > _pending:
			_pending = dv - 1.3
			_pending_at = st.get_contact_collider_position(i)

# ---------------------------------------------------------------- shared
func apply_net(p: Vector3, q: Quaternion, v: Vector3) -> void:
	_net_xf = Transform3D(Basis(q), p)
	_net_v = v
	_net_t = 0.0

func enter(s: int) -> void:
	state = s
	state_t = 0.0
	if s >= MOUNTED:
		freeze = true
		holders.clear()

func _fx() -> void:
	var hot := clampf((heat - 45.0) / 55.0, 0.0, 1.0)
	var lit := state in [FIZZ, COUNTDOWN]
	var burn := state in [FLY, LAUNCHED]
	sparks.emitting = lit or burn
	drips.emitting = state == IDLE and heat > 65.0
	flame.emitting = burn
	smoke.emitting = burn or lit
	hot_mat.emission_energy_multiplier = 1.4 if lit and fmod(state_t, 0.24) < 0.12 else hot * (0.45 + 0.35 * sin(Time.get_ticks_msec() * 0.012))
	_snd(fuse_snd, lit)
	_snd(roar_snd, burn)

func _snd(p: AudioStreamPlayer3D, on: bool) -> void:
	if p.stream and p.playing != on:
		p.playing = on
