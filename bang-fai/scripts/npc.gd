class_name Npc
extends Node3D
## Story characters. People reuse the villager model; the Toad King gets his own.

var who := ""
var talking := false
var dance := false
var _model: PlayerModel
var _body: Node3D
var _throat: Node3D
var _t := randf() * 10.0

const CAST := {
	"granny": {"shirt": Color("d6478c"), "legs": Color("4a2f5a"), "skin": Color("b98258"), "hat": "bun", "hair": Color("e9e4ea")},
	"chief": {"shirt": Color("3a3350"), "legs": Color("8a3340"), "skin": Color("c08457"), "hat": "topknot", "stache": true},
	"raider": {"shirt": Color("3a3350"), "legs": Color("8a3340"), "skin": Color("b87a4e"), "hat": "topknot", "stache": true},
}

func setup(id: String) -> void:
	who = id
	if id == "toad":
		_toad()
		return
	_model = PlayerModel.new()
	add_child(_model)
	_model.setup(CAST[id])
	if id == "granny":
		_model.scale = Vector3.ONE * 0.9
	elif id == "chief":
		_model.scale = Vector3(1.22, 1.12, 1.2)

func head() -> Vector3:
	return global_position + Vector3(0, 0.42 if who == "toad" else 1.2, 0)

func _toad() -> void:
	_body = Node3D.new()
	add_child(_body)
	var g := Color("7a9a3c")
	var dk := Color("5d7a30")
	var k := MeshKit.new()
	k.ball(Vector3(0, 0.26, 0.04), Vector3(0.36, 0.27, 0.34), g, 12, 8)
	k.ball(Vector3(0, 0.2, -0.08), Vector3(0.3, 0.2, 0.28), Color("e6dba0"), 12, 7)
	k.ball(Vector3(0, 0.46, -0.1), Vector3(0.33, 0.17, 0.26), g, 12, 7)
	k.box(Vector3(0, 0.41, -0.345), Vector3(0.36, 0.022, 0.03), Color("4a3a24"))
	for s: float in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.19, 0.62, -0.12), Vector3.ONE * 0.12, g, 10, 6)
		k.ball(Vector3(s * 0.19, 0.63, -0.18), Vector3.ONE * 0.09, Color("ffe07a"), 10, 6)
		k.ball(Vector3(s * 0.19, 0.63, -0.255), Vector3(0.055, 0.03, 0.025), Color("17121a"), 7, 5)
		k.ball(Vector3(s * 0.36, 0.13, 0.08), Vector3(0.14, 0.13, 0.22), dk, 8, 5)
		k.ball(Vector3(s * 0.4, 0.04, -0.14), Vector3(0.11, 0.04, 0.12), dk, 7, 4)
		k.cyl(Vector3(s * 0.24, 0.25, -0.2), Vector3(s * 0.27, 0.03, -0.3), 0.06, 0.05, g, 6, true)
		k.ball(Vector3(s * 0.27, 0.03, -0.34), Vector3(0.09, 0.03, 0.09), dk, 7, 4)
	for w: Vector3 in [Vector3(0.16, 0.5, 0.12), Vector3(-0.2, 0.42, 0.18), Vector3(0.05, 0.5, 0.2), Vector3(-0.05, 0.56, 0.02), Vector3(0.26, 0.36, 0.2)]:
		k.ball(w, Vector3.ONE * 0.05, dk, 6, 4)
	k.cyl(Vector3(0, 0.6, -0.02), Vector3(0, 0.68, -0.02), 0.13, 0.15, Color("f5b829"), 9)
	for i in 5:
		var a := TAU * i / 5.0
		k.cyl(Vector3(cos(a) * 0.13, 0.68, sin(a) * 0.13 - 0.02), Vector3(cos(a) * 0.15, 0.8, sin(a) * 0.15 - 0.02), 0.04, 0.0, Color("f5b829"), 4)
	_body.add_child(k.node())
	_throat = Node3D.new()
	_throat.position = Vector3(0, 0.3, -0.26)
	_body.add_child(_throat)
	k = MeshKit.new()
	k.ball(Vector3.ZERO, Vector3(0.17, 0.13, 0.13), Color("efe6b8"), 10, 6)
	_throat.add_child(k.node())

func _process(dt: float) -> void:
	_t += dt
	if _model:
		if talking:
			_model._squash = maxf(_model._squash, 0.05 + 0.05 * sin(_t * 17.0))
		_model.animate(dt, Vector3.ZERO, true, false, Vector2.ZERO, 0, dance, false)
	elif _body:
		var s := 1.0 + (0.3 * absf(sin(_t * 9.0)) if talking else 0.08 * absf(sin(_t * 1.6)))
		_throat.scale = Vector3(s, s, s)
		_body.position.y = absf(sin(_t * 8.0)) * 0.3 if dance else 0.0
