class_name TouchPad
extends Control
## On-screen stick and buttons, shown only once a finger touches the screen.

var game: Node3D
var stick := Vector2.ZERO
var grab := false                       # toggles, because holding a button and steering is miserable
var jump := false
var use := false
var use_label := ""
var _move_id := -1
var _look_id := -1
var _btn: Dictionary = {}
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var font: Font = load("res://fonts/body.woff2")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _buttons() -> Dictionary:
	var s := size
	var u := minf(s.y, s.x) / 720.0
	u = clampf(u, 0.75, 1.6)
	return {"grab": [Vector2(s.x - 118 * u, s.y - 130 * u), 74 * u], "jump": [Vector2(s.x - 268 * u, s.y - 88 * u), 52 * u], "use": [Vector2(s.x - 92 * u, s.y - 286 * u), 52 * u], "hey": [Vector2(s.x - 226 * u, s.y - 232 * u), 46 * u]}

func _input(e: InputEvent) -> void:
	if game.phase != game.Phase.PLAY or game.hud.blocking():
		_reset()
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for n: String in _buttons():
				var b: Array = _buttons()[n]
				if e.position.distance_to(b[0]) < b[1] * 1.2:
					_btn[e.index] = n
					if n == "grab":
						grab = not grab
					elif n == "jump":
						jump = true
					elif n == "use":
						use = true
					elif n == "hey":
						game.shout()
					queue_redraw()
					return
			if e.position.y < 90:
				return
			if e.position.x < size.x * 0.45 and _move_id < 0:
				_move_id = e.index
				_origin = e.position
				_knob = e.position
			elif _look_id < 0:
				_look_id = e.index
		else:
			if _btn.has(e.index):
				var n: String = _btn[e.index]
				if n == "jump":
					jump = false
				elif n == "use":
					use = false
				_btn.erase(e.index)
			if e.index == _move_id:
				_move_id = -1
				stick = Vector2.ZERO
			if e.index == _look_id:
				_look_id = -1
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == _move_id:
			_knob = _origin + (e.position - _origin).limit_length(80)
			stick = (_knob - _origin) / 80.0
			queue_redraw()
		elif e.index == _look_id:
			game.look -= e.relative * 0.0052

func _reset() -> void:
	stick = Vector2.ZERO
	jump = false
	use = false
	grab = false
	_btn.clear()
	_move_id = -1
	_look_id = -1

func _process(_dt: float) -> void:
	visible = game.hud.touch_mode and game.phase == game.Phase.PLAY and not game.hud.blocking()
	if visible:
		var p: Player = game.me()
		var a: Dictionary = game.context(p) if p else {}
		var l: String = a.get("text", "")
		if l != use_label:
			use_label = l
			queue_redraw()
		if grab and p and p.flop_t > 0.0:
			grab = false
			queue_redraw()

func _draw() -> void:
	var ink := Color("2a1a35")
	var o := _origin if _move_id >= 0 else Vector2(150, size.y - 150)
	draw_circle(o, 84, Color(ink, 0.28))
	draw_arc(o, 84, 0, TAU, 40, Color(1, 0.95, 0.85, 0.5), 3, true)
	draw_circle(_knob if _move_id >= 0 else o, 36, Color(1, 0.95, 0.85, 0.75))
	for n: String in _buttons():
		var b: Array = _buttons()[n]
		var on := (n == "grab" and grab) or (n == "jump" and jump) or (n == "use" and use)
		var dim := n == "use" and use_label == ""
		var col := Color("e8432e") if n == "grab" else (Color("2f9e8f") if n == "jump" else (Color("d6478c") if n == "hey" else Color("f5b829")))
		draw_circle(b[0], b[1], Color(col, 0.3 if dim else (1.0 if on else 0.82)))
		draw_arc(b[0], b[1], 0, TAU, 40, Color(1, 0.95, 0.85, 0.4 if dim else 0.95), 4, true)
		var t: String = {"grab": "LET GO" if grab else "GRAB", "jump": "JUMP", "use": "USE", "hey": "HEY!"}[n]
		var fs := int(b[1] * 0.42)
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, b[0] + Vector2(-w * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.5 if dim else 1.0) if n != "use" else Color(ink, 0.4 if dim else 1.0))
