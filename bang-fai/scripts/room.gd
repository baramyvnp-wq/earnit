class_name RoomScreen
extends PanelContainer
## The room: who is in, what you look like, and what you are about to play.
## The host changes the settings; everyone else sees them live. Also used for playing alone with bots.

var hud: Hud
var box := VBoxContainer.new()
var code_i := 0

func _init(h: Hud) -> void:
	hud = h

func _ready() -> void:
	add_child(box)
	box.add_theme_constant_override("separation", 10)
	fill()

func fill() -> void:
	var keep := _focus_path()
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var wide := hud.size_wide()
	var cols: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	cols.add_theme_constant_override("separation", 34 if wide else 8)
	box.add_child(cols)
	if Net.online:
		cols.add_child(_people(wide))
	cols.add_child(_you(wide))
	cols.add_child(_festival(wide))
	box.add_child(_buttons())
	_refocus(keep)

func _col(w: float, wide: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	if wide:
		v.custom_minimum_size.x = w
	else:
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v

func _head(s: String) -> Label:
	return hud._label(s, 25, Hud.INK, hud.title_font)

func _people(wide: bool) -> Control:
	var v := _col(340, wide)
	v.add_child(_head(Net.room.name if Net.room.name != "" else "Room"))
	for s in Net.MAX_PLAYERS:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(8, 30)
		sw.color = hud.shirt(s) if Net.roster.has(s) else Color(Hud.INK, 0.15)
		h.add_child(sw)
		var n := hud._label(Net.roster[s].name if Net.roster.has(s) else "Free seat", 22, Hud.INK if Net.roster.has(s) else Color(Hud.INK, 0.55))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		h.add_child(n)
		if Net.roster.has(s):
			var r: Dictionary = Net.roster[s]
			var st := "Bot" if r.bot else ("Host" if r.peer == 1 else ("Ready" if r.ready else "Not ready"))
			h.add_child(hud._label(st, 18, Hud.TEAL.darkened(0.3) if st in ["Ready", "Host"] else Color(Hud.INK, 0.72)))
			if Net.is_host() and not r.bot and r.peer != 1:
				h.add_child(_mini("Kick", func() -> void: Net.kick(s)))
		v.add_child(h)
	if Net.is_host():
		var codes: Array = []
		for ip in Net.my_ips():
			codes.append(Net.code_from_ip(ip))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.add_child(hud._label("Room code", 20))
		if codes.is_empty():
			h.add_child(hud._label("no network", 20))
		else:
			h.add_child(hud._label(codes[code_i % codes.size()], 27, Hud.RED.darkened(0.12), hud.title_font))
			h.add_child(_mini("Copy", func() -> void:
				DisplayServer.clipboard_set(codes[code_i % codes.size()])
				hud.toast("Code copied. Send it to your friends.")))
		v.add_child(h)
		if codes.size() > 1:
			v.add_child(_mini("Can't connect? Try another code", func() -> void:
				code_i += 1
				fill()))
	return v

func _you(wide: bool) -> Control:
	var v := _col(300, wide)
	if wide:
		v.add_child(_head("You"))
	var look: Array = Net.my_look
	v.add_child(pick("Clothes", PlayerModel.COLORS[look[0]][0], func(d: int) -> void:
		_look(posmod(look[0] + d, PlayerModel.COLORS.size()), look[1])))
	var hats := []
	for i in PlayerModel.HATS.size():
		if hud.total_stars() >= PlayerModel.HAT_STARS[i]:
			hats.append(i)
	v.add_child(pick("Hat", PlayerModel.HATS[look[1]], func(d: int) -> void:
		var at := maxi(0, hats.find(look[1]))
		_look(look[0], hats[posmod(at + d, hats.size())])))
	for i in PlayerModel.HATS.size():
		if hud.total_stars() < PlayerModel.HAT_STARS[i]:
			v.add_child(hud._small("%s unlocks at %d story stars. You have %d." % [PlayerModel.HATS[i], PlayerModel.HAT_STARS[i], hud.total_stars()]))
			break
	if Net.online and Net.is_host():
		v.add_child(pick("Free seats", "Bots" if Net.room.bots else "Empty", func(_d: int) -> void: Net.set_room("bots", not Net.room.bots)))
		v.add_child(pick("Room list", "Show us" if Net.room.public else "Code only", func(_d: int) -> void: Net.set_room("public", not Net.room.public)))
	return v

func _look(c: int, h: int) -> void:
	hud._save("me", "color", c)
	hud._save("me", "hat", h)
	var s := Net.my_slot()
	Net.set_me([c, h], s >= 0 and Net.roster[s].ready)

func _festival(wide: bool) -> Control:
	var r: Dictionary = Net.room
	var v := _col(430, wide)
	if wide:
		v.add_child(_head("Tonight's festival" if r.mode == 1 and r.weather in [1, 3] else "Today's festival"))
	var host := Net.is_host()
	v.add_child(pick("Play", ["Story", "Quick game"][r.mode], (func(_d: int) -> void: Net.set_room("mode", 1 - r.mode)) if host else Callable()))
	if r.mode == 0:
		var ch: Dictionary = Story.CHAPTERS[r.chapter]
		var n := hud.unlocked() + 1
		v.add_child(pick("Chapter", "%d. %s" % [r.chapter + 1, ch.title], (func(d: int) -> void:
			Net.set_room("chapter", posmod(r.chapter + d, n))
			hud._save("room", "chapter", r.chapter)) if host and n > 1 else Callable()))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var a := hud._small(ch.about)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a.custom_minimum_size.x = 200
		h.add_child(a)
		h.add_child(Stars.make(hud.stars(r.chapter), 24))
		v.add_child(h)
	else:
		v.add_child(pick("Rocket", Rocket.TIERS[r.tier].name, (func(d: int) -> void: Net.set_room("tier", posmod(r.tier + d, 4))) if host else Callable()))
		v.add_child(pick("Weather", Story.WEATHER[r.weather], (func(d: int) -> void: Net.set_room("weather", posmod(r.weather + d, 4))) if host else Callable()))
	v.add_child(pick("Difficulty", Story.DIFF[r.diff].name, (func(d: int) -> void:
		Net.set_room("diff", posmod(r.diff + d, 3))
		hud._save("room", "diff", r.diff)) if host else Callable()))
	v.add_child(hud._small(Story.DIFF[r.diff].about))
	return v

func _buttons() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(hud._button("Leave" if Net.online else "Back", func() -> void:
		Net.leave()
		hud.game.known.clear()
		hud.game.to_menu(), Hud.GREY))
	h.add_child(hud._button("How to play", func() -> void: hud.show_guide(), Hud.GREY))
	if Net.is_host():
		var w := Net.waiting_for()
		var b := hud._button("Start" if w.is_empty() else "Start without waiting", func() -> void: hud.game.begin())
		b.name = "Start"
		if not w.is_empty():
			var l := hud._small("Waiting for %s" % ", ".join(w))
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			h.add_child(l)
		b.custom_minimum_size.x = 190
		h.add_child(b)
	else:
		var s := Net.my_slot()
		var ready: bool = s >= 0 and Net.roster[s].ready
		if Net.room.playing:
			h.add_child(hud._small("The others are playing. You join the next round."))
		var b := hud._button("Ready!" if not ready else "Wait, not ready", func() -> void: Net.set_me(Net.my_look, not ready), Hud.RED if not ready else Hud.TEAL)
		b.custom_minimum_size.x = 190
		h.add_child(b)
	return h

# ---------------------------------------------------------------- small parts
func pick(what: String, value: String, change: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var l := hud._label(what, 20)
	l.custom_minimum_size.x = 92
	h.add_child(l)
	if change.is_valid():
		h.add_child(_mini("<", func() -> void: change.call(-1)))
	var t := hud._label(value, 21, Hud.INK, hud.body_font)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.clip_text = true
	t.custom_minimum_size.y = 34
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(t)
	if change.is_valid():
		h.add_child(_mini(">", func() -> void: change.call(1)))
	return h

func _mini(s: String, f: Callable) -> Button:
	var b := hud._button(s, f, Hud.GREY)
	b.add_theme_font_size_override("font_size", 18)
	for st: String in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
		sb.content_margin_left = 13
		sb.content_margin_right = 13
		sb.content_margin_top = 4
		sb.content_margin_bottom = 6
		sb.border_width_bottom = 3
		sb.set_corner_radius_all(9)
		b.add_theme_stylebox_override(st, sb)
	return b

## Rebuilding must not steal the gamepad's place in the menu.
func _all_buttons(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is BaseButton:
			out.append(c)
		_all_buttons(c, out)
	return out

func _focus_path() -> int:
	return _all_buttons(box, []).find(get_viewport().gui_get_focus_owner()) if is_inside_tree() else -1

func _refocus(i: int) -> void:
	var l := _all_buttons(box, [])
	if i >= 0 and i < l.size():
		l[i].grab_focus()
