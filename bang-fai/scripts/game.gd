extends Node3D
## Director: owns the round, the host-side rules, the camera and all gameplay RPCs.
## Peers own their villager; the host owns the rocket, animals, hazards, clock and score.

enum Phase { MENU, PLAY, LAUNCH, RESULT }
const TIMES := [210.0, 270.0, 330.0]

var phase := Phase.MENU
var level: Level
var rocket: Rocket
var players: Dictionary = {}          # slot -> Player
var buffalo: Array[Buffalo] = []
var tier := 0
var seed_value := 1
var time_left := 0.0
var misfires := 0
var pots_broken := 0
var stats: Dictionary = {}
var known: Dictionary = {}            # peers that already have the current round
var auto_me := false                  # drive the local villager with bot brains (tests, trailer)
var auto_lead := false
var sloppy := false
var hud: Hud
var voice: Voice
var world := Node3D.new()
var rig := SpringArm3D.new()
var cam := Camera3D.new()
var look := Vector2(0.0, -0.32)       # yaw, pitch
var sens := 0.0026
var shake := 0.0
var _look_wait := 0.0                # browsers fire a big fake mouse move when they capture the pointer
var _snap_n := 0
var _cine := {}
var _cracker_t := 0.0
var _splash_t := 0.0
var _menu_t := 0.0
var _result_sent := false
var _launch_h := 0.0
var _test: Node
var art := false                      # key-art mode: the test driver owns the camera

func _ready() -> void:
	_inputs()
	_lighting()
	add_child(world)
	rig.spring_length = 5.8
	rig.collision_mask = 1
	rig.margin = 0.3
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	rig.shape = ball
	add_child(rig)
	add_child(cam)                    # not under the arm: it would fight the cutscene cameras
	cam.fov = 68
	cam.far = 420
	cam.current = true
	voice = Voice.new()
	voice.game = self
	voice.name = "Voice"
	add_child(voice)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	Net.roster_changed.connect(_on_roster)
	Net.disconnected.connect(func() -> void:
		to_menu()
		hud.toast("The host left the game."))
	Net.join_failed.connect(func(why: String) -> void:
		to_menu()
		hud.toast(why))
	Net.solo()
	to_menu()
	Sfx.start_music()
	if OS.get_cmdline_user_args().size() > 0 and ResourceLoader.exists("res://tests/driver.gd"):
		_test = load("res://tests/driver.gd").new()
		_test.game = self
		add_child(_test)

func _inputs() -> void:
	var keys := {
		"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "fwd": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN],
		"jump": [KEY_SPACE], "grab": [KEY_E], "use": [KEY_F], "talk": [KEY_V], "hey": [KEY_Q], "menu": [KEY_ESCAPE]}
	for a: String in keys:
		InputMap.add_action(a, 0.25)
		for k: Key in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for pair: Array in [["grab", MOUSE_BUTTON_LEFT], ["use", MOUSE_BUTTON_RIGHT]]:
		var e := InputEventMouseButton.new()
		e.button_index = pair[1]
		InputMap.action_add_event(pair[0], e)
	for pair: Array in [["jump", JOY_BUTTON_A], ["use", JOY_BUTTON_X], ["hey", JOY_BUTTON_Y], ["talk", JOY_BUTTON_LEFT_SHOULDER], ["menu", JOY_BUTTON_START]]:
		var e := InputEventJoypadButton.new()
		e.button_index = pair[1]
		InputMap.action_add_event(pair[0], e)
	for pair: Array in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["fwd", JOY_AXIS_LEFT_Y, -1.0], ["back", JOY_AXIS_LEFT_Y, 1.0], ["grab", JOY_AXIS_TRIGGER_RIGHT, 1.0]]:
		var e := InputEventJoypadMotion.new()
		e.axis = pair[1]
		e.axis_value = pair[2]
		InputMap.action_add_event(pair[0], e)

func _lighting() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("3f7fc4")
	sky.sky_horizon_color = Color("ffd9a3")
	sky.sky_curve = 0.13
	sky.ground_horizon_color = Color("e9d9c4")
	sky.ground_bottom_color = Color("c9d3e6")
	sky.sun_angle_max = 12.0
	sky.sun_curve = 0.08
	var s := Sky.new()
	s.sky_material = sky
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b4b9e6")
	env.ambient_light_energy = 0.47
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("c9d3e6")
	env.fog_density = 0.0036
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(38), 0)
	sun.light_color = Color("ffe9cc")
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_bias = 0.12
	sun.shadow_normal_bias = 3.0
	sun.shadow_blur = 0.8
	add_child(sun)

