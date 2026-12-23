class_name PlayerModel
extends Node3D
## Chunky villager with googly eyes, checked sash and a silly hat. Built and animated in code.

const COLORS := [
	["Red", Color("e8432e"), Color("3a3f6b"), Color("c98a5c")],
	["Teal", Color("2f9e8f"), Color("5b3a63"), Color("b87a4e")],
	["Yellow", Color("f7b32b"), Color("2f5d50"), Color("d69c6e")],
	["Purple", Color("a05bc4"), Color("7a3b2e"), Color("c08457")],
	["Blue", Color("3b6fc4"), Color("6b3a3a"), Color("a86f47")],
	["Pink", Color("e874a8"), Color("3f5a7a"), Color("d8a578")],
	["Green", Color("6fae3a"), Color("57406b"), Color("b57c50")],
	["White", Color("f4ead6"), Color("8a3340"), Color("9c6540")],
]
const HATS := ["Straw hat", "Headband", "Bucket hat", "Flower", "Scooter helmet", "Pot", "Toad hat", "Festival crown"]
const HAT_STARS := [0, 0, 0, 0, 0, 3, 7, 12]      # story stars needed to wear each one
const _HAT_ID := ["straw", "band", "bucket", "flower", "helmet", "pot", "toad", "crown"]

static func look(c: int, h: int) -> Dictionary:
	var k: Array = COLORS[posmod(c, COLORS.size())]
	return {"shirt": k[1], "legs": k[2], "skin": k[3], "hat": _HAT_ID[posmod(h, HATS.size())]}

var pivot := Node3D.new()            # tumbles around the belly
var torso: MeshInstance3D
var arms: Array[Node3D] = []
var legs: Array[Node3D] = []
var pupils: Array[Node3D] = []
var bucket: MeshInstance3D
var torch: MeshInstance3D
var _meshes: Array[MeshInstance3D] = []
var _t := 0.0
var _squash := 0.0
var _was_ground := true
var _eye_v := Vector2.ZERO
var _eye := Vector2.ZERO
static var _mud: StandardMaterial3D

