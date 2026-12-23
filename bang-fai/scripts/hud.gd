class_name Hud
extends CanvasLayer
## Every menu and meter. Festival-poster look: cream paper, plum ink, red and gold.

const INK := Color("2a1a35")
const PAPER := Color("fbeed3")
const RED := Color("e8432e")
const GOLD := Color("f5b829")
const TEAL := Color("2f9e8f")
const GREY := Color("6a5578")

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
var room: RoomScreen
var in_room := false
var screen := show_menu                # what to rebuild when the window changes shape
var rooms_box: VBoxContainer
var book: Guide
var talk: Control
var _said: Label
var _who: Label
var _who_box: StyleBoxFlat
var _more: Label
var _skip: Button
var _typed := 0.0
var opening := 0.0                    # chapter title over the wide shot, before anyone talks
var _speaker := ""
var _card: PanelContainer
var _card_t := 0.0
var _card_h: Label
var _card_b: Label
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
	Net.my_look = [clampi(cfg.get_value("me", "color", 0), 0, PlayerModel.COLORS.size() - 1), clampi(cfg.get_value("me", "hat", 0), 0, PlayerModel.HATS.size() - 1)]
	Net.room.diff = clampi(cfg.get_value("room", "diff", 1), 0, 2)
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
	_make_card()
	Net.rooms_found.connect(_fill_rooms)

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
	Net.stop_scan()
	in_room = false
	for c: Control in [menu, pause, result, talk]:
		if c:
			c.queue_free()
	menu = null
	pause = null
	result = null
	talk = null
	room = null
	rooms_box = null
	book = null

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
	screen = show_menu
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
	var ch := unlocked()
	v.add_child(_button("Story: chapter %d of %d" % [ch + 1, Story.CHAPTERS.size()] if total_stars() > 0 else "Start the story", func() -> void:
		Net.solo()
		Net.room.mode = 0
		Net.room.chapter = ch
		show_room()))
	v.add_child(_button("Quick game with bots", func() -> void:
		Net.solo()
		Net.room.mode = 1
		show_room()))
	v.add_child(_button("Play with friends", func() -> void: show_rooms(), TEAL))
	v.add_child(_button("How to play", func() -> void: show_guide(), TEAL))
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 12)
	last.add_child(_button("Settings", func() -> void: _settings(), GREY))
	if not OS.has_feature("web"):
		last.add_child(_button("Quit", func() -> void: get_tree().quit(), GREY))
	for b: Control in last.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(last)

# ---------------------------------------------------------------- rooms
func show_room() -> void:
	_clear()
	screen = show_room
	in_room = true
	Net.room.chapter = mini(Net.room.chapter, unlocked()) if Net.is_host() else Net.room.chapter
	var mc := _full(28 if size_wide() else 14)
	room = RoomScreen.new(self)
	room.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if size_wide() else Control.SIZE_FILL
	room.size_flags_vertical = Control.SIZE_SHRINK_END
	mc.add_child(room)
	menu = mc
	_fit = room
	game.lineup()
	game._on_roster()

func _full(margin: int) -> MarginContainer:
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m: String in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + m, margin)
	root.add_child(mc)
	return mc