# ================================================================ world set-up
func to_menu() -> void:
	phase = Phase.MENU
	if Net.roster.is_empty():
		Net.solo()
	_build(0, randi() % 1000)
	hud.show_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _build(t: int, sd: int) -> void:
	tier = t
	seed_value = sd
	for c in world.get_children():
		world.remove_child(c)
		c.queue_free()
	buffalo.clear()
	level = Level.new()
	world.add_child(level)
	level.build(t, sd)
	rocket = Rocket.new()
	rocket.name = "Rocket"
	rocket.setup(self, t)
	world.add_child(rocket)
	rocket.global_position = Vector3(0, 0.62 + rocket.radius, -rocket.length * 0.05)
	for i in level.buffalo_spots.size():
		var b := Buffalo.new()
		b.setup(self, level.buffalo_spots[i])
		world.add_child(b)
		buffalo.append(b)
	_cine = {}
	misfires = 0
	pots_broken = 0
	time_left = TIMES[t]
	_result_sent = false
	stats = {}
	_on_roster()
	for s: int in players:
		var p: Player = players[s]
		p.item = 0
		p.dance = false
		p.muddy = false
		p.model.set_muddy(false)
		p.place(_spawn(s), 0.0)

func _spawn(s: int) -> Vector3:
	return [Vector3(-1.9, 0.1, 1.6), Vector3(1.9, 0.1, 0.9), Vector3(-1.9, 0.1, -0.9), Vector3(1.9, 0.1, -1.6)][s % 4]

func _on_roster() -> void:
	for s: int in players.keys():
		if not Net.roster.has(s):
			players[s].queue_free()
			players.erase(s)
	for s: int in Net.roster:
		if not players.has(s):
			var p := Player.new()
			add_child(p)
			p.setup(self, s)
			players[s] = p
			p.place(_spawn(s) if phase != Phase.PLAY else rocket.global_position + Vector3(2, 1, 2), 0.0)
		var pl: Player = players[s]
		var was := pl.peer
		pl.configure(Net.roster[s])
		if was != pl.peer and rocket and Net.is_host():
			rocket.holders.erase(s)
	if Net.is_host() and Net.online:
		for s: int in Net.roster:
			var id: int = Net.roster[s].peer
			if id != 1 and not known.has(id):
				known[id] = true
				if phase == Phase.PLAY:
					start_round.rpc_id(id, tier, seed_value)
					_catch_up.rpc_id(id, s, players[s].global_position, _broken_list())
		for id: int in known.keys():
			var here := false
			for s: int in Net.roster:
				here = here or Net.roster[s].peer == id
			if not here:
				known.erase(id)
	hud.refresh_lobby()

func _broken_list() -> PackedInt32Array:
	var a := PackedInt32Array()
	for i in level.pots.size():
		if level.pots[i].broken:
			a.append(i)
	return a

@rpc("authority", "call_remote", "reliable")
func _catch_up(s: int, pos: Vector3, broken: PackedInt32Array) -> void:
	for i in broken:
		level.pots[i].broken = true
		level.pots[i].node.visible = false
	if players.has(s):
		players[s].place(pos + Vector3(0, 0.5, 0), 0.0)

func begin(t: int) -> void:
	if Net.is_host():
		start_round.rpc(t, randi() % 100000)

@rpc("authority", "call_local", "reliable")
func start_round(t: int, sd: int) -> void:
	phase = Phase.PLAY
	_build(t, sd)
	look = Vector2(0, -0.30)
	_look_wait = 0.5
	hud.show_play()
	hud.banner(Rocket.TIERS[t].name, "Carry it to the launch tower. Gently!", 3.4)
	Sfx.play("go")
	if not hud.touch_mode and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ================================================================ per tick
func me() -> Player:
	return players.get(Net.my_slot())

func _physics_process(dt: float) -> void:
	if level == null:
		return
	_plank_tick(dt)
	if Net.is_host():
		_host_tick(dt)
	_snap_n += 1
	if Net.online and _snap_n % 2 == 0:
		for s: int in players:
			var p: Player = players[s]
			if p.is_mine():
				_ps.rpc(s, p.global_position, p.velocity, p.yaw, p.flags(), p.want)
		if Net.is_host() and phase == Phase.PLAY:
			var hold := PackedFloat32Array([-99, -99, -99, -99])
			for s: int in rocket.holders:
				hold[s] = rocket.holders[s]
			var bf := PackedVector3Array()
			for b in buffalo:
				bf.append(b.global_position)
				bf.append(Vector3(b.yaw, b.state, 0))
			_snap.rpc(time_left, rocket.global_position, rocket.global_basis.get_rotation_quaternion(), rocket.linear_velocity, rocket.heat, rocket.powder, hold, bf)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ps(s: int, p: Vector3, v: Vector3, y: float, f: int, w: Vector2) -> void:
	if not players.has(s) or not Net.roster.has(s) or Net.roster[s].peer != multiplayer.get_remote_sender_id():
		return
	players[s].apply_state(p, v, y, f, w)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snap(tl: float, rp: Vector3, rq: Quaternion, rv: Vector3, h: float, pw: float, hold: PackedFloat32Array, bf: PackedVector3Array) -> void:
	if phase != Phase.PLAY:
		return
	time_left = tl
	rocket.apply_net(rp, rq, rv)
	rocket.heat = h
	rocket.powder = pw
	for s in 4:
		if hold[s] > -90.0:
			rocket.holders[s] = hold[s]
		else:
			rocket.holders.erase(s)
	for i in buffalo.size():
		if i * 2 + 1 < bf.size():
			buffalo[i]._net_pos = bf[i * 2]
			buffalo[i]._net_yaw = bf[i * 2 + 1].x
			buffalo[i].state = int(bf[i * 2 + 1].y)

