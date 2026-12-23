extends Node3D
## Director: owns the round, the host-side rules, the camera and all gameplay RPCs.
## Peers own their villager; the host owns the rocket, animals, hazards, clock and score.

enum Phase { MENU, PLAY, LAUNCH, RESULT, STORY }

var phase := Phase.MENU
var level: Level
var rocket: Rocket
var players: Dictionary = {}          # slot -> Player
var buffalo: Array[Buffalo] = []
var rc := {"seed": 1, "diff": 1, "chapter": -1, "tier": 0, "segs": ["village", "river"], "night": false, "storm": false, "raiders": 0, "title": ""}   # this round's recipe
var tier := 0
var seed_value := 1
var time_left := 0.0
var time_total := 1.0
var clock := 0.0                      # round clock shared by all peers; the mills turn on it
var raiders: Array[Raider] = []
var wind := Vector3.ZERO              # current push, 0..1 sideways
var gust := {}                        # {dir, t}: first second is the warning, then it blows
var cast := {}                        # story characters on stage: id -> Npc
var step := -1                        # practice yard progress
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
var _raid_t := 12.0
var _nut_t := 0.0
var _gust_t := 10.0
var _bolt_t := 6.0
var _mill_cd := {}
var _hey_cd := {}
var _seg_i := -1
var _lines: Array = []
var _line_i := -1
var _story_key := ""
var _step_t := 0.0
var _sky: ProceduralSkyMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _rain: CPUParticles3D
var _streaks: CPUParticles3D
var _wind_snd: AudioStreamPlayer
var _rain_snd: AudioStreamPlayer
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
	_weather_nodes()
	Net.roster_changed.connect(_on_roster)
	Net.room_changed.connect(func() -> void: hud.refresh_lobby())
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
	_sky = sky
	_env = env
	var sun := DirectionalLight3D.new()
	_sun = sun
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

## Sky, light and fog for the four kinds of weather.
func _mood(night: bool, storm: bool) -> void:
	var m: Array = [["3f7fc4", "ffd9a3", "e9d9c4", "c9d3e6", 0.0036, "b4b9e6", 0.47, "ffe9cc", 0.72],
		["0d1538", "4a4585", "2a2c58", "232a58", 0.0105, "6f7fd6", 0.44, "a9bbff", 0.34],
		["56657d", "a9afb8", "98a0ab", "a3abb8", 0.0085, "a9b2cc", 0.5, "dfe6f0", 0.36],
		["0b1026", "2f3358", "1e2142", "1d2344", 0.0145, "6474c4", 0.42, "9fb0f0", 0.26]][(1 if night else 0) + (2 if storm else 0)]
	_sky.sky_top_color = Color(m[0])
	_sky.sky_horizon_color = Color(m[1])
	_sky.ground_horizon_color = Color(m[2])
	_sky.ground_bottom_color = Color(m[3])
	_env.fog_light_color = Color(m[3])
	_env.fog_density = m[4]
	_env.ambient_light_color = Color(m[5])
	_env.ambient_light_energy = m[6]
	_sun.light_color = Color(m[7])
	_sun.light_energy = m[8]
	_rain.emitting = storm
	_rain.visible = storm
	_set_loop(_rain_snd, storm, "rain")

func _weather_nodes() -> void:
	_rain = Fx.streaks(self, 260, Vector3(0.018, 0.5, 0.018), Vector3(9, 0.5, 9), Vector3(0.6, -17, 0), Color(0.86, 0.92, 1.0, 0.6), 0.75)
	_streaks = Fx.streaks(self, 40, Vector3(1.6, 0.03, 0.03), Vector3(1, 2.4, 9), Vector3(20, 0, 0), Color(1, 1, 1, 0.55), 0.7)
	_wind_snd = AudioStreamPlayer.new()
	_rain_snd = AudioStreamPlayer.new()
	for p: AudioStreamPlayer in [_wind_snd, _rain_snd]:
		p.bus = "SFX"
		p.volume_db = -13.0
		add_child(p)

