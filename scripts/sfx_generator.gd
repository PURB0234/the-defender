extends Node

# ==============================================================================
# SFX GENERATOR — RUNTIME AUDIO PLAYBACK FACADE, VOICE POOL & ENVELOPE MIXER
# Sub-sistem terpisah di res://scripts/audio/:
#   - sfx_synth_bank.gd      : Sintesis prosedural WAV (Flakvierling, Flak88, dll.)
#   - sfx_library_builder.gd : Loader aset audio, loop helikopter & generator WAV
#   - sfx_loop_deck.gd       : Dual-deck crossfade loop untuk senjata otomatis
# ==============================================================================

const SfxLibraryBuilder = preload("res://scripts/audio/sfx_library_builder.gd")
const SfxLoopDeck = preload("res://scripts/audio/sfx_loop_deck.gd")

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12
const AUDIO_DIR: String = "res://assets/audio/"
const TARGET_PEAK: float = 0.88

const ONE_SHOT_VOICES_PER_WEAPON: int = 3
const MIN_RETRIGGER_MS: int = 45
const ONE_SHOT_START_OFFSET: Dictionary = {"cannon": 0.08}

# Batas durasi maksimum tiap suara senjata one-shot (detik) dengan fade-out halus.
# Mencegah rekaman MP3 panjang (mis. missile.mp3 22.9 dtk, cannon.mp3 5.4 dtk)
# memblokir tembakan berikutnya atau terus berbunyi terlalu lama setelah satu tembakan.
const MAX_ONE_SHOT_DURATION: Dictionary = {
	"flakvierling": 0.38,
	"flak88": 2.65,
	"cannon": 1.55,
	"missile": 1.85,
	"autocannon": 0.72,
}
const ONE_SHOT_FADE_SEC: float = 0.24

# Gain staging sengaja konservatif. AudioStreamPlayer tidak pernah didorong di atas 0 dB.
const SOUND_GAIN_DB: Dictionary = {
	"cannon": -3.5,
	"missile": -4.0,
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
	"combo": -8.0,
	"ricochet": -2.5,
	"breech_reload": -3.5,
	"ammo_rack": -1.0
}

# Pitch jitter maksimum per kategori; tetap kecil agar identitas senjata konsisten.
const DEFAULT_PITCH_VARIATION: Dictionary = {
	"cannon": 0.018,
	"missile": 0.025,
	"autocannon": 0.025,
	"flakvierling": 0.05,
	"flak88": 0.012,
	"explosion": 0.035,
	"enemy_fire": 0.025,
	"bunker_hit": 0.025,
	"empty": 0.012,
	"switch": 0.018,
	"ricochet": 0.08,
	"breech_reload": 0.03,
	"ammo_rack": 0.04
}

var _variants: Dictionary = {}
var _last_variant_idx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_active_sounds: Dictionary = {}
var _pool_index: int = 0
var _weapon_one_shot_pools: Dictionary = {}
var _weapon_one_shot_cursor: Dictionary = {}
var _one_shot_envelopes: Array[Dictionary] = []
var _last_play_time_ms: Dictionary = {}
var _loop_deck: SfxLoopDeck = SfxLoopDeck.new()

static func get_helicopter_loop_stream() -> AudioStream:
	return SfxLibraryBuilder.get_helicopter_loop_stream()

func play_3d(parent: Node, sound_name: String, world_position: Vector3, volume_db: float = -15.0, pitch_jitter: float = 0.04, reusable_player: AudioStreamPlayer3D = null) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D) or not _variants.has(sound_name):
		return
	var streams: Array = _variants[sound_name]
	if streams.is_empty():
		return
	var player: AudioStreamPlayer3D = reusable_player
	var owns_player: bool = not is_instance_valid(player)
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
	for _i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.volume_db = -8.0
		player.max_polyphony = 1
		player.bus = "CombatSFX"
		add_child(player)
		_pool.append(player)

	for sound_id: String in ["cannon", "missile", "autocannon", "flakvierling", "flak88"]:
		var voices: Array[AudioStreamPlayer] = []
		var voice_count: int = 4 if sound_id == "flakvierling" else ONE_SHOT_VOICES_PER_WEAPON
		for _v in range(voice_count):
			var one_shot_player := AudioStreamPlayer.new()
			one_shot_player.volume_db = -8.0
			one_shot_player.max_polyphony = 1
			one_shot_player.bus = "CombatSFX"
			add_child(one_shot_player)
			voices.append(one_shot_player)
		_weapon_one_shot_pools[sound_id] = voices
		_weapon_one_shot_cursor[sound_id] = 0

	var legacy_loops: Array[String] = []
	_loop_deck.setup(self, legacy_loops)

	_variants = SfxLibraryBuilder.build_all_sounds()
	for automatic_id: String in legacy_loops:
		var automatic_variants: Array = _variants.get(automatic_id, [])
		if not automatic_variants.is_empty():
			_loop_deck.register_stream(automatic_id, SfxLibraryBuilder.make_one_shot_stream(automatic_variants[0] as AudioStream))