func _host_tick(dt: float) -> void:
	if phase != Phase.PLAY:
		return
	if rocket.state < Rocket.COUNTDOWN:
		time_left -= dt
		if time_left <= 0.0:
			_finish(0.0, "Too late. The crowd went home.")
			return
		if rocket.powder <= 0.0:
			_finish(0.0, "No powder left. It's just a big stick now.")
			return
	for s: int in rocket.holders:
		add_stat(s, "carry", dt)
	_rocket_hits()
	_pot_hits()
	_plank_hits()
	_crackers(dt)
	var tz := level.cradle.z - 1.6
	match rocket.state:
		Rocket.IDLE:
			var d := rocket.global_position - level.cradle
			if absf(d.x) < 2.6 and absf(d.z) < 3.4 and rocket.global_position.y < 5.0:
				set_rocket_state.rpc(Rocket.MOUNTED)
		Rocket.MOUNTED, Rocket.COUNTDOWN:
			var goal := mount_pose()
			var k := 1.0 - exp(-dt * 4.0)
			rocket.global_transform = Transform3D(Basis(rocket.global_basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)), rocket.global_position.lerp(goal.origin, k))
			if rocket.state == Rocket.COUNTDOWN and rocket.state_t > 5.0:
				for s: int in players:
					var away: Vector3 = players[s].global_position - Vector3(0, 0, tz)
					away.y = 0
					if away.length() < 6.0:
						flop(s, away.normalized() * 11.0 + Vector3(0, 9, 0), 2.2)
				var c: Dictionary = Rocket.TIERS[tier]
				var h: float = c.max * (0.35 + 0.65 * rocket.powder / 100.0) * randf_range(0.95, 1.05)
				_launch.rpc(h, c.max * c.rival)

func mount_pose() -> Transform3D:
	var base := Vector3(0, 0.3, level.cradle.z - 1.6)
	var b := Basis.looking_at(level.tower_dir, Vector3(0, 0, 1))
	return Transform3D(b, base + level.tower_dir * (rocket.length * 0.5 + 0.5) + Vector3(0, 0.05, 0.2 + rocket.radius))

func fuse_pos() -> Vector3:
	return level.cradle + Vector3(0, -1.4, 0.2)

func _rocket_hits() -> void:
	var v := rocket.linear_velocity.length()
	if rocket.state != Rocket.FLY and v < 6.5:
		return
	for s: int in players:
		var p: Player = players[s]
		if rocket.holders.has(s) or p.flop_t > 0.0:
			continue
		var c := p.global_position + Vector3(0, 0.8, 0)
		if rocket.grab_point(rocket.nearest_t(c)).distance_to(c) < 0.95 + rocket.radius:
			flop(s, rocket.linear_velocity.limit_length(9.0) + Vector3(0, 6, 0), 1.6)

func _pot_hits() -> void:
	for i in level.pots.size():
		var q: Dictionary = level.pots[i]
		if q.broken:
			continue
		var pos: Vector3 = q.pos
		var hit := false
		var gp := rocket.grab_point(rocket.nearest_t(pos + Vector3(0, 1.0, 0)))
		if Vector2(gp.x - pos.x, gp.z - pos.z).length() < 0.34 + rocket.radius and gp.y < 2.05 + rocket.radius and rocket.linear_velocity.length() > 0.6:
			hit = true
		for s: int in players:
			var p: Player = players[s]
			if p.global_position.distance_to(pos) < 0.68 and (p.velocity.length() > 2.0 or p.flop_t > 0.0):
				hit = true
				add_stat(s, "pots", 1.0)
		if hit:
			_pot.rpc(i)
			pots_broken += 1
			if gp.distance_to(pos + Vector3(0, 1, 0)) < 2.4 and rocket.state == Rocket.IDLE:
				rocket.heat += 6.0
				rocket._calm = 0.0

@rpc("authority", "call_local", "reliable")
func _pot(i: int) -> void:
	var q: Dictionary = level.pots[i]
	q.broken = true
	q.node.visible = false
	Fx.burst(world, q.pos + Vector3(0, 0.9, 0), [Color("dd8a55"), Color("b5552f")], 26, 6.0, 0.13, 0.9)
	Sfx.at("pot", q.pos, 0.0)

