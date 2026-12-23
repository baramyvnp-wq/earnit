class_name Player
extends CharacterBody3D
## One villager. The peer that owns it simulates it; everyone else interpolates.
## The rocket is simulated by the host, so holding it is a two-way tug: the host pulls the
## rocket towards our hands, and we get pulled along when the rocket disagrees.

const GRAV := 22.0
const RUN := 6.4
const JUMP := 7.6

var game: Node3D
var slot := 0
var bot := false
var peer := 1
var brain: Bot
var model: PlayerModel
var tag: Label3D
var bubble: Label3D
var _look: Array = []
var yaw := 0.0
var item := 0                # 0 nothing, 1 bucket of water, 2 torch
var flop_t := 0.0
var spin := Vector2.ZERO
var spin_v := Vector2.ZERO
var grounded := true
var want := Vector2.ZERO        # where this villager is trying to walk; bots react to it
var dance := false
var muddy := false
var talking := 0.0
var use_hold := 0.0
var inp := {"move": Vector2.ZERO, "grab": false, "jump": false, "use": false}
var _grab_cd := 0.0
var _net_pos := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _net_yaw := 0.0
var _net_t := 0.0
var _step := 0.0
var _use_was := false
var _jump_was := false
var splash_cd := 0.0
var _coyote := 0.0

func setup(g: Node3D, s: int) -> void:
	game = g
	slot = s
	name = "P%d" % s
	collision_layer = 2
	collision_mask = 1 | 8 | 16
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.35
	var sh := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.45
	sh.shape = cap
	sh.position.y = 0.725
	add_child(sh)
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font = load("res://fonts/body.woff2")
	tag.font_size = 56
	tag.outline_size = 18
	tag.pixel_size = 0.0052
	tag.position.y = 2.75
	tag.outline_modulate = Color("2a1a35")
	add_child(tag)
	bubble = tag.duplicate()
	bubble.font = load("res://fonts/title.woff2")
	bubble.font_size = 110
	bubble.outline_size = 34
	bubble.modulate = Color("ffd23f")
	bubble.position.y = 3.3
	bubble.visible = false
	add_child(bubble)

func _dress(l: Array) -> void:
	if model and _look == l:
		return
	_look = l.duplicate()
	if model:
		model.queue_free()
	model = PlayerModel.new()
	add_child(model)
	model.setup(PlayerModel.look(l[0], l[1]))
	model.set_muddy(muddy)
	tag.modulate = (PlayerModel.COLORS[l[0]][1] as Color).lightened(0.45)

func shout() -> void:
	bubble.text = ["HEY!", "OI!", "HOY!", "SHOO!"][randi() % 4]
	bubble.visible = true
	bubble.scale = Vector3.ONE * 0.4
	var tw := bubble.create_tween()
	tw.tween_property(bubble, "scale", Vector3.ONE, 0.12)
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void: bubble.visible = false)

func configure(info: Dictionary) -> void:
	_dress(info.look)
	bot = info.bot
	peer = info.peer
	brain = Bot.new() if (bot and Net.is_host()) or (is_mine() and game.auto_me) else null
	tag.text = info.name + ("\nREADY" if game.phase == game.Phase.MENU and info.ready and not bot else "")

func is_mine() -> bool:
	return peer == Net.my_id()

func hand_pos() -> Vector3:
	return global_position + Vector3(0, 1.66 + (game.rocket.radius if game.rocket else 0.2), 0)

func holding() -> bool:
	return game.rocket != null and game.rocket.holders.has(slot)

func place(p: Vector3, y: float) -> void:
	global_position = p
	velocity = Vector3.ZERO
	yaw = y
	flop_t = 0.0
	spin = Vector2.ZERO
	spin_v = Vector2.ZERO
	_net_pos = p
	_net_vel = Vector3.ZERO