func _process(delta: float) -> void:
	_loop_deck.step(delta)
	for i in range(_one_shot_envelopes.size() - 1, -1, -1):
		var env: Dictionary = _one_shot_envelopes[i]
		var player: AudioStreamPlayer = env.get("player") as AudioStreamPlayer
		if not is_instance_valid(player) or not player.playing:
			_one_shot_envelopes.remove_at(i)
			continue
		var remaining: float = float(env["remaining"]) - delta
		env["remaining"] = remaining
		var fade_sec: float = float(env["fade_sec"])
		if remaining <= 0.0:
			player.stop()
			_one_shot_envelopes.remove_at(i)
		elif remaining < fade_sec and fade_sec > 0.001:
			player.volume_db = lerpf(-36.0, float(env["base_db"]), clampf(remaining / fade_sec, 0.0, 1.0))

func _ensure_sfx_bus() -> void:
	var bus_index: int = AudioServer.get_bus_index("CombatSFX")
	if bus_index < 0:
		bus_index = AudioServer.bus_count
		AudioServer.add_bus(bus_index)
		AudioServer.set_bus_name(bus_index, "CombatSFX")
		AudioServer.set_bus_send(bus_index, "Master")

	var has_limiter: bool = false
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
	var max_dur: float = float(MAX_ONE_SHOT_DURATION[sound_name])
	_one_shot_envelopes.append({
		"player": player,
		"remaining": max_dur,
		"fade_sec": minf(ONE_SHOT_FADE_SEC, max_dur * 0.3),
		"base_db": base_db
	})

func play(sound_name: String, volume_db: float = -6.0, pitch_jitter: float = 0.05) -> void:
	if _loop_deck.has_deck(sound_name):
		return
	if not _variants.has(sound_name):
		return
	var streams: Array = _variants[sound_name]
	if streams.is_empty():
		return

	var now_ms: int = Time.get_ticks_msec()
	var last_ms: int = int(_last_play_time_ms.get(sound_name, -9999))
	if _weapon_one_shot_pools.has(sound_name):
		if now_ms - last_ms < MIN_RETRIGGER_MS:
			return
	_last_play_time_ms[sound_name] = now_ms

	var variant_index: int = 0
	if streams.size() > 1:
		var last_index: int = int(_last_variant_idx.get(sound_name, -1))
		variant_index = randi_range(0, streams.size() - 1)
		if variant_index == last_index:
			variant_index = (variant_index + randi_range(1, streams.size() - 1)) % streams.size()
		_last_variant_idx[sound_name] = variant_index

	var player: AudioStreamPlayer = null
	var is_weapon_one_shot: bool = _weapon_one_shot_pools.has(sound_name)
	if is_weapon_one_shot:
		var voices: Array = _weapon_one_shot_pools[sound_name]
		for voice in voices:
			var candidate: AudioStreamPlayer = voice as AudioStreamPlayer
			if is_instance_valid(candidate) and not candidate.playing:
				player = candidate
				break
		if player == null:
			var cursor: int = int(_weapon_one_shot_cursor.get(sound_name, 0)) % voices.size()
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

	var gain_trim: float = float(SOUND_GAIN_DB.get(sound_name, -4.0))
	var random_gain: float = randf_range(-0.55, 0.40)
	var final_db: float = clampf(volume_db + gain_trim + random_gain, -36.0, 0.0)
	player.volume_db = final_db

	var category_jitter: float = float(DEFAULT_PITCH_VARIATION.get(sound_name, 0.02))
	var allowed_jitter: float = minf(absf(pitch_jitter), category_jitter)
	player.pitch_scale = randf_range(1.0 - allowed_jitter, 1.0 + allowed_jitter)
	var start_offset: float = float(ONE_SHOT_START_OFFSET.get(sound_name, 0.0))
	if start_offset > 0.0 and player.stream.get_length() > start_offset + 0.35:
		player.play(start_offset)
	else:
		player.play(0.0)
	if is_weapon_one_shot:
		_register_one_shot_envelope(player, sound_name, final_db)

func set_weapon_fire_loop(sound_name: String, active: bool, immediate_stop: bool = false) -> void:
	_loop_deck.set_fire_loop(sound_name, active, SOUND_GAIN_DB, DEFAULT_PITCH_VARIATION, immediate_stop)

func stop_weapon_audio() -> void:
	_one_shot_envelopes.clear()
	for player in _pool:
		if not is_instance_valid(player):
			continue
		var pooled_sound: String = str(_pool_active_sounds.get(player.get_instance_id(), ""))
		if pooled_sound in ["switch", "empty", "lock_beep"]:
			player.stop()
			_pool_active_sounds.erase(player.get_instance_id())
	for ai_audio in get_tree().get_nodes_in_group("ai_gunner_audio"):
		if is_instance_valid(ai_audio) and ai_audio is AudioStreamPlayer3D:
			(ai_audio as AudioStreamPlayer3D).stop()
	_loop_deck.stop_all()
	for voices_variant in _weapon_one_shot_pools.values():
		for player_variant in voices_variant:
			var player: AudioStreamPlayer = player_variant as AudioStreamPlayer
			if is_instance_valid(player) and player.playing:
				player.stop()

func generate_audio_assets(force_overwrite: bool = false) -> Dictionary:
	return SfxLibraryBuilder.generate_audio_assets(AUDIO_DIR, force_overwrite)