func _set_loop(p: AudioStreamPlayer, on: bool, n: String) -> void:
	if Sfx.mute or p.playing == on:
		return
	if p.stream == null:
		p.stream = Sfx.stream(n, true)
	p.playing = on

## Difficulty number for this round, e.g. d("heat").
func d(k: String) -> float:
	return Story.DIFF[rc.diff][k]

# ================================================================ world set-up
func to_menu() -> void:
	phase = Phase.MENU
	if Net.roster.is_empty():
		Net.solo()
	if Net.is_host():
		Net.set_room("playing", false)
	_build({"seed": randi() % 1000, "diff": 1, "chapter": -1, "tier": 0, "segs": ["village", "river"], "night": false, "storm": false, "raiders": 0, "title": ""})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Net.online:
		hud.show_room()
	else:
		hud.show_menu()

## Host: everyone back to the room screen, seats and settings kept.
@rpc("authority", "call_local", "reliable")
func to_lobby() -> void:
	if Net.is_host():
		Net.clear_ready()
	to_menu()
	if not Net.online:
		hud.show_room()

## Everyone lines up for the room screen.
func lineup() -> void:
	for s: int in players:
		players[s].place(Vector3(3.3 - s * 2.2, 0.1, -5.4), 0.0)

func _build(r: Dictionary) -> void:
	rc = r
	var t: int = r.tier
	tier = t
	seed_value = r.seed
	cast.clear()
	raiders.clear()
	wind = Vector3.ZERO
	gust = {}
	clock = 0.0
	step = -1
	_seg_i = -1
	_raid_t = randf_range(9.0, 14.0)
	_gust_t = randf_range(7.0, 11.0)
	_mill_cd.clear()
	_mood(r.night, r.storm)
	hud.hide_card()
	for c in world.get_children():
		world.remove_child(c)
		c.queue_free()
	buffalo.clear()
	level = Level.new()
	world.add_child(level)
	level.build(r)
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
	for i in int(r.raiders):
		var rd := Raider.new()
		world.add_child(rd)
		rd.setup(self)
		raiders.append(rd)
	if r.night:
		var fire := OmniLight3D.new()
		fire.light_color = Color("ff9a4a")
		fire.light_energy = 2.4
		fire.omni_range = 13.0
		fire.position = level.brazier + Vector3(0, 1.8, 0)
		world.add_child(fire)
	_cine = {}
	misfires = 0
	pots_broken = 0
	time_total = (22.0 + level.total * (0.92 + 0.05 * t)) * d("time")
	time_left = time_total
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
	if rocket:
		rocket.fit_team(players.size())
	if Net.is_host() and Net.online:
		for s: int in Net.roster:
			var id: int = Net.roster[s].peer
			if id != 1 and not known.has(id):
				known[id] = true
				if phase == Phase.STORY:
					start_story.rpc_id(id, rc, _story_key, _line_i)
				elif phase == Phase.PLAY:
					start_round.rpc_id(id, rc)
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

## Host: play what the room screen says. The story scene is skipped when retrying.
func begin(skip_intro := false) -> void:
	if not Net.is_host():
		return
	var r := Story.make_round(Net.room, randi() % 100000)
	Net.set_room("playing", true)
	if r.chapter >= 0 and not skip_intro:
		start_story.rpc(r, "intro", 0)
	else:
		start_round.rpc(r)

func practice() -> void:
	Net.solo()
	start_round(Story.training())

# ---------------------------------------------------------------- story scenes
@rpc("authority", "call_local", "reliable")
func start_story(r: Dictionary, key: String, line: int) -> void:
	phase = Phase.STORY
	_build(r)
	_story_key = key
	_lines = Story.ENDING if key == "ending" else Story.CHAPTERS[r.chapter].intro
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var ids := []
	for l: Array in _lines:
		if not l[0] in ids:
			ids.append(l[0])
	for id: String in ids:
		_actor(id, {"granny": Vector3(-1.7, 0, -8.4), "toad": Vector3(0.25, 0, -8.9), "chief": Vector3(2.3, 0, -8.2)}[id], {"granny": -0.25, "toad": 0.0, "chief": 0.3}[id])
	if key == "ending":
		_rain.visible = true
		_rain.emitting = true
		_set_loop(_rain_snd, true, "rain")
		for s: int in players:
			players[s].dance = true
	cam.global_position = Vector3(1.0, 3.2, -17.0)
	cam.fov = 48
	hud.show_story(r, key)
	_line_i = -1
	_line(line)