func setup(l: Dictionary) -> void:
	var hair: Color = l.get("hair", Color("2a2028"))
	add_child(pivot)
	pivot.position.y = 0.7
	var k := MeshKit.new()
	k.at(Vector3(0, -0.7, 0))
	k.ball(Vector3(0, 0.74, 0), Vector3(0.37, 0.43, 0.32), l.shirt, 14, 9)
	for i in 5:                       # checked sash
		k.cyl(Vector3(0, 0.44 + i * 0.045, 0), Vector3(0, 0.485 + i * 0.045, 0), 0.325 + i * 0.012, 0.337 + i * 0.012, (Color("fbeed3") if i % 2 == 0 else l.legs), 14, true)
	k.cyl(Vector3(0.24, 0.55, -0.2), Vector3(0.3, 0.26, -0.27), 0.07, 0.1, Color("fbeed3"), 6)
	k.ball(Vector3(0, 1.22, 0), Vector3(0.31, 0.3, 0.3), l.skin, 14, 9)
	for s: float in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.125, 1.28, -0.235), Vector3(0.108, 0.118, 0.085), Color.WHITE, 10, 7)
		k.ball(Vector3(s * 0.31, 1.2, 0), Vector3(0.06, 0.085, 0.06), l.skin.darkened(0.08), 7, 5)
	k.ball(Vector3(0, 1.17, -0.31), Vector3(0.055, 0.045, 0.05), l.skin.darkened(0.12), 7, 5)
	k.ball(Vector3(0, 1.075, -0.265), Vector3(0.09, 0.028, 0.04), Color("7a2f2a"), 8, 5)
	k.ball(Vector3(0, 1.33, 0.05), Vector3(0.325, 0.235, 0.3), hair, 12, 7)
	if l.has("stache"):
		for s: float in [-1.0, 1.0]:
			k.ball(Vector3(s * 0.085, 1.115, -0.3), Vector3(0.1, 0.035, 0.05), hair, 8, 5)
		k.cyl(Vector3(0, 0.98, -0.02), Vector3(0, 1.02, -0.02), 0.27, 0.25, Color("f5b829"), 14, true)
	match l.hat:
		"straw":
			k.cyl(Vector3(0, 1.36, 0.02), Vector3(0, 1.68, 0.02), 0.56, 0.02, Color("ecc977"), 14, true)
			k.cyl(Vector3(0, 1.35, 0.02), Vector3(0, 1.37, 0.02), 0.57, 0.57, Color("c99f4a"), 14)
		"band":
			k.cyl(Vector3(0, 1.33, 0.0), Vector3(0, 1.42, 0.0), 0.335, 0.315, Color("e8432e"), 14, true)
			k.box(Vector3(0.1, 1.4, 0.36), Vector3(0.09, 0.3, 0.03), Color("e8432e"), Basis(Vector3.FORWARD, 0.4))
			k.box(Vector3(-0.06, 1.42, 0.36), Vector3(0.09, 0.26, 0.03), Color("c8322e"), Basis(Vector3.FORWARD, -0.5))
		"bucket":
			k.cyl(Vector3(0, 1.42, 0), Vector3(0, 1.64, 0), 0.315, 0.24, Color("3b6fc4"), 12, true)
			k.cyl(Vector3(0, 1.34, 0), Vector3(0, 1.42, 0), 0.43, 0.32, Color("3260ae"), 12, true)
		"helmet":
			k.ball(Vector3(0, 1.36, 0.03), Vector3(0.37, 0.33, 0.37), Color("e8432e"), 14, 8)
			k.box(Vector3(0, 1.42, -0.3), Vector3(0.5, 0.05, 0.2), Color("fbeed3"))
			k.cyl(Vector3(0, 1.3, 0.03), Vector3(0, 1.34, 0.03), 0.38, 0.38, Color("fbeed3"), 14, true)
		"pot":
			k.cyl(Vector3(0, 1.36, 0.02), Vector3(0, 1.6, 0.02), 0.36, 0.42, Color("b5552f"), 12, true)
			k.cyl(Vector3(0, 1.6, 0.02), Vector3(0, 1.78, 0.02), 0.42, 0.24, Color("c96b3c"), 12, true)
			k.cyl(Vector3(0, 1.4, 0.02), Vector3(0, 1.45, 0.02), 0.385, 0.395, Color("fbeed3"), 12)
		"toad":
			k.ball(Vector3(0, 1.46, 0.03), Vector3(0.37, 0.22, 0.37), Color("6f9e3a"), 12, 7)
			for s: float in [-1.0, 1.0]:
				k.ball(Vector3(s * 0.19, 1.66, -0.1), Vector3.ONE * 0.12, Color("6f9e3a"), 9, 6)
				k.ball(Vector3(s * 0.19, 1.68, -0.18), Vector3.ONE * 0.075, Color("ffe07a"), 8, 5)
				k.ball(Vector3(s * 0.19, 1.68, -0.24), Vector3(0.045, 0.025, 0.02), Color("17121a"), 6, 4)
		"crown":
			k.cyl(Vector3(0, 1.4, 0), Vector3(0, 1.52, 0), 0.34, 0.31, Color("f5b829"), 12, true)
			k.cyl(Vector3(0, 1.52, 0), Vector3(0, 1.72, 0), 0.24, 0.17, Color("e8432e"), 12, true)
			k.cyl(Vector3(0, 1.72, 0), Vector3(0, 2.15, 0), 0.17, 0.01, Color("f5b829"), 10, true)
			for s: float in [-1.0, 1.0]:
				k.cyl(Vector3(s * 0.33, 1.42, 0), Vector3(s * 0.46, 1.78, 0), 0.08, 0.01, Color("f5b829"), 5)
		"bun":
			k.ball(Vector3(0, 1.58, 0.12), Vector3(0.19, 0.17, 0.19), hair, 10, 6)
			k.cyl(Vector3(-0.28, 1.62, 0.1), Vector3(0.28, 1.6, 0.14), 0.018, 0.018, Color("f5b829"), 5)
		"topknot":
			k.ball(Vector3(0, 1.62, 0.02), Vector3(0.1, 0.13, 0.1), hair, 8, 5)
			k.cyl(Vector3(0, 1.34, 0.0), Vector3(0, 1.42, 0.0), 0.335, 0.318, Color("e8432e"), 14, true)
		"flower":
			k.ball(Vector3(0, 1.58, 0.1), Vector3(0.16, 0.17, 0.16), Color("2a2028"), 9, 6)
			for i in 5:
				var a := TAU * i / 5.0
				k.ball(Vector3(0.24 + cos(a) * 0.075, 1.46 + sin(a) * 0.075, -0.13), Vector3(0.055, 0.055, 0.03), Color("fbeed3"), 7, 4)
			k.ball(Vector3(0.24, 1.46, -0.155), Vector3.ONE * 0.04, Color("f7b32b"), 6, 4)
	torso = _add(k, pivot)
	for s: float in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(s * 0.125, 0.58, -0.305)
		pivot.add_child(e)
		k = MeshKit.new()
		k.ball(Vector3.ZERO, Vector3(0.05, 0.056, 0.03), Color("17121a"), 8, 5)
		_add(k, e)
		pupils.append(e)
		var arm := Node3D.new()
		arm.position = Vector3(s * 0.35, 0.24, 0)
		pivot.add_child(arm)
		k = MeshKit.new()
		k.cyl(Vector3.ZERO, Vector3(0, -0.24, 0), 0.115, 0.1, l.shirt, 9, true)
		k.cyl(Vector3(0, -0.2, 0), Vector3(0, -0.46, 0), 0.08, 0.075, l.skin, 9, true)
		k.ball(Vector3(0, -0.52, 0), Vector3.ONE * 0.11, l.skin, 9, 6)
		_add(k, arm)
		arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(s * 0.16, -0.26, 0)
		pivot.add_child(leg)
		k = MeshKit.new()
		k.cyl(Vector3.ZERO, Vector3(0, -0.3, 0), 0.15, 0.12, l.legs, 9, true)
		k.cyl(Vector3(0, -0.28, 0), Vector3(0, -0.4, 0), 0.08, 0.08, l.skin, 8, true)
		k.ball(Vector3(0, -0.39, -0.05), Vector3(0.11, 0.06, 0.17), Color("4a3328"), 9, 5)
		_add(k, leg)
		legs.append(leg)
	k = MeshKit.new()
	k.cyl(Vector3(0, -0.34, 0), Vector3(0, 0, 0), 0.17, 0.24, Color("9aa7b5"), 10, true)
	k.cyl(Vector3(0, -0.04, 0), Vector3(0, -0.02, 0), 0.22, 0.22, Color("58b6c4"), 10)
	bucket = _add(k, pivot)
	bucket.position = Vector3(0, 0.02, -0.56)
	k = MeshKit.new()
	k.cyl(Vector3(0, -0.4, 0), Vector3(0, 0.45, 0), 0.04, 0.05, Color("8a5a3b"), 6)
	k.ball(Vector3(0, 0.55, 0), Vector3(0.13, 0.22, 0.13), Color("ff8a2e"), 8, 5)
	k.ball(Vector3(0, 0.6, 0), Vector3(0.08, 0.2, 0.08), Color("ffe07a"), 8, 5)
	torch = _add(k, pivot)
	torch.position = Vector3(0.42, 0.45, -0.35)
	bucket.visible = false
	torch.visible = false