func _plank_hits() -> void:
	for i in level.planks.size():
		var q: Dictionary = level.planks[i]
		if q.t >= 0.0:
			continue
		for s: int in players:
			var d: Vector3 = players[s].global_position - q.pos
			if absf(d.x) < 0.95 and absf(d.z) < 0.35 and absf(d.y) < 0.5:
				_plank.rpc(i)
				break

@rpc("authority", "call_local", "reliable")
func _plank(i: int) -> void:
	level.planks[i].t = 0.0
	Sfx.at("warn", level.planks[i].pos, -8.0, 0.7)

func _plank_tick(dt: float) -> void:
	for q in level.planks:
		if q.t < 0.0:
			continue
		q.t += dt
		var n: Node3D = q.node
		if q.t < 0.65:
			n.position = q.pos + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.03
		elif q.t < 7.0:
			q.shape.disabled = true
			var f: float = q.t - 0.65
			n.position = q.pos - Vector3(0, 9.0 * f * f, 0)
			n.rotation.x = f * 3.0
			n.visible = f < 1.0
		else:
			q.t = -1.0
			q.shape.disabled = false
			n.position = q.pos
			n.rotation = Vector3.ZERO
			n.visible = true

func _crackers(dt: float) -> void:
	_cracker_t -= dt
	if _cracker_t > 0.0:
		return
	for z in level.cracker_zones:
		var targets: Array[Vector3] = []
		for s: int in players:
			var p: Vector3 = players[s].global_position
			if p.z < z.z0 and p.z > z.z1:
				targets.append(p + players[s].velocity * 0.8)
		if targets.size() > 0:
			_cracker_t = 1.7
			var t: Vector3 = targets[randi() % targets.size()] + Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.6, 1.6))
			t.y = maxf(level.at(level.project(t)).y, 0.0) + 0.1
			t.x = clampf(t.x, -Level.W + 1, Level.W - 1)
			var sd := 1.0 if randf() < 0.5 else -1.0
			_cracker.rpc(Vector3(sd * z.x, z.y + 1.4, z.z + randf_range(-2.5, 2.5)), t)

@rpc("authority", "call_local", "reliable")
func _cracker(from: Vector3, to: Vector3) -> void:
	var k := MeshKit.new()
	k.cyl(Vector3(0, -0.16, 0), Vector3(0, 0.16, 0), 0.09, 0.09, Color("e8432e"), 8)
	k.cyl(Vector3(0, 0.16, 0), Vector3(0.05, 0.3, 0), 0.02, 0.02, Color("fbeed3"), 4)
	var n := k.node()
	world.add_child(n)
	var sp := Fx.sparks(n, Vector3(0, 0.3, 0), 14)
	sp.emitting = true
	var tw := n.create_tween()
	tw.tween_method(func(t: float) -> void:
		n.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 2.6, 0)
		n.rotation = Vector3(t * 9.0, t * 4.0, 0), 0.0, 1.0, 0.85)
	tw.tween_interval(0.75)
	tw.tween_callback(func() -> void:
		Fx.burst(world, to + Vector3(0, 0.2, 0), [Color("fff3b0"), Color("ff7b2e"), Color("e8432e"), Color("8d8794")], 34, 9.0, 0.11, 0.55)
		Sfx.at("pop", to, 2.0)
		bump_cam(to, 0.25)
		if Net.is_host() and phase == Phase.PLAY:
			for s: int in players:
				var d: Vector3 = players[s].global_position - to
				if d.length() < 1.9:
					d.y = 0
					flop(s, d.normalized() * 5.0 + Vector3(0, 6.5, 0), 1.2)
			if rocket.state == Rocket.IDLE and rocket.grab_point(rocket.nearest_t(to)).distance_to(to) < 3.0:
				rocket.heat += 12.0
				rocket._calm = 0.0
		n.queue_free())

# ================================================================ actions
func context(p: Player) -> Dictionary:
	if phase != Phase.PLAY or p.holding() or p.flop_t > 0.0:
		return {}
	var pos := p.global_position
	if rocket.state == Rocket.MOUNTED:
		if p.item == 2 and pos.distance_to(fuse_pos()) < 2.7:
			return {"kind": "light", "text": "Light the fuse", "hold": 0.9}
		if p.item != 2 and pos.distance_to(level.brazier) < 2.4:
			return {"kind": "torch", "text": "Take a torch", "hold": 0.0}
	if p.item == 1:
		var c := pos + Vector3(0, 1, 0)
		if rocket.state in [Rocket.IDLE, Rocket.FIZZ] and rocket.grab_point(rocket.nearest_t(c)).distance_to(c) < 3.2:
			return {"kind": "splash", "text": "Cool it down!", "hold": 0.0}
	if p.item == 0 and rocket.state < Rocket.MOUNTED:
		for j in level.jars:
			if pos.distance_to(j) < 1.9:
				return {"kind": "water", "text": "Fill a bucket", "hold": 0.0}
	return {}