func _actor(id: String, at: Vector3, yaw: float) -> Npc:
	var n := Npc.new()
	world.add_child(n)
	n.setup(id)
	n.rotation.y = yaw
	n.position = at
	if id == "toad":
		var k := MeshKit.new()
		k.cyl(Vector3.ZERO, Vector3(0, 0.5, 0), 0.36, 0.55, Color("8c4a32"), 12, true)
		k.cyl(Vector3(0, 0.5, 0), Vector3(0, 0.95, 0), 0.55, 0.4, Color("a05a3e"), 12, true)
		k.cyl(Vector3(0, 0.45, 0), Vector3(0, 0.54, 0), 0.565, 0.565, Color("f5b829"), 12)
		var j := k.node()
		world.add_child(j)
		j.position = at
		n.position.y += 0.95
		n.scale = Vector3.ONE * 1.35
	cast[id] = n
	return n

@rpc("authority", "call_local", "reliable")
func _line(i: int) -> void:
	if phase != Phase.STORY:
		return
	_line_i = i
	if i < _lines.size():
		for id: String in cast:
			cast[id].talking = false
		hud.say_line(_lines[i][0], _lines[i][1], i, _lines.size())
	elif Net.is_host():
		if _story_key == "ending":
			_the_end.rpc()
		else:
			start_round.rpc(rc)

## Host only: next line, or straight to the round.
func story_next(skip := false) -> void:
	if phase == Phase.STORY and Net.is_host():
		_line.rpc(_lines.size() if skip else _line_i + 1)

@rpc("authority", "call_local", "reliable")
func _the_end() -> void:
	for id: String in cast:
		cast[id].talking = false
		cast[id].dance = true
	Sfx.play("cheer", -4.0)
	hud.show_end()

@rpc("authority", "call_local", "reliable")
func start_round(r: Dictionary) -> void:
	phase = Phase.PLAY
	_build(r)
	look = Vector2(0, -0.30)
	_look_wait = 0.5
	hud.show_play()
	if r.chapter != -2:
		hud.banner(r.title if r.chapter >= 0 else Rocket.TIERS[tier].name, "Carry it to the launch tower. Gently!", 3.4)
	Sfx.play("go")
	if not hud.touch_mode and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ================================================================ per tick
func me() -> Player:
	return players.get(Net.my_slot())

func _physics_process(dt: float) -> void:
	if level == null:
		return
	clock += dt
	_plank_tick(dt)
	_mill_tick(dt)
	_wind_tick(dt)
	if phase == Phase.PLAY:
		_tip_tick()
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
			for r in raiders:
				bf.append(r.global_position)
				bf.append(Vector3(r.yaw, r.state, 0))
			_snap.rpc(time_left, clock, rocket.global_position, rocket.global_basis.get_rotation_quaternion(), rocket.linear_velocity, rocket.heat, rocket.powder, hold, bf)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ps(s: int, p: Vector3, v: Vector3, y: float, f: int, w: Vector2) -> void:
	if not players.has(s) or not Net.roster.has(s) or Net.roster[s].peer != multiplayer.get_remote_sender_id():
		return
	players[s].apply_state(p, v, y, f, w)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snap(tl: float, ck: float, rp: Vector3, rq: Quaternion, rv: Vector3, h: float, pw: float, hold: PackedFloat32Array, bf: PackedVector3Array) -> void:
	if phase != Phase.PLAY:
		return
	time_left = tl
	clock = ck if absf(ck - clock) > 0.4 else lerpf(clock, ck + 0.03, 0.1)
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
	for i in raiders.size():
		var j := (buffalo.size() + i) * 2
		if j + 1 < bf.size():
			raiders[i]._net_pos = bf[j]
			raiders[i]._net_yaw = bf[j + 1].x
			raiders[i].state = int(bf[j + 1].y)

