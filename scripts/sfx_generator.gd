extends Node

const AssetLoader = preload("res://scripts/asset_loader.gd")

# Generator efek suara prosedural (tanpa perlu file .wav/.mp3 eksternal).
# Kamu bisa mengganti stream di sini dengan file audio asli kapan saja.

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
const SAMPLE_RATE := 22050
const POOL_SIZE := 16

func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_pool.append(p)
	_build_all_sounds()

func play(sound_name: String, volume_db: float = -6.0, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(sound_name):
		return
	var player: AudioStreamPlayer = _pool[_pool_index]
	_pool_index = (_pool_index + 1) % POOL_SIZE
	player.stream = _streams[sound_name]
	player.volume_db = volume_db
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.play()

func _build_all_sounds() -> void:
	_streams["lmg"] = _make_gunshot(0.11, 180.0, 0.9, 0.25)
	_streams["minigun"] = _make_gunshot(0.08, 130.0, 1.0, 0.4)
	_streams["shotgun"] = _make_gunshot(0.24, 90.0, 0.85, 0.8)
	_streams["cannon"] = _make_explosion(0.45, 75.0, 0.85)
	_streams["mortar"] = _make_gunshot(0.32, 95.0, 0.7, 0.55)
	_streams["missile"] = _make_whoosh(0.55)
	_streams["explosion"] = _make_explosion(0.75, 55.0, 1.0)
	_streams["airstrike"] = _make_whoosh(1.1)
	_streams["hit"] = _make_beep(0.045, 1400.0, 0.35)
	_streams["kill"] = _make_beep(0.09, 920.0, 0.45)
	_streams["reload"] = _make_beep(0.12, 420.0, 0.3)
	_streams["empty"] = _make_beep(0.05, 240.0, 0.3)
	_streams["bunker_hit"] = _make_explosion(0.22, 110.0, 0.7)
	_streams["wave"] = _make_beep(0.32, 660.0, 0.45)
	_streams["enemy_fire"] = _make_gunshot(0.095, 245.0, 0.78, 0.22)
	_streams["switch"] = _make_beep(0.065, 760.0, 0.22)
	for sound_id in _streams.keys():
		var external_stream := AssetLoader.load_audio(str(sound_id))
		if external_stream != null:
			_streams[sound_id] = external_stream

func _create_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _make_gunshot(duration: float, base_freq: float, noise_mix: float, punch: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 2.4)
		var freq := lerpf(base_freq * 2.2, base_freq * 0.45, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var tone := sin(phase) * punch
		var noise := randf_range(-1.0, 1.0) * noise_mix
		buf[i] = clampf((tone + noise) * env, -1.0, 1.0)
	return _create_wav(buf)

func _make_explosion(duration: float, base_freq: float, strength: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lowpass := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 1.7)
		var raw_noise := randf_range(-1.0, 1.0)
		lowpass = lerpf(lowpass, raw_noise, 0.14)
		phase += TAU * lerpf(base_freq * 1.6, base_freq * 0.35, t) / float(SAMPLE_RATE)
		var sub := sin(phase) * 0.55
		buf[i] = clampf((lowpass * 1.3 + sub) * env * strength, -1.0, 1.0)
	return _create_wav(buf)

func _make_whoosh(duration: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := sin(t * PI)
		var n := randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, lerpf(0.06, 0.28, env))
		buf[i] = clampf(lp * env * 1.1, -1.0, 1.0)
	return _create_wav(buf)

func _make_beep(duration: float, freq: float, vol: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(count)
		var env := (1.0 - t) * minf(t * 15.0, 1.0)
		var s := sin(TAU * freq * float(i) / float(SAMPLE_RATE))
		buf[i] = clampf(s * env * vol, -1.0, 1.0)
	return _create_wav(buf)