func _add(k: MeshKit, to: Node3D) -> MeshInstance3D:
	var n := k.node()
	to.add_child(n)
	_meshes.append(n)
	return n

func set_muddy(on: bool) -> void:
	if _mud == null:
		_mud = MeshKit.material().duplicate()
		_mud.albedo_color = Color(0.52, 0.36, 0.25)
	for m in _meshes:
		m.material_override = _mud if on else null

func animate(dt: float, vel: Vector3, grounded: bool, holding: bool, spin: Vector2, item: int, dance: bool, scared: bool) -> void:
	_t += dt
	var sp := Vector2(vel.x, vel.z).length()
	if grounded and not _was_ground:
		_squash = 0.28
	_was_ground = grounded
	_squash = move_toward(_squash, 0.0, dt * 1.6)
	var tumbling := spin.length() > 0.02
	pivot.rotation = Vector3(spin.x, 0, spin.y)
	var ph := _t * (7.0 + sp * 1.6)
	var amp := clampf(sp / 4.5, 0.0, 1.0)
	pivot.position.y = 0.7 + absf(sin(ph)) * 0.09 * amp - _squash * 0.4
	pivot.scale = Vector3(1.0 + _squash * 0.6, 1.0 - _squash, 1.0 + _squash * 0.6)
	if dance:
		pivot.position.y = 0.7 + absf(sin(_t * 9.0)) * 0.35
		pivot.rotation.y = sin(_t * 4.5) * 0.8
	elif not tumbling:
		pivot.rotation.x = -0.12 * amp
		pivot.rotation.z = sin(ph) * 0.07 * amp
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var swing := sin(ph + (0.0 if i == 0 else PI))
		var leg_x := swing * 0.95 * amp
		var arm_x := -swing * 0.8 * amp
		var arm_z := s * 0.22
		if not grounded:
			leg_x = s * 0.5
			arm_x = sin(_t * 22.0 + i * PI) * 0.5
			arm_z = s * 2.0
		if tumbling:
			leg_x = sin(_t * 17.0 + i * 2.0) * 0.9
			arm_x = sin(_t * 19.0 + i * 2.4) * 1.1
			arm_z = s * 1.5
		if holding:
			arm_x = PI + sin(ph) * 0.05
			arm_z = -s * 0.12
		elif item == 1:
			arm_x = 1.15
			arm_z = -s * 0.25
		elif item == 2 and i == 1:
			arm_x = 1.9
			arm_z = 0.1
		elif dance or scared:
			arm_x = PI + sin(_t * 14.0 + i * 1.5) * 0.35
			arm_z = s * -0.3
		var k := 1.0 - exp(-dt * 18.0)
		arms[i].rotation.x = lerpf(arms[i].rotation.x, arm_x, k)
		arms[i].rotation.z = lerpf(arms[i].rotation.z, arm_z, k)
		legs[i].rotation.x = lerpf(legs[i].rotation.x, leg_x, k)
	# googly eyes: pupils on loose little springs
	var pull := Vector2(vel.x + vel.z, -vel.y) * 0.004
	_eye_v += (-_eye * 90.0 + pull * 60.0 + Vector2(sin(_t * 1.3), cos(_t * 0.9)) * 0.6) * dt
	_eye_v *= exp(-dt * 4.0)
	_eye += _eye_v * dt
	_eye = _eye.limit_length(0.05)
	for i in 2:
		pupils[i].position = Vector3((-0.125 if i == 0 else 0.125) + _eye.x, 0.58 + _eye.y, -0.305)
	bucket.visible = item == 1
	torch.visible = item == 2
