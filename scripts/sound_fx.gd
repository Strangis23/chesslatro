class_name SoundFX
extends Node

## Lightweight procedural sound effect generator (wooden move thock, capture snap,
## castling double-click, check bell, promotion chime, and game-over chord).

const SAMPLE_RATE := 22050

var muted: bool = false
var _player: AudioStreamPlayer
var _streams: Dictionary = {}


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = -6.0
	add_child(_player)

	_streams["move"] = _build_wood_thock(190.0, 0.085, 0.65)
	_streams["capture"] = _build_capture_snap()
	_streams["castle"] = _build_castle_double()
	_streams["check"] = _build_tone_chime([660.0, 880.0], 0.16, 0.45)
	_streams["promote"] = _build_tone_chime([523.25, 659.25, 783.99, 1046.5], 0.24, 0.42)
	_streams["gameover"] = _build_tone_chime([392.0, 493.88, 587.33], 0.42, 0.45)
	_streams["explosion"] = _build_explosion()
	_streams["shield"] = _build_tone_chime([740.0, 520.0], 0.14, 0.45)
	_streams["cash"] = _build_tone_chime([880.0, 1174.66, 1567.98], 0.22, 0.42)


func _exit_tree() -> void:
	if _player != null:
		_player.stop()


func play(sfx_name: String) -> void:
	if muted or not _streams.has(sfx_name):
		return
	_player.stream = _streams[sfx_name]
	_player.play()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _build_wood_thock(base_freq: float, dur: float, gain: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 42.0)
		var body := sin(TAU * base_freq * t * (1.0 - t * 2.5)) * 0.72
		var overtone := sin(TAU * base_freq * 2.35 * t) * 0.22 * exp(-t * 65.0)
		var click := rng.randf_range(-1.0, 1.0) * 0.35 * exp(-t * 140.0)
		samples[i] = (body + overtone + click) * env * gain
	return _make_wav(samples)


func _build_capture_snap() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.11)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 36.0)
		var thump := sin(TAU * 145.0 * t) * 0.65
		var snap := sin(TAU * 420.0 * t) * 0.35 * exp(-t * 85.0)
		var noise := rng.randf_range(-1.0, 1.0) * 0.60 * exp(-t * 110.0)
		samples[i] = (thump + snap + noise) * env * 0.78
	return _make_wav(samples)


func _build_castle_double() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.22)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var s := 0.0
		# First thock at t=0
		s += (sin(TAU * 185.0 * t) * 0.7 + rng.randf_range(-0.3, 0.3) * exp(-t * 130.0)) * exp(-t * 45.0)
		# Second thock at t=0.095
		if t >= 0.095:
			var t2 := t - 0.095
			s += (sin(TAU * 220.0 * t2) * 0.7 + rng.randf_range(-0.3, 0.3) * exp(-t2 * 130.0)) * exp(-t2 * 45.0)
		samples[i] = s * 0.65
	return _make_wav(samples)


func _build_tone_chime(freqs: Array, dur: float, gain: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var step := dur / float(max(freqs.size(), 1)) * 0.45
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var s := 0.0
		for idx in range(freqs.size()):
			var t0 := float(idx) * step
			if t >= t0:
				var dt := t - t0
				var env := (1.0 - exp(-dt * 120.0)) * exp(-dt * 9.0)
				s += sin(TAU * float(freqs[idx]) * dt) * env
		samples[i] = (s / float(max(freqs.size(), 1))) * gain
	return _make_wav(samples)


func _build_explosion() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.34)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 9.5)
		var raw := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.72 + raw * 0.28
		var rumble := sin(TAU * (85.0 - t * 90.0) * t) * 0.65
		samples[i] = (lp * 0.85 + rumble) * env * 0.85
	return _make_wav(samples)
