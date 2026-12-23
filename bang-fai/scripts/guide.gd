class_name Guide
extends PanelContainer
## The how-to-play book. Pictures are taken from the game itself (tools/guide_pics.sh).

const PAGES := [
	["1", "Bring the rocket to the tower", "Four villagers carry one giant rocket through the village. Put it on the tower, light it, and fly higher than the rival village. If you lose, your team goes in the mud."],
	["2", "Lift together", "Stand next to the rocket and hold {grab}. More hands make it lighter. Everyone walks the same way. Turn early, because a long rocket swings wide. Let go to put it down."],
	["3", "Keep it cool", "Bumps, sharp turns and jumping heat the rocket. At 100 the fuse starts to fizz. Let go within two seconds, or you fly away with it. Every misfire burns powder, and less powder means a lower launch."],
	["4", "Water saves you", "Stand at a water jar and press {use} to fill a bucket. Press {use} next to the rocket to cool it. Water even puts out a fuse that is already fizzing."],
	["5", "Scare off thieves", "The next village sends thieves to drag your rocket away. Press {hey} to shout at them, throw water, or run into them. On Legend they need two shouts."],
	["6", "Watch the road", "Pale planks break. Buffalo charge after a red !. Coconuts land on the red circles. Jump over the low mill arm and wait for the high one. When the wind blows, push against it."],
	["7", "Light it and run", "At the tower, one person takes a torch from the fire bowl and holds {use} at the bottom of the rocket. Then everybody runs. Win for one star. Save 70% of the powder and finish early for all three."],
]
const KEYS := [["Move", "W A S D", "Left stick"], ["Look", "Mouse", "Right stick"], ["Hold the rocket", "Left mouse or E", "Right trigger"], ["Jump", "Space", "A"],
	["Use, throw, light", "F or right mouse", "X"], ["Shout", "Q", "Y"], ["Talk to friends", "V", "Left shoulder"], ["Menu", "Esc", "Start"]]

var hud: Hud
var close: Callable
var page := 0
var box := VBoxContainer.new()

func _init(h: Hud, on_close: Callable) -> void:
	hud = h
	close = on_close

func _ready() -> void:
	add_child(box)
	box.add_theme_constant_override("separation", 12)
	fill()

func fill() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var last := page == PAGES.size()
	var w := minf(760.0, hud.root.size.x - 92.0)
	var slim := w < 620.0          # phone held upright
	if last:
		box.add_child(hud._label("Controls", 34, Hud.INK, hud.title_font))
		var g := GridContainer.new()
		g.columns = 3
		g.add_theme_constant_override("h_separation", 12 if slim else 34)
		g.add_theme_constant_override("v_separation", 7)
		g.custom_minimum_size.x = w
		for t: String in ["", "Keyboard and mouse", "Gamepad"]:
			g.add_child(_cell(t, 15 if slim else 18, Color(Hud.INK, 0.72), w / 3.0 - 8.0 if slim else 0.0))
		for r: Array in KEYS:
			for i in 3:
				g.add_child(_cell(r[i], 16 if slim else 21, Hud.INK if i == 0 else Hud.RED.darkened(0.2), w / 3.0 - 8.0 if slim else 0.0))
		box.add_child(g)
		box.add_child(_text("On a phone: left thumb walks, right thumb looks, and the buttons do the rest. GRAB stays on until you tap it again.", w))
	else:
		var p: Array = PAGES[page]
		var path := "res://guide/%s.webp" % p[0]
		if ResourceLoader.exists(path):
			var fr := PanelContainer.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Hud.INK
			sb.set_corner_radius_all(12)
			sb.set_content_margin_all(5)
			fr.add_theme_stylebox_override("panel", sb)
			var t := TextureRect.new()
			t.texture = load(path)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t.custom_minimum_size = Vector2(w, w * 0.4)
			fr.add_child(t)
			box.add_child(fr)
		var head := hud._label(p[1], 26 if slim else 34, Hud.INK, hud.title_font)
		if slim:
			head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			head.custom_minimum_size.x = w
		box.add_child(head)
		box.add_child(_text(hud.keys(p[2]), w))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var top := h
	if slim:                       # two short rows instead of one long one
		top = HBoxContainer.new()
		top.add_theme_constant_override("separation", 12)
		box.add_child(top)
	top.add_child(hud._button("Close", close, Hud.GREY))
	if hud.game.phase == hud.game.Phase.MENU and not Net.online:
		top.add_child(hud._button("Practice yard", func() -> void: hud.game.practice(), Hud.TEAL))
	var n := hud._label("%d of %d" % [page + 1, PAGES.size() + 1], 19, Color(Hud.INK, 0.72))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(n)
	if page > 0:
		h.add_child(hud._button("Back", _turn.bind(-1), Hud.GREY))
	if not last:
		h.add_child(hud._button("Next", _turn.bind(1)))
	box.add_child(h)

func _turn(d: int) -> void:
	page = clampi(page + d, 0, PAGES.size())
	fill()

func _cell(s: String, size: int, col: Color, w: float) -> Label:
	var l := hud._label(s, size, col)
	if w > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = w
	return l

func _text(s: String, w: float) -> Label:
	var l := hud._label(s, 22)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w, 180 if w < 620.0 else 92)
	return l