func _sender_ok(s: int) -> bool:
	if not Net.is_host() or not Net.roster.has(s) or not players.has(s):
		return false
	var id := multiplayer.get_remote_sender_id()
	return Net.roster[s].peer == (id if id != 0 else 1)

@rpc("any_peer", "call_local", "reliable")
func req_grab(s: int) -> void:
	if not _sender_ok(s) or phase != Phase.PLAY or not rocket.state in [Rocket.IDLE, Rocket.FIZZ]:
		return
	var p: Player = players[s]
	if rocket.holders.has(s) or rocket.reach(p.hand_pos()) > 2.2:
		return
	rocket.holders[s] = rocket.nearest_t(p.hand_pos())
	if p.item != 0:
		_item.rpc(s, 0)
	fx_event.rpc("grab", p.global_position)

@rpc("any_peer", "call_local", "reliable")
func req_release(s: int) -> void:
	if _sender_ok(s):
		drop_holder(s, false)

func drop_holder(s: int, slipped: bool) -> void:
	if rocket.holders.has(s):
		rocket.holders.erase(s)
		if rocket.state == Rocket.IDLE:
			add_stat(s, "drops", 1.0)
		fx_event.rpc("letgo", players[s].global_position if players.has(s) else rocket.global_position)
		if slipped and rocket.state == Rocket.FLY:
			flop(s, rocket.linear_velocity * 0.6 + Vector3(0, 4, 0), 1.6)

@rpc("any_peer", "call_local", "reliable")
func req_use(s: int, kind: String) -> void:
	if not _sender_ok(s):
		return
	var a := context(players[s])
	if a.is_empty() or a.kind != kind:
		return
	match kind:
		"water":
			_item.rpc(s, 1)
			fx_event.rpc("splash_small", players[s].global_position)
		"torch":
			_item.rpc(s, 2)
			fx_event.rpc("grab", players[s].global_position)
		"splash":
			_item.rpc(s, 0)
			add_stat(s, "water", 1.0)
			if rocket.state == Rocket.FIZZ:
				rocket.heat = 35.0
				set_rocket_state.rpc(Rocket.IDLE)
				say.rpc("SAVED IT!", players[s].tag.text + " put the fuse out")
			else:
				rocket.heat = maxf(0.0, rocket.heat - 55.0)
			fx_event.rpc("cool", rocket.global_position)
		"light":
			_item.rpc(s, 0)
			set_rocket_state.rpc(Rocket.COUNTDOWN)

@rpc("authority", "call_local", "reliable")
func _item(s: int, i: int) -> void:
	if players.has(s):
		players[s].item = i

@rpc("any_peer", "call_local", "unreliable")
func hey(s: int) -> void:
	if players.has(s):
		Sfx.at("hey", players[s].global_position, 4.0, 0.85 + s * 0.12)
		players[s].model._squash = 0.2

func flop(s: int, impulse: Vector3, secs: float) -> void:
	if not players.has(s):
		return
	add_stat(s, "flops", 1.0)
	if rocket.holders.has(s):
		drop_holder(s, false)
	if players[s].item != 0:
		_item.rpc(s, 0)
	var id: int = Net.roster[s].peer
	if id == Net.my_id():
		players[s].knock(impulse, secs)
	else:
		_knock.rpc_id(id, s, impulse, secs)

@rpc("authority", "call_remote", "reliable")
func _knock(s: int, impulse: Vector3, secs: float) -> void:
	if players.has(s):
		players[s].knock(impulse, secs)
		if s == Net.my_slot():
			shake = maxf(shake, 0.35)

## Owner-side: this villager went in the water.
func fell_in(p: Player) -> void:
	if p.splash_cd > 0.0:
		return
	p.splash_cd = 0.5
	var at := p.global_position
	var c := level.checkpoint_for(at)
	p.place(c + Vector3(randf_range(-2, 2), 0.3, 1.0), p.yaw)
	_swam.rpc_id(1, p.slot, at)

@rpc("any_peer", "call_local", "reliable")
func _swam(s: int, at: Vector3) -> void:
	if _sender_ok(s):
		add_stat(s, "swims", 1.0)
		drop_holder(s, false)
		fx_event.rpc("splash", Vector3(at.x, -0.7, at.z))

func add_stat(s: int, k: String, v: float) -> void:
	if not stats.has(s):
		stats[s] = {}
	stats[s][k] = float(stats[s].get(k, 0.0)) + v

func on_bump(add: float, pos: Vector3) -> void:
	_bump.rpc(add, pos)

@rpc("authority", "call_local", "unreliable")
func _bump(add: float, pos: Vector3) -> void:
	Sfx.at("bump", pos, clampf(-12.0 + add * 0.6, -12.0, 3.0))
	bump_cam(pos, add * 0.012)
	if add > 5.0:
		Fx.burst(world, pos, [Color("fff3b0"), Color("ffb02e")], int(6 + add * 0.6), 5.0, 0.05, 0.4)
	hud.heat_kick = maxf(hud.heat_kick, add / 25.0)

