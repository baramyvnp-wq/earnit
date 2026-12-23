class_name Hud
extends CanvasLayer
## Every menu and meter. Festival-poster look: cream paper, plum ink, red and gold.

const INK := Color("2a1a35")
const PAPER := Color("fbeed3")
const RED := Color("e8432e")
const GOLD := Color("f5b829")
const TEAL := Color("2f9e8f")

var game: Node3D
var root := Control.new()
var gauges := Gauges.new()
var touch := TouchPad.new()
var touch_mode := false
var heat_kick := 0.0
var countdown := 0.0
var title_font: Font = load("res://fonts/title.woff2")
var body_font: Font = load("res://fonts/body.woff2")
var lao_font: Font = load("res://fonts/lao.woff2")
var menu: Control
var lobby: VBoxContainer
var pause: Control
var result: Control
var _banner: Label
var _sub: Label
var _toast: Label
var _prompt: Label
var _ban_t := 0.0
var _toast_t := 0.0
var _ip: LineEdit
var _last_count := 0
var _fit: Control
var cfg := ConfigFile.new()

func _ready() -> void:
	layer = 5
	cfg.load("user://bangfai.cfg")
	Net.my_name = cfg.get_value("me", "name", "Player")
	for b: String in ["Music", "SFX", "Voice"]:
		Sfx.set_bus(b, cfg.get_value("vol", b, 0.8))
	touch_mode = DisplayServer.is_touchscreen_available()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	gauges.hud = self
	root.add_child(gauges)
	touch.game = game
	root.add_child(touch)
	_banner = _label("", 84, PAPER, title_font)
	_sub = _label("", 30, PAPER, body_font)
	_toast = _label("", 26, PAPER, body_font)
	_prompt = _label("", 26, PAPER, body_font)
	for l: Label in [_banner, _sub, _toast, _prompt]:
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", 22 if l == _banner else 12)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(l)

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 24
	for st: Array in [["normal", RED, 5], ["hover", RED.lightened(0.12), 5], ["pressed", RED.darkened(0.12), 1], ["disabled", Color("a99a94"), 5]]:
		var s := StyleBoxFlat.new()
		s.bg_color = st[1]
		s.set_corner_radius_all(14)
		s.border_color = (st[1] as Color).darkened(0.32)
		s.border_width_bottom = st[2]
		s.content_margin_left = 22
		s.content_margin_right = 22
		s.content_margin_top = 11
		s.content_margin_bottom = 13
		t.set_stylebox(st[0], "Button", s)
	var foc := StyleBoxFlat.new()
	foc.draw_center = false
	foc.set_border_width_all(4)
	foc.border_color = GOLD
	foc.set_corner_radius_all(16)
	foc.set_expand_margin_all(4)
	t.set_stylebox("focus", "Button", foc)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", Color.WHITE)
	var e := StyleBoxFlat.new()
	e.bg_color = Color.WHITE
	e.set_corner_radius_all(10)
	e.set_border_width_all(3)
	e.border_color = INK
	e.set_content_margin_all(10)
	t.set_stylebox("normal", "LineEdit", e)
	t.set_stylebox("focus", "LineEdit", foc)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.5))
	t.set_color("font_color", "Label", INK)
	var p := StyleBoxFlat.new()
	p.bg_color = PAPER
	p.set_corner_radius_all(20)
	p.set_border_width_all(5)
	p.border_color = INK
	p.set_content_margin_all(26)
	p.shadow_color = Color(INK, 0.35)
	p.shadow_size = 1
	p.shadow_offset = Vector2(0, 9)
	t.set_stylebox("panel", "PanelContainer", p)
	return t

func _label(s: String, fs: int, col := INK, f: Font = null) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if f:
		l.add_theme_font_override("font", f)
	return l

func _button(s: String, f: Callable, col := RED) -> Button:
	var b := Button.new()
	b.text = s
	if col != RED:
		for st: Array in [["normal", col], ["hover", col.lightened(0.12)], ["pressed", col.darkened(0.12)]]:
			var sb: StyleBoxFlat = root.theme.get_stylebox(st[0], "Button").duplicate()
			sb.bg_color = st[1]
			sb.border_color = (st[1] as Color).darkened(0.32)
			b.add_theme_stylebox_override(st[0], sb)
	b.pressed.connect(func() -> void:
		Sfx.play("click")
		f.call())
	return b

