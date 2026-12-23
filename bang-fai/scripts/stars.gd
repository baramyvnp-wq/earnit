class_name Stars
extends Control
## A row of drawn stars, because no font we ship has nice ones.

var got := 0
var of := 3
var px := 26.0
var pop := 0.0                        # >0: stars land one after another

static func make(g: int, size_px := 26.0, animate := false) -> Stars:
	var s := Stars.new()
	s.got = g
	s.px = size_px
	s.pop = 1.0 if animate else 0.0
	s.custom_minimum_size = Vector2(size_px * 3.45, size_px * 1.1)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s

func _process(dt: float) -> void:
	if pop > 0.0:
		var a := int((1.0 - pop) * 4.0)
		pop = maxf(0.0, pop - dt * 0.7)
		if int((1.0 - pop) * 4.0) != a and a < got:
			Sfx.play("grab", 0.0, 1.0 + a * 0.25)
		queue_redraw()

func _draw() -> void:
	for i in of:
		var k := 1.0 if pop <= 0.0 else clampf((1.0 - pop) * 4.0 - i - 0.6, 0.0, 1.0)
		var c := Vector2(px * (0.55 + i * 1.15), size.y * 0.5)
		_star(c, px * 0.56, Hud.INK)
		_star(c, px * 0.42, Color("cdbfa9"))
		if i < got and k > 0.0:
			_star(c, px * 0.42 * (k + 0.5 * sin(k * PI)), Hud.GOLD)

func _star(c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + TAU * i / 10.0
		p.append(c + Vector2(cos(a), sin(a)) * r * (1.0 if i % 2 == 0 else 0.5))
	draw_colored_polygon(p, col)