@rpc("authority", "call_local", "reliable")
func say(a: String, b: String) -> void:
	hud.banner(a, b, 2.4)

@rpc("authority", "call_local", "reliable")
func set_rocket_state(s: int) -> void:
	rocket.enter(s)
	match s:
		Rocket.FIZZ:
			hud.banner("LET GO!", "or splash it with water, quick", 2.2, true)
			Sfx.play("warn", 0.0, 1.2)
		Rocket.FLY:
			Sfx.at("boom", rocket.global_position, 2.0)
			bump_cam(rocket.global_position, 0.7)
			Fx.burst(world, rocket.global_position, [Color("fff3b0"), Color("ff7b2e"), Color("d9cdd0")], 50, 9.0, 0.22, 0.9)
			for sl: int in rocket.holders:
				Sfx.at("waah", players[sl].global_position, 3.0, 0.9 + sl * 0.13)
		Rocket.MOUNTED:
			hud.banner("ON THE TOWER!", "Get a torch from the fire and light the fuse", 3.0)
			Sfx.play("cheer", -6.0)
			level.crowd_mat.set_shader_parameter("hype", 0.25)
		Rocket.COUNTDOWN:
			hud.banner("RUN!", "", 1.6, true)
			hud.countdown = 5.0

@rpc("authority", "call_local", "reliable")
func fx_event(kind: String, pos: Vector3) -> void:
	match kind:
		"grab": Sfx.at("grab", pos, -6.0)
		"letgo": Sfx.at("letgo", pos, -8.0)
		"moo": Sfx.at("moo", pos, 3.0)
		"splash", "splash_small":
			Sfx.at("splash", pos, 0.0 if kind == "splash" else -9.0)
			Fx.burst(world, pos, [Color("e6f7f5"), Color("6fc4c4")], 36 if kind == "splash" else 12, 7.0 if kind == "splash" else 3.5, 0.14, 0.8)
		"cool":
			Sfx.at("sizzle", pos, 2.0)
			Sfx.at("splash", pos, -5.0)
			rocket.steam.restart()
			rocket.steam.emitting = true
		"boom":
			Sfx.at("pop", pos, 3.0, 0.7)
			Fx.burst(world, pos, [Color("d9cdd0"), Color("8d8794")], 30, 5.0, 0.3, 1.2, 0.5)
			hud.toast("Misfire! That cost you some powder.")
		"rescue":
			Sfx.at("splash", pos, -8.0)
			Fx.burst(world, pos, [Color("fbeed3"), Color("d9cdd0")], 24, 4.0, 0.22, 0.8, 0.5)
			hud.toast("The village fished your rocket out. It's a bit damp.")

func first_bot() -> int:
	for s in 4:
		if players.has(s) and (players[s].bot or auto_me):
			return s
	return -1

func human_near_rocket() -> bool:
	for s: int in players:
		var p: Player = players[s]
		if not p.bot and (rocket.holders.has(s) or rocket.reach(p.hand_pos()) < 5.0):
			return true
	return false

# ================================================================ launch and result
@rpc("authority", "call_local", "reliable")
func _launch(height: float, rival: float) -> void:
	phase = Phase.LAUNCH
	_launch_h = height
	rocket.enter(Rocket.LAUNCHED)
	rocket.set_physics_process(false)
	rocket._fx()
	rocket.smoke.amount = 160
	rocket.smoke.lifetime = 3.0
	_cine = {"t": 0.0, "h": height, "rival": rival, "from": rocket.global_position, "boom": false, "dur": 6.5}
	level.crowd_mat.set_shader_parameter("hype", 0.45)
	Sfx.play("boom", 2.0)
	Sfx.play("cheer", 0.0)
	Fx.burst(world, rocket.global_position - Vector3(0, 2, 0), [Color("ffe9c9"), Color("d9cdd0"), Color("c9bfc9")], 90, 12.0, 0.45, 2.0, 0.5)
	shake = 0.8
	hud.show_launch(height, rival)

func launch_height_now() -> float:
	if _cine.is_empty():
		return 0.0
	var k := clampf(_cine.t / _cine.dur, 0.0, 1.0)
	return _cine.h * (1.0 - pow(1.0 - k, 2.2))