## Open rooms on this network, busiest first, plus create and join by code.
func show_rooms() -> void:
	_clear()
	screen = show_rooms
	var v := _panel_side(false)
	menu = v.get_meta("root")
	(v.get_parent() as Control).custom_minimum_size.x = minf(620.0, root.size.x - 40.0)
	v.add_child(_label("Play with friends", 40, INK, title_font))
	if OS.has_feature("web"):
		v.add_child(_para("A browser page can't open rooms. The Windows version has rooms for up to four friends, a room list, room codes and voice chat."))
		v.add_child(_button("Back", func() -> void: show_menu(), GREY))
		return
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	row2.add_child(_label("Your name", 21))
	var nm := LineEdit.new()
	nm.text = Net.my_name
	nm.max_length = 16
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_changed.connect(func(x: String) -> void:
		Net.my_name = x
		_save("me", "name", x))
	row2.add_child(nm)
	v.add_child(row2)
	v.add_child(_label("Open rooms, busiest first", 21))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.y = 214
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	rooms_box = VBoxContainer.new()
	rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rooms_box.add_theme_constant_override("separation", 8)
	sc.add_child(rooms_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_ip = LineEdit.new()
	_ip.placeholder_text = "Room code"
	_ip.text = cfg.get_value("me", "code", "")
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.text_submitted.connect(func(_x: String) -> void: _join(_ip.text))
	row.add_child(_ip)
	row.add_child(_button("Join with code", func() -> void: _join(_ip.text), TEAL))
	v.add_child(row)
	v.add_child(_button("Create a room", _host))
	v.add_child(_small("Rooms work on the same Wi-Fi. For friends far away, everyone joins the same VPN (such as Tailscale) and uses the code."))
	v.add_child(_button("Back", func() -> void: show_menu(), GREY))
	Net.start_scan()
	_fill_rooms()

func _fill_rooms() -> void:
	if rooms_box == null or not is_instance_valid(rooms_box):
		return
	for c in rooms_box.get_children():
		rooms_box.remove_child(c)
		c.queue_free()
	var l := Net.room_list()
	if l.is_empty():
		rooms_box.add_child(_para("Looking for rooms on your network. None yet, so why not create the first one?"))
	for r: Dictionary in l:
		var full: bool = r.p >= Net.MAX_PLAYERS
		var note := "Update needed" if not r.ok else ("Full" if full else ("Playing now" if r.playing else ("Popular" if r.p >= 3 else "Open")))
		var b := _button("%s   %d of 4\n%s, %s. %s" % [r.name, r.p, r.what, r.diff, note], func() -> void: _join(r.ip, r.port), TEAL if r.ok and not full else GREY)
		b.disabled = full or not r.ok
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 19)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rooms_box.add_child(b)

func _para(s: String) -> Label:
	var l := _label(s, 21)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _host() -> void:
	if Net.host() != OK:
		toast("Could not open a room. Is another copy of the game already hosting?")
		Net.solo()
		show_rooms()
		return
	Net.room.chapter = mini(cfg.get_value("room", "chapter", unlocked()), unlocked())
	game.voice.start_mic()
	show_room()

func _join(where: String, on_port := 0) -> void:
	if where.strip_edges() == "":
		toast("Type the room code first.")
		return
	if on_port == 0:
		_save("me", "code", where)
	if Net.join(where, on_port) != OK:
		toast("That code doesn't look right. It has 7 letters and numbers.")
		Net.solo()
		return
	game.voice.start_mic()
	toast("Knocking on the door...")

func refresh_lobby() -> void:
	if not Net.online or not in_room:
		if Net.online and not Net.roster.is_empty() and game.phase == game.Phase.MENU:
			show_room()                 # just got a seat
			return
	if room and is_instance_valid(room) and room.is_inside_tree():
		room.fill()

func shirt(s: int) -> Color:
	return PlayerModel.COLORS[Net.roster[s].look[0]][1] if Net.roster.has(s) else GREY

# ---------------------------------------------------------------- story progress (each player keeps their own)
func stars(ch: int) -> int:
	return clampi(cfg.get_value("story", str(ch), 0), 0, 3)

func total_stars() -> int:
	var n := 0
	for i in Story.CHAPTERS.size():
		n += stars(i)
	return n

## Highest chapter you may play: everything won so far, plus the next one.
func unlocked() -> int:
	for i in Story.CHAPTERS.size():
		if stars(i) == 0:
			return i
	return Story.CHAPTERS.size() - 1

