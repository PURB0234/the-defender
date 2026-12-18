extends Node

const AssetLoader = preload("res://scripts/asset_loader.gd")

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12
const AUDIO_DIR: String = "res://assets/audio/"
const TARGET_PEAK: float = 0.88

const EXTERNAL_AUDIO_STEMS: Array[String] = [
	"cannon", "mortar", "missile", "m249_machine_gun", "minigun"
]

const ONE_SHOT_VOICES_PER_WEAPON: int = 3
const MIN_RETRIGGER_MS: int = 45
const AUTO_LOOP_RELEASE_SEC: float = 0.065
const AUTO_LOOP_WINDOWS: Dictionary = {"minigun": {"start": 3.92, "end": 4.78, "fade": 0.08}, "lmg": {"start": 0.02, "end": 29.60, "fade": 0.10}}
const ONE_SHOT_START_OFFSET: Dictionary = {"cannon": 0.08}

# Batas durasi maksimum tiap suara senjata one-shot (detik) dengan fade-out halus.
# Mencegah rekaman MP3 panjang (mis. missile.mp3 22.9 dtk, cannon.mp3 5.4 dtk, mortar.mp3 4.8 dtk)
# memblokir tembakan berikutnya atau terus berbunyi terlalu lama setelah satu tembakan.
const MAX_ONE_SHOT_DURATION: Dictionary = {
	"flakvierling": 0.38,
	"flak88": 2.65,
	"cannon": 1.55,
	"missile": 1.85,
	"mortar": 1.45,
	"autocannon": 0.72,
	"airstrike": 2.10,
}
const ONE_SHOT_FADE_SEC: float = 0.24

# Gain staging sengaja konservatif. AudioStreamPlayer tidak pernah didorong di atas 0 dB.
const SOUND_GAIN_DB: Dictionary = {
	"lmg": -2.5,
	"minigun": -5.0,
	"cannon": -3.5,
	"missile": -4.0,
	"mortar": -3.5,
	"airstrike": -5.0,
	"autocannon": -3.8,
	"flakvierling": -1.8,
	"flak88": -0.2,
	"explosion": -5.0,
	"enemy_fire": -4.0,
	"bunker_hit": -4.0,
	"empty": -7.0,
	"switch": -6.0,
	"jet_flyby": -7.0,
	"hit": -8.0,
	"kill": -7.0,
	"wave": -8.0,
	"airdrop": -7.0,
	"lock_beep": -8.0,
	"combo": -8.0
}

# Pitch jitter maksimum per kategori; tetap kecil agar identitas senjata konsisten.
const DEFAULT_PITCH_VARIATION: Dictionary = {
	"lmg": 0.025,
	"minigun": 0.012,
	"cannon": 0.018,
	"missile": 0.025,
	"mortar": 0.022,
	"autocannon": 0.025,
	"flakvierling": 0.05,
	"flak88": 0.012,
	"explosion": 0.035,
	"enemy_fire": 0.025,
	"bunker_hit": 0.025,
	"empty": 0.012,
	"switch": 0.018
}

var _variants: Dictionary = {}
var _last_variant_idx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_active_sounds: Dictionary = {}
var _pool_index: int = 0
var _motor_player: AudioStreamPlayer
var _weapon_one_shot_pools: Dictionary = {}
var _weapon_one_shot_cursor: Dictionary = {}
var _one_shot_envelopes: Array[Dictionary] = []
var _last_play_time_ms: Dictionary = {}
var _weapon_loop_decks: Dictionary = {}
var _weapon_loop_streams: Dictionary = {}
var _loop_active_deck: Dictionary = {}
var _loop_crossfades: Dictionary = {}
var _loop_release_timers: Dictionary = {}
var _loop_release_start_db: Dictionary = {}
var _loop_resume_timers: Dictionary = {}
var _loop_resume_start_db: Dictionary = {}
var _loop_base_db: Dictionary = {}
static var _helicopter_loop_stream: AudioStream = null