func _cine_tick(dt: float) -> void:
	_cine.t += dt
	var k: float = clampf(_cine.t / _cine.dur, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 2.2)
	var frac: float = _cine.h / Rocket.TIERS[tier].max
	var up: float = 150.0 * frac * (0.15 * k + 0.85 * e)
	var pos: Vector3 = _cine.from + level.tower_dir * up + Vector3(sin(_cine.t * 5.0) * 0.5 * k, 0, 0)
	if not _cine.boom:
		rocket.global_position = pos
		rocket.rotate_object_local(Vector3.FORWARD, dt * 5.0)
	# lift-off from the crowd's side, then chase it up with the valley shrinking underneath
	var eye := Vector3(4.6, 1.5, level.cradle.z + 11.0)
	var a: float = 0.55 + float(_cine.t) * 0.12
	var back := lerpf(2.1, 4.6, smoothstep(0.72, 1.0, k)) * rocket.length
	var chase := pos + Vector3(sin(a) * back, back * 0.62, cos(a) * back)
	var blend: float = smoothstep(1.5, 2.5, float(_cine.t))
	if _cine.t < 0.5:
		eye = cam.global_position.lerp(eye, 1.0 - exp(-dt * 9.0))
	cam.global_position = eye.lerp(chase, blend)
	cam.look_at(pos + Vector3(0, lerpf(0.5, -0.8, blend), 0), Vector3.UP)
	cam.fov = lerpf(cam.fov, 62.0, 1.0 - exp(-dt * 4.0))
	if k >= 1.0 and not _cine.boom:
		_cine.boom = true
		rocket.visible = false
		rocket.fuse_snd.stop()
		rocket.roar_snd.stop()
		for i in 3:
			Fx.burst(world, pos + Vector3(randf_range(-6, 6), randf_range(-3, 4), randf_range(-4, 0)) * (0.0 if i == 0 else 1.0), [[Color("ffe07a"), Color("e8432e")], [Color("fbeed3"), Color("2f9e8f")], [Color("f7b32b"), Color("d6478c")]][i], 90, 17.0, 0.42, 2.4, -3.0)
		Sfx.play("boom", -2.0, 0.8)
		Sfx.play("cheer" if _cine.h > _cine.rival else "aww", 2.0)
	if Net.is_host() and _cine.t > _cine.dur + 2.2:
		_finish(_cine.h, "")

func _finish(height: float, why: String) -> void:
	if _result_sent:
		return
	_result_sent = true
	var c: Dictionary = Rocket.TIERS[tier]
	_result.rpc({"height": height, "rival": c.max * c.rival, "why": why, "tier": tier, "misfires": misfires, "pots": pots_broken,
		"powder": rocket.powder, "time": TIMES[tier] - time_left, "awards": _awards()})

func _awards() -> Array:
	var list := [["air", "Frequent flyer", "%.1f s hanging off a live rocket", 0.8], ["swims", "River inspector", "fell in %s", 1.0], ["water", "Fire brigade", "cooled the rocket %s", 1.0],
		["pots", "Owes the potter", "smashed a stack %s", 1.0], ["flops", "Professional ragdoll", "flattened %s", 1.0], ["drops", "Butterfingers", "let go %s", 3.0], ["carry", "Strong back", "carried for %d s", 5.0]]
	var out: Array = []
	var used := {}
	for a: Array in list:
		var best := -1
		var bv: float = a[3] - 0.001
		for s: int in stats:
			var v: float = stats[s].get(a[0], 0.0)
			if not used.has(s) and v > bv:
				bv = v
				best = s
		if best >= 0 and Net.roster.has(best):
			used[best] = true
			out.append([best, Net.roster[best].name, a[1], (a[2] as String) % (bv if a[0] == "air" else (int(bv) if a[0] == "carry" else ("once" if int(bv) == 1 else "%d times" % int(bv))))])
	return out

@rpc("authority", "call_local", "reliable")
func _result(d: Dictionary) -> void:
	phase = Phase.RESULT
	var win: bool = d.height > d.rival
	_cine = {}
	rocket.visible = false
	rocket.fuse_snd.stop()
	rocket.roar_snd.stop()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("win" if win else "lose", -4.0)
	level.crowd_mat.set_shader_parameter("hype", 0.4 if win else 0.06)
	# losers go in the mud, as tradition demands
	var c := level.mud_pit if not win else level.mud_pit + Vector3(5.0, 0, 0.5)
	for s: int in players:
		var p: Player = players[s]
		p.item = 0
		if p.is_mine():
			p.place(c + Vector3(-1.7 + s * 1.05, 0.1 if win else 5.0 + s * 1.3, 0.4 * (s % 2)), PI)
			if win:
				p.dance = true
			else:
				p.knock(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), 1.2 + s * 0.15)
		p.dance = win
		p.muddy = not win
		p.model.set_muddy(p.muddy)
	if not win:
		get_tree().create_timer(0.75).timeout.connect(func() -> void:
			Sfx.at("splash", c, 2.0)
			Fx.burst(world, c + Vector3(0, 0.3, 0), [Color("7d5239"), Color("5c3a28")], 60, 9.0, 0.2, 1.2))
	else:
		for i in 4:
			Fx.burst(world, c + Vector3(-3 + i * 2, 3.5, -1), Level.FLAGS, 40, 7.0, 0.08, 2.4, -4.0)
	hud.show_result(d, win)

