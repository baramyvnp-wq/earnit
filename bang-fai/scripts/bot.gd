class_name Bot
extends RefCounted
## Teammate for empty seats. Follows the humans' lead with the rocket: if you carry, they carry;
## if you stop, they stop. How much they steer depends on the difficulty (Story.DIFF.assist). With no humans (autoplay, tests) they run the whole course themselves.

var _stuck := 0.0
var _last := Vector3.ZERO
var _jump_t := 0.0
var _side := 0.0
var _phase := randf() * 10.0
var _go := 0.0
var _regrab := 0.0
var _trip := randf_range(14.0, 45.0)
var _alarm := 0.0
var _nerve := randf_range(0.75, 1.3)
var _hop := true
var _rest := false
var _fetch := 0.0                    # simulated player only: seconds left to go and get water
var _best := -1.0                    # and how far the rocket got, to notice when it is wedged
var _no_gain := 0.0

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
	# shout at thieves, after thinking about it for a while
	var th: Raider = g.thief_near(me, 4.6)
	_alarm = _alarm + dt if th and th.state == Raider.PULL else 0.0
	if _alarm > (1.8 if leads else g.d("react") * _nerve):
		_alarm = 0.0
		_nerve = randf_range(0.75, 1.3)
		g.hey.rpc(p.slot)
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
			var gp := r.grab_point(t) if hold else _dry_spot(r, lv, t)
			if leads and not g.sloppy:
				_fetch = maxf(0.0, _fetch - dt)
				if hold and r.heat > 68.0 and _fetch <= 0.0 and me.distance_to(_jar(lv, me)) < 12.0 and not lv.on_bridge(_jar(lv, me).z + 3.0) and not lv.on_bridge(me.z) and not lv.on_bridge(_jar(lv, me).z - 3.0):
					_fetch = 14.0
			if _fetch > 0.0 and leads:
				target = _jar(lv, me) if p.item == 0 else r.grab_point(r.nearest_t(me))
				stop = 1.2
				var c: Dictionary = g.context(p)
				if not c.is_empty():
					out.use = fmod(_phase, 0.3) < 0.1
					if c.kind == "splash" and p.item == 1 and out.use:
						_fetch = 0.2
			elif hold:
				out.grab = true
				stop = 0.08
				var sc := lv.project(r.global_position)
				var lead := _lead(g, r, lv, sc, leads)
				# nobody's perfect
				_trip -= dt * clampf(p.velocity.length() / 3.0, 0.0, 1.0)
				if _trip < 0.0 and p.bot:
					_trip = randf_range(26.0, 60.0) / g.d("trip")
					g.flop(p.slot, p.velocity * 1.1 + Vector3(0, 4.5, 0), 0.9)
				_go = move_toward(_go, lead, dt * 3.0)
				if absf(_go) > 0.05:
					target = lv.at(sc - t + 1.7 * _go)
					# close in on the cradle
					if sc > lv.total - 3.0:
						target = lv.cradle + Vector3(0, 0, t)
					elif not leads:
						# on harder settings they stop steering and just go where the humans push
						var a := maxf(g.d("assist"), 0.12)
						# but on every setting they help keep it pointing down the road, and turn it before pushing on
						var fwd := (lv.at(sc + 2.0) - lv.at(sc - 1.0)).normalized()
						var al := clampf((-r.global_basis.z).dot(fwd) * 1.6 - 0.5, 0.0, 1.0)
						var ln := _lean(g, r) * al
						target = me + (target - me).limit_length(1.7) * a + (Vector3(gp.x + ln.x * 1.7, me.y, gp.z + ln.y * 1.7) - me) * (1.0 - a)
						var off := r.global_position - fwd * t - gp
						off.y = 0.0
						target += off.limit_length(1.4) * lerpf(1.3, 0.7, al)
				else:
					# no clear direction along the road: just help push wherever the humans lean
					var lean := _lean(g, r)
					target = Vector3(gp.x + lean.x * 1.2, me.y, gp.z + lean.y * 1.2)
			else:
				var s_me := lv.project(me)
				var s_gp := lv.project(gp)
				if absf(s_me - s_gp) > 7.0 or (lv.on_bridge(me.z + signf(gp.z - me.z)) and absf(gp.z - me.z) > 1.2):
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
	# hop over the low mill arm, most of the time
	var eta: float = g.mill_eta(me)
	if eta > 1.0:
		_hop = randf() < 0.86
	elif eta < 0.21 and eta > 0.1 and _hop:
		out.jump = true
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

## Closest place to hold the rocket that is not hanging over the river.
func _dry_spot(r: Rocket, lv: Level, t: float) -> Vector3:
	for i in 9:
		for sg: float in [1.0, -1.0]:
			var p := r.grab_point(clampf(t + sg * i * r.length * 0.1, -r.length * 0.4, r.length * 0.46))
			if not lv.on_bridge(p.z) or absf(p.x) < 1.6:
				return p
	return r.grab_point(t)

func _jar(lv: Level, p: Vector3) -> Vector3:
	var out := Vector3.INF
	for j in lv.jars:
		if p.distance_to(j) < p.distance_to(out):
			out = j
	return out

func _lead(g: Node3D, r: Rocket, lv: Level, sc: float, leads: bool) -> float:
	if leads and g.sloppy:              # even a clumsy person stops for breath when it glows
		_rest = r.heat > (55.0 if _rest else 80.0)
		if _rest:
			return 0.0
	if leads and g.mill_blocks(r.grab_point(-r.length * 0.5).z):
		return 0.0
	if leads:
		if sc > _best + 0.5:
			_best = sc
			_no_gain = 0.0
		_no_gain += 1.0 / 60.0
		if _no_gain > 7.0:             # wedged: back up for a moment and try again
			if _no_gain > 8.8:
				_no_gain = 0.0
				_best = sc
			return -1.0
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