func _physics_process(dt: float) -> void:
	if game == null or game.level == null:
		return
	talking = maxf(0.0, talking - dt)
	splash_cd = maxf(0.0, splash_cd - dt)
	if is_mine():
		_sim(dt)
	else:
		_net_t += dt
		var target := _net_pos + _net_vel * minf(_net_t, 0.12)
		if global_position.distance_to(target) > 6.0:
			global_position = target
		else:
			global_position = global_position.lerp(target, 1.0 - exp(-dt * 16.0))
		velocity = _net_vel
		yaw = lerp_angle(yaw, _net_yaw, 1.0 - exp(-dt * 14.0))
		flop_t = maxf(0.0, flop_t - dt)
		if flop_t > 0.0:
			spin += spin_v * dt
		else:
			spin = spin.lerp(Vector2.ZERO, 1.0 - exp(-dt * 10.0))
	model.rotation.y = yaw
	var scared: bool = holding() and game.rocket.state in [Rocket.FIZZ, Rocket.FLY]
	model.animate(dt, velocity, grounded, holding(), spin, item, dance, scared)
	match game.phase:
		game.Phase.STORY: tag.visible = false
		game.Phase.MENU: tag.visible = game.hud.in_room
		game.Phase.PLAY: tag.visible = not holding() if bot else not is_mine()
		_: tag.visible = bot or not is_mine()
	_step += Vector2(velocity.x, velocity.z).length() * dt
	if grounded and flop_t <= 0.0 and _step > 1.5:
		_step = 0.0
		Sfx.at("squelch" if game.level.in_mud(global_position) else "step", global_position, -14.0)

func _sim(dt: float) -> void:
	if brain:
		brain.think(self, dt)
	elif is_mine():
		inp = game.read_input()
	var r: Rocket = game.rocket
	var hold := holding()
	want = inp.move if flop_t <= 0.0 else Vector2.ZERO
	_grab_cd -= dt
	if game.phase == game.Phase.PLAY and flop_t <= 0.0:
		if inp.grab and not hold and _grab_cd <= 0.0:
			_grab_cd = 0.15
			if r.reach(hand_pos()) < 1.9:
				game.req_grab.rpc_id(1, slot)
		elif hold and not inp.grab and _grab_cd <= 0.0:
			_grab_cd = 0.12
			game.req_release.rpc_id(1, slot)
		_use(dt)
	hold = holding()                  # on the host, the calls above can change it right away
	var mud: bool = game.level.in_mud(global_position)
	if flop_t > 0.0:
		flop_t -= dt
		velocity.y -= GRAV * dt
		if is_on_floor():
			velocity.x = move_toward(velocity.x, 0, dt * 9.0)
			velocity.z = move_toward(velocity.z, 0, dt * 9.0)
			spin_v = spin_v.lerp(Vector2.ZERO, dt * 3.0)
			if spin_v.length() < 2.0:
				spin.x = lerp_angle(spin.x, -PI * 0.5, dt * 8.0)
				spin.y = lerp_angle(spin.y, 0.0, dt * 8.0)
		spin += spin_v * dt
		var before := velocity
		move_and_slide()
		if get_slide_collision_count() > 0 and before.length() > 5.0:
			velocity = before.bounce(get_slide_collision(0).get_normal()) * 0.42
			if game.phase == game.Phase.PLAY:
				Sfx.at("oof", global_position, -6.0)
	elif hold and r.state == Rocket.FLY:
		# hanging on for dear life
		var gp := r.grab_point(r.holders[slot])
		var d := gp - Vector3(0, 0.9, 0) - global_position
		velocity = velocity.lerp(r.linear_velocity + d * 9.0, 1.0 - exp(-dt * 12.0)).limit_length(24.0)
		spin = spin.lerp(Vector2(sin(Time.get_ticks_msec() * 0.012) * 0.7 - 0.9, cos(Time.get_ticks_msec() * 0.009) * 0.6), dt * 8.0)
		move_and_slide()
	else:
		spin = Vector2(lerp_angle(spin.x, 0, 1.0 - exp(-dt * 11.0)), lerp_angle(spin.y, 0, 1.0 - exp(-dt * 11.0)))
		var speed := RUN
		if hold:
			speed = lerpf(4.3, 1.9, clampf(r.share() - 0.3, 0.0, 1.0))
		elif item > 0:
			speed = 5.4
		if mud:
			speed *= 0.5
		var mv: Vector2 = (inp.move as Vector2).limit_length(1.0)
		var wish := Vector3(mv.x, 0, mv.y) * speed
		if hold:
			# shuffle in under your grip point rather than walking alongside it
			var under := r.grab_point(r.holders[slot]) - hand_pos()
			under.y = 0.0
			if under.length() > 0.1:
				wish += under.limit_length(1.0) * 4.5
		if game.wind != Vector3.ZERO:
			wish += game.wind * (1.9 if hold else 1.3)
		var acc := 42.0 if is_on_floor() else 14.0
		velocity.x = move_toward(velocity.x, wish.x, acc * dt)
		velocity.z = move_toward(velocity.z, wish.z, acc * dt)
		velocity.y -= GRAV * dt
		_coyote = 0.1 if is_on_floor() else _coyote - dt
		if inp.jump and not _jump_was and _coyote > 0.0:
			velocity.y = JUMP * (0.72 if hold or mud else 1.0)
			_coyote = 0.0
			Sfx.at("jump", global_position, -12.0)
		_jump_was = inp.jump
		if hold:
			var d := r.grab_point(r.holders[slot]) - hand_pos()
			d.y = 0.0
			var st := d.length()
			if st > 0.12:
				var n := d / st
				var out := -velocity.dot(n)
				if out > 0.0:
					velocity += n * out * clampf((st - 0.12) / 0.9, 0.0, 1.0)
				velocity += n * minf((st - 0.12) * 60.0, 45.0) * dt
		_separate(dt)
		if mv.length() > 0.15:
			yaw = lerp_angle(yaw, atan2(-mv.x, -mv.y), 1.0 - exp(-dt * (7.0 if hold else 13.0)))
		move_and_slide()
	grounded = is_on_floor()
	if game.level.in_river(global_position) or global_position.y < -7.0:
		game.fell_in(self)