# ================================================================ camera and input
func bump_cam(pos: Vector3, amount: float) -> void:
	var d := cam.global_position.distance_to(pos)
	shake = clampf(maxf(shake, amount * clampf(1.4 - d / 30.0, 0.0, 1.0)), 0.0, 1.0)

func _process(dt: float) -> void:
	if level == null or art:
		return
	shake = move_toward(shake, 0.0, dt * 1.6)
	if phase == Phase.LAUNCH and not _cine.is_empty():
		_cine_tick(dt)
	elif phase == Phase.MENU:
		_menu_t += dt
		var a := 0.5 + sin(_menu_t * 0.13) * 0.35
		var ctr := Vector3(0, 1.2, 0)
		cam.global_position = ctr + Vector3(sin(a) * 6.6, 1.1 + sin(_menu_t * 0.2) * 0.25, -cos(a) * 6.6)
		cam.look_at(ctr + Vector3(0, 0.35, 0), Vector3.UP)
		cam.fov = 55
		cam.h_offset = -1.9 if hud.size_wide() else 0.0
		cam.v_offset = 0.0 if hud.size_wide() else -1.6
	elif phase == Phase.RESULT:
		var c := level.mud_pit + Vector3(2.5, 0, 0)
		cam.global_position = cam.global_position.lerp(c + Vector3(0.9, 2.1, 6.4), 1.0 - exp(-dt * 3.0))
		cam.look_at(c + Vector3(0, 1.1, 0), Vector3.UP)
		cam.fov = lerpf(cam.fov, 50.0, dt * 3.0)
		cam.h_offset = lerpf(cam.h_offset, -1.5 if hud.size_wide() else 0.0, dt * 3.0)
		cam.v_offset = 0.0 if hud.size_wide() else -1.4
	else:
		_follow(dt)
	if shake > 0.0 and phase != Phase.MENU:
		cam.h_offset += randf_range(-1, 1) * shake * 0.12
		cam.v_offset += randf_range(-1, 1) * shake * 0.12

func _follow(dt: float) -> void:
	_look_wait -= dt
	cam.h_offset = lerpf(cam.h_offset, 0.0, 0.3)
	cam.v_offset = lerpf(cam.v_offset, 0.0, 0.3)
	var p := me()
	var focus: Vector3
	if p:
		focus = p.global_position + Vector3(0, 1.9, 0)
	else:
		focus = rocket.global_position + Vector3(0, 1, 0)
	if auto_me:
		focus = rocket.global_position + Vector3(0, 0.9, 0)
		var s := level.project(rocket.global_position)
		var d := level.at(s + 5.0) - level.at(s - 1.0)
		look.x = lerp_angle(look.x, atan2(-d.x, -d.z) + 0.55, dt * 0.9)
		look.y = -0.30
	var joy := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if joy.length() > 0.18:
		look += Vector2(-joy.x, -joy.y) * dt * 2.8
	look.y = clampf(look.y, -1.2, 0.5)
	rig.global_position = rig.global_position.lerp(focus, 1.0 - exp(-dt * 16.0)) if rig.global_position.distance_to(focus) < 12.0 else focus
	rig.rotation = Vector3(look.y, look.x, 0)
	var held := p != null and p.holding()
	rig.spring_length = lerpf(rig.spring_length, (5.0 + rocket.length * 0.3) if held or auto_me else 5.6, dt * 3.0)
	cam.global_transform = rig.global_transform.translated_local(Vector3(0, 0, rig.get_hit_length()))
	var fast := rocket.state == Rocket.FLY and held
	cam.fov = lerpf(cam.fov, 84.0 if fast else 68.0, dt * 4.0)

func read_input() -> Dictionary:
	if phase != Phase.PLAY or hud.blocking():
		return {"move": Vector2.ZERO, "grab": false, "jump": false, "use": false}
	var v := Input.get_vector("left", "right", "fwd", "back")
	if hud.touch.stick.length() > 0.05:
		v = hud.touch.stick
	var f := Vector2(-sin(look.x), -cos(look.x))
	var r := Vector2(cos(look.x), -sin(look.x))
	return {"move": r * v.x - f * v.y, "grab": (Input.is_action_pressed("grab") and not hud.touch_mode) or hud.touch.grab,
		"jump": Input.is_action_pressed("jump") or hud.touch.jump, "use": (Input.is_action_pressed("use") and not hud.touch_mode) or hud.touch.use}

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu") and phase == Phase.PLAY:
		hud.toggle_pause()
	elif phase == Phase.PLAY and not hud.blocking():
		if e is InputEventMouseMotion and not hud.touch_mode and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or OS.has_feature("web")):
			if _look_wait <= 0.0:
				look -= (e.relative as Vector2).limit_length(160.0) * sens
		elif e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not hud.touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_look_wait = 0.25
		elif e.is_action_pressed("hey") and me():
			hey.rpc(Net.my_slot())