func _host_tick(dt: float) -> void:
	if phase != Phase.PLAY:
		return
	if rc.chapter == -2:
		_train_tick(dt)
	elif rocket.state < Rocket.COUNTDOWN:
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
	_monkeys(dt)
	_raids(dt)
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
				_launch.rpc(h, rival_height())

func rival_height() -> float:
	return 0.0 if rc.chapter == -2 else float(Rocket.TIERS[tier].max) * (float(Rocket.TIERS[tier].rival) + d("rival"))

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
			_cracker_t = 1.7 / d("raid")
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
				rocket.heat += 12.0 * d("heat")
				rocket._calm = 0.0
		n.queue_free())

# ---------------------------------------------------------------- monkeys
func _monkeys(dt: float) -> void:
	_nut_t -= dt
	if _nut_t > 0.0:
		return
	for z in level.monkey_zones:
		var targets: Array[Vector3] = []
		for s: int in players:
			var p: Player = players[s]
			if p.global_position.z < z.z0 and p.global_position.z > z.z1:
				targets.append(p.global_position + p.velocity * 0.9)
		if targets.is_empty():
			continue
		_nut_t = randf_range(1.2, 1.9) / d("raid")
		var t: Vector3 = targets[randi() % targets.size()] + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))
		t = Vector3(clampf(t.x, -Level.W + 1, Level.W - 1), 0.03, t.z)
		var from: Vector3 = z.perches[0]
		for q: Vector3 in z.perches:
			if q.distance_to(t) < from.distance_to(t):
				from = q
		_coconut.rpc(from, t)

@rpc("authority", "call_local", "reliable")
func _coconut(from: Vector3, to: Vector3) -> void:
	var k := MeshKit.new()
	k.ball(Vector3.ZERO, Vector3.ONE * 0.24, Color("7a5230"), 9, 6)
	k.ball(Vector3(0, 0.1, 0), Vector3(0.2, 0.18, 0.2), Color("8f6a40"), 7, 5)
	var n := k.node()
	world.add_child(n)
	n.position = from
	var ring := Fx.ring(world, to, 1.15)
	Sfx.at("whoosh", from, -4.0)
	var tw := n.create_tween()
	tw.tween_method(func(t: float) -> void:
		n.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 2.2, 0)
		n.rotation = Vector3(t * 7.0, 0, t * 5.0)
		ring.scale = Vector3.ONE * lerpf(0.35, 1.0, t), 0.0, 1.0, 1.15)
	tw.tween_callback(func() -> void:
		ring.queue_free()
		Sfx.at("bump", to, 2.0, 0.8)
		Fx.burst(world, to + Vector3(0, 0.25, 0), [Color("fff8ea"), Color("7a5230"), Color("8f6a40")], 18, 5.0, 0.1, 0.6)
		if Net.is_host() and phase == Phase.PLAY:
			if rocket.state == Rocket.IDLE:
				var gp := rocket.grab_point(rocket.nearest_t(to + Vector3(0, 1.6, 0)))
				if Vector2(gp.x - to.x, gp.z - to.z).length() < 0.75 + rocket.radius:
					rocket.apply_impulse(Vector3(0, -rocket.mass * 2.2, 0), gp - rocket.global_position)
					rocket.heat += 11.0 * d("heat")
					rocket._calm = 0.0
					on_bump(11.0, gp)
			for s: int in players:
				var q: Vector3 = players[s].global_position - to
				if absf(q.y) < 1.6 and Vector2(q.x, q.z).length() < 0.95:
					q.y = 0
					add_stat(s, "nuts", 1.0)
					flop(s, q.normalized() * 2.5 + Vector3(0, 5.0, 0), 1.1)
		n.queue_free())

