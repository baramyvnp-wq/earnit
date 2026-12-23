extends Node
## Command-line test driver. Example:
##   godot --headless --fixed-fps 60 -- --auto --tier=0 --seed=4
## --auto        bots play the whole course, prints one RESULT line, quits
## --host/--join=IP   same, across two processes
## --shots=DIR   saves screenshots at the times given by --at=2,8,20
var game: Node3D
var args := {}
var t := 0.0
var shots: Array = []
var started := false
var _log := 0.0
var maxheat := 0.0
var seen_hold := {}
var seen_move := 0.0
var _last_r := Vector3.INF
var vt := 0.0
var jolts: Array = []
var _anchor := Vector3.ZERO
var _still := 0.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("at"):
		for x: String in args.at.split(","):
			shots.append(float(x))
	if args.has("rseed"):
		seed(int(args.rseed))
	if args.has("size"):
		var p: PackedStringArray = args.size.split("x")
		get_window().size = Vector2i(int(p[0]), int(p[1]))
	if args.has("touch"):
		game.hud.touch_mode = true
	if args.has("port"):
		Net.port = int(args.port)
	if args.has("nolock"):
		game._look_wait = 1e9
	if args.has("host"):
		Net.my_name = "HostA"
		print("HOST ", Net.host())
		game.hud.show_room()
	elif args.has("join"):
		Net.my_name = "ClientB"
		Net.join(args.join)
	if args.has("flow"):
		_flow()
	if args.has("stars"):                   # pretend this many story stars were won
		for i in 5:
			game.hud.cfg.set_value("story", str(i), clampi(int(args.stars) - i * 3, 0, 3))
	if args.has("page"):
		game.hud.show_guide()
		game.hud.book.page = int(args.page)
		game.hud.book.fill()
	match args.get("screen", ""):
		"room": game.hud.show_room()
		"rooms": game.hud.show_rooms()
		"story": Net.room.mode = 0
		"pause": game.hud.toggle_pause()
	if args.has("auto"):
		game.auto_me = true
		game.auto_lead = not args.has("follow")
		game.sloppy = args.has("sloppy")
		game._on_roster()

