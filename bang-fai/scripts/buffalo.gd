class_name Buffalo
extends CharacterBody3D
## Grazes until something noisy walks past, paws the ground, then charges in a straight line.

enum { GRAZE, WARN, CHARGE, REST }
var game: Node3D
var home := Vector3.ZERO
var state := GRAZE
var t := 0.0
var dir := Vector3.FORWARD
var yaw := 0.0
var _hit: Dictionary = {}
var _legs: Array[Node3D] = []
var _head := Node3D.new()
var _ph := 0.0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var mark: Label3D

func setup(g: Node3D, p: Vector3) -> void:
	game = g
	home = p
	position = p
	_net_pos = p
	yaw = randf() * TAU
	collision_layer = 8
	collision_mask = 1 | 16
	var sh := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.1, 1.5, 2.4)
	sh.shape = b
	sh.position.y = 0.95
	add_child(sh)
	var c := Color("5a5560")
	var k := MeshKit.new()
	k.ball(Vector3(0, 1.15, 0.1), Vector3(0.68, 0.62, 1.15), c, 14, 9)
	k.ball(Vector3(0, 1.4, -0.55), Vector3(0.52, 0.5, 0.6), c.lightened(0.05), 12, 8)
	k.cyl(Vector3(0, 1.3, 1.2), Vector3(0.1, 0.6, 1.4), 0.05, 0.03, c.darkened(0.2), 5)
	k.ball(Vector3(0.1, 0.55, 1.42), Vector3.ONE * 0.09, Color("2a2028"), 6, 4)
	add_child(k.node())
	_head.position = Vector3(0, 1.45, -1.05)
	add_child(_head)
	k = MeshKit.new()
	k.ball(Vector3(0, 0, -0.15), Vector3(0.33, 0.34, 0.45), c, 10, 7)
	k.ball(Vector3(0, -0.12, -0.55), Vector3(0.25, 0.22, 0.26), Color("8f7f86"), 10, 6)
	for s: float in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.12, -0.08, -0.78), Vector3.ONE * 0.05, Color("2a2028"), 6, 4)
		k.ball(Vector3(s * 0.23, 0.13, -0.42), Vector3.ONE * 0.1, Color.WHITE, 8, 6)
		k.ball(Vector3(s * 0.25, 0.14, -0.5), Vector3.ONE * 0.05, Color("17121a"), 6, 4)
		k.cyl(Vector3(s * 0.2, 0.25, 0.0), Vector3(s * 0.75, 0.4, 0.1), 0.1, 0.08, Color("d8cdb8"), 7, true)
		k.cyl(Vector3(s * 0.75, 0.4, 0.1), Vector3(s * 0.95, 0.75, 0.35), 0.08, 0.01, Color("d8cdb8"), 7, true)
		k.ball(Vector3(s * 0.42, 0.08, 0.1), Vector3(0.2, 0.08, 0.12), c.darkened(0.1), 7, 4)
	_head.add_child(k.node())
	for x: float in [-0.36, 0.36]:
		for z: float in [-0.65, 0.75]:
			var l := Node3D.new()
			l.position = Vector3(x, 0.75, z)
			add_child(l)
			k = MeshKit.new()
			k.cyl(Vector3.ZERO, Vector3(0, -0.6, 0), 0.17, 0.12, c.darkened(0.08), 7, true)
			k.cyl(Vector3(0, -0.6, 0), Vector3(0, -0.75, 0), 0.14, 0.15, Color("2a2028"), 7)
			l.add_child(k.node())
			_legs.append(l)
	mark = Label3D.new()
	mark.text = "!"
	mark.font = load("res://fonts/title.woff2")
	mark.font_size = 160
	mark.outline_size = 36
	mark.pixel_size = 0.006
	mark.modulate = Color("ff4a2e")
	mark.outline_modulate = Color("2a1a35")
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.position.y = 3.0
	mark.visible = false
	add_child(mark)