# ---------------------------------------------------------------- rice mills
func mill_speed(m: Dictionary) -> float:
	return m.speed * [0.8, 1.1, 1.4][rc.diff]

func mill_angle(m: Dictionary, arm: int) -> float:
	return m.phase + mill_speed(m) * clock + TAU * arm / m.arms

## Seconds until a low arm reaches this spot (bots jump on it).
func mill_eta(p: Vector3) -> float:
	var best := 99.0
	for m in level.mills:
		if m.y > 1.0 or Vector2(p.x - m.pos.x, p.z - m.pos.z).length() > float(m.len) + 0.3:
			continue
		var b := atan2(p.z - m.pos.z, p.x - m.pos.x)
		var sp := mill_speed(m)
		for a in int(m.arms):
			best = minf(best, fposmod((b - mill_angle(m, a)) * signf(sp), TAU) / absf(sp))
	return best

## True while a rocket with its nose at `z` should wait for the high arm to pass.
func mill_blocks(z: float) -> bool:
	for m in level.mills:
		var gap: float = z - (m.pos.z + 5.2)
		if m.y < 1.0 or gap < 0.0 or gap > 2.0:
			continue
		var sp := mill_speed(m)
		var sg := signf(sp)
		var into := fposmod((mill_angle(m, 0) - ((PI if m.pos.x > 0.0 else 0.0) - sg * 0.75)) * sg, TAU)
		if into < 1.5 or (TAU - into) / absf(sp) < 3.6:
			return true
	return false

func _mill_tick(dt: float) -> void:
	for i in level.mills.size():
		var m: Dictionary = level.mills[i]
		m.node.rotation.y = -mill_angle(m, 0)
		if not Net.is_host() or phase != Phase.PLAY:
			continue
		var o := Vector2(m.pos.x, m.pos.z)
		for a in int(m.arms):
			var an := mill_angle(m, a)
			var tip := o + Vector2(cos(an), sin(an)) * float(m.len)
			var push := Vector3(-sin(an), 0, cos(an)) * signf(mill_speed(m))
			if m.y < 1.0:
				for s: int in players:
					var p: Player = players[s]
					var q := Vector2(p.global_position.x, p.global_position.z)
					if p.flop_t <= 0.0 and p.global_position.y < 0.36 and _mill_cd.get(s, 0.0) < clock and Geometry2D.get_closest_point_to_segment(q, o, tip).distance_to(q) < 0.4:
						_mill_cd[s] = clock + 1.2
						add_stat(s, "mills", 1.0)
						flop(s, push * 4.5 + Vector3(0, 5.0, 0), 1.0)
			if rocket.state == Rocket.IDLE and _mill_cd.get("r%d" % i, 0.0) < clock:
				var r0 := rocket.grab_point(-rocket.length * 0.5)
				var r1 := rocket.grab_point(rocket.length * 0.5)
				var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(r0.x, r0.z), Vector2(r1.x, r1.z), o, tip)
				if hit != null:
					var tt := Vector2(r0.x, r0.z).distance_to(hit) / maxf(0.01, Vector2(r1.x - r0.x, r1.z - r0.z).length())
					var at := r0.lerp(r1, clampf(tt, 0.0, 1.0))
					if absf(at.y - float(m.y)) < rocket.radius + 0.34:
						_mill_cd["r%d" % i] = clock + 1.3
						rocket.apply_impulse(push * rocket.mass * 3.4 + Vector3(0, rocket.mass, 0), at - rocket.global_position)
						rocket.heat += 14.0 * d("heat")
						rocket._calm = 0.0
						on_bump(14.0, at)