## Pictures for the how-to-play book: --pic=1..7 freezes a small scene.
func _pic(n: int) -> void:
	game.art = true
	var segs: Array = {1: ["village"], 2: ["train"], 3: ["train"], 4: ["train"], 5: ["train"], 6: ["grove", "mill"], 7: ["train"]}[n]
	game.start_round({"seed": 3, "diff": 1, "chapter": -1, "tier": 1, "segs": segs, "night": false, "storm": false, "raiders": 1, "title": ""})
	game.hud.root.visible = false
	game.set_physics_process(false)
	var r: Rocket = game.rocket
	r.set_physics_process(false)
	r.freeze = true
	var o := Vector3(0, 0, -30.0)
	if n in [1, 7]:
		o = game.level.cradle * Vector3(0, 0, 1) + Vector3(0, 0, 13.0 if n == 1 else 0.0)
	if n == 6:
		o = Vector3(0, 0, game.level.mills[0].pos.z + 5.5)
	var yaw := 0.0
	var pos := o + Vector3(0, 1.95, 0)
	r.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	var spots: Array = []
	for s in 4:
		spots.append(r.grab_point([-1.5, -0.5, 0.6, 1.8][s]) - Vector3(0, 1.93, 0))
	var hold := [true, true, true, true]
	var items := [0, 0, 0, 0]
	var spins := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var face := [0.0, 0.0, 0.0, 0.0]
	var eye := o + Vector3(6.4, 2.5, -5.4)
	var at := o + Vector3(0, 1.35, 0)
	match n:
		1: eye = o + Vector3(6.0, 2.7, 6.6); at = o + Vector3(-0.8, 2.3, -5.0)
		2: hold[0] = true
		3:
			r.state = Rocket.FIZZ
			r.state_t = 0.05
			r.heat = 100.0
			hold = [false, false, true, false]
			spots = [o + Vector3(2.0, 0, -1.4), o + Vector3(-2.2, 0, -1.0), spots[2], o + Vector3(2.4, 0, 1.6)]
			face = [2.2, -2.2, 0.0, 2.4]
		4:
			r.global_position.y = 0.32
			hold = [false, false, false, false]
			var j: Vector3 = game.level.jars[1] - Vector3(1.1, 0, 0)
			r.global_position = j + Vector3(-2.6, 0.32, -0.5)
			spots = [j, r.global_position + Vector3(1.2, -0.3, -0.6), r.global_position + Vector3(-1.2, -0.3, 0.6), r.global_position + Vector3(-1.1, -0.3, -1.2)]
			items = [1, 1, 0, 0]
			face = [-PI * 0.5, PI * 0.5, -PI * 0.5, -PI * 0.5]
			o = j + Vector3(-1.4, 0, 0)
			eye = o + Vector3(1.6, 2.7, 6.0); at = o + Vector3(0, 0.8, 0)
		5:
			hold = [true, true, false, true]
			spots[2] = o + Vector3(2.0, 0, 0.5)
			face[2] = 2.7
			var t: Raider = game.raiders[0]
			t.set_physics_process(false)
			t.visible = true
			t.mark.visible = true
			t.global_position = r.grab_point(1.9) + Vector3(0.25, -1.93, 0.6)
			spots[3] = r.grab_point(0.4) - Vector3(0, 1.93, 0)
			for i in 20:
				t.model.animate(0.03, Vector3(2, 0, 1), true, true, Vector2.ZERO, 0, false, false)
			t.model.rotation.y = 2.6
			eye = o + Vector3(5.6, 2.5, 5.6); at = o + Vector3(0.4, 1.5, 0.6)
		6:
			game.level.mills[0].node.rotation.y = -0.4 if game.level.mills[0].pos.x < 0 else 2.7
			eye = o + Vector3(-3.0, 3.6, 7.6); at = o + Vector3(0.6, 1.2, -4.0)
		7:
			r.global_transform = game.mount_pose()
			hold = [false, false, false, false]
			items = [2, 0, 0, 0]
			spots = [o + Vector3(1.1, 0, 0.9), o + Vector3(-2.6, 0, 3.0), o + Vector3(4.6, 0, 2.2), o + Vector3(-4.4, 0, 3.6)]
			face = [0.6, PI - 0.3, PI + 0.2, PI + 0.4]
			eye = o + Vector3(3.4, 2.2, 8.4); at = o + Vector3(-0.2, 2.3, 0)
	r._fx()
	for s in 4:
		var p: Player = game.players[s]
		p.set_physics_process(false)
		p.tag.visible = false
		p.global_position = spots[s]
		p.model.rotation.y = face[s]
		for i in 30:
			p.model.animate(0.03, Vector3(0, 0, -3) if hold[s] or n in [3, 7] and s > 0 else Vector3.ZERO, true, hold[s], spins[s], items[s], false, n in [3, 7] and s > 0 and not hold[s])
	if n == 5:
		game.players[2].bubble.text = "HEY!"
		game.players[2].bubble.visible = true
	game.cam.global_position = eye
	game.cam.look_at(at, Vector3.UP)
	game.cam.fov = 44
	game.cam.h_offset = 0
	game.cam.v_offset = 0

## Two processes walk through everything a group does around a round:
## find the room, join by code, dress up, ready, story, round, result, back to the room, kick.
func _flow() -> void:
	var host: bool = args.flow == "host"
	var phases := []
	var watch := func() -> void:
		var n: String = game.Phase.keys()[game.phase]
		if phases.is_empty() or phases[-1] != n:
			phases.append(n)
	get_tree().process_frame.connect(watch)
	if args.has("port"):
		Net.beacon_port = Net.port + 500
	if host:
		game.hud._host()
		Net.set_room("chapter", 0)
		Net.set_room("diff", 2)
		while Net.human_count() < 2 or not Net.waiting_for().is_empty():
			await get_tree().create_timer(0.2).timeout
		print("FLOW host sees: ", Net.roster[1].name, " look ", Net.roster[1].look, " ready ", Net.roster[1].ready, " bots ", Net.roster[2].bot)
		game.begin()
		while game.phase == game.Phase.STORY:
			await get_tree().create_timer(0.3).timeout
			game.story_next()
		await get_tree().create_timer(2.0).timeout
		game._finish(300.0, "")
		await get_tree().create_timer(1.5).timeout
		game.to_lobby.rpc()
		await get_tree().create_timer(1.0).timeout
		print("FLOW host back in room: ready=", Net.roster[1].ready, " humans=", Net.human_count())
		Net.kick(1)
		await get_tree().create_timer(1.5).timeout
		print("FLOW host after kick: humans=", Net.human_count(), " seat 1 bot=", Net.roster[1].bot)
	else:
		var why := []
		Net.join_failed.connect(func(w: String) -> void: why.append(w))
		Net.my_name = "Dao"
		game.hud.show_rooms()
		while Net.room_list().is_empty():
			await get_tree().create_timer(0.2).timeout
		var r: Dictionary = Net.room_list()[0]
		print("FLOW client found: ", r.name, " | ", r.what, " | ", r.diff, " | ", r.p, "/4")
		var code := Net.code_from_ip(r.ip)
		print("FLOW code ", code, " -> ", Net.ip_from_code(code), " ok=", Net.ip_from_code(code) == r.ip)
		game.hud._join(code, r.port)
		while Net.my_slot() < 0:
			await get_tree().create_timer(0.1).timeout
		print("FLOW client in room screen=", game.hud.in_room, " chapter=", Net.room.chapter, " diff=", Net.room.diff)
		await get_tree().create_timer(0.4).timeout
		Net.set_me([5, 4], true)
		while why.is_empty():
			await get_tree().create_timer(0.2).timeout
		print("FLOW client told: ", why[0], " | online=", Net.online)
		await get_tree().create_timer(0.5).timeout
	print("FLOW phases ", " > ".join(phases))
	get_tree().quit()