func _physics_process(dt: float) -> void:
	t += dt
	if Net.is_host():
		_host(dt)
	else:
		velocity = (_net_pos - global_position) * 10.0
		global_position = global_position.lerp(_net_pos, 1.0 - exp(-dt * 12.0))
		yaw = lerp_angle(yaw, _net_yaw, 1.0 - exp(-dt * 12.0))
	rotation.y = yaw
	mark.visible = state == WARN
	mark.scale = Vector3.ONE * (1.0 + 0.25 * sin(t * 18.0))
	var sp := Vector2(velocity.x, velocity.z).length()
	_ph += sp * dt * 2.2
	for i in 4:
		var a := sin(_ph + (PI if i in [1, 2] else 0.0)) * clampf(sp / 5.0, 0.0, 1.0) * 0.8
		if state == WARN and i == 0:
			a = sin(t * 16.0) * 0.7
		_legs[i].rotation.x = a
	_head.rotation.x = lerpf(_head.rotation.x, -0.9 if state == GRAZE else (0.35 if state == WARN else -0.45), dt * 6.0)

func _host(dt: float) -> void:
	velocity.y -= 20.0 * dt
	match state:
		GRAZE:
			velocity.x = 0.0
			velocity.z = 0.0
			var best: Node3D = null
			var bd := 9.5
			for s: int in game.players:
				var p: Player = game.players[s]
				var d := p.global_position.distance_to(global_position)
				if d < bd and p.flop_t <= 0.0 and absf(p.global_position.z - home.z) < 15.0:
					bd = d
					best = p
			if best and t > 1.2 and game.phase == game.Phase.PLAY:
				_go(WARN)
				dir = best.global_position - global_position
				game.fx_event.rpc("moo", global_position)
		WARN:
			velocity.x = 0.0
			velocity.z = 0.0
			var tp: Vector3 = _nearest()
			if t < 0.75 and tp != Vector3.INF:
				dir = tp - global_position
			dir.y = 0
			dir = dir.normalized()
			yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), dt * 8.0)
			if t > 1.25:
				_hit.clear()
				_go(CHARGE)
		CHARGE:
			velocity.x = dir.x * 11.5
			velocity.z = dir.z * 11.5
			_strike()
			if t > 1.25 or (t > 0.15 and is_on_wall()):
				_go(REST)
		REST:
			velocity.x = move_toward(velocity.x, 0, dt * 16.0)
			velocity.z = move_toward(velocity.z, 0, dt * 16.0)
			if t > 1.5:
				var h := home - global_position
				h.y = 0
				if h.length() > 1.0 and t < 7.0:
					velocity.x = h.normalized().x * 2.4
					velocity.z = h.normalized().z * 2.4
					yaw = lerp_angle(yaw, atan2(-h.x, -h.z), dt * 4.0)
				else:
					_go(GRAZE)
	move_and_slide()

func _go(s: int) -> void:
	state = s
	t = 0.0

func _nearest() -> Vector3:
	var bd := 14.0
	var out := Vector3.INF
	for s: int in game.players:
		var d: float = game.players[s].global_position.distance_to(global_position)
		if d < bd:
			bd = d
			out = game.players[s].global_position
	return out

func _strike() -> void:
	for s: int in game.players:
		var p: Player = game.players[s]
		if not _hit.has(s) and p.global_position.distance_to(global_position + dir * 0.9) < 1.45:
			_hit[s] = true
			game.flop(s, dir * 8.5 + Vector3(0, 7.5, 0), 1.7)
	var r: Rocket = game.rocket
	if not _hit.has("r") and r.state == Rocket.IDLE:
		var c := global_position + Vector3(0, 1.2, 0) + dir * 0.9
		var gp := r.grab_point(r.nearest_t(c))
		if gp.distance_to(c) < 1.5:
			_hit["r"] = true
			r.apply_impulse(dir * r.mass * 5.0 + Vector3(0, r.mass * 2.0, 0), gp - r.global_position)
			r.heat += 14.0
			r._calm = 0.0
			game.on_bump(14.0, gp)
