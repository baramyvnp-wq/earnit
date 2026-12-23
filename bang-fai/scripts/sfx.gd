extends Node
## Small sound helper: 2D one-shots, positional one-shots and named loops.

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3: Array[AudioStreamPlayer3D] = []
var _i := 0
var _j := 0
var music: AudioStreamPlayer
var mute := false

func _ready() -> void:
	mute = DisplayServer.get_name() == "headless"
	for b: String in ["Music", "SFX", "Voice", "Mic"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Mic"), true)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i in 14:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 9.0
		p.max_distance = 70.0
		add_child(p)
		_pool3.append(p)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)

func stream(n: String, loop := false) -> AudioStream:
	var key := n + ("*" if loop else "")
	if not _streams.has(key):
		var path := "res://audio/%s.wav" % n
		if not ResourceLoader.exists(path):
			path = "res://audio/%s.ogg" % n
		var s: AudioStream = load(path)
		if loop:
			s = s.duplicate()
			if s is AudioStreamWAV:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = int(s.get_length() * s.mix_rate)
			elif s is AudioStreamOggVorbis:
				s.loop = true
		_streams[key] = s
	return _streams[key]

func play(n: String, db := 0.0, pitch := 1.0) -> void:
	if mute:
		return
	var p := _pool[_i]
	_i = (_i + 1) % _pool.size()
	p.stream = stream(n)
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()

func at(n: String, pos: Vector3, db := 0.0, pitch := 0.0) -> void:
	if mute:
		return
	var p := _pool3[_j]
	_j = (_j + 1) % _pool3.size()
	p.stream = stream(n)
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = pitch if pitch > 0.0 else randf_range(0.92, 1.1)
	p.play()

func loop3d(n: String, parent: Node3D, db := 0.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.unit_size = 12.0
	p.max_distance = 120.0
	p.volume_db = db
	if not mute:
		p.stream = stream(n, true)
	parent.add_child(p)
	return p

func start_music(db := -11.0) -> void:
	if mute:
		return
	if music.stream == null:
		music.stream = stream("music", true)
	music.volume_db = db
	if not music.playing:
		music.play()

func set_bus(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