## Poses a scene for store art: everyone hanging off a live rocket over the village.
func _art(kind: String) -> void:
	game.art = true
	game.start_round(_recipe({"tier": "2" if kind == "key" else "0", "seed": "1"}))
	game.hud.root.visible = false
	if kind == "key":
		var cl := CanvasLayer.new()
		add_child(cl)
		for i in 2:
			var l := Label.new()
			l.text = ["BANG FAI!", "ບັ້ງໄຟ"][i]
			l.add_theme_font_override("font", load("res://fonts/title.woff2") if i == 0 else game.hud.lao_font)
			l.add_theme_font_size_override("font_size", [150, 84][i])
			l.add_theme_color_override("font_color", [Color("ffd23f"), Color("fbeed3")][i])
			l.add_theme_color_override("font_outline_color", Color("2a1a35"))
			l.add_theme_constant_override("outline_size", 44 if i == 0 else 30)
			l.position = [Vector2(600, 480), Vector2(1120, 380)][i]
			cl.add_child(l)
	game.set_physics_process(false)
	var r: Rocket = game.rocket
	r.set_physics_process(false)
	r.freeze = true
	r.state = Rocket.FLY
	r._fx()
	r.smoke.amount = 40
	if kind == "key":
		r.global_transform = Transform3D(Basis.from_euler(Vector3(0.3, 2.1, 0)), Vector3(0, 6, -20))
	else:
		r.global_transform = Transform3D(Basis.from_euler(Vector3(0.45, 2.25, 0)), Vector3(0, 6, -20))
	for s: int in game.players:
		var p: Player = game.players[s]
		p.set_physics_process(false)
		p.tag.visible = false
		p.visible = kind == "key"
		var tt: float = [-0.25, -0.1, 0.05, 0.2][s] * r.length
		var a: float = [-0.5, -0.8, -1.1, -1.35][s]
		p.global_position = r.grab_point(tt) - Vector3(0, 1.62, 0)
		p.model.rotation.y = PI + [0.5, 0.15, 0.4, -0.1][s]
		for i in 40:
			p.model.animate(0.03, Vector3(6, 2, 0), false, true, Vector2(a, [-0.3, 0.2, -0.2, 0.3][s]), 0, false, true)
	if kind == "key":
		game.cam.global_position = Vector3(-0.2, 4.9, -13.4)
		game.cam.look_at(Vector3(0.1, 5.35, -20), Vector3.UP)
		game.cam.fov = 52
	else:
		game.cam.global_position = r.grab_point(-1.3) + Vector3(-0.35, 0.25, 2.1)
		game.cam.look_at(r.grab_point(-1.25), Vector3.UP)
		game.cam.fov = 40

## --chapter=0..4 plays a story chapter; otherwise --tier, --weather=0..3, --segs=a,b. --diff=0..2, default 1.
func _recipe(a: Dictionary) -> Dictionary:
	var ch := int(a.get("chapter", "-1"))
	var rm := {"mode": 0 if ch >= 0 else 1, "chapter": ch, "tier": int(a.get("tier", "0")), "diff": int(a.get("diff", "1")), "weather": int(a.get("weather", "0"))}
	var rc := Story.make_round(rm, int(a.get("seed", "1")))
	if a.has("segs"):
		rc.segs = Array(a.segs.split(","))
	if a.has("raiders"):
		rc.raiders = int(a.raiders)
	return rc

