class_name Raider
extends CharacterBody3D
## A lad from the next village. Runs in, grabs the rocket and hauls it the wrong way.
## Shout, throw water or run into him and he bolts. Host simulates; everyone else interpolates.

enum { AWAY, RUN, PULL, FLEE, DOWN }
var game: Node3D
var state := AWAY
var t := 0.0
var grip_t := 0.0                    # where on the rocket he is holding
var yaw := 0.0
var model: PlayerModel
var mark: Label3D
var nerve := 1                       # shouts it takes to scare him off
var _side := 1.0
var _stuck := 0.0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _spin := Vector2.ZERO

func setup(g: Node3D) -> void:
	game = g
	collision_layer = 0
	collision_mask = 1
	floor_max_angle = deg_to_rad(52)
	var sh := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.45
	sh.shape = cap
	sh.position.y = 0.725
	add_child(sh)
	model = PlayerModel.new()
	add_child(model)
	model.setup(Npc.CAST.raider)
	mark = Label3D.new()
	mark.text = "THIEF!"
	mark.font = load("res://fonts/title.woff2")
	mark.font_size = 72
	mark.outline_size = 24
	mark.pixel_size = 0.0042
	mark.modulate = Color("ff4a2e")
	mark.outline_modulate = Color("2a1a35")
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.position.y = 2.7
	add_child(mark)
	visible = false
	position = Vector3(0, -30, 0)

func enter(at: Vector3) -> void:
	global_position = at
	_net_pos = at
	velocity = Vector3.ZERO
	_side = signf(at.x) if at.x != 0.0 else 1.0
	nerve = 2 if game.rc.diff == 2 else 1
	_stuck = 0.0
	_go(RUN)

func _go(s: int) -> void:
	state = s
	t = 0.0

## Returns true when he gives up and runs.
func scare(from: Vector3) -> bool:
	if state in [RUN, PULL]:
		nerve -= 1
		if nerve > 0:
			velocity.y = 4.0
			return false
		_side = signf(global_position.x - from.x) if absf(global_position.x - from.x) > 0.3 else _side
		_go(FLEE)
		return true
	return false

func knock(impulse: Vector3) -> void:
	if state in [RUN, PULL, FLEE]:
		velocity = impulse
		_go(DOWN)

func hand() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)

func _physics_process(dt: float) -> void:
	t += dt
	if Net.is_host():
		_host(dt)
	else:
		var want := (_net_pos - global_position) * 10.0
		if want.length() > 80.0:
			global_position = _net_pos
			want = Vector3.ZERO
		velocity = want
		global_position = global_position.lerp(_net_pos, 1.0 - exp(-dt * 12.0))
		yaw = lerp_angle(yaw, _net_yaw, 1.0 - exp(-dt * 12.0))
	visible = state != AWAY
	mark.visible = state in [RUN, PULL] and game.cam.global_position.distance_to(global_position) > 3.5
	if not visible:
		return
	model.rotation.y = yaw
	_spin = _spin + Vector2(9, 3) * dt if state == DOWN else _spin.lerp(Vector2.ZERO, dt * 10.0)
	model.animate(dt, velocity, true, state == PULL, _spin, 0, false, state == FLEE)

func _host(dt: float) -> void:
	if state == AWAY:
		return
	var r: Rocket = game.rocket
	velocity.y -= 22.0 * dt
	var dir := Vector3.ZERO
	var speed := 5.6
	match state:
		RUN:
			var gp := r.grab_point(r.nearest_t(global_position))
			dir = gp - global_position
			dir.y = 0
			if r.state != Rocket.IDLE or t > 12.0 or game.phase != game.Phase.PLAY:
				_go(FLEE)
			elif dir.length() < 0.8 and absf(gp.y - global_position.y) < 3.2:
				grip_t = r.nearest_t(global_position)
				_go(PULL)
				game.fx_event.rpc("thief", global_position)
		PULL:
			var gp := r.grab_point(grip_t)
			var d := gp - global_position
			d.y = 0
			# he leans back towards where you came from
			dir = Vector3(_side * 0.55, 0, 0.8).normalized() * 0.35 + d.limit_length(1.0)
			speed = 4.6
			if r.state != Rocket.IDLE or d.length() > 2.4 or t > 14.0 or game.phase != game.Phase.PLAY:
				_go(FLEE)
			else:
				var pull := Vector3(_side * 0.55, 0, 0.8).normalized() * r.weight() * 0.34
				r.apply_force(pull, gp - r.global_position)
				r.heat += 2.4 * dt * game.d("heat")
				r._calm = minf(r._calm, 1.0)
		FLEE:
			dir = Vector3(_side, 0, 0.5)
			speed = 7.4
			if t > 3.2 or absf(global_position.x) > 16.0:
				_go(AWAY)
				global_position.y = -30.0
		DOWN:
			velocity.x = move_toward(velocity.x, 0, dt * 6.0)
			velocity.z = move_toward(velocity.z, 0, dt * 6.0)
			if t > 1.6:
				_go(FLEE)
	if state != DOWN:
		var w := dir.limit_length(1.0) * speed
		velocity.x = move_toward(velocity.x, w.x, 40.0 * dt)
		velocity.z = move_toward(velocity.z, w.z, 40.0 * dt)
		if dir.length() > 0.2:
			yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-dt * 10.0))
	move_and_slide()
	# hop over tables and jars, but walls beat him
	_stuck = _stuck + dt if is_on_wall() and state in [RUN, FLEE] else 0.0
	if _stuck > 0.15 and is_on_floor():
		velocity.y = 8.5
	if global_position.y < -6.0 and state != AWAY:
		game.fx_event.rpc("splash", Vector3(global_position.x, -0.7, global_position.z))
		_go(AWAY)
		global_position.y = -30.0