func size_wide() -> bool:
	return root.size.x > root.size.y * 1.15

func blocking() -> bool:
	return pause != null

func _clear() -> void:
	for c: Control in [menu, pause, result]:
		if c:
			c.queue_free()
	menu = null
	pause = null
	result = null
	lobby = null

func _panel_side(right: bool) -> VBoxContainer:
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m: String in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + m, 34 if size_wide() else 20)
	root.add_child(mc)
	var pc := PanelContainer.new()
	_fit = pc
	pc.custom_minimum_size.x = minf(470.0, root.size.x - 40.0)
	pc.size_flags_horizontal = (Control.SIZE_SHRINK_END if right else Control.SIZE_SHRINK_BEGIN) if size_wide() else Control.SIZE_SHRINK_CENTER
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER if size_wide() else Control.SIZE_SHRINK_END
	mc.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	v.set_meta("root", mc)
	return v

# ---------------------------------------------------------------- menus
func show_menu() -> void:
	_clear()
	_ban_t = 0.0
	_banner.text = ""
	_sub.text = ""
	countdown = 0.0
	var v := _panel_side(false)
	menu = v.get_meta("root")
	var lao := _label("ບັ້ງໄຟ", 34, RED, lao_font)
	v.add_child(lao)
	var t := _label("BANG FAI!", 66, INK, title_font)
	v.add_child(t)
	var s := _label("Four friends. One giant rocket.\nDon't drop it.", 23)
	v.add_child(s)
	if Net.online:
		_lobby(v)
		return
	v.add_child(_button("Play now (with bots)", func() -> void:
		Net.solo()
		game.begin(0)))
	if OS.has_feature("web"):
		v.add_child(_small("Browser preview. Online play and voice chat are in the desktop version."))
		return
	v.add_child(_button("Host a game", _host, TEAL))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_ip = LineEdit.new()
	_ip.placeholder_text = "Host's IP address"
	_ip.text = cfg.get_value("me", "ip", "")
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_ip)
	row.add_child(_button("Join", _join, TEAL))
	v.add_child(row)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	row2.add_child(_label("Name", 22))
	var nm := LineEdit.new()
	nm.text = Net.my_name
	nm.max_length = 16
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_changed.connect(func(x: String) -> void:
		Net.my_name = x
		_save("me", "name", x))
	row2.add_child(nm)
	v.add_child(row2)
	v.add_child(_button("Settings", func() -> void: _settings(), Color("6a5578")))
	v.add_child(_button("Quit", func() -> void: get_tree().quit(), Color("6a5578")))