func _physics_process(dt: float) -> void:
	t += dt
	if args.has("pic"):
		if not started and t > 0.3:
			started = true
			_pic(int(args.pic))
		return
	if args.has("art"):
		if not started:
			started = true
			_art(args.art)
		return
	var wait_for := int(args.get("humans", "1"))
	if not started and t > 0.5 and not args.has("menu") and not args.has("flow") and not args.has("join") and Net.human_count() >= wait_for:
		started = true
		if args.has("train"):
			game.practice()
		elif args.has("story"):
			game.start_story.rpc(_recipe(args), args.story, int(args.get("line", "0")))
		else:
			game.start_round.rpc(_recipe(args))
		if args.has("powder"):
			game.rocket.powder = float(args.powder)
		if args.has("warp"):
			var c: Vector3 = game.level.checkpoints[mini(int(args.warp), game.level.checkpoints.size() - 1)]
			game.rocket.global_position = c + Vector3(0, 1.4, 0)
			for s: int in game.players:
				game.players[s].place(c + Vector3(-1.5 + s, 0.3, 1.5), 0.0)
	if game.rocket == null or args.has("flow"):
		return
	maxheat = maxf(maxheat, game.rocket.heat)
	if game.rocket.state == Rocket.IDLE and game.rocket.holders.size() > 0:
		jolts.append(game.rocket.jolt)
	for s: int in game.rocket.holders:
		seen_hold[s] = true
	if _last_r != Vector3.INF:
		seen_move += minf(1.0, _last_r.distance_to(game.rocket.global_position))
	_last_r = game.rocket.global_position
	if args.has("fake_voice") and Net.online and Net.my_slot() >= 0:
		vt += dt
		if vt > 0.04:
			vt = 0.0
			var fr := PackedFloat32Array()
			for i in Voice.FRAME:
				fr.append(sin(i * 0.2) * 0.5)
			game.voice.send(fr)
	if args.has("verbose"):
		_log -= dt
		if _log <= 0.0:
			_log = 5.0
			print("t=%.0f phase=%d s=%.1f/%.1f y=%.2f hold=%d heat=%.0f powder=%.0f state=%d" % [t, game.phase, game.level.project(game.rocket.global_position), game.level.total, game.rocket.global_position.y, game.rocket.holders.size(), game.rocket.heat, game.rocket.powder, game.rocket.state])
	if game.phase == game.Phase.PLAY and args.has("auto") and not args.has("shots"):
		if game.rocket.global_position.distance_to(_anchor) > 2.0 or game.rocket.state >= Rocket.MOUNTED:
			_anchor = game.rocket.global_position
			_still = 0.0
		_still += dt
		if _still > 30.0:
			print("STUCK tier=%d seed=%d route=%s rocket=%s basis_z=%s" % [game.tier, game.seed_value, str(game.level.names), str(game.rocket.global_position), str(game.rocket.global_basis.z)])
			for s: int in game.players:
				var p: Player = game.players[s]
				print("  P%d pos=%s move=%s t=%s vel=%s wall=%s item=%d" % [s, str(p.global_position), str(p.inp.move), str(game.rocket.holders.get(s, "-")), str(p.velocity), str(p.is_on_wall()), p.item])
			get_tree().quit(1)
			set_physics_process(false)
	if game.phase == game.Phase.RESULT and not args.has("shots"):
		jolts.sort()
		var jn := jolts.size()
		print("JOLT p50=%.1f p80=%.1f p95=%.1f" % ([jolts[jn / 2], jolts[int(jn * 0.8)], jolts[int(jn * 0.95)]] if jn > 0 else [0, 0, 0]))
		var names: Array = game.level.names
		print("RESULT ", JSON.stringify({"tier": game.tier, "seed": game.seed_value, "route": names, "height": game._launch_h, "diff": game.rc.diff, "chapter": game.rc.chapter, "weather": Story.WEATHER[(1 if game.rc.night else 0) + (2 if game.rc.storm else 0)], "win": game._launch_h > game.rival_height(), "limit": int(game.time_total),
			"time": snappedf(game.time_total - game.time_left, 0.1), "misfires": game.misfires, "powder": game.rocket.powder, "maxheat": snappedf(maxheat, 0.1), "holders_seen": seen_hold.keys(), "travel": snappedf(seen_move, 0.1), "voice_in": game.voice.packets_in, "pots": game.pots_broken, "stats": game.stats}))
		get_tree().quit()
	if t > float(args.get("limit", "600")):
		print("TIMEOUT phase=%d state=%d s=%.1f/%.1f pos=%s" % [game.phase, game.rocket.state, game.level.project(game.rocket.global_position), game.level.total, str(game.rocket.global_position)])
		get_tree().quit(1)

func _process(_dt: float) -> void:
	if args.has("shots"):
		get_viewport().disable_3d = shots.size() > 0 and t < shots[0] - 0.7
	if shots.size() > 0 and t >= shots[0]:
		var at: float = shots.pop_front()
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.save_png("%s/shot_%05.1f.png" % [args.shots, at])
		print("SHOT ", at, " phase ", game.phase, " fps ", Engine.get_frames_per_second())
		if shots.is_empty():
			get_tree().quit()