# ---------------------------------------------------------------- guide book and hint cards
func show_guide() -> void:
	if book:
		return
	var under := pause if pause else menu
	if under:
		under.visible = false
	var mc := _full(22)
	mc.mouse_filter = Control.MOUSE_FILTER_STOP
	book = Guide.new(self, func() -> void:
		mc.queue_free()
		book = null
		if is_instance_valid(under):
			under.visible = true
			_fit = room if room else under.get_child(0))
	book.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	book.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mc.add_child(book)
	_fit = book

## Fills {grab}, {use} and {hey} with what the player actually presses.
func keys(s: String) -> String:
	var pad := Input.get_connected_joypads().size() > 0 and not touch_mode
	return s.format({"grab": "GRAB" if touch_mode else ("the right trigger" if pad else "the left mouse button"), "use": "USE" if touch_mode else ("X" if pad else "F"),
		"hey": "HEY!" if touch_mode else ("Y" if pad else "Q"), "move": "the left stick" if touch_mode or pad else "W A S D"})

func _make_card() -> void:
	_card = PanelContainer.new()
	var sb: StyleBoxFlat = root.theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.set_content_margin_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.border_width_left = 14
	sb.border_color = TEAL.darkened(0.25)
	_card.add_theme_stylebox_override("panel", sb)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_card_h = _label("", 23, INK, title_font)
	_card_b = _label("", 20)
	_card_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_b.custom_minimum_size.x = 330
	v.add_child(_card_h)
	v.add_child(_card_b)
	_card.add_child(v)
	_card.visible = false
	root.add_child(_card)

func card(a: String, b: String, secs: float) -> void:
	_card_h.text = a
	_card_b.text = keys(b)
	_card.reset_size()
	_card.visible = true
	_card.modulate.a = 0.0
	_card_t = secs
	Sfx.play("click", -4.0, 0.8)

func hide_card() -> void:
	_card_t = 0.0
	_card.visible = false

const LESSONS := [
	["The Toad King says", "No clock and no rivals here. Walk to the rocket with {move}."],
	["Lift it", "Hold {grab}. Your friends will help."],
	["Carry it", "Keep holding and walk to the flags. Go gently and miss the pots."],
	["It's getting hot!", "Let go. Fill a bucket at the jar with {use}, then press {use} next to the rocket."],
	["A thief!", "He wants your rocket. Get close and shout with {hey}."],
	["Almost there", "Carry the rocket to the red square under the tower."],
	["Light it", "Take a torch from the fire bowl with {use}. Then hold {use} at the bottom of the tower."],
	["Run!", "Get away from the tower."],
]
func train_card(i: int) -> void:
	if i < LESSONS.size():
		card("%s  %d/%d" % [LESSONS[i][0], i + 1, LESSONS.size()], LESSONS[i][1], 1e6)
		Sfx.play("ribbit", -3.0)

# ---------------------------------------------------------------- story scenes
func show_story(r: Dictionary, key: String) -> void:
	_clear()
	_ban_t = 0.0
	hide_card()
	talk = _full(26 if size_wide() else 14)
	talk.mouse_filter = Control.MOUSE_FILTER_STOP
	talk.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			_advance())
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_SHRINK_END
	v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", -8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	talk.add_child(v)
	var np := PanelContainer.new()
	_who_box = StyleBoxFlat.new()
	_who_box.set_corner_radius_all(12)
	_who_box.set_border_width_all(4)
	_who_box.border_color = INK
	_who_box.content_margin_left = 18
	_who_box.content_margin_right = 18
	_who_box.content_margin_top = 4
	_who_box.content_margin_bottom = 7
	np.add_theme_stylebox_override("panel", _who_box)
	np.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np.z_index = 1
	_who = _label("", 23, Color.WHITE, title_font)
	np.add_child(_who)
	v.add_child(np)
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.custom_minimum_size.x = minf(900.0, root.size.x - 60.0)
	v.add_child(pc)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(vb)
	_said = _label("", 28)
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_said.custom_minimum_size.y = 76 if size_wide() else 140
	_said.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	vb.add_child(_said)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more = _small("")
	_more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_more)
	_skip = _button("Skip", func() -> void: game.story_next(true), GREY)
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.visible = Net.is_host()
	h.add_child(_skip)
	vb.add_child(h)
	opening = 0.0
	if key == "intro":
		opening = 2.4
		talk.visible = false
		banner(r.title, "Chapter %d" % (r.chapter + 1), 2.6)

