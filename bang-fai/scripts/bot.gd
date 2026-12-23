class_name Bot
extends RefCounted
## Teammate for empty seats. Follows the humans' lead with the rocket: if you carry, they carry;
## if you stop, they stop. With no humans (autoplay, tests) they run the whole course themselves.

var _stuck := 0.0
var _last := Vector3.ZERO
var _jump_t := 0.0
var _side := 0.0
var _phase := randf() * 10.0
var _go := 0.0
var _regrab := 0.0
var _trip := randf_range(14.0, 45.0)

func think(p: Player, dt: float) -> void:
	var g: Node3D = p.game
	var r: Rocket = g.rocket
	var lv: Level = g.level
	var out := {"move": Vector2.ZERO, "grab": false, "jump": false, "use": false}
	p.inp = out
	if g.phase != g.Phase.PLAY:
		return
	_phase += dt
	_regrab -= dt
	var leads: bool = g.auto_lead or (g.auto_me and p.is_mine() and not p.bot)
	var me := p.global_position
	var target := me
	var stop := 0.35
	var hold := p.holding()
	match r.state:
		Rocket.FIZZ, Rocket.FLY:
			_regrab = randf_range(0.2, 0.9)
			var away := me - r.global_position
			away.y = 0
			# the brave one hangs on a little too long
			out.grab = hold and p.slot == 3 and r.state == Rocket.FIZZ and r.state_t < 2.2
			if away.length() < 7.0:
				target = me + away.normalized() * 4.0
		Rocket.MOUNTED:
			if leads and p.slot == g.first_bot():
				if p.item != 2:
					target = lv.brazier + Vector3(0, 0, 1.2)
				else:
					target = g.fuse_pos() + Vector3(0, 0, 0.8)
				stop = 0.5
				out.use = not g.context(p).is_empty() and (p.item != 2 or g.context(p).kind == "light") and (p.item == 2 or fmod(_phase, 0.4) < 0.2)
			else:
				target = lv.cradle + Vector3(-5.0 + p.slot * 3.2, 0, 9.5)
		Rocket.COUNTDOWN:
			target = lv.cradle + Vector3(-4.0 + p.slot * 2.6, 0, 15.0)
		Rocket.IDLE:
			var order: Array = g.players.keys()
			order.sort()
			var frac: float = [-0.34, -0.08, 0.16, 0.4][order.find(p.slot) % 4]
			var t: float = r.holders[p.slot] if hold else frac * r.length
			var gp := r.grab_point(t)
			if hold:
				out.grab = true
				stop = 0.08
				var sc := lv.project(r.global_position)
				var lead := _lead(g, r, lv, sc, leads)
				# nobody's perfect
				_trip -= dt * clampf(p.velocity.length() / 3.0, 0.0, 1.0)
				if _trip < 0.0 and p.bot:
					_trip = randf_range(26.0, 60.0)
					g.flop(p.slot, p.velocity * 1.1 + Vector3(0, 4.5, 0), 0.9)
				_go = move_toward(_go, lead, dt * 3.0)
				if _go > 0.05:
					target = lv.at(sc - t + 1.7 * _go)
					# close in on the cradle
					if sc > lv.total - 3.0:
						target = lv.cradle + Vector3(0, 0, t)
				else:
					# no clear direction along the road: just help push wherever the humans lean
					var lean := _lean(g, r)
					target = Vector3(gp.x + lean.x * 1.2, me.y, gp.z + lean.y * 1.2)
			else:
				var s_me := lv.project(me)
				var s_gp := lv.project(gp)
				if absf(s_me - s_gp) > 7.0:
					target = lv.at(s_me + signf(s_gp - s_me) * 3.0)
				else:
					target = gp
				if Vector2(gp.x - me.x, gp.z - me.z).length() < 1.1 and _regrab <= 0.0:
					out.grab = leads or g.human_near_rocket()
				if not (leads or g.human_near_rocket()):
					stop = 1.4
	var d := target - me
	d.y = 0
	if d.length() > stop:
		out.move = Vector2(d.x, d.z).limit_length(1.0) if not hold else (Vector2(d.x, d.z) * 1.3).limit_length(1.0)
	# keep out of furniture when walking alone
	if me.distance_to(_last) < 0.9 * dt and (out.move as Vector2).length() > 0.4:
		_stuck += dt
	else:
		_stuck = maxf(0.0, _stuck - dt * 2.0)
	_last = me
	if _stuck > 0.5 and not hold:
		if _side == 0.0:
			_side = 1.0 if randf() < 0.5 else -1.0
		out.jump = fmod(_phase, 0.5) < 0.1
		var m: Vector2 = out.move
		out.move = (m + Vector2(-m.y, m.x) * _side * 1.6).normalized()
		if _stuck > 6.0:
			_stuck = 0.0
			p.place(lv.at(lv.project(me)) + Vector3(0, 0.4, 0), p.yaw)
	elif _stuck <= 0.0:
		_side = 0.0
	if leads and g.sloppy:
		# imitates a person who oversteers, hops around and lets go at bad moments
		out.move = (out.move as Vector2).rotated(sin(_phase * 0.9) * 0.55 + sin(_phase * 2.3) * 0.45)
		if fmod(_phase, 9.0) < 0.12:
			out.jump = true
		if fmod(_phase, 17.0) < 0.6:
			out.grab = false
	if lv.in_mud(me) and not hold and is_equal_approx(_stuck, 0.0) == false:
		out.jump = fmod(_phase, 0.6) < 0.1

func _lead(g: Node3D, r: Rocket, lv: Level, sc: float, leads: bool) -> float:
	if leads:
		return 1.0 if r.holders.size() >= mini(g.players.size(), 3 if r.tier < 2 else 4) or r.state_t > 8.0 and r.share() < 0.9 else 0.0
	var tan := (lv.at(sc + 1.0) - lv.at(sc - 1.0)).normalized()
	for s: int in r.holders:
		var h: Player = g.players[s]
		if not h.bot and Vector3(h.want.x, 0, h.want.y).dot(tan) > 0.35:
			return 1.0
	return 0.0

func _lean(g: Node3D, r: Rocket) -> Vector2:
	var v := Vector2.ZERO
	for s: int in r.holders:
		if not g.players[s].bot:
			v += g.players[s].want
	return v.limit_length(1.0)
