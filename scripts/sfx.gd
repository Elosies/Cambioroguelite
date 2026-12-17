extends Node
## Autoload "Sfx". All sounds are synthesized at startup, so no audio assets are needed.

const RATE := 22050

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _ambience: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_rng.seed = 1234
	_streams["card"] = _make(0.07, func(t, _i): return _noise() * exp(-t * 70.0) * 0.6)
	_streams["flip"] = _make(0.05, func(t, _i): return _noise() * exp(-t * 110.0) * 0.45)
	_streams["slap"] = _make(0.22, func(t, _i): return (_noise() * exp(-t * 35.0) * 0.8 + sin(TAU * 70.0 * t) * exp(-t * 18.0) * 0.9))
	_streams["buzz"] = _make(0.4, func(t, _i): return (1.0 if fmod(t * 92.0, 1.0) < 0.5 else -1.0) * 0.25 * (1.0 - t / 0.4))
	_streams["bell"] = _make(1.6, func(t, _i): return (sin(TAU * 1318.0 * t) * 0.5 + sin(TAU * 2637.0 * t) * 0.25 + sin(TAU * 3950.0 * t) * 0.1) * exp(-t * 3.0) * 0.7)
	_streams["thud"] = _make(0.35, func(t, _i): return sin(TAU * (55.0 - t * 40.0) * t) * exp(-t * 9.0) * 1.0)
	_streams["click"] = _make(0.03, func(t, _i): return _noise() * exp(-t * 200.0) * 0.4)
	_streams["turn"] = _make(0.5, func(t, _i): return sin(TAU * 220.0 * t) * 0.3 * exp(-t * 6.0) + sin(TAU * 330.0 * t) * 0.2 * exp(-t * 8.0))
	var hum := _make(4.0, func(t, _i): return sin(TAU * 50.0 * t) * 0.16 + sin(TAU * 100.0 * t) * 0.06 + _brown() * 0.12)
	hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum.loop_end = int(4.0 * RATE)
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = hum
	_ambience.volume_db = -14.0
	add_child(_ambience)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func play(sound: String, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(sound):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[sound]
			p.volume_db = volume_db
			p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return


func ambience(on: bool) -> void:
	if _ambience == null:
		return
	if on and not _ambience.playing:
		_ambience.play()
	elif not on:
		_ambience.stop()


var _brown_state := 0.0

func _brown() -> float:
	_brown_state = clamp(_brown_state + _rng.randf_range(-0.05, 0.05), -1.0, 1.0)
	return _brown_state


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _make(seconds: float, gen: Callable) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var v: float = clamp(gen.call(float(i) / RATE, i), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