func say_line(who: String, text: String, i: int, n: int) -> void:
	if talk == null:
		return
	_speaker = who
	_who.text = Story.WHO[who].name
	_who_box.bg_color = Story.WHO[who].color
	_said.text = text
	_said.visible_characters = 0
	_typed = 0.0
	if Net.is_host():
		_more.text = "%s to continue   %d/%d" % ["Tap" if touch_mode else "Space or click", i + 1, n]
	else:
		_more.text = "The host turns the page   %d/%d" % [i + 1, n]
	if who == "toad" and opening <= 0.0:
		Sfx.play("ribbit", -2.0)

func _advance() -> void:
	if talk == null:
		return
	if opening > 0.0:
		opening = 0.0
		return
	if _said.visible_characters >= 0 and _said.visible_characters < _said.text.length():
		_typed = 1e6                    # first press finishes the line
	else:
		game.story_next()

func _talk_tick(dt: float) -> void:
	if opening > 0.0:
		opening -= dt
		return
	if not talk.visible:
		talk.visible = true
		_ban_t = minf(_ban_t, 0.2)
		if _speaker == "toad":
			Sfx.play("ribbit", -2.0)
	var n := _said.text.length()
	var was := _said.visible_characters
	_typed += dt * 42.0
	_said.visible_characters = mini(int(_typed), n)
	var busy := _said.visible_characters < n
	if game.cast.has(_speaker):
		game.cast[_speaker].talking = busy
	if busy and int(_typed / 3.0) != int((_typed - dt * 42.0) / 3.0) and _said.text[mini(was, n - 1)] != " ":
		Sfx.play("blip", -9.0, {"granny": 1.35, "toad": 0.62, "chief": 0.85}[_speaker] * randf_range(0.92, 1.12))

func show_end() -> void:
	_clear()
	screen = show_end
	_ban_t = 0.0
	var v := _panel_side(false)
	menu = v.get_meta("root")
	v.add_child(_label("The rain came", 46, TEAL.darkened(0.25), title_font))
	v.add_child(_para("Two villages, one rocket, and a very smug toad. Thank you for playing."))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.add_child(_label("Story stars: %d of %d" % [total_stars(), Story.CHAPTERS.size() * 3], 24))
	v.add_child(h)
	v.add_child(_para("You have every star. Phaya Thaen is impressed." if total_stars() >= 15 else "Go back for the stars you missed, or try Legend."))
	if Net.is_host():
		v.add_child(_button("Back to the room" if Net.online else "Continue", func() -> void: game.to_lobby.rpc()))
	else:
		v.add_child(_small("Waiting for the host..."))