# ---------------------------------------------------------------- weather
func _wind_tick(dt: float) -> void:
	if rc.storm and phase == Phase.PLAY and Net.is_host() and rocket.state < Rocket.MOUNTED and gust.is_empty() and current_seg() != "river":   # never on the bridge, that is just mean
		_gust_t -= dt
		if _gust_t <= 0.0:
			_gust_t = randf_range(7.0, 12.0) / d("raid")
			_gust.rpc(1.0 if randf() < 0.5 else -1.0)
	if gust.is_empty():
		wind = Vector3.ZERO
		return
	gust.t += dt
	var k := smoothstep(1.1, 1.8, gust.t) * (1.0 - smoothstep(3.9, 4.6, gust.t))
	wind = Vector3(gust.dir * k, 0, 0)
	_streaks.emitting = gust.t < 4.2
	if not Sfx.mute:
		_set_loop(_wind_snd, true, "wind")
		_wind_snd.volume_db = lerpf(-30.0, -5.0, maxf(k, minf(gust.t, 1.0) * 0.5))
	if gust.t > 4.7 or phase != Phase.PLAY:
		gust = {}
		_streaks.emitting = false
		_set_loop(_wind_snd, false, "wind")

@rpc("authority", "call_local", "reliable")
func _gust(dir: float) -> void:
	gust = {"dir": dir, "t": 0.0}
	_streaks.gravity = Vector3.ZERO
	_streaks.direction = Vector3(dir, 0, 0)
	hud.banner("", "Wind coming! Push against it", 1.5)

func _sky_tick(dt: float) -> void:
	# in the yard scenes the camera looks back at people's faces, so the sun moves behind it
	_sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(155), 0) if phase == Phase.STORY or (phase == Phase.MENU and hud.in_room) else Vector3(deg_to_rad(-42), deg_to_rad(38), 0)
	var c := cam.global_position
	if _rain.visible:
		_rain.global_position = c + Vector3(0, 7.5, 0) - cam.global_basis.z * 5.0
	if not gust.is_empty():
		_streaks.global_position = c - cam.global_basis.z * 7.0 - Vector3(gust.dir * 8.0, 0.5, 0)
	if rc.storm:
		_bolt_t -= dt
		if _bolt_t < 0.0:
			_bolt_t = randf_range(9.0, 17.0)
			var e := _env.ambient_light_energy
			var tw := create_tween()
			tw.tween_property(_env, "ambient_light_energy", e + 0.7, 0.04)
			tw.tween_property(_env, "ambient_light_energy", e, 0.35)
			Sfx.play("thunder", -5.0, randf_range(0.8, 1.1))

# ---------------------------------------------------------------- thieves from the next village
func _raids(dt: float) -> void:
	for r in raiders:
		if r.state in [Raider.RUN, Raider.PULL, Raider.FLEE]:
			for s: int in players:
				var p: Player = players[s]
				if not p.holding() and p.global_position.distance_to(r.global_position) < 1.15 and (p.velocity.length() > 3.6 or p.flop_t > 0.0) and r.state != Raider.FLEE:
					r.knock((r.global_position - p.global_position).normalized() * 6.0 + Vector3(0, 5, 0))
					add_stat(s, "thieves", 1.0)
					fx_event.rpc("oof", r.global_position)
			if rocket.state == Rocket.FLY and rocket.grab_point(rocket.nearest_t(r.hand())).distance_to(r.hand()) < 1.5:
				r.knock(rocket.linear_velocity.limit_length(9.0) + Vector3(0, 6, 0))
	if raiders.is_empty() or rc.chapter == -2:
		return
	_raid_t -= dt
	if _raid_t > 0.0 or rocket.state != Rocket.IDLE or rocket.holders.is_empty():
		return
	var s := level.project(rocket.global_position)
	if s < 16.0 or s > level.total - 13.0 or current_seg() == "river":
		_raid_t = 1.5
		return
	for r in raiders:
		if r.state == Raider.AWAY:
			raid(r)
			_raid_t = randf_range(12.0, 19.0) / d("raid")
			return
	_raid_t = 3.0

func raid(r: Raider) -> void:
	var p := rocket.global_position
	var y := level.at(level.project(p)).y
	r.enter(Vector3((Level.W + 0.8) * (1.0 if randf() < 0.5 else -1.0), y + 0.8, p.z + randf_range(-3.0, 3.0)))

