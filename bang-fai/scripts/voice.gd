class_name Voice
extends Node
## Proximity voice chat. Mic -> 12 kHz mono, 8-bit mu-law, 40 ms packets -> played back
## from the speaker's head, so friends fade out as they fly away on the rocket.

const RATE := 12000.0
const FRAME := 480
enum { PUSH, OPEN, OFF }

var game: Node3D
var mode := PUSH
var mic: AudioStreamPlayer
var cap: AudioEffectCapture
var out: Dictionary = {}               # slot -> AudioStreamPlayer3D
var _acc := PackedFloat32Array()
var _phase := 0.0
var _hang := 0.0
var packets_in := 0

func start_mic() -> void:
	if mic or DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return
	cap = AudioEffectCapture.new()
	cap.buffer_length = 0.3
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Mic"), cap)
	mic = AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = "Mic"
	add_child(mic)
	mic.play()

func _process(dt: float) -> void:
	for s: int in out:
		if game.players.has(s) and is_instance_valid(out[s]):
			out[s].global_position = game.players[s].global_position + Vector3(0, 1.4, 0)
	if cap == null or not Net.online:
		return
	var n := cap.get_frames_available()
	if n == 0:
		return
	var buf := cap.get_buffer(n)
	if mode == OFF or (mode == PUSH and not Input.is_action_pressed("talk")):
		_acc.clear()
		return
	var step := RATE / AudioServer.get_mix_rate()
	var sum := 0.0
	var cnt := 0
	for f in buf:
		sum += (f.x + f.y) * 0.5
		cnt += 1
		_phase += step
		if _phase >= 1.0:
			_phase -= 1.0
			_acc.append(sum / cnt)
			sum = 0.0
			cnt = 0
	_hang -= dt
	while _acc.size() >= FRAME:
		var fr := _acc.slice(0, FRAME)
		_acc = _acc.slice(FRAME)
		var loud := 0.0
		for v in fr:
			loud = maxf(loud, absf(v))
		if loud > 0.02:
			_hang = 0.35
		if mode == PUSH or _hang > 0.0:
			send(fr)

func send(fr: PackedFloat32Array) -> void:
	var s := Net.my_slot()
	if s >= 0:
		_packet.rpc(s, encode(fr))
		game.players[s].talking = 0.25

static func encode(fr: PackedFloat32Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(fr.size())
	for i in fr.size():
		var v := clampf(fr[i], -1.0, 1.0)
		var m := log(1.0 + 255.0 * absf(v)) / log(256.0)
		b[i] = int(round(m * 127.0)) | (128 if v < 0.0 else 0)
	return b

static func decode(b: PackedByteArray) -> PackedVector2Array:
	var o := PackedVector2Array()
	o.resize(b.size())
	for i in b.size():
		var m := (b[i] & 127) / 127.0
		var v := (pow(256.0, m) - 1.0) / 255.0
		if b[i] & 128:
			v = -v
		o[i] = Vector2(v, v)
	return o

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _packet(s: int, data: PackedByteArray) -> void:
	if data.size() > FRAME or not Net.roster.has(s) or Net.roster[s].peer != multiplayer.get_remote_sender_id() or not game.players.has(s):
		return
	packets_in += 1
	game.players[s].talking = 0.25
	if DisplayServer.get_name() == "headless":
		return
	if not out.has(s):
		var p := AudioStreamPlayer3D.new()
		var g := AudioStreamGenerator.new()
		g.mix_rate = RATE
		g.buffer_length = 0.4
		p.stream = g
		p.bus = "Voice"
		p.unit_size = 7.0
		p.max_distance = 60.0
		p.volume_db = 6.0
		add_child(p)
		out[s] = p
	var pl: AudioStreamPlayer3D = out[s]
	if not pl.playing:
		pl.play()
	var pb: AudioStreamGeneratorPlayback = pl.get_stream_playback()
	var fr := decode(data)
	if pb and pb.can_push_buffer(fr.size()):
		pb.push_buffer(fr)