func _small(s: String) -> Label:
	var l := _label(s, 18, Color(INK, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _save(a: String, b: String, x: Variant) -> void:
	cfg.set_value(a, b, x)
	cfg.save("user://bangfai.cfg")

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
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN), GREY))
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
	v.add_child(_button("How to play", func() -> void: show_guide(), TEAL))
	v.add_child(_button("Settings", func() -> void: _settings(), GREY))
	if Net.is_host():
		v.add_child(_button("Rocket stuck? Reset it (-10 powder)", func() -> void:
			if game.rocket.state == Rocket.IDLE:
				game.rocket.rescue(10.0)
			toggle_pause(), TEAL))
		v.add_child(_button("Start again", func() -> void:
			if game.rc.chapter == -2:
				game.practice()
			else:
				game.begin(true), GREY))
		if Net.online:
			v.add_child(_button("Everyone back to the room", func() -> void: game.to_lobby.rpc(), GREY))
	v.add_child(_button("Main menu", func() -> void:
		Net.leave()
		game.known.clear()
		game.to_menu(), GREY))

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
	var train: bool = d.chapter == -2
	v.add_child(_label("You're ready!" if train else ("YOU WON!" if win else "IN THE MUD!"), 52, TEAL.darkened(0.15) if win else RED, title_font))
	if d.why != "":
		v.add_child(_para(d.why))
	elif train:
		v.add_child(_para("%d m. The Toad King nods slowly. From him, that's a standing ovation." % int(d.height)))
	else:
		v.add_child(_label("%d m" % int(d.height), 56, INK, title_font))
		v.add_child(_label("Rival village: %d m" % int(d.rival), 23))
		var best: float = cfg.get_value("best", str(d.tier), 0.0)
		if d.height > best:
			_save("best", str(d.tier), d.height)
			v.add_child(_label("New village record!", 23, RED.darkened(0.12)))
	if not train:
		var had: int = total_stars()
		if d.chapter >= 0:
			if d.stars > stars(d.chapter):
				_save("story", str(d.chapter), d.stars)
			var l: Array = Story.CHAPTERS[d.chapter]["win" if win else "lose"]
			v.add_child(_small("%s: \"%s\"" % [Story.WHO[l[0]].name, l[1]]))
		if win:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 16)
			h.add_child(Stars.make(d.stars, 44, true))
			var miss := []
			if not d.crit[1]:
				miss.append("keep 70% of the powder")
			if not d.crit[2]:
				miss.append("finish with a fifth of the time left")
			var t := _small("All three stars!" if miss.is_empty() else "Next time: " + " and ".join(miss) + ".")
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.custom_minimum_size.x = 200
			h.add_child(t)
			v.add_child(h)
		for i in PlayerModel.HATS.size():
			var need: int = PlayerModel.HAT_STARS[i]
			if need > had and need <= total_stars():
				v.add_child(_label("New hat: %s!" % PlayerModel.HATS[i], 23, RED.darkened(0.12)))
	if not train:
		v.add_child(_small("Misfires: %d. Pot stacks broken: %d. Powder left: %d%%. Time: %d:%02d." % [d.misfires, d.pots, int(d.powder), int(d.time) / 60, int(d.time) % 60]))
	for a: Array in (d.awards as Array).slice(0, 4 if not win else 3):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(10, 40)
		sw.color = shirt(a[0])
		h.add_child(sw)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", -4)
		vb.add_child(_label("%s: %s" % [a[1], a[2]], 21))
		vb.add_child(_label(a[3], 17, Color(INK, 0.78)))
		h.add_child(vb)
		v.add_child(h)
	if Net.is_host():
		if train:
			_save("me", "trained", true)
			v.add_child(_button("Start the story", func() -> void:
				Net.room.mode = 0
				Net.room.chapter = unlocked()
				game.to_lobby.rpc()))
		elif d.chapter == Story.CHAPTERS.size() - 1 and win:
			v.add_child(_button("See what happens", func() -> void: game.start_story.rpc(game.rc, "ending", 0)))
		elif d.chapter >= 0 and win:
			v.add_child(_button("Next: " + str(Story.CHAPTERS[d.chapter + 1].title), func() -> void:
				Net.set_room("chapter", d.chapter + 1)
				game.begin()))
		else:
			v.add_child(_button("Again!" if win else "Try again", func() -> void: game.begin(true)))
		if not train:
			v.add_child(_button("Back to the room" if Net.online else "Change chapter or difficulty" if d.chapter >= 0 else "Change the game", func() -> void: game.to_lobby.rpc(), GREY))
	else:
		v.add_child(_small("Waiting for the host..."))
	v.add_child(_button("Main menu", func() -> void:
		Net.leave()
		game.known.clear()
		game.to_menu(), GREY))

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
	if talk and (e.is_action_pressed("jump") or e.is_action_pressed("ui_accept")):
		_advance()
		get_viewport().set_input_as_handled()
	elif talk and e.is_action_pressed("menu"):
		game.story_next(true)
	elif e is InputEventJoypadButton and e.pressed and get_viewport().gui_get_focus_owner() == null:
		# first press on a gamepad picks the first button on screen
		for c: Control in [book, pause, result, menu]:
			if is_instance_valid(c) and c.is_visible_in_tree():
				for b in c.find_children("*", "BaseButton", true, false):
					if b.is_visible_in_tree():
						b.grab_focus()
						return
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
		if game.phase == game.Phase.MENU and pause == null and book == null:
			screen.call_deferred()
		elif book:
			book.fill.call_deferred()
	if is_instance_valid(_fit) and _fit.size.y > 1.0:
		# too tall for the screen: shrink towards the edge it hangs from
		var k := minf(1.0, (root.size.y - 24.0) / _fit.size.y)
		_fit.pivot_offset = Vector2(_fit.size.x * (0.5 if _fit in [room, book] else 0.0), _fit.size.y if _fit == room else 0.0)
		_fit.scale = Vector2(k, k)
		if _fit != room and _fit.position.y + _fit.size.y * k > root.size.y - 12.0:
			_fit.position.y = maxf(12.0, (root.size.y - _fit.size.y * k) * 0.5)