func thief_near(pos: Vector3, reach: float) -> Raider:
	for r in raiders:
		if r.state in [Raider.RUN, Raider.PULL] and r.global_position.distance_to(pos) < reach:
			return r
	return null

# ---------------------------------------------------------------- hints on the way
func current_seg() -> String:
	var i := 0
	for j in level.checkpoints.size():
		if rocket.global_position.z <= level.checkpoints[j].z + 1.0:
			i = j
	return level.names[i]

func _tip_tick() -> void:
	if rc.chapter == -2 or _snap_n % 15 != 0:
		return
	var i := level.names.find(current_seg())
	if i > _seg_i:
		_seg_i = i
		var tip: Array = Story.TIPS.get(level.names[i], ["", ""])
		if tip[1] != "":
			hud.card(tip[0], tip[1], 6.0)

func _train_tick(dt: float) -> void:
	var p := me()
	if p == null:
		return
	_step_t += dt
	var s := level.project(rocket.global_position)
	var next := false
	match step:
		-1: next = true
		0: next = rocket.reach(p.hand_pos()) < 2.0
		1: next = p.holding() and _step_t > 1.0
		2: next = s > 42.0 or rocket.heat > 70.0
		3: next = rocket.heat < 45.0 and _step_t > 1.0 and rocket.state == Rocket.IDLE
		4: next = raiders[0].state in [Raider.FLEE, Raider.DOWN, Raider.AWAY] and _step_t > 0.5
		5: next = rocket.state == Rocket.MOUNTED
		6: next = rocket.state == Rocket.COUNTDOWN
	if step >= 5 and rocket.state == Rocket.COUNTDOWN:
		step = 6
		next = true
	if not next:
		return
	step += 1
	_step_t = 0.0
	if step == 3:
		rocket.heat = 78.0
		rocket._calm = -6.0
	elif step == 4:
		raid(raiders[0])
	hud.train_card(step)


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
		if thief_near(pos, 3.4):
			return {"kind": "soak", "text": "Soak the thief!", "hold": 0.0}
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
		"soak":
			_item.rpc(s, 0)
			var r := thief_near(players[s].global_position, 4.0)
			if r:
				r.nerve = 0
				r.scare(players[s].global_position)
				add_stat(s, "thieves", 1.0)
				fx_event.rpc("splash", r.global_position + Vector3(0, 1, 0))
		"light":
			_item.rpc(s, 0)
			set_rocket_state.rpc(Rocket.COUNTDOWN)

@rpc("authority", "call_local", "reliable")
func _item(s: int, i: int) -> void:
	if players.has(s):
		players[s].item = i

