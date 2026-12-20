extends Node

# ==============================================================================
# 8.8 CM FLAK 36 — AUDIO CONTROLLER (PURE WAV POOL + MASTER LIMITER)
# ==============================================================================

const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")

static var _bonus_fire_stream: AudioStream = null
static var _bonus_fire_stream_checked: bool = false

var _sfx: Node = null
var _fire_audio_pool: Array[AudioStreamPlayer] = []
var _fire_audio_cursor: int = 0

func setup(sfx_ref: Node) -> void:
	_sfx = sfx_ref
	if not _bonus_fire_stream_checked:
		_bonus_fire_stream_checked = true
		for p: String in Flak88Config.BONUS_FIRE_SFX_PATHS:
			if ResourceLoader.exists(p):
				_bonus_fire_stream = load(p) as AudioStream
				if _bonus_fire_stream != null:
					print("[Flak88 Audio] BERHASIL load WAV murni: ", p)
					break
		if _bonus_fire_stream == null:
			push_warning("[Flak88 Audio] GAGAL! File WAV tidak ditemukan di: " + str(Flak88Config.BONUS_FIRE_SFX_PATHS))

	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx != -1 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var master_lim := AudioEffectLimiter.new()
		master_lim.ceiling_db = -0.3
		master_lim.threshold_db = -0.5
		AudioServer.add_bus_effect(master_idx, master_lim)

	if not _fire_audio_pool.is_empty():
		return
	for i in range(3):
		var ap := AudioStreamPlayer.new()
		ap.name = "Flak88HeavyFireSFX_%d" % i
		ap.volume_db = Flak88Config.BONUS_FIRE_SFX_DB
		ap.bus = "Master"
		add_child(ap)
		_fire_audio_pool.append(ap)

func play_fire() -> void:
	if _bonus_fire_stream != null and not _fire_audio_pool.is_empty():
		var ap: AudioStreamPlayer = _fire_audio_pool[_fire_audio_cursor % _fire_audio_pool.size()]
		_fire_audio_cursor += 1
		if is_instance_valid(ap):
			ap.stream = _bonus_fire_stream
			ap.pitch_scale = 1.0
			ap.volume_db = Flak88Config.BONUS_FIRE_SFX_DB
			ap.play()
			return
	if is_instance_valid(_sfx) and _sfx.has_method("play"):
		_sfx.call("play", "flak88", -1.0, 0.012)