func _process(dt: float) -> void:
	_scale_ui()
	heat_kick = maxf(0.0, heat_kick - dt * 2.0)
	_ban_t -= dt
	_toast_t -= dt
	_card_t -= dt
	if talk:
		_talk_tick(dt)
	if _card.visible:
		_card.modulate.a = clampf(minf(_card.modulate.a + dt * 5.0, _card_t * 2.5), 0.0, 1.0)
		_card.position = Vector2(26, 138) if size_wide() else Vector2(root.size.x * 0.5 - _card.size.x * 0.5, 158)
		_card.visible = _card_t > 0.0 and game.phase == game.Phase.PLAY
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
		if game.thief_near(p.global_position, 5.0):
			return "%s to scare the thief" % ("HEY!" if touch_mode else "Q")
		if not p.holding():
			return "%s to lift the rocket" % g if r.reach(p.hand_pos()) < 1.9 else "Get back to the rocket!"
		if r.share() > 1.0:
			return "Too heavy! You need more hands"
		if r.heat > 65.0 and game.rc.chapter != -2:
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
		var need: float = clampf((g.rival_height() / float(Rocket.TIERS[r.tier].max) - 0.35) / 0.65, 0.0, 1.0)
		var nx := o.x + 84 + w * need
		draw_rect(Rect2(nx - 2, o.y - 6, 4, 32), PAPER)
		if not narrow and g.rc.chapter != -2:
			_txt(Vector2(nx, o.y + 46), "to beat rivals", 17, PAPER, null, 1)
		# clock
		var tl := maxf(0.0, g.time_left)
		var late: bool = tl < 30.0
		if g.rc.chapter != -2:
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
		# wind: which way it pushes, as seen from the camera
		if not g.gust.is_empty():
			var dir: Vector2 = Vector2(g.gust.dir, 0).rotated(g.look.x)
			var on: bool = g.wind != Vector3.ZERO
			var c := Vector2(size.x * 0.5, 196.0 if not narrow else 236.0)
			for i in 3:
				var m := c + dir * (i * 30.0 - 30.0 + fmod(g.gust.t * (70.0 if on else 25.0), 30.0))
				var n := Vector2(-dir.y, dir.x)
				for w2: Array in [[15.0, INK], [7.0, Color("9fe0ff") if on else PAPER]]:
					draw_polyline(PackedVector2Array([m - dir * 9 + n * 17, m + dir * 9, m - dir * 9 - n * 17]), w2[1], w2[0], true)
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
