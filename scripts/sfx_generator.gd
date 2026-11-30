extends Node

const AssetLoader = preload("res://scripts/asset_loader.gd")

# Sistem Audio Tempur Realistis:
# - Memuat otomatis 26 file WAV 44.1kHz multi-lapis dari res://assets/audio/
# - Mendukung variasi round-robin non-berulang per senjata agar tembakan beruntun terasa organik
# - Dilengkapi motor listrik berputar (loop halus) untuk Minigun yang sinkron dengan kecepatan laras
# - Tetap memiliki fallback generator prosedural bila file eksternal tidak ditemukan

const SAMPLE_RATE := 22050
const POOL_SIZE := 24
const AUDIO_DIR := "res://assets/audio/"

const SOUND_GAIN_DB := {
	"lmg": -1.5,
	"minigun": -3.2,
	"cannon": 2.0,
	"missile": 0.5,
	"mortar": 1.5,
	"airstrike": 1.0,
	"shotgun": 1.5,
	"explosion": 2.2,
	"enemy_fire": -2.0,
	"bunker_hit": 1.0,
	"reload": 1.5,
	"empty": 0.0,
	"switch": 1.0,
	"jet_flyby": 1.0
}

var _variants: Dictionary = {} # sound_name -> Array[AudioStream]
var _last_variant_idx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _motor_player: AudioStreamPlayer

func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_pool.append(p)

	_motor_player = AudioStreamPlayer.new()
	_motor_player.volume_db = -45.0
	add_child(_motor_player)

	_build_all_sounds()

func play(sound_name: String, volume_db: float = -6.0, pitch_jitter: float = 0.05) -> void:
	if not _variants.has(sound_name):
		return
	var list: Array = _variants[sound_name]
	if list.is_empty():
		return

	# Pilih variasi round-robin acak tanpa mengulang sampel yang sama 2x berturut-turut
	var idx := 0
	if list.size() > 1:
		var last_idx: int = int(_last_variant_idx.get(sound_name, -1))
		idx = randi() % list.size()
		if idx == last_idx:
			idx = (idx + 1) % list.size()
		_last_variant_idx[sound_name] = idx

	var player: AudioStreamPlayer = _pool[_pool_index]
	_pool_index = (_pool_index + 1) % POOL_SIZE
	player.stream = list[idx] as AudioStream
	var trim_db: float = float(SOUND_GAIN_DB.get(sound_name, 0.0))
	var jitter_db: float = randf_range(-0.8, 0.8)
	player.volume_db = clampf(volume_db + trim_db + jitter_db, -40.0, 4.0)
	var effective_jitter := minf(pitch_jitter, 0.06)
	player.pitch_scale = randf_range(1.0 - effective_jitter, 1.0 + effective_jitter)
	player.play()

func update_minigun_motor(spin_ratio: float) -> void:
	if _motor_player == null or _motor_player.stream == null:
		return
	var ratio := clampf(spin_ratio, 0.0, 1.0)
	if ratio <= 0.04:
		if _motor_player.playing:
			_motor_player.stop()
		return
	if not _motor_player.playing:
		_motor_player.play()
	_motor_player.pitch_scale = lerpf(0.62, 1.18, ratio)
	_motor_player.volume_db = lerpf(-34.0, -15.0, ratio)

func _build_all_sounds() -> void:
	# 1. Fallback prosedural dasar (terpakai hanya jika file WAV eksternal tidak ada)
	var fallbacks: Dictionary = {
		"lmg": _make_gunshot(0.11, 180.0, 0.9, 0.25),
		"minigun": _make_gunshot(0.08, 130.0, 1.0, 0.4),
		"shotgun": _make_gunshot(0.24, 90.0, 0.85, 0.8),
		"cannon": _make_explosion(0.45, 75.0, 0.85),
		"mortar": _make_gunshot(0.32, 95.0, 0.7, 0.55),
		"missile": _make_whoosh(0.55),
		"explosion": _make_explosion(0.75, 55.0, 1.0),
		"airstrike": _make_whoosh(1.1),
		"hit": _make_beep(0.045, 1400.0, 0.35),
		"kill": _make_beep(0.09, 920.0, 0.45),
		"reload": _make_beep(0.12, 420.0, 0.3),
		"empty": _make_beep(0.05, 240.0, 0.3),
		"bunker_hit": _make_explosion(0.22, 110.0, 0.7),
		"wave": _make_beep(0.32, 660.0, 0.45),
		"enemy_fire": _make_gunshot(0.095, 245.0, 0.78, 0.22),
		"switch": _make_beep(0.065, 760.0, 0.22),
		"airdrop": _make_chime(0.38, 620.0, 930.0, 0.45),
		"lock_beep": _make_beep(0.06, 1780.0, 0.28),
		"jet_flyby": _make_whoosh(1.35),
		"combo": _make_chime(0.22, 740.0, 1120.0, 0.35)
	}

	# 2. Daftar file WAV realistis 44.1kHz multi-variasi di res://assets/audio/
	var variant_files: Dictionary = {
		"lmg": ["lmg_01", "lmg_02", "lmg_03"],
		"minigun": ["minigun_01", "minigun_02", "minigun_03"],
		"cannon": ["cannon_01", "cannon_02"],
		"missile": ["missile_01", "missile_02"],
		"mortar": ["mortar_01", "mortar_02"],
		"airstrike": ["airstrike"],
		"shotgun": ["shotgun_01", "shotgun_02"],
		"explosion": ["explosion_01", "explosion_02"],
		"enemy_fire": ["enemy_fire_01", "enemy_fire_02"],
		"bunker_hit": ["bunker_hit_01", "bunker_hit_02"],
		"reload": ["reload"],
		"empty": ["empty"],
		"switch": ["switch"],
		"jet_flyby": ["jet_flyby"]
	}

	for sound_id in fallbacks.keys():
		var loaded: Array = []
		# Cek file langsung <sound_id>.wav/.ogg/.mp3 atau multi-variasi <sound_id>_01.wav dst.
		if variant_files.has(sound_id):
			for stem in variant_files[sound_id]:
				var st := AssetLoader.load_audio(str(stem))
				if st != null:
					loaded.append(st)
		if loaded.is_empty():
			var single_ext := AssetLoader.load_audio(str(sound_id))
			if single_ext != null:
				loaded.append(single_ext)
		if loaded.is_empty():
			loaded.append(fallbacks[sound_id])
		_variants[sound_id] = loaded

	# 3. Muat suara motor putar Minigun (loopable seamless)
	var motor_stream := AssetLoader.load_audio("minigun_motor")
	if motor_stream != null:
		if motor_stream is AudioStreamWAV:
			var wav := (motor_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.mix_rate) # 1.0 detik persis
			_motor_player.stream = wav
		else:
			_motor_player.stream = motor_stream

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

func _make_chime(duration: float, freq_a: float, freq_b: float, vol: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(count)
		var freq := freq_a if t < 0.45 else freq_b
		var env := (1.0 - t) * minf(t * 20.0, 1.0)
		var s := sin(TAU * freq * float(i) / float(SAMPLE_RATE))
		buf[i] = clampf(s * env * vol, -1.0, 1.0)
	return _create_wav(buf)
