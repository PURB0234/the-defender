extends RefCounted

# ==============================================================================
# AUDIO — SOUND LIBRARY LOADER, HELICOPTER ROTOR LOOP & WAV ASSET GENERATOR
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const SfxSynthBank = preload("res://scripts/audio/sfx_synth_bank.gd")

const SAMPLE_RATE: int = 22050
const AUDIO_DIR: String = "res://assets/audio/"
const EXTERNAL_AUDIO_STEMS: Array[String] = ["cannon", "missile"]

static var _helicopter_loop_stream: AudioStream = null

static func get_helicopter_loop_stream() -> AudioStream:
	if _helicopter_loop_stream != null:
		return _helicopter_loop_stream

	# Prefer an authored recording when one is present.
	for external_path in ["res://assets/audio/heli_loop.ogg", "res://assets/audio/heli_loop.wav"]:
		if ResourceLoader.exists(external_path):
			var external_stream: AudioStream = load(external_path) as AudioStream
			if external_stream is AudioStreamWAV:
				var wav_loop: AudioStreamWAV = (external_stream as AudioStreamWAV).duplicate() as AudioStreamWAV
				wav_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav_loop.loop_begin = 0
				var channel_count: int = 2 if wav_loop.stereo else 1
				wav_loop.loop_end = int(wav_loop.data.size() / (2 * channel_count))
				_helicopter_loop_stream = wav_loop
				return _helicopter_loop_stream
			elif external_stream is AudioStreamOggVorbis:
				var ogg_loop: AudioStreamOggVorbis = (external_stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
				ogg_loop.loop = true
				_helicopter_loop_stream = ogg_loop
				return _helicopter_loop_stream

	const LOOP_COUNT: int = 44100
	const BLADE_FREQUENCY: float = 12.0
	const FILTER_PASSES: int = 5
	var samples := PackedFloat32Array()
	samples.resize(LOOP_COUNT)

	var low_160: float = 0.0
	var low_380: float = 0.0
	var low_280: float = 0.0
	var low_750: float = 0.0
	var low_1100: float = 0.0
	var low_2200: float = 0.0
	var alpha_160: float = 1.0 - exp(-TAU * 160.0 / float(SAMPLE_RATE))
	var alpha_380: float = 1.0 - exp(-TAU * 380.0 / float(SAMPLE_RATE))
	var alpha_280: float = 1.0 - exp(-TAU * 280.0 / float(SAMPLE_RATE))
	var alpha_750: float = 1.0 - exp(-TAU * 750.0 / float(SAMPLE_RATE))
	var alpha_1100: float = 1.0 - exp(-TAU * 1100.0 / float(SAMPLE_RATE))
	var alpha_2200: float = 1.0 - exp(-TAU * 2200.0 / float(SAMPLE_RATE))

	for pass_index in range(FILTER_PASSES):
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x48454C49
		for i in range(LOOP_COUNT):
			var t: float = float(i) / float(SAMPLE_RATE)
			var noise: float = rng.randf_range(-1.0, 1.0)
			low_160 += (noise - low_160) * alpha_160
			low_380 += (noise - low_380) * alpha_380
			low_280 += (noise - low_280) * alpha_280
			low_750 += (noise - low_750) * alpha_750
			low_1100 += (noise - low_1100) * alpha_1100
			low_2200 += (noise - low_2200) * alpha_2200

			var blade_phase: float = fposmod(t * BLADE_FREQUENCY, 1.0)
			var blade_envelope: float = 0.0
			if blade_phase < 0.13:
				blade_envelope = 1.0 - exp(-blade_phase * 42.0)
			else:
				blade_envelope = exp(-7.2 * (blade_phase - 0.13))
			blade_envelope = clampf(blade_envelope, 0.0, 1.0)

			var hit_time: float = blade_phase / BLADE_FREQUENCY
			var sub_time: float = minf(hit_time, 0.0108)
			var sub_cycles: float = 52.0 * sub_time - (4.0 / 0.0108) * sub_time * sub_time
			var sub_thump: float = sin(TAU * sub_cycles) * 0.30
			var bvi_band: float = (low_380 - low_160) * 1.25
			var bvi_layer: float = (bvi_band * 0.62 + sub_thump) * blade_envelope

			var downwash_band: float = low_750 - low_280
			var downwash_mod: float = 0.78 + 0.22 * (0.5 + 0.5 * sin(TAU * 48.0 * t))
			var downwash_layer: float = downwash_band * 0.14 * downwash_mod
			var turbine_air_band: float = low_2200 - low_1100
			var turbine_layer: float = turbine_air_band * 0.06
			var combined: float = tanh((bvi_layer + downwash_layer + turbine_layer) * 1.4)
			if pass_index == FILTER_PASSES - 1:
				samples[i] = combined

	var peak: float = 0.0
	for sample in samples:
		peak = maxf(peak, absf(sample))
	var data := PackedByteArray()
	data.resize(LOOP_COUNT * 2)
	var gain: float = 0.85 / maxf(peak, 0.00001)
	for i in range(LOOP_COUNT):
		data.encode_s16(i * 2, int(round(clampf(samples[i] * gain, -0.96, 0.96) * 32767.0)))

	var generated_loop := AudioStreamWAV.new()
	generated_loop.format = AudioStreamWAV.FORMAT_16_BITS
	generated_loop.mix_rate = SAMPLE_RATE
	generated_loop.stereo = false
	generated_loop.data = data
	generated_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	generated_loop.loop_begin = 0
	generated_loop.loop_end = LOOP_COUNT
	_helicopter_loop_stream = generated_loop
	return _helicopter_loop_stream

static func audio_file_stems() -> Dictionary:
	return {
		"cannon": ["cannon", "cannon_01", "cannon_02"],
		"missile": ["missile", "missile_01", "missile_02"],
		"autocannon": ["autocannon_01", "autocannon_02"],
		"explosion": ["explosion_01", "explosion_02"],
		"enemy_fire": ["enemy_fire_01", "enemy_fire_02"],
		"bunker_hit": ["bunker_hit_01", "bunker_hit_02"],
		"empty": ["empty"],
		"switch": ["switch"],
		"jet_flyby": ["jet_flyby"]
	}

static func make_one_shot_stream(source: AudioStream) -> AudioStream:
	var one_shot: AudioStream = source.duplicate() as AudioStream
	if one_shot is AudioStreamMP3:
		(one_shot as AudioStreamMP3).loop = false
	elif one_shot is AudioStreamWAV:
		(one_shot as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif one_shot is AudioStreamOggVorbis:
		(one_shot as AudioStreamOggVorbis).loop = false
	return one_shot

static func get_wav_frame_count(wav: AudioStreamWAV) -> int:
	var bytes_per_sample: int = 0
	match wav.format:
		AudioStreamWAV.FORMAT_8_BITS:
			bytes_per_sample = 1
		AudioStreamWAV.FORMAT_16_BITS:
			bytes_per_sample = 2
		AudioStreamWAV.FORMAT_IMA_ADPCM:
			return 0
		_:
			return 0
	var channel_count: int = 2 if wav.stereo else 1
	return maxi(1, int(wav.data.size() / (bytes_per_sample * channel_count)))

static func make_loop_stream(source: AudioStream) -> AudioStream:
	var loop_stream: AudioStream = source.duplicate() as AudioStream
	if loop_stream is AudioStreamMP3:
		(loop_stream as AudioStreamMP3).loop = true
	elif loop_stream is AudioStreamOggVorbis:
		(loop_stream as AudioStreamOggVorbis).loop = true
	elif loop_stream is AudioStreamWAV:
		var wav: AudioStreamWAV = loop_stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = get_wav_frame_count(wav)
	return loop_stream

static func build_all_sounds() -> Dictionary:
	var variants: Dictionary = {}
	var fallback_ids: Array[String] = [
		"cannon", "missile",
		"autocannon", "flakvierling", "flak88", "explosion", "enemy_fire", "bunker_hit",
		"empty", "switch", "jet_flyby"
	]
	var file_stems: Dictionary = audio_file_stems()
	for sound_id: String in fallback_ids:
		var loaded: Array[AudioStream] = []
		var stems: Array = file_stems.get(sound_id, [])
		for stem in stems:
			var stream: AudioStream = AssetLoader.load_audio(str(stem))
			if stream != null:
				loaded.append(make_one_shot_stream(stream) if sound_id in ["cannon", "missile", "autocannon", "flakvierling"] else stream)
				if str(stem) in EXTERNAL_AUDIO_STEMS:
					break
		if loaded.is_empty():
			var single: AudioStream = AssetLoader.load_audio(sound_id)
			if single != null:
				loaded.append(make_one_shot_stream(single) if sound_id in ["cannon", "missile", "autocannon", "flakvierling"] else single)
		if loaded.is_empty():
			loaded.append(make_one_shot_stream(SfxSynthBank.synthesize_clip(sound_id, 0)) if sound_id in ["cannon", "missile", "flakvierling"] else SfxSynthBank.synthesize_clip(sound_id, 0))
			if sound_id in ["cannon", "missile", "autocannon", "flakvierling", "explosion", "enemy_fire", "bunker_hit"]:
				loaded.append(SfxSynthBank.synthesize_clip(sound_id, 1))
		variants[sound_id] = loaded

	variants["flakvierling"] = [
		SfxSynthBank.make_flakvierling_clip(0),
		SfxSynthBank.make_flakvierling_clip(1)
	]
	variants["flak88"] = [
		SfxSynthBank.make_flak88_clip(0),
		SfxSynthBank.make_flak88_clip(1),
		SfxSynthBank.make_flak88_clip(2)
	]
	variants["ricochet"] = [
		SfxSynthBank.make_ricochet_clip(0),
		SfxSynthBank.make_ricochet_clip(1)
	]
	variants["breech_reload"] = [
		SfxSynthBank.make_breech_reload_clip()
	]
	variants["ammo_rack"] = [
		SfxSynthBank.make_ammo_rack_clip()
	]

	for utility_id: String in ["hit", "kill", "wave", "airdrop", "lock_beep", "combo"]:
		var stream: AudioStream = AssetLoader.load_audio(utility_id)
		if stream != null:
			variants[utility_id] = [stream]
		else:
			match utility_id:
				"airdrop":
					variants[utility_id] = [SfxSynthBank.make_chime(0.38, 620.0, 930.0, 0.34)]
				"combo":
					variants[utility_id] = [SfxSynthBank.make_chime(0.22, 740.0, 1120.0, 0.30)]
				"lock_beep":
					variants[utility_id] = [SfxSynthBank.make_beep(0.06, 1780.0, 0.24)]
				"hit":
					variants[utility_id] = [SfxSynthBank.make_beep(0.045, 1400.0, 0.25)]
				"kill":
					variants[utility_id] = [SfxSynthBank.make_beep(0.09, 920.0, 0.30)]
				_:
					variants[utility_id] = [SfxSynthBank.make_beep(0.32, 660.0, 0.28)]

	variants["switch"] = [SfxSynthBank.make_switch_click()]
	return variants

static func generate_audio_assets(audio_dir: String = AUDIO_DIR, force_overwrite: bool = false) -> Dictionary:
	var directory_path: String = ProjectSettings.globalize_path(audio_dir)
	var make_dir_error: Error = DirAccess.make_dir_recursive_absolute(directory_path)
	if make_dir_error != OK:
		push_error("Tidak bisa membuat folder audio: %s (error %d)" % [directory_path, make_dir_error])
		return {"written": 0, "skipped": 0, "errors": 1}

	var written: int = 0
	var skipped: int = 0
	var errors: int = 0
	var file_map: Dictionary = audio_file_stems()
	for sound_id in file_map.keys():
		var stems: Array = file_map[sound_id]
		for variant_index in range(stems.size()):
			var stem: String = str(stems[variant_index])
			var output_path: String = audio_dir + stem + ".wav"
			var source_mp3_path: String = audio_dir + stem + ".mp3"
			if ResourceLoader.exists(source_mp3_path):
				skipped += 1
				continue
			if FileAccess.file_exists(output_path) and not force_overwrite:
				skipped += 1
				continue
			var wav: AudioStreamWAV = SfxSynthBank.synthesize_clip(str(sound_id), variant_index)
			var save_error: Error = wav.save_to_wav(ProjectSettings.globalize_path(output_path))
			if save_error == OK:
				written += 1
			else:
				errors += 1
				push_error("Gagal menulis %s (error %d)" % [output_path, save_error])

	return {"written": written, "skipped": skipped, "errors": errors}