func _separate(dt: float) -> void:
	for s: int in game.players:
		if s != slot:
			var d: Vector3 = global_position - game.players[s].global_position
			d.y *= 0.4
			var l := d.length()
			if l < 0.72 and l > 0.001:
				d.y = 0
				velocity += d.normalized() * (0.72 - l) * 90.0 * dt

func _use(dt: float) -> void:
	var a: Dictionary = game.context(self)
	if a.is_empty() or not inp.use:
		use_hold = 0.0
		_use_was = inp.use
		return
	if a.hold > 0.0:
		use_hold += dt / float(a.hold)
		if use_hold >= 1.0:
			use_hold = 0.0
			game.req_use.rpc_id(1, slot, a.kind)
	elif not _use_was:
		game.req_use.rpc_id(1, slot, a.kind)
	_use_was = true

## Runs on the owner. Thrown through the air, no control until you land and get up.
func knock(impulse: Vector3, secs: float) -> void:
	velocity = impulse
	flop_t = maxf(flop_t, secs)
	spin_v = Vector2(randf_range(6, 11) * (1 if randf() < 0.5 else -1), randf_range(-5, 5))
	Sfx.at("waah" if impulse.length() > 9.0 else "oof", global_position, -3.0)

func flags() -> int:
	return (1 if grounded else 0) | (2 if flop_t > 0.0 else 0) | (4 if dance else 0) | (8 if muddy else 0)

func apply_state(p: Vector3, v: Vector3, y: float, f: int, w: Vector2) -> void:
	want = w.limit_length(1.0)
	_net_pos = p
	_net_vel = v
	_net_yaw = y
	_net_t = 0.0
	grounded = f & 1
	if f & 2:
		if flop_t <= 0.0:
			spin_v = Vector2(9.0, 3.0)
		flop_t = 0.25
	dance = f & 4
	if muddy != bool(f & 8):
		muddy = f & 8
		model.set_muddy(muddy)