## A shout. Loud, silly, and the only thing the lads from the next village are afraid of.
@rpc("any_peer", "call_local", "reliable")
func hey(s: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not players.has(s) or not Net.roster.has(s) or (id > 1 and Net.roster[s].peer != id) or _hey_cd.get(s, 0) > Time.get_ticks_msec():
		return
	_hey_cd[s] = Time.get_ticks_msec() + 700
	var pos: Vector3 = players[s].global_position
	Sfx.at("hey", pos, 4.0, 0.85 + s * 0.12)
	players[s].model._squash = 0.2
	players[s].shout()
	if Net.is_host() and phase == Phase.PLAY:
		var r := thief_near(pos, 5.0)
		if r and r.scare(pos):
			add_stat(s, "thieves", 1.0)

func shout() -> void:
	if me() and phase in [Phase.PLAY, Phase.MENU]:
		hey.rpc(Net.my_slot())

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
			if rc.chapter != -2:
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
		"oof": Sfx.at("oof", pos, 0.0, 0.8)
		"thief":
			Sfx.play("warn", -2.0, 0.8)
			hud.banner("", "A thief is pulling your rocket! %s" % ("Tap HEY!" if hud.touch_mode else "Shout with Q"), 2.6)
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
	var win := height > rival_height()
	var crit := [win, win and rocket.powder >= 70.0, win and time_left >= time_total * 0.2]
	_result.rpc({"height": height, "rival": rival_height(), "why": why, "tier": tier, "misfires": misfires, "pots": pots_broken,
		"powder": rocket.powder, "time": time_total - time_left, "awards": _awards(), "chapter": rc.chapter, "diff": rc.diff, "crit": crit, "stars": crit.count(true)})

func _awards() -> Array:
	var list := [["air", "Frequent flyer", "%.1f s hanging off a live rocket", 0.8], ["swims", "River inspector", "fell in %s", 1.0], ["water", "Fire brigade", "cooled the rocket %s", 1.0],
		["thieves", "Thief's nightmare", "chased one off %s", 1.0], ["nuts", "Coconut magnet", "hit on the head %s", 1.0], ["mills", "Forgot to jump", "swept by the mill %s", 1.0],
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
	if level == null or phase == Phase.MENU:
		return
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
	if d.chapter >= 0:
		var l: Array = Story.CHAPTERS[d.chapter]["win" if win else "lose"]
		var n := _actor(l[0], level.mud_pit + Vector3(2.6, 0, 1.6), PI + 0.15)
		n.talking = true
		var tw := n.create_tween()       # dies with the actor if the round is rebuilt early
		tw.tween_interval(3.5)
		tw.tween_callback(n.set.bind("talking", false))
	hud.show_result(d, win)

# ================================================================ camera and input
func bump_cam(pos: Vector3, amount: float) -> void:
	var d := cam.global_position.distance_to(pos)
	shake = clampf(maxf(shake, amount * clampf(1.4 - d / 30.0, 0.0, 1.0)), 0.0, 1.0)

func _process(dt: float) -> void:
	if level == null or art:
		return
	shake = move_toward(shake, 0.0, dt * 1.6)
	_sky_tick(dt)
	if phase == Phase.STORY:
		_story_cam(dt)
	elif phase == Phase.MENU and hud.in_room:
		var wide := hud.size_wide()
		cam.global_position = Vector3(0, 2.3 if wide else 2.7, -15.2 if wide else -17.0)
		cam.look_at(Vector3(0, 1.3, -5.4), Vector3.UP)
		cam.fov = 48
		cam.h_offset = 0.0
		cam.v_offset = -1.8 if wide else -2.6
		if wide and hud.root.size.y < 620.0:
			# short window: the panel covers most of it, so show everybody small along the top
			cam.global_position = Vector3(0, 2.6, -12.6)
			cam.look_at(Vector3(0, -2.0, -5.4), Vector3.UP)
			cam.fov = 70
			cam.v_offset = 0.0
	elif phase == Phase.LAUNCH and not _cine.is_empty():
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

func _story_cam(dt: float) -> void:
	var who: String = _lines[clampi(_line_i, 0, _lines.size() - 1)][0] if _lines.size() > 0 else ""
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	if not cast.has(who) or _line_i >= _lines.size() or hud.opening > 0.0:
		var e := Vector3(0.6, 2.3, -14.6)
		cam.global_position = cam.global_position.lerp(e, 1.0 - exp(-dt * 2.0))
		cam.look_at(Vector3(0.3, 1.2, -6), Vector3.UP)
		return
	var h: Vector3 = cast[who].head()
	var side := 0.7 if h.x > 0.5 else (-0.7 if h.x < -0.5 else 0.5)
	var far := 3.3 if hud.size_wide() else 4.6
	var eye := h + Vector3(side, 0.35, -far)
	cam.global_position = cam.global_position.lerp(eye, 1.0 - exp(-dt * 3.2))
	cam.look_at(Vector3(cam.global_position.x - side, h.y - 0.42, h.z), Vector3.UP)
	cam.fov = lerpf(cam.fov, 46.0, dt * 3.0)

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
		elif e.is_action_pressed("hey"):
			shout()
	elif phase == Phase.MENU and hud.in_room and e.is_action_pressed("hey"):
		shout()