func _small(s: String) -> Label:
	var l := _label(s, 18, Color(INK, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _save(a: String, b: String, x: Variant) -> void:
	cfg.set_value(a, b, x)
	cfg.save("user://bangfai.cfg")

func _host() -> void:
	if Net.host() != OK:
		toast("Could not open port %d. Is another game already hosting?" % Net.port)
		Net.solo()
		return
	game.voice.start_mic()
	show_menu()

func _join() -> void:
	if _ip.text.strip_edges() == "":
		toast("Type the host's IP address first.")
		return
	_save("me", "ip", _ip.text)
	if Net.join(_ip.text) != OK:
		toast("That address doesn't look right.")
		Net.solo()
		return
	game.voice.start_mic()
	toast("Connecting...")
	show_menu()

func _lobby(v: VBoxContainer) -> void:
	lobby = VBoxContainer.new()
	lobby.add_theme_constant_override("separation", 6)
	v.add_child(lobby)
	if Net.is_host():
		var ips := PackedStringArray()
		for a in IP.get_local_addresses():
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
				ips.append(a)
		v.add_child(_small("Friends on your network join with: %s" % (", ".join(ips) if ips.size() else "your IP address")))
		var cb := CheckButton.new()
		cb.text = "Bots fill empty places"
		cb.button_pressed = Net.fill_bots
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			cb.add_theme_color_override(c, INK)
		cb.toggled.connect(func(on: bool) -> void:
			Net.fill_bots = on
			Net.refill())
		v.add_child(cb)
		v.add_child(_button("Start the festival", func() -> void: game.begin(0)))
	else:
		v.add_child(_small("Waiting for the host to start..."))
	v.add_child(_button("Leave", func() -> void:
		Net.leave()
		game.known.clear()
		game.to_menu(), Color("6a5578")))
	refresh_lobby()

func refresh_lobby() -> void:
	if lobby == null or not is_instance_valid(lobby):
		return
	for c in lobby.get_children():
		c.queue_free()
	for s in 4:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(26, 26)
		sw.color = PlayerModel.LOOKS[s].shirt
		h.add_child(sw)
		var txt := "Empty"
		if Net.roster.has(s):
			txt = Net.roster[s].name + ("  (bot)" if Net.roster[s].bot else "")
		h.add_child(_label(txt, 24, INK if Net.roster.has(s) else Color(INK, 0.45)))
		lobby.add_child(h)

func _settings() -> void:
	if pause:
		pause.queue_free()
	var v := _panel_side(false) if menu else _panel_side(true)
	pause = v.get_meta("root")
	if menu:
		menu.visible = false
	v.add_child(_label("Settings", 44, INK, title_font))
	for b: Array in [["Music", "Music"], ["SFX", "Sounds"], ["Voice", "Voices"]]:
		var h := HBoxContainer.new()
		var l := _label(b[1], 22)
		l.custom_minimum_size.x = 110
		h.add_child(l)
		var sl := _slider(cfg.get_value("vol", b[0], 0.8), 0.0, 1.0)
		sl.value_changed.connect(func(x: float) -> void:
			Sfx.set_bus(b[0], x)
			_save("vol", b[0], x))
		h.add_child(sl)
		v.add_child(h)
	var h2 := HBoxContainer.new()
	var l2 := _label("Mouse", 22)
	l2.custom_minimum_size.x = 110
	h2.add_child(l2)
	var s2 := _slider(game.sens, 0.0008, 0.006)
	s2.value_changed.connect(func(x: float) -> void:
		game.sens = x
		_save("me", "sens", x))
	h2.add_child(s2)
	v.add_child(h2)
	var names := ["Mic: hold V to talk", "Mic: always on", "Mic: off"]
	var mb := Button.new()
	mb.text = names[game.voice.mode]
	mb.pressed.connect(func() -> void:
		game.voice.mode = (game.voice.mode + 1) % 3
		mb.text = names[game.voice.mode])
	v.add_child(mb)
	v.add_child(_button("Full screen", func() -> void:
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN), Color("6a5578")))
	v.add_child(_button("Back", func() -> void:
		pause.queue_free()
		pause = null
		if menu:
			menu.visible = true
		else:
			toggle_pause()))

func _slider(val: float, lo: float, hi: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 50.0
	s.value = val
	s.custom_minimum_size = Vector2(230, 36)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := StyleBoxFlat.new()
	g.bg_color = Color(INK, 0.25)
	g.set_corner_radius_all(6)
	g.content_margin_top = 6
	g.content_margin_bottom = 6
	s.add_theme_stylebox_override("slider", g)
	var f: StyleBoxFlat = g.duplicate()
	f.bg_color = RED
	s.add_theme_stylebox_override("grabber_area", f)
	s.add_theme_stylebox_override("grabber_area_highlight", f)
	return s

func toggle_pause() -> void:
	if pause:
		pause.queue_free()
		pause = null
		if not touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var v := _panel_side(true)
	pause = v.get_meta("root")
	v.add_child(_label("Paused" if not Net.online else "Menu", 44, INK, title_font))
	if Net.online:
		v.add_child(_small("Online games keep running while this is open."))
	v.add_child(_button("Back to the rocket", toggle_pause))
	v.add_child(_button("Settings", func() -> void: _settings(), Color("6a5578")))
	if Net.is_host():
		v.add_child(_button("Rocket stuck? Reset it (-10 powder)", func() -> void:
			if game.rocket.state == Rocket.IDLE:
				game.rocket.rescue(10.0)
			toggle_pause(), TEAL))
		v.add_child(_button("Restart this rocket", func() -> void: game.begin(game.tier), Color("6a5578")))
	v.add_child(_button("Main menu", func() -> void:
		Net.leave()
		game.known.clear()
		game.to_menu(), Color("6a5578")))

func show_play() -> void:
	_clear()
	touch._reset()

func show_launch(_h: float, _r: float) -> void:
	countdown = 0.0
	_ban_t = 0.0

func show_result(d: Dictionary, win: bool) -> void:
	_clear()
	_ban_t = 0.0
	var v := _panel_side(false)
	result = v.get_meta("root")
	var champ: bool = win and d.tier == 2
	var head := "CHAMPIONS!" if champ else ("YOU WON!" if win else "IN THE MUD!")
	v.add_child(_label(head, 52, TEAL.darkened(0.15) if win else RED, title_font))
	if d.why != "":
		var w := _label(d.why, 23)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(w)
	else:
		v.add_child(_label("%d m" % int(d.height), 60, INK, title_font))
		v.add_child(_label("Rival village: %d m" % int(d.rival), 23))
		var best: float = cfg.get_value("best", str(d.tier), 0.0)
		if d.height > best:
			_save("best", str(d.tier), d.height)
			v.add_child(_label("New village record!", 23, RED))
	v.add_child(_small("Misfires: %d. Pot stacks broken: %d. Powder left: %d%%. Time: %d:%02d." % [d.misfires, d.pots, int(d.powder), int(d.time) / 60, int(d.time) % 60]))
	for a: Array in d.awards:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(10, 40)
		sw.color = PlayerModel.LOOKS[a[0]].shirt
		h.add_child(sw)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", -4)
		vb.add_child(_label("%s: %s" % [a[1], a[2]], 21))
		vb.add_child(_label(a[3], 17, Color(INK, 0.78)))
		h.add_child(vb)
		v.add_child(h)
	if Net.is_host():
		if win and d.tier < 2:
			v.add_child(_button("Next: " + Rocket.TIERS[d.tier + 1].name, func() -> void: game.begin(d.tier + 1)))
			v.add_child(_button("Fly this one again", func() -> void: game.begin(d.tier), Color("6a5578")))
		elif champ:
			v.add_child(_button("New festival", func() -> void: game.begin(0)))
		else:
			v.add_child(_button("Try again", func() -> void: game.begin(d.tier)))
	else:
		v.add_child(_small("Waiting for the host..."))
	v.add_child(_button("Main menu", func() -> void:
		Net.leave()
		game.known.clear()
		game.to_menu(), Color("6a5578")))

# ---------------------------------------------------------------- messages
func banner(a: String, b: String, secs: float, hot := false) -> void:
	_banner.text = a
	_sub.text = b
	_banner.add_theme_color_override("font_color", Color("ffd23f") if hot else PAPER)
	_ban_t = secs

func toast(s: String) -> void:
	_toast.text = s
	_toast_t = 3.2

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not touch_mode:
		touch_mode = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _scale_ui() -> void:
	# phones get bigger text; portrait gets its own layout width
	var w := get_window()
	var px := Vector2(w.size)
	var want := Vector2i(1280, 720)
	if px.x < px.y:
		want = Vector2i(600, 1000)
	elif px.y < 620.0:
		want = Vector2i(960, 540)
	if w.content_scale_size != want:
		w.content_scale_size = want
		if game.phase == game.Phase.MENU and pause == null:
			show_menu.call_deferred()
	if is_instance_valid(_fit) and _fit.size.y > 1.0:
		var k := minf(1.0, (root.size.y - 2.0 * _fit.global_position.y) / _fit.size.y) if _fit.size.y > root.size.y - 40.0 else 1.0
		_fit.scale = Vector2(k, k)

func _process(dt: float) -> void:
	_scale_ui()
	heat_kick = maxf(0.0, heat_kick - dt * 2.0)
	_ban_t -= dt
	_toast_t -= dt
	var h := root.size.y
	var k := clampf(root.size.x / 1100.0, 0.5, 1.0)
	_banner.add_theme_font_size_override("font_size", int(84 * k))
	_banner.position.y = h * 0.2
	_sub.position.y = h * 0.2 + 112 * k
	_banner.visible = _ban_t > 0.0
	_sub.visible = _ban_t > 0.0
	_banner.modulate.a = clampf(_ban_t * 3.0, 0.0, 1.0)
	_sub.modulate.a = _banner.modulate.a
	_toast.visible = _toast_t > 0.0
	_toast.position.y = h * 0.68
	_toast.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
	if countdown > 0.0:
		countdown -= dt
		var n := int(ceil(countdown))
		if n != _last_count and n > 0:
			_last_count = n
			Sfx.play("beep")
			if n < 5:
				banner(str(n), "Get clear of the tower!", 1.0, true)
	_prompt.position.y = h - (62 if not touch_mode else 0)
	if touch_mode:
		_prompt.position.y = h * 0.8
	_prompt.text = _hint() if game.phase == game.Phase.PLAY and not blocking() else ""

func _hint() -> String:
	var p: Player = game.me()
	if p == null:
		return ""
	var r: Rocket = game.rocket
	var g := "GRAB" if touch_mode else "Hold left mouse"
	var u := "USE" if touch_mode else "F"
	var a: Dictionary = game.context(p)
	if not a.is_empty():
		return "%s: %s" % [u, a.text]
	if r.state == Rocket.MOUNTED:
		return "Take the torch to the bottom of the tower" if p.item == 2 else "Fetch a torch from the fire bowl"
	if r.state == Rocket.IDLE:
		if p.item == 1:
			return "Carry the water to the rocket"
		if not p.holding():
			return "%s to lift the rocket" % g if r.reach(p.hand_pos()) < 1.9 else "Get back to the rocket!"
		if r.share() > 1.0:
			return "Too heavy! You need more hands"
		if r.heat > 65.0:
			return "It's getting hot. Go gently, or fetch water from a jar"
	return ""


class Gauges:
	extends Control
	## Heat fuse, powder keg, clock and route line, all drawn by hand.
	var hud: Hud
	var _heat := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		var g: Node3D = hud.game
		visible = g.phase in [g.Phase.PLAY, g.Phase.LAUNCH]
		if g.rocket:
			_heat = lerpf(_heat, g.rocket.heat, 1.0 - exp(-dt * 10.0))
		if visible:
			queue_redraw()

	func _txt(p: Vector2, s: String, fs: int, col := PAPER, f: Font = null, align := 0) -> void:
		var ft: Font = f if f else hud.body_font
		var w := ft.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var q := p - Vector2(w * align * 0.5, 0)
		draw_string_outline(ft, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.42), INK)
		draw_string(ft, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _bar(r: Rect2, v: float, col: Color) -> void:
		var bg := StyleBoxFlat.new()
		bg.bg_color = INK
		bg.set_corner_radius_all(int(r.size.y * 0.5))
		draw_style_box(bg, r.grow(5))
		bg.bg_color = Color("5a4766")
		draw_style_box(bg, r)
		if v > 0.02:
			bg.bg_color = col
			draw_style_box(bg, Rect2(r.position, Vector2(maxf(r.size.y, r.size.x * clampf(v, 0, 1)), r.size.y)))
			draw_rect(Rect2(r.position + Vector2(r.size.y * 0.4, r.size.y * 0.18), Vector2(maxf(0.0, r.size.x * clampf(v, 0, 1) - r.size.y * 0.8), r.size.y * 0.16)), Color(1, 1, 1, 0.35))

	func _draw() -> void:
		var g: Node3D = hud.game
		var r: Rocket = g.rocket
		if r == null:
			return
		if g.phase == g.Phase.LAUNCH:
			_altimeter(g)
			return
		var hot := clampf((_heat - 55.0) / 45.0, 0.0, 1.0)
		if hot > 0.0 or r.state == Rocket.FIZZ:
			var a := (0.35 + 0.25 * sin(Time.get_ticks_msec() * 0.012)) * (1.0 if r.state == Rocket.FIZZ else hot)
			var th := 70.0
			var c0 := Color(RED, a)
			var c1 := Color(RED, 0.0)
			draw_polygon([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x - th, th), Vector2(th, th)], [c0, c0, c1, c1])
			draw_polygon([Vector2(0, size.y), Vector2(size.x, size.y), Vector2(size.x - th, size.y - th), Vector2(th, size.y - th)], [c0, c0, c1, c1])
			draw_polygon([Vector2.ZERO, Vector2(0, size.y), Vector2(th, size.y - th), Vector2(th, th)], [c0, c0, c1, c1])
			draw_polygon([Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(size.x - th, size.y - th), Vector2(size.x - th, th)], [c0, c0, c1, c1])
		var narrow := size.x < 760.0
		var w := 180.0 if size.x < 1150.0 else 270.0
		var o := Vector2(26, 30) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * hud.heat_kick * 7.0
		_txt(o + Vector2(0, 16), "Heat", 22)
		var hc := Color("f7b32b").lerp(RED, clampf(_heat / 80.0, 0, 1))
		_bar(Rect2(o + Vector2(84, 0), Vector2(w, 20)), _heat / 100.0, Color("fff3b0") if r.state == Rocket.FIZZ and fmod(r.state_t, 0.2) < 0.1 else hc)
		draw_rect(Rect2(o + Vector2(84 + w - 3, -9), Vector2(5, 38)), GOLD)
		o = Vector2(26, 72)
		_txt(o + Vector2(0, 16), "Powder", 22)
		_bar(Rect2(o + Vector2(84, 0), Vector2(w, 20)), r.powder / 100.0, TEAL)
		var need: float = (float(Rocket.TIERS[r.tier].rival) - 0.35) / 0.65
		var nx := o.x + 84 + w * need
		draw_rect(Rect2(nx - 2, o.y - 6, 4, 32), PAPER)
		if not narrow:
			_txt(Vector2(nx, o.y + 46), "to beat rivals", 17, PAPER, null, 1)
		# clock
		var tl := maxf(0.0, g.time_left)
		var late: bool = tl < 30.0
		_txt(Vector2(size.x - 26, 50 if not narrow else 48), "%d:%02d" % [int(tl) / 60, int(tl) % 60], 42 if not narrow else 34, Color("ffd23f") if late and fmod(tl, 1.0) > 0.5 else PAPER, hud.title_font, 2)
		# route
		var rx := 110.0 + w + 52.0
		var rw := minf(size.x - 210.0 - rx, 520.0)
		var ry := 40.0 if not narrow else 128.0
		if narrow:
			rw = size.x - 120.0
			rx = 60.0
		draw_line(Vector2(rx, ry), Vector2(rx + rw, ry), INK, 14, true)
		draw_line(Vector2(rx, ry), Vector2(rx + rw, ry), PAPER, 6, true)
		for c: Vector3 in g.level.checkpoints:
			draw_circle(Vector2(rx + rw * g.level.project(c) / g.level.total, ry), 5, INK)
		var fr: float = g.level.project(r.global_position) / g.level.total
		draw_line(Vector2(rx, ry), Vector2(rx + rw * fr, ry), GOLD, 6, true)
		var q := Vector2(rx + rw * fr, ry)
		draw_colored_polygon([q + Vector2(-20, -13), q + Vector2(10, -13), q + Vector2(26, 0), q + Vector2(10, 13), q + Vector2(-20, 13)], INK)
		draw_colored_polygon([q + Vector2(-16, -9), q + Vector2(8, -9), q + Vector2(20, 0), q + Vector2(8, 9), q + Vector2(-16, 9)], RED)
		var e := Vector2(rx + rw + 16, ry)
		draw_line(e + Vector2(-9, 16), e + Vector2(0, -18), INK, 5, true)
		draw_line(e + Vector2(9, 16), e + Vector2(0, -18), INK, 5, true)
		# hold-to-light ring
		var p: Player = g.me()
		if p and p.use_hold > 0.0:
			draw_arc(size * 0.5, 40, 0, TAU, 40, INK, 14, true)
			draw_arc(size * 0.5, 40, -PI * 0.5, -PI * 0.5 + TAU * p.use_hold, 40, GOLD, 8, true)
		for s: int in g.players:
			var pl: Player = g.players[s]
			if pl.talking > 0.0 and not g.cam.is_position_behind(pl.global_position):
				var sp: Vector2 = g.cam.unproject_position(pl.global_position + Vector3(0, 3.3, 0))
				for i in 3:
					draw_arc(sp, 6.0 + i * 7.0, -PI * 0.8, -PI * 0.2, 10, PAPER, 4, true)

	func _altimeter(g: Node3D) -> void:
		if g._cine.is_empty():
			return
		var h: float = g.launch_height_now()
		var mx: float = maxf(g._cine.h, g._cine.rival) * 1.12
		var x := size.x - 92.0
		var y0 := size.y - 60.0
		var y1 := 90.0
		_bar(Rect2(x - 12, y1, 24, y0 - y1), 0.0, RED)
		var y := lerpf(y0, y1, h / mx)
		var b := StyleBoxFlat.new()
		b.bg_color = RED
		b.set_corner_radius_all(12)
		draw_style_box(b, Rect2(x - 12, y, 24, y0 - y + 1))
		var ry := lerpf(y0, y1, float(g._cine.rival) / mx)
		draw_line(Vector2(x - 26, ry), Vector2(x + 26, ry), INK, 10)
		draw_line(Vector2(x - 24, ry), Vector2(x + 24, ry), GOLD, 5)
		_txt(Vector2(x - 36, ry + 8), "Rival village", 22, GOLD, null, 2)
		_txt(Vector2(x - 36, y + 14), "%d m" % int(h), 54, PAPER, hud.title_font, 2)
