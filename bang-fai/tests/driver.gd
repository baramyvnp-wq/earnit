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
		game.hud.show_menu()
	elif args.has("join"):
		Net.my_name = "ClientB"
		Net.join(args.join)
	if args.has("auto"):
		game.auto_me = true
		game.auto_lead = not args.has("follow")
		game.sloppy = args.has("sloppy")
		game._on_roster()

## Poses a scene for store art: everyone hanging off a live rocket over the village.
func _art(kind: String) -> void:
	game.art = true
	game.start_round(2 if kind == "key" else 0, 1)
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

func _physics_process(dt: float) -> void:
	t += dt
	if args.has("art"):
		if not started:
			started = true
			_art(args.art)
		return
	var wait_for := int(args.get("humans", "1"))
	if not started and t > 0.5 and not args.has("menu") and not args.has("join") and Net.human_count() >= wait_for:
		started = true
		game.start_round.rpc(int(args.get("tier", "0")), int(args.get("seed", "1")))
		if args.has("powder"):
			game.rocket.powder = float(args.powder)
		if args.has("warp"):
			var c: Vector3 = game.level.checkpoints[mini(int(args.warp), game.level.checkpoints.size() - 1)]
			game.rocket.global_position = c + Vector3(0, 1.4, 0)
			for s: int in game.players:
				game.players[s].place(c + Vector3(-1.5 + s, 0.3, 1.5), 0.0)
	if game.rocket == null:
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
		print("RESULT ", JSON.stringify({"tier": game.tier, "seed": game.seed_value, "route": names, "height": game._launch_h, "win": game._launch_h > Rocket.TIERS[game.tier].max * Rocket.TIERS[game.tier].rival,
			"time": snappedf(Net.is_host() if false else game.TIMES[game.tier] - game.time_left, 0.1), "misfires": game.misfires, "powder": game.rocket.powder, "maxheat": snappedf(maxheat, 0.1), "holders_seen": seen_hold.keys(), "travel": snappedf(seen_move, 0.1), "voice_in": game.voice.packets_in, "pots": game.pots_broken, "stats": game.stats}))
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