static func get_helicopter_loop_stream() -> AudioStream:
	if _helicopter_loop_stream != null:
		return _helicopter_loop_stream

	# Prefer an authored recording when one is present.
	for external_path in ["res://assets/audio/heli_loop.ogg", "res://assets/audio/heli_loop.wav"]:
		if ResourceLoader.exists(external_path):
			var external_stream := load(external_path) as AudioStream
			if external_stream is AudioStreamWAV:
				var wav_loop := (external_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
				wav_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav_loop.loop_begin = 0
				var channel_count := 2 if wav_loop.stereo else 1
				wav_loop.loop_end = int(wav_loop.data.size() / (2 * channel_count))
				_helicopter_loop_stream = wav_loop
				return _helicopter_loop_stream
			elif external_stream is AudioStreamOggVorbis:
				var ogg_loop := (external_stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
				ogg_loop.loop = true
				_helicopter_loop_stream = ogg_loop
				return _helicopter_loop_stream

	const loop_count: int = 44100
	const blade_frequency: float = 12.0
	const filter_passes: int = 5
	var samples := PackedFloat32Array()
	samples.resize(loop_count)

	var low_160 := 0.0
	var low_380 := 0.0
	var low_280 := 0.0
	var low_750 := 0.0
	var low_1100 := 0.0
	var low_2200 := 0.0
	var alpha_160 := 1.0 - exp(-TAU * 160.0 / float(SAMPLE_RATE))
	var alpha_380 := 1.0 - exp(-TAU * 380.0 / float(SAMPLE_RATE))
	var alpha_280 := 1.0 - exp(-TAU * 280.0 / float(SAMPLE_RATE))
	var alpha_750 := 1.0 - exp(-TAU * 750.0 / float(SAMPLE_RATE))
	var alpha_1100 := 1.0 - exp(-TAU * 1100.0 / float(SAMPLE_RATE))
	var alpha_2200 := 1.0 - exp(-TAU * 2200.0 / float(SAMPLE_RATE))

	for pass_index in range(filter_passes):
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x48454C49
		for i in range(loop_count):
			var t := float(i) / float(SAMPLE_RATE)
			var noise := rng.randf_range(-1.0, 1.0)
			low_160 += (noise - low_160) * alpha_160
			low_380 += (noise - low_380) * alpha_380
			low_280 += (noise - low_280) * alpha_280
			low_750 += (noise - low_750) * alpha_750
			low_1100 += (noise - low_1100) * alpha_1100
			low_2200 += (noise - low_2200) * alpha_2200

			var blade_phase := fposmod(t * blade_frequency, 1.0)
			var blade_envelope := 0.0
			if blade_phase < 0.13:
				blade_envelope = 1.0 - exp(-blade_phase * 42.0)
			else:
				blade_envelope = exp(-7.2 * (blade_phase - 0.13))
			blade_envelope = clampf(blade_envelope, 0.0, 1.0)

			var hit_time := blade_phase / blade_frequency
			var sub_time := minf(hit_time, 0.0108)
			var sub_cycles := 52.0 * sub_time - (4.0 / 0.0108) * sub_time * sub_time
			var sub_thump := sin(TAU * sub_cycles) * 0.30
			var bvi_band := (low_380 - low_160) * 1.25
			var bvi_layer := (bvi_band * 0.62 + sub_thump) * blade_envelope

			var downwash_band := low_750 - low_280
			var downwash_mod := 0.78 + 0.22 * (0.5 + 0.5 * sin(TAU * 48.0 * t))
			var downwash_layer := downwash_band * 0.14 * downwash_mod
			var turbine_air_band := low_2200 - low_1100
			var turbine_layer := turbine_air_band * 0.06
			var combined := tanh((bvi_layer + downwash_layer + turbine_layer) * 1.4)
			if pass_index == filter_passes - 1:
				samples[i] = combined

	var peak := 0.0
	for sample in samples:
		peak = maxf(peak, absf(sample))
	var data := PackedByteArray()
	data.resize(loop_count * 2)
	var gain := 0.85 / maxf(peak, 0.00001)
	for i in range(loop_count):
		data.encode_s16(i * 2, int(round(clampf(samples[i] * gain, -0.96, 0.96) * 32767.0)))

	var generated_loop := AudioStreamWAV.new()
	generated_loop.format = AudioStreamWAV.FORMAT_16_BITS
	generated_loop.mix_rate = SAMPLE_RATE
	generated_loop.stereo = false
	generated_loop.data = data
	generated_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	generated_loop.loop_begin = 0
	generated_loop.loop_end = loop_count
	_helicopter_loop_stream = generated_loop
	return _helicopter_loop_stream


func play_3d(parent: Node, sound_name: String, world_position: Vector3, volume_db: float = -15.0, pitch_jitter: float = 0.04, reusable_player: AudioStreamPlayer3D = null) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D) or not _variants.has(sound_name):
		return
	var streams: Array = _variants[sound_name]
	if streams.is_empty():
		return
	var player := reusable_player
	var owns_player := not is_instance_valid(player)
	if owns_player:
		player = AudioStreamPlayer3D.new()
		player.name = "AIGunnerGunfire3D"
		(parent as Node3D).add_child(player)
	elif player.get_parent() != parent:
		if player.get_parent() != null:
			player.reparent(parent)
		else:
			(parent as Node3D).add_child(player)
	player.add_to_group("ai_gunner_audio")
	player.bus = "CombatSFX"
	player.max_polyphony = 1
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.unit_size = 8.0
	player.max_distance = 90.0
	player.volume_db = clampf(volume_db + float(SOUND_GAIN_DB.get(sound_name, -4.0)), -14.0, -10.0)
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.stream = streams[randi_range(0, streams.size() - 1)] as AudioStream
	player.stop()
	player.global_position = world_position
	if owns_player:
		player.finished.connect(player.queue_free)
	player.play()

func _ready() -> void:
	_ensure_sfx_bus()
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.volume_db = -8.0
		player.max_polyphony = 1
		player.bus = "CombatSFX"
		add_child(player)
		_pool.append(player)

	_motor_player = AudioStreamPlayer.new()
	_motor_player.volume_db = -36.0
	_motor_player.bus = "CombatSFX"
	add_child(_motor_player)

	# Setiap senjata berat/one-shot punya voice pool (round-robin) agar tembakan berikutnya
	# selalu langsung berbunyi tanpa harus menunggu audio sebelumnya selesai.
	for sound_id in ["cannon", "missile", "mortar", "autocannon", "flakvierling", "flak88", "airstrike"]:
		var voices: Array[AudioStreamPlayer] = []
		var voice_count := 4 if sound_id == "flakvierling" else ONE_SHOT_VOICES_PER_WEAPON
		for _v in range(voice_count):
			var one_shot_player := AudioStreamPlayer.new()
			one_shot_player.volume_db = -8.0
			one_shot_player.max_polyphony = 1
			one_shot_player.bus = "CombatSFX"
			add_child(one_shot_player)
			voices.append(one_shot_player)
		_weapon_one_shot_pools[sound_id] = voices
		_weapon_one_shot_cursor[sound_id] = 0

	# Dua deck non-loop per senjata otomatis.
	for sound_id in ["lmg", "minigun"]:
		var decks: Array[AudioStreamPlayer] = []
		for _deck_index in range(2):
			var deck := AudioStreamPlayer.new()
			deck.volume_db = -34.0
			deck.max_polyphony = 1
			deck.bus = "CombatSFX"
			add_child(deck)
			decks.append(deck)
		_weapon_loop_decks[sound_id] = decks
		_loop_active_deck[sound_id] = 0
		_loop_release_timers[sound_id] = 0.0
		_loop_resume_timers[sound_id] = 0.0
		_loop_base_db[sound_id] = -9.0

	_build_all_sounds()
	# A short clean mechanical tick replaces the harsh legacy switch recording.
	_variants["switch"] = [_make_switch_click()]


func _process(delta: float) -> void:
	for id_variant in _weapon_loop_decks.keys():
		var sound_id := str(id_variant)
		var decks: Array = _weapon_loop_decks[sound_id]
		var active_index := int(_loop_active_deck.get(sound_id, 0))
		var active_deck := decks[active_index] as AudioStreamPlayer
		var inactive_index := 1 - active_index
		var inactive_deck := decks[inactive_index] as AudioStreamPlayer

		var release_left := maxf(0.0, float(_loop_release_timers.get(sound_id, 0.0)) - delta)
		if release_left > 0.0 or float(_loop_release_timers.get(sound_id, 0.0)) > 0.0:
			_loop_release_timers[sound_id] = release_left
			var starts: Array = _loop_release_start_db.get(sound_id, [-9.0, -9.0])
			var ratio := clampf(release_left / AUTO_LOOP_RELEASE_SEC, 0.0, 1.0)
			for i in range(2):
				var deck := decks[i] as AudioStreamPlayer
				if is_instance_valid(deck) and deck.playing:
					deck.volume_db = lerpf(-34.0, float(starts[i]), ratio)
			if release_left <= 0.0:
				for deck_variant in decks:
					(deck_variant as AudioStreamPlayer).stop()
				_loop_crossfades.erase(sound_id)
			continue

		var resume_left := maxf(0.0, float(_loop_resume_timers.get(sound_id, 0.0)) - delta)
		if resume_left > 0.0 or float(_loop_resume_timers.get(sound_id, 0.0)) > 0.0:
			_loop_resume_timers[sound_id] = resume_left
			var ratio := 1.0 - clampf(resume_left / AUTO_LOOP_RELEASE_SEC, 0.0, 1.0)
			if active_deck.playing:
				active_deck.volume_db = lerpf(float(_loop_resume_start_db.get(sound_id, -34.0)), float(_loop_base_db[sound_id]), ratio)

		if _loop_crossfades.has(sound_id):
			var fade: Dictionary = _loop_crossfades[sound_id]
			var elapsed := minf(float(fade["elapsed"]) + delta, float(fade["duration"]))
			fade["elapsed"] = elapsed
			var ratio := clampf(elapsed / maxf(0.001, float(fade["duration"])), 0.0, 1.0)
			var angle := ratio * PI * 0.5
			var base_db := float(fade["base_db"])
			var old_deck := decks[int(fade["old_index"])] as AudioStreamPlayer
			var new_deck := decks[int(fade["new_index"])] as AudioStreamPlayer
			old_deck.volume_db = maxf(-34.0, base_db + linear_to_db(maxf(0.0001, cos(angle))))
			new_deck.volume_db = base_db + linear_to_db(maxf(0.0001, sin(angle)))
			if ratio >= 1.0:
				old_deck.stop()
				new_deck.volume_db = base_db
				_loop_active_deck[sound_id] = int(fade["new_index"])
				_loop_crossfades.erase(sound_id)
				active_index = int(_loop_active_deck[sound_id])
				active_deck = decks[active_index] as AudioStreamPlayer
				inactive_index = 1 - active_index
				inactive_deck = decks[inactive_index] as AudioStreamPlayer
			else:
				continue

		if not active_deck.playing:
			continue
		var window := _get_auto_loop_window(sound_id, active_deck.stream)
		if active_deck.get_playback_position() >= float(window["end"]) - float(window["fade"]):
			inactive_deck.stop()
			inactive_deck.stream = _weapon_loop_streams[sound_id] as AudioStream
			inactive_deck.pitch_scale = active_deck.pitch_scale
			inactive_deck.volume_db = -30.0
			inactive_deck.play(float(window["start"]))
			_loop_crossfades[sound_id] = {"old_index": active_index, "new_index": inactive_index, "elapsed": 0.0, "duration": float(window["fade"]), "base_db": float(_loop_base_db[sound_id])}

	for i in range(_one_shot_envelopes.size() - 1, -1, -1):
		var env: Dictionary = _one_shot_envelopes[i]
		var player := env.get("player") as AudioStreamPlayer
		if not is_instance_valid(player) or not player.playing:
			_one_shot_envelopes.remove_at(i)
			continue
		var remaining := float(env["remaining"]) - delta
		env["remaining"] = remaining
		var fade_sec := float(env["fade_sec"])
		if remaining <= 0.0:
			player.stop()
			_one_shot_envelopes.remove_at(i)
		elif remaining < fade_sec and fade_sec > 0.001:
			player.volume_db = lerpf(-36.0, float(env["base_db"]), clampf(remaining / fade_sec, 0.0, 1.0))


func _get_auto_loop_window(sound_id: String, stream: AudioStream) -> Dictionary:
	var requested: Dictionary = AUTO_LOOP_WINDOWS.get(sound_id, {"start": 0.0, "end": 0.0, "fade": 0.08})
	var length := stream.get_length() if stream != null else 0.0
	var start_time := float(requested["start"])
	var end_time := float(requested["end"])
	var fade_time := float(requested["fade"])
	if length <= end_time + 0.05:
		start_time = 0.0
		end_time = maxf(0.18, length - 0.04)
	fade_time = minf(fade_time, maxf(0.025, (end_time - start_time) * 0.35))
	return {"start": start_time, "end": end_time, "fade": fade_time}


func _ensure_sfx_bus() -> void:
	var bus_index := AudioServer.get_bus_index("CombatSFX")
	if bus_index < 0:
		bus_index = AudioServer.bus_count
		AudioServer.add_bus(bus_index)
		AudioServer.set_bus_name(bus_index, "CombatSFX")
		AudioServer.set_bus_send(bus_index, "Master")

	var has_limiter := false
	for effect_index in range(AudioServer.get_bus_effect_count(bus_index)):
		if AudioServer.get_bus_effect(bus_index, effect_index) is AudioEffectLimiter:
			has_limiter = true
			break
	if not has_limiter:
		var limiter := AudioEffectLimiter.new()
		limiter.threshold_db = -2.0
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(bus_index, limiter)


func _register_one_shot_envelope(player: AudioStreamPlayer, sound_name: String, base_db: float) -> void:
	for i in range(_one_shot_envelopes.size() - 1, -1, -1):
		if _one_shot_envelopes[i].get("player") == player:
			_one_shot_envelopes.remove_at(i)
	if not MAX_ONE_SHOT_DURATION.has(sound_name):
		return
	var max_dur := float(MAX_ONE_SHOT_DURATION[sound_name])
	_one_shot_envelopes.append({
		"player": player,
		"remaining": max_dur,
		"fade_sec": minf(ONE_SHOT_FADE_SEC, max_dur * 0.3),
		"base_db": base_db
	})


# API kompatibel dengan pemanggilan lama dari player/main/enemy.
func play(sound_name: String, volume_db: float = -6.0, pitch_jitter: float = 0.05) -> void:
	# Senjata otomatis dikendalikan oleh set_weapon_fire_loop(), bukan play() per peluru.
	if _weapon_loop_decks.has(sound_name):
		return
	if not _variants.has(sound_name):
		return
	var streams: Array = _variants[sound_name]
	if streams.is_empty():
		return

	var now_ms := Time.get_ticks_msec()
	var last_ms := int(_last_play_time_ms.get(sound_name, -9999))
	if _weapon_one_shot_pools.has(sound_name):
		if now_ms - last_ms < MIN_RETRIGGER_MS:
			return
	_last_play_time_ms[sound_name] = now_ms

	var variant_index := 0
	if streams.size() > 1:
		var last_index := int(_last_variant_idx.get(sound_name, -1))
		variant_index = randi_range(0, streams.size() - 1)
		if variant_index == last_index:
			variant_index = (variant_index + randi_range(1, streams.size() - 1)) % streams.size()
		_last_variant_idx[sound_name] = variant_index

	var player: AudioStreamPlayer = null
	var is_weapon_one_shot := _weapon_one_shot_pools.has(sound_name)
	if is_weapon_one_shot:
		var voices: Array = _weapon_one_shot_pools[sound_name]
		# Prioritaskan voice yang idle; jika semua aktif, ambil voice tertua (round-robin).
		for voice in voices:
			var candidate := voice as AudioStreamPlayer
			if is_instance_valid(candidate) and not candidate.playing:
				player = candidate
				break
		if player == null:
			var cursor := int(_weapon_one_shot_cursor.get(sound_name, 0)) % voices.size()
			player = voices[cursor] as AudioStreamPlayer
			_weapon_one_shot_cursor[sound_name] = (cursor + 1) % voices.size()
			if is_instance_valid(player):
				player.stop()
	else:
		player = _pool[_pool_index]
		_pool_index = (_pool_index + 1) % _pool.size()
		player.stop()

	if not is_instance_valid(player):
		return
	if not is_weapon_one_shot:
		_pool_active_sounds[player.get_instance_id()] = sound_name

	player.stream = streams[variant_index] as AudioStream

	var gain_trim := float(SOUND_GAIN_DB.get(sound_name, -4.0))
	var random_gain := randf_range(-0.55, 0.40)
	var final_db := clampf(volume_db + gain_trim + random_gain, -36.0, 0.0)
	player.volume_db = final_db

	var category_jitter := float(DEFAULT_PITCH_VARIATION.get(sound_name, 0.02))
	var allowed_jitter := minf(absf(pitch_jitter), category_jitter)
	player.pitch_scale = randf_range(1.0 - allowed_jitter, 1.0 + allowed_jitter)
	var start_offset := float(ONE_SHOT_START_OFFSET.get(sound_name, 0.0))
	if start_offset > 0.0 and player.stream.get_length() > start_offset + 0.35:
		player.play(start_offset)
	else:
		player.play(0.0)
	if is_weapon_one_shot:
		_register_one_shot_envelope(player, sound_name, final_db)


# Mengaktifkan loop selama trigger otomatis ditahan; pelepasan memakai fade-out singkat
# agar tap cepat tetap terdengar tegas dan tidak terpotong sebelum transien berbunyi.
func set_weapon_fire_loop(sound_name: String, active: bool, immediate_stop: bool = false) -> void:
	if not _weapon_loop_decks.has(sound_name):
		return
	var decks: Array = _weapon_loop_decks[sound_name]
	if not active:
		if immediate_stop:
			_loop_release_timers[sound_name] = 0.0
			_loop_resume_timers[sound_name] = 0.0
			_loop_crossfades.erase(sound_name)
			for deck_variant in decks:
				var deck := deck_variant as AudioStreamPlayer
				deck.stop()
				deck.volume_db = -34.0
		elif float(_loop_release_timers.get(sound_name, 0.0)) <= 0.0:
			var starts: Array[float] = []
			for deck_variant in decks:
				var deck := deck_variant as AudioStreamPlayer
				starts.append(deck.volume_db)
			_loop_release_start_db[sound_name] = starts
			_loop_release_timers[sound_name] = AUTO_LOOP_RELEASE_SEC
		return

	for other_id_variant in _weapon_loop_decks.keys():
		var other_id := str(other_id_variant)
		if other_id == sound_name:
			continue
		for other_variant in _weapon_loop_decks[other_id]:
			(other_variant as AudioStreamPlayer).stop()
		_loop_release_timers[other_id] = 0.0
		_loop_resume_timers[other_id] = 0.0
		_loop_crossfades.erase(other_id)

	var was_releasing := float(_loop_release_timers.get(sound_name, 0.0)) > 0.0
	_loop_release_timers[sound_name] = 0.0
	var active_index := int(_loop_active_deck.get(sound_name, 0))
	var active_deck := decks[active_index] as AudioStreamPlayer
	if active_deck.playing:
		if was_releasing:
			_loop_resume_start_db[sound_name] = active_deck.volume_db
			_loop_resume_timers[sound_name] = AUTO_LOOP_RELEASE_SEC
		return
	if not _weapon_loop_streams.has(sound_name):
		return
	var stream := _weapon_loop_streams[sound_name] as AudioStream
	var window := _get_auto_loop_window(sound_name, stream)
	var base_db := clampf(-6.0 + float(SOUND_GAIN_DB.get(sound_name, -4.0)), -30.0, -3.0)
	_loop_base_db[sound_name] = base_db
	active_deck.stream = stream
	active_deck.volume_db = base_db
	var jitter := float(DEFAULT_PITCH_VARIATION.get(sound_name, 0.02)) * 0.5
	active_deck.pitch_scale = randf_range(1.0 - jitter, 1.0 + jitter)
	active_deck.play(float(window["start"]))


# Dipakai saat ganti senjata, pause, menu, atau kehilangan fokus window (stop instan).
func stop_weapon_audio() -> void:
	_one_shot_envelopes.clear()
	for player in _pool:
		if not is_instance_valid(player):
			continue
		var pooled_sound := str(_pool_active_sounds.get(player.get_instance_id(), ""))
		if pooled_sound in ["switch", "empty", "lock_beep"]:
			player.stop()
			_pool_active_sounds.erase(player.get_instance_id())
	for ai_audio in get_tree().get_nodes_in_group("ai_gunner_audio"):
		if is_instance_valid(ai_audio) and ai_audio is AudioStreamPlayer3D:
			(ai_audio as AudioStreamPlayer3D).stop()
	for id_variant in _weapon_loop_decks.keys():
		var sound_id := str(id_variant)
		_loop_release_timers[sound_id] = 0.0
		_loop_resume_timers[sound_id] = 0.0
		_loop_crossfades.erase(sound_id)
		for deck_variant in _weapon_loop_decks[sound_id]:
			var deck := deck_variant as AudioStreamPlayer
			deck.stop()
			deck.volume_db = -34.0
		_loop_active_deck[sound_id] = 0
	for voices_variant in _weapon_one_shot_pools.values():
		for player_variant in voices_variant:
			var player := player_variant as AudioStreamPlayer
			if is_instance_valid(player) and player.playing:
				player.stop()
	if is_instance_valid(_motor_player) and _motor_player.playing:
		_motor_player.stop()


func update_minigun_motor(spin_ratio: float) -> void:
	if _motor_player == null or _motor_player.stream == null:
		return
	var ratio := clampf(spin_ratio, 0.0, 1.0)
	if ratio <= 0.035:
		if _motor_player.playing:
			_motor_player.stop()
		return
	if not _motor_player.playing:
		_motor_player.play()
	_motor_player.pitch_scale = lerpf(0.68, 1.16, ratio)
	_motor_player.volume_db = lerpf(-38.0, -19.0, ratio)


func _build_all_sounds() -> void:
	var fallback_ids: Array[String] = [
		"lmg", "minigun", "cannon", "missile", "mortar", "airstrike",
		"autocannon", "flakvierling", "flak88", "explosion", "enemy_fire", "bunker_hit",
		"empty", "switch", "jet_flyby"
	]
	var file_stems: Dictionary = _audio_file_stems()
	for sound_id in fallback_ids:
		var loaded: Array[AudioStream] = []
		var stems: Array = file_stems.get(sound_id, [])
		for stem in stems:
			var stream := AssetLoader.load_audio(str(stem))
			if stream != null:
				loaded.append(_make_one_shot_stream(stream) if sound_id in ["lmg", "minigun", "cannon", "missile", "mortar", "autocannon", "flakvierling", "airstrike"] else stream)
				# Jika audio eksternal tersedia, gunakan sebagai suara utama tunggal.
				# Variasi WAV lama hanya dipakai ketika file eksternal belum ada.
				if str(stem) in EXTERNAL_AUDIO_STEMS:
					break
		if loaded.is_empty():
			var single := AssetLoader.load_audio(sound_id)
			if single != null:
				loaded.append(_make_one_shot_stream(single) if sound_id in ["lmg", "minigun", "cannon", "missile", "mortar", "autocannon", "flakvierling", "airstrike"] else single)
		if loaded.is_empty():
			loaded.append(_make_one_shot_stream(_synthesize_clip(sound_id, 0)) if sound_id in ["lmg", "minigun", "cannon", "missile", "mortar", "flakvierling", "airstrike"] else _synthesize_clip(sound_id, 0))
			if sound_id in ["lmg", "minigun", "cannon", "missile", "mortar", "autocannon", "flakvierling", "explosion", "enemy_fire", "bunker_hit"]:
				loaded.append(_synthesize_clip(sound_id, 1))
		_variants[sound_id] = loaded

	# Flakvierling memakai sintesis khusus 20 mm; tidak bergantung pada file eksternal.
	_variants["flakvierling"] = [
		_make_flakvierling_clip(0),
		_make_flakvierling_clip(1)
	]
	# Dedicated heavy 88 mm artillery report; separate from the 20 mm Flakvierling.
	_variants["flak88"] = [
		_make_flak88_clip(0),
		_make_flak88_clip(1),
		_make_flak88_clip(2)
	]

	# Deck melakukan loop manual, jadi stream otomatis harus non-loop.
	for automatic_id in ["lmg", "minigun"]:
		var automatic_variants: Array = _variants.get(automatic_id, [])
		if not automatic_variants.is_empty():
			_weapon_loop_streams[automatic_id] = _make_one_shot_stream(automatic_variants[0] as AudioStream)

	# UI dan feedback pendek tetap punya fallback sintetis tanpa file tambahan.
	for utility_id in ["hit", "kill", "wave", "airdrop", "lock_beep", "combo"]:
		var stream := AssetLoader.load_audio(utility_id)
		if stream != null:
			_variants[utility_id] = [stream]
		else:
			match utility_id:
				"airdrop":
					_variants[utility_id] = [_make_chime(0.38, 620.0, 930.0, 0.34)]
				"combo":
					_variants[utility_id] = [_make_chime(0.22, 740.0, 1120.0, 0.30)]
				"lock_beep":
					_variants[utility_id] = [_make_beep(0.06, 1780.0, 0.24)]
				"hit":
					_variants[utility_id] = [_make_beep(0.045, 1400.0, 0.25)]
				"kill":
					_variants[utility_id] = [_make_beep(0.09, 920.0, 0.30)]
				_:
					_variants[utility_id] = [_make_beep(0.32, 660.0, 0.28)]

	var motor := AssetLoader.load_audio("minigun_motor")
	if motor is AudioStreamWAV:
		var loop_wav := (motor as AudioStreamWAV).duplicate() as AudioStreamWAV
		loop_wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop_wav.loop_begin = 0
		loop_wav.loop_end = _get_wav_frame_count(loop_wav)
		_motor_player.stream = loop_wav
	elif motor != null:
		_motor_player.stream = motor
	else:
		var generated_motor := _make_motor_loop()
		generated_motor.loop_mode = AudioStreamWAV.LOOP_FORWARD
		generated_motor.loop_begin = 0
		generated_motor.loop_end = SAMPLE_RATE
		_motor_player.stream = generated_motor


func _make_one_shot_stream(source: AudioStream) -> AudioStream:
	# Duplikasi resource agar pengaturan loop tidak mengubah asset global.
	var one_shot := source.duplicate() as AudioStream
	if one_shot is AudioStreamMP3:
		(one_shot as AudioStreamMP3).loop = false
	elif one_shot is AudioStreamWAV:
		(one_shot as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif one_shot is AudioStreamOggVorbis:
		(one_shot as AudioStreamOggVorbis).loop = false
	return one_shot


func _get_wav_frame_count(wav: AudioStreamWAV) -> int:
	# Godot AudioStreamWAV hanya menyediakan PCM 8/16-bit dan IMA ADPCM.
	# Untuk IMA ADPCM, loop_end = 0 meminta Godot memakai akhir stream.
	var bytes_per_sample := 0
	match wav.format:
		AudioStreamWAV.FORMAT_8_BITS:
			bytes_per_sample = 1
		AudioStreamWAV.FORMAT_16_BITS:
			bytes_per_sample = 2
		AudioStreamWAV.FORMAT_IMA_ADPCM:
			return 0
		_:
			return 0

	var channel_count := 2 if wav.stereo else 1
	return maxi(1, int(wav.data.size() / (bytes_per_sample * channel_count)))


func _make_loop_stream(source: AudioStream) -> AudioStream:
	# Loop hanya dipakai pada player otomatis dan langsung di-stop saat trigger dilepas.
	var loop_stream := source.duplicate() as AudioStream
	if loop_stream is AudioStreamMP3:
		(loop_stream as AudioStreamMP3).loop = true
	elif loop_stream is AudioStreamOggVorbis:
		(loop_stream as AudioStreamOggVorbis).loop = true
	elif loop_stream is AudioStreamWAV:
		var wav := loop_stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = _get_wav_frame_count(wav)
	return loop_stream


func _audio_file_stems() -> Dictionary:
	# Stem eksternal ditempatkan paling depan. AssetLoader mencari .ogg/.wav/.mp3
	# untuk setiap stem, sehingga MP3 asli menang selama tidak ada WAV bernama sama.
	return {
		"lmg": ["m249_machine_gun", "lmg_01", "lmg_02", "lmg_03"],
		"minigun": ["minigun", "minigun_01", "minigun_02", "minigun_03"],
		"cannon": ["cannon", "cannon_01", "cannon_02"],
		"missile": ["missile", "missile_01", "missile_02"],
		"mortar": ["mortar", "mortar_01", "mortar_02"],
		"airstrike": ["airstrike"],
		"autocannon": ["autocannon_01", "autocannon_02"],
		"explosion": ["explosion_01", "explosion_02"],
		"enemy_fire": ["enemy_fire_01", "enemy_fire_02"],
		"bunker_hit": ["bunker_hit_01", "bunker_hit_02"],
		"empty": ["empty"],
		"switch": ["switch"],
		"jet_flyby": ["jet_flyby"]
	}


# Generate WAVs langsung ke res://assets/audio/. Default aman: file existing dilewati.
# Pakai force_overwrite=true untuk regenerasi seluruh bank.
func generate_audio_assets(force_overwrite: bool = false) -> Dictionary:
	var directory_path := ProjectSettings.globalize_path(AUDIO_DIR)
	var make_dir_error := DirAccess.make_dir_recursive_absolute(directory_path)
	if make_dir_error != OK:
		push_error("Tidak bisa membuat folder audio: %s (error %d)" % [directory_path, make_dir_error])
		return {"written": 0, "skipped": 0, "errors": 1}

	var written := 0
	var skipped := 0
	var errors := 0
	var file_map: Dictionary = _audio_file_stems()
	for sound_id in file_map.keys():
		var stems: Array = file_map[sound_id]
		for variant_index in range(stems.size()):
			var stem := str(stems[variant_index])
			var output_path := AUDIO_DIR + stem + ".wav"
			var source_mp3_path := AUDIO_DIR + stem + ".mp3"
			# MP3 eksternal adalah source-of-truth: jangan pernah membuat atau
			# menimpanya dengan WAV sintetis, termasuk saat --force digunakan.
			if ResourceLoader.exists(source_mp3_path):
				skipped += 1
				continue
			if FileAccess.file_exists(output_path) and not force_overwrite:
				skipped += 1
				continue
			var wav := _synthesize_clip(str(sound_id), variant_index)
			var save_error := wav.save_to_wav(ProjectSettings.globalize_path(output_path))
			if save_error == OK:
				written += 1
			else:
				errors += 1
				push_error("Gagal menulis %s (error %d)" % [output_path, save_error])

	var motor_path := AUDIO_DIR + "minigun_motor.wav"
	if not FileAccess.file_exists(motor_path) or force_overwrite:
		var motor_wav := _make_motor_loop()
		motor_wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		motor_wav.loop_begin = 0
		motor_wav.loop_end = SAMPLE_RATE
		var motor_error := motor_wav.save_to_wav(ProjectSettings.globalize_path(motor_path))
		if motor_error == OK:
			written += 1
		else:
			errors += 1
			push_error("Gagal menulis %s (error %d)" % [motor_path, motor_error])
	else:
		skipped += 1

	return {"written": written, "skipped": skipped, "errors": errors}


func _synthesize_clip(sound_id: String, variant_index: int) -> AudioStreamWAV:
	var spec := _get_sound_spec(sound_id)
	var duration := float(spec["duration"])
	var count := maxi(16, int(duration * SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s_%d" % [sound_id, variant_index])
	var phase_a := rng.randf_range(0.0, TAU)
	var phase_b := rng.randf_range(0.0, TAU)
	var low_state := 0.0
	var mid_state := 0.0
	var high_state := 0.0
	var transient_state := 0.0

	var low_freq := float(spec["low"])
	var mid_freq := float(spec["mid"])
	var transient_gain := float(spec["transient"])
	var body_gain := float(spec["body"])
	var crack_gain := float(spec["crack"])
	var tail_gain := float(spec["tail"])
	var decay := float(spec["decay"])
	var pitch_offset := rng.randf_range(-0.035, 0.035) * float(variant_index)

	for i in range(count):
		var t := float(i) / float(count - 1)
		var transient_env := exp(-t * float(spec["transient_decay"]) * duration)
		var body_env := exp(-t * decay * 5.0)
		var tail_env := pow(maxf(0.0, 1.0 - t), float(spec["tail_curve"]))
		var sweep := lerpf(1.55, 0.62, t)
		var noise := rng.randf_range(-1.0, 1.0)

		low_state = lerpf(low_state, noise, 0.018)
		mid_state = lerpf(mid_state, noise, 0.13)
		high_state = noise - mid_state
		transient_state = noise

		var sub_frequency := low_freq * sweep * (1.0 + pitch_offset)
		var mid_frequency := mid_freq * lerpf(1.25, 0.72, t) * (1.0 + pitch_offset)
		phase_a += TAU * sub_frequency / float(SAMPLE_RATE)
		phase_b += TAU * mid_frequency / float(SAMPLE_RATE)

		var sub_layer := sin(phase_a) * body_env * body_gain
		var mid_layer := sin(phase_b) * body_env * body_gain * 0.34
		var transient_layer := transient_state * transient_env * transient_gain
		var crack_layer := high_state * (transient_env * 0.55 + tail_env * 0.18) * crack_gain
		var rumble_layer := (low_state * 0.8 + sin(phase_a * 0.5) * 0.2) * tail_env * tail_gain

		var sample_value := sub_layer + mid_layer + transient_layer + crack_layer + rumble_layer
		# Soft saturation membulatkan puncak, kemudian normalisasi memberi headroom.
		samples[i] = tanh(sample_value * 1.25)

	return _create_wav_normalized(samples, TARGET_PEAK)


func _make_flakvierling_clip(variant_index: int) -> AudioStreamWAV:
	var duration := 0.30
	var count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("flakvierling_heavy_20mm_%d" % variant_index)
	var sub_phase := rng.randf_range(0.0, TAU)
	var metal_phase := rng.randf_range(0.0, TAU)
	var low_noise := 0.0
	var mid_noise := 0.0
	var tail_noise := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var sub_t := minf(t, 0.095)
		var sub_freq := lerpf(112.0, 48.0, clampf(sub_t / 0.095, 0.0, 1.0))
		sub_phase += TAU * sub_freq / float(SAMPLE_RATE)
		var sub_env := exp(-t * 17.0) * clampf(t * 180.0, 0.0, 1.0)
		var sub_layer := sin(sub_phase) * sub_env * 0.78
		var noise := rng.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, noise, 0.035)
		mid_noise = lerpf(mid_noise, noise, 0.24)
		var high_noise := noise - mid_noise
		var crack_env := exp(-t * 25.0) * clampf(t * 500.0, 0.0, 1.0)
		var roar_env := exp(-t * 8.0) * (1.0 - exp(-t * 90.0))
		var crack := (high_noise * 0.42 + (noise - low_noise) * 0.20) * crack_env
		var roar := (mid_noise * 0.55 + low_noise * 0.42) * roar_env * 0.72
		var metal_t := clampf((t - 0.015) / 0.030, 0.0, 1.0)
		var metal_freq := lerpf(3500.0, 1850.0, metal_t)
		metal_phase += TAU * metal_freq / float(SAMPLE_RATE)
		var metal_env := exp(-maxf(0.0, t - 0.015) * 72.0) * clampf((t - 0.012) * 250.0, 0.0, 1.0) * (1.0 if t < 0.075 else 0.0)
		var metallic := sin(metal_phase) * metal_env * 0.22
		tail_noise = lerpf(tail_noise, noise, 0.018)
		var tail_env := clampf((t - 0.075) / 0.035, 0.0, 1.0) * exp(-maxf(0.0, t - 0.075) * 9.0)
		var outdoor_tail := (tail_noise * 0.24 + sin(TAU * 142.0 * t + 0.4) * 0.13) * tail_env
		samples[i] = tanh((sub_layer + crack + roar + metallic + outdoor_tail) * 1.55)
	return _create_wav_normalized(samples, 0.82)


func _make_flak88_clip(variant_index: int) -> AudioStreamWAV:
	const SR: int = 32000
	var duration: float = 2.65
	var active_dur: float = 1.05
	var count: int = int(duration * float(SR))
	var active_count: int = int(active_dur * float(SR))
	var inv_sr: float = 1.0 / float(SR)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("flak88_heavy_v2_%d" % variant_index)
	var tone_scale: float = rng.randf_range(0.94, 1.06)
	var clack_delay: float = rng.randf_range(0.135, 0.165)

	# Koefisien filter 1-pole (dihitung sekali di luar loop agar loading cepat)
	var alpha_sub: float = 1.0 - exp(-TAU * 62.0 * inv_sr)
	var alpha_low: float = 1.0 - exp(-TAU * 185.0 * inv_sr)
	var alpha_mid: float = 1.0 - exp(-TAU * 680.0 * inv_sr)
	var alpha_hi: float = 1.0 - exp(-TAU * 2800.0 * inv_sr)
	var alpha_mod: float = 1.0 - exp(-TAU * 26.0 * inv_sr)

	# Koefisien peluruhan eksponensial per-sample (tanpa exp() berulang di loop)
	var decay_crack: float = exp(-58.0 * inv_sr)
	var decay_blast: float = exp(-13.5 * inv_sr)
	var decay_roar: float = exp(-5.2 * inv_sr)
	var decay_rumble: float = exp(-2.85 * inv_sr)
	var decay_sub: float = exp(-14.5 * inv_sr)

	var crack_env: float = 1.0
	var blast_env: float = 1.0
	var roar_env: float = 1.0
	var rumble_env: float = 1.0
	var sub_env: float = 1.0

	var lp_sub1: float = 0.0
	var lp_sub2: float = 0.0
	var lp_low: float = 0.0
	var lp_mid: float = 0.0
	var lp_hi: float = 0.0
	var lp_mod: float = 0.0
	var sub_phase: float = 0.0

	# Mode getaran baja sungsang inharmonic (bukan sine sweep kartun)
	var ring_f1: float = 463.0 * tone_scale
	var ring_f2: float = 811.0 * tone_scale
	var ring_f3: float = 1367.0 * tone_scale
	var ring_p1: float = rng.randf_range(0.0, TAU)
	var ring_p2: float = rng.randf_range(0.0, TAU)
	var ring_p3: float = rng.randf_range(0.0, TAU)
	var ring_d1: float = TAU * ring_f1 * inv_sr
	var ring_d2: float = TAU * ring_f2 * inv_sr
	var ring_d3: float = TAU * ring_f3 * inv_sr
	var ring_env: float = 1.0
	var decay_ring: float = exp(-68.0 * inv_sr)

	# Pass 1: Ledakan utama close-mic (crack + N-wave shock + roar + sub turbulen)
	var dry_buf := PackedFloat32Array()
	dry_buf.resize(active_count)
	var dry_fade_start: int = active_count - int(0.09 * float(SR))
	var dry_fade_inv: float = 1.0 / float(maxi(1, active_count - dry_fade_start))

	for i: int in range(active_count):
		var t: float = float(i) * inv_sr
		var n: float = rng.randf_range(-1.0, 1.0)

		lp_sub1 += (n - lp_sub1) * alpha_sub
		lp_sub2 += (lp_sub1 - lp_sub2) * alpha_sub
		lp_low += (n - lp_low) * alpha_low
		lp_mid += (n - lp_mid) * alpha_mid
		lp_hi += (n - lp_hi) * alpha_hi
		lp_mod += (n - lp_mod) * alpha_mod

		var n_sub: float = lp_sub2 * 11.5
		var n_low: float = lp_low * 4.2
		var n_mid: float = lp_mid * 2.4
		var n_crack: float = n - lp_hi
		var flicker: float = 0.68 + 0.65 * clampf(absf(lp_mod * 10.0), 0.0, 1.0)

		# 1. Tekanan kejut N-wave instan (naik tajam lalu rarefaction negatif singkat)
		var nwave: float = 0.0
		if t < 0.055:
			nwave = exp(-t * 72.0) * (1.0 - t * 88.0) * 0.95

		# 2. Hentakan sub-tekanan sangat singkat (< 180 ms) tercampur sub-noise
		var sub_punch: float = 0.0
		if t < 0.22:
			var sub_freq: float = lerpf(58.0, 29.0, clampf(t * 7.5, 0.0, 1.0)) * tone_scale
			sub_phase += TAU * sub_freq * inv_sr
			sub_punch = sin(sub_phase) * sub_env * 0.72

		# 3. Komponen ledakan berlapis
		var crack: float = (n_crack * 1.15 + n * 0.28) * crack_env
		var blast_body: float = (n_low * 0.85 + n_sub * 0.78) * blast_env
		var powder_roar: float = (n_mid * 0.52 + (n_mid - n_low * 0.55) * 0.45) * roar_env * flicker
		var deep_rumble: float = (n_sub * 0.62 + n_low * 0.34) * rumble_env

		# 4. Dering & hentak mekanis baja sungsang (sangat halus)
		var breech_fx: float = 0.0
		if t > 0.008 and t < 0.095:
			ring_p1 += ring_d1
			ring_p2 += ring_d2
			ring_p3 += ring_d3
			breech_fx += (sin(ring_p1) * 0.50 + sin(ring_p2) * 0.34 + sin(ring_p3) * 0.22) * ring_env * 0.09
			ring_env *= decay_ring
		var clack_t: float = t - clack_delay
		if clack_t > 0.0 and clack_t < 0.085:
			var clack_env: float = clampf(clack_t * 320.0, 0.0, 1.0) * exp(-clack_t * 58.0)
			breech_fx += (n_mid - n_low) * clack_env * 0.14

		var ramp_in: float = clampf(float(i) / 14.0, 0.0, 1.0)
		var sig: float = (nwave + crack + sub_punch + blast_body + powder_roar + deep_rumble + breech_fx) * ramp_in

		# Saturasi mikrofon dinamis: kasar & ganas saat blast awal, bersih di ekor
		var drive: float = 1.45 + 1.90 * blast_env
		var out_dry: float = tanh(sig * drive)

		if i >= dry_fade_start:
			out_dry *= clampf(float(active_count - i) * dry_fade_inv, 0.0, 1.0)
		dry_buf[i] = out_dry

		crack_env *= decay_crack
		blast_env *= decay_blast
		roar_env *= decay_roar
		rumble_env *= decay_rumble
		sub_env *= decay_sub

	# Pass 2: Gema medan terbuka 5-tap + guntur atmosferik yang makin gelap seiring jarak
	var tap_delays: Array[int] = [
		int(rng.randf_range(0.080, 0.105) * float(SR)),
		int(rng.randf_range(0.180, 0.225) * float(SR)),
		int(rng.randf_range(0.325, 0.385) * float(SR)),
		int(rng.randf_range(0.545, 0.630) * float(SR)),
		int(rng.randf_range(0.860, 0.990) * float(SR))
	]
	var tap_gains: Array[float] = [0.38, 0.31, 0.27, 0.21, 0.15]

	var alpha_echo_hi: float = 1.0 - exp(-TAU * 1150.0 * inv_sr)
	var alpha_echo_lo: float = 1.0 - exp(-TAU * 150.0 * inv_sr)
	var alpha_swell: float = 1.0 - exp(-TAU * 7.0 * inv_sr)
	var decay_tail_air: float = exp(-1.45 * inv_sr)

	var echo_lp: float = 0.0
	var tail_sub1: float = 0.0
	var tail_sub2: float = 0.0
	var tail_low: float = 0.0
	var tail_swell: float = 0.0
	var tail_air_env: float = 1.0

	var dc_prev_x: float = 0.0
	var dc_prev_y: float = 0.0

	var samples := PackedFloat32Array()
	samples.resize(count)
	var peak: float = 0.0
	var end_fade_start: int = count - int(0.24 * float(SR))
	var end_fade_inv: float = 1.0 / float(maxi(1, count - end_fade_start))

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var dry_sample: float = dry_buf[i] if i < active_count else 0.0

		var echo_sum: float = 0.0
		for k: int in range(5):
			var idx: int = i - tap_delays[k]
			if idx >= 0 and idx < active_count:
				echo_sum += dry_buf[idx] * tap_gains[k]

		# Guntur turbulen jauh (tanpa sine wave) agar ekor bergulung halus
		var tn: float = rng.randf_range(-1.0, 1.0)
		tail_sub1 += (tn - tail_sub1) * alpha_sub
		tail_sub2 += (tail_sub1 - tail_sub2) * alpha_sub
		tail_low += (tn - tail_low) * alpha_low
		tail_swell += (tn - tail_swell) * alpha_swell

		var tail_in: float = clampf((t - 0.08) / 0.14, 0.0, 1.0)
		var swell_mod: float = 0.62 + 0.72 * clampf(absf(tail_swell * 18.0), 0.0, 1.0)
		var diffuse_thunder: float = (tail_sub2 * 10.5 * 0.58 + tail_low * 3.8 * 0.42) * tail_in * tail_air_env * swell_mod * 0.34
		if t >= 0.16:
			tail_air_env *= decay_tail_air

		# Menurunkan cutoff gema bertahap (simulasi redaman udara jarak jauh)
		var alpha_echo: float = lerpf(alpha_echo_hi, alpha_echo_lo, clampf(t / 1.45, 0.0, 1.0))
		echo_lp += ((echo_sum + diffuse_thunder) - echo_lp) * alpha_echo

		var mixed: float = dry_sample + echo_lp * 1.28

		# DC blocker (~23 Hz) agar sub-bass bersih tanpa menggeser headroom
		var dc_y: float = mixed - dc_prev_x + 0.9955 * dc_prev_y
		dc_prev_x = mixed
		dc_prev_y = dc_y

		if i >= end_fade_start:
			dc_y *= clampf(float(count - i) * end_fade_inv, 0.0, 1.0)

		samples[i] = dc_y
		var abs_v: float = absf(dc_y)
		if abs_v > peak:
			peak = abs_v

	# Normalisasi ke peak 0.94 lalu encode 16-bit PCM 32 kHz
	var norm_gain: float = 0.94 / maxf(peak, 0.00001)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		var v: float = clampf(samples[i] * norm_gain, -0.98, 0.98)
		data.encode_s16(i * 2, int(round(v * 32767.0)))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.data = data
	return wav

func _get_sound_spec(sound_id: String) -> Dictionary:
	var specs: Dictionary = {
		"lmg": {"duration": 0.19, "low": 112.0, "mid": 760.0, "transient": 0.42, "body": 0.58, "crack": 0.30, "tail": 0.16, "decay": 5.8, "transient_decay": 42.0, "tail_curve": 1.8},
		"minigun": {"duration": 0.085, "low": 92.0, "mid": 510.0, "transient": 0.32, "body": 0.46, "crack": 0.22, "tail": 0.08, "decay": 8.5, "transient_decay": 65.0, "tail_curve": 2.8},
		"cannon": {"duration": 0.82, "low": 48.0, "mid": 190.0, "transient": 0.72, "body": 0.82, "crack": 0.38, "tail": 0.48, "decay": 2.3, "transient_decay": 24.0, "tail_curve": 1.25},
		"missile": {"duration": 0.92, "low": 68.0, "mid": 340.0, "transient": 0.25, "body": 0.42, "crack": 0.26, "tail": 0.42, "decay": 2.6, "transient_decay": 12.0, "tail_curve": 1.15},
		"mortar": {"duration": 0.64, "low": 58.0, "mid": 270.0, "transient": 0.62, "body": 0.68, "crack": 0.27, "tail": 0.30, "decay": 3.1, "transient_decay": 26.0, "tail_curve": 1.5},
		"airstrike": {"duration": 1.35, "low": 42.0, "mid": 150.0, "transient": 0.24, "body": 0.38, "crack": 0.18, "tail": 0.55, "decay": 1.6, "transient_decay": 7.0, "tail_curve": 0.9},
		"autocannon": {"duration": 0.48, "low": 62.0, "mid": 310.0, "transient": 0.82, "body": 0.72, "crack": 0.62, "tail": 0.24, "decay": 3.8, "transient_decay": 34.0, "tail_curve": 1.7},
		"flakvierling": {"duration": 0.36, "low": 74.0, "mid": 390.0, "transient": 0.86, "body": 0.70, "crack": 0.68, "tail": 0.18, "decay": 4.8, "transient_decay": 42.0, "tail_curve": 1.9},
		"explosion": {"duration": 1.18, "low": 38.0, "mid": 130.0, "transient": 0.58, "body": 0.82, "crack": 0.42, "tail": 0.72, "decay": 1.7, "transient_decay": 18.0, "tail_curve": 0.85},
		"enemy_fire": {"duration": 0.15, "low": 145.0, "mid": 880.0, "transient": 0.36, "body": 0.42, "crack": 0.25, "tail": 0.10, "decay": 6.8, "transient_decay": 48.0, "tail_curve": 2.2},
		"bunker_hit": {"duration": 0.48, "low": 72.0, "mid": 520.0, "transient": 0.62, "body": 0.48, "crack": 0.48, "tail": 0.38, "decay": 3.0, "transient_decay": 30.0, "tail_curve": 1.25},
		"empty": {"duration": 0.13, "low": 210.0, "mid": 1250.0, "transient": 0.34, "body": 0.10, "crack": 0.48, "tail": 0.02, "decay": 8.0, "transient_decay": 70.0, "tail_curve": 3.0},
		"switch": {"duration": 0.22, "low": 160.0, "mid": 920.0, "transient": 0.30, "body": 0.18, "crack": 0.42, "tail": 0.08, "decay": 6.0, "transient_decay": 36.0, "tail_curve": 2.4},
		"jet_flyby": {"duration": 1.65, "low": 52.0, "mid": 240.0, "transient": 0.12, "body": 0.32, "crack": 0.10, "tail": 0.58, "decay": 1.15, "transient_decay": 5.0, "tail_curve": 0.75}
	}
	var spec: Dictionary = specs.get(sound_id, specs["lmg"]).duplicate()
	# Variasi tiap take kecil pada frekuensi/durasi, tanpa mengubah karakter senjata.
	return spec


func _make_motor_loop() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(SAMPLE_RATE)
	for i in range(SAMPLE_RATE):
		var t := float(i) / float(SAMPLE_RATE)
		var fundamental := sin(TAU * 46.0 * t)
		var harmonic := sin(TAU * 92.0 * t + 0.18) * 0.28
		var whine := sin(TAU * 184.0 * t + 0.42) * 0.12
		var pulse := 0.78 + 0.22 * sin(TAU * 2.0 * t)
		samples[i] = (fundamental * 0.48 + harmonic + whine) * pulse
	return _create_wav_normalized(samples, 0.58, true)


func _create_wav_normalized(samples: PackedFloat32Array, target_peak: float, keep_loop: bool = false) -> AudioStreamWAV:
	var peak := 0.0
	for value in samples:
		peak = maxf(peak, absf(value))
	var scale := target_peak / peak if peak > 0.00001 else 1.0
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var value := clampf(samples[i] * scale, -0.96, 0.96)
		data.encode_s16(i * 2, int(round(value * 32767.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	if keep_loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _create_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	return _create_wav_normalized(samples, 0.72)


func _make_switch_click() -> AudioStreamWAV:
	const DURATION: float = 0.14
	var sample_count := int(DURATION * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	for i in range(sample_count):
		var t := float(i) / float(SAMPLE_RATE)
		var attack := clampf(t * 900.0, 0.0, 1.0)
		var envelope := attack * exp(-t * 42.0)
		var low_click := sin(TAU * 620.0 * t) * 0.62
		var high_tick := sin(TAU * 1480.0 * t) * 0.18 * exp(-t * 58.0)
		samples[i] = (low_click + high_tick) * envelope
	return _create_wav_normalized(samples, 0.24)


func _make_beep(duration: float, frequency: float, volume: float) -> AudioStreamWAV:
	var count := maxi(16, int(duration * SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(count - 1)
		var envelope := minf(1.0, t * 24.0) * pow(maxf(0.0, 1.0 - t), 1.7)
		samples[i] = sin(TAU * frequency * t) * envelope * volume
	return _create_wav_normalized(samples, 0.55)


func _make_chime(duration: float, frequency_a: float, frequency_b: float, volume: float) -> AudioStreamWAV:
	var count := maxi(16, int(duration * SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(count - 1)
		var frequency := frequency_a if t < 0.45 else frequency_b
		var envelope := minf(1.0, t * 20.0) * pow(maxf(0.0, 1.0 - t), 1.5)
		samples[i] = sin(TAU * frequency * t) * envelope * volume
	return _create_wav_normalized(samples, 0.52)
