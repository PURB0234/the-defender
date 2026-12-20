extends RefCounted

# ==============================================================================
# AUDIO — PROCEDURAL WAV SYNTHESIS BANK (FLAK 38, FLAK 88, DUAL AA, ENEMY, UI)
# ==============================================================================

const SAMPLE_RATE: int = 22050
const TARGET_PEAK: float = 0.88

static func synthesize_clip(sound_id: String, variant_index: int) -> AudioStreamWAV:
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
		samples[i] = tanh(sample_value * 1.25)

	return _create_wav_normalized(samples, TARGET_PEAK)


static func make_flakvierling_clip(variant_index: int) -> AudioStreamWAV:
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


static func make_flak88_clip(variant_index: int) -> AudioStreamWAV:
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

	var alpha_sub: float = 1.0 - exp(-TAU * 62.0 * inv_sr)
	var alpha_low: float = 1.0 - exp(-TAU * 185.0 * inv_sr)
	var alpha_mid: float = 1.0 - exp(-TAU * 680.0 * inv_sr)
	var alpha_hi: float = 1.0 - exp(-TAU * 2800.0 * inv_sr)
	var alpha_mod: float = 1.0 - exp(-TAU * 26.0 * inv_sr)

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

		var nwave: float = 0.0
		if t < 0.055:
			nwave = exp(-t * 72.0) * (1.0 - t * 88.0) * 0.95

		var sub_punch: float = 0.0
		if t < 0.22:
			var sub_freq: float = lerpf(58.0, 29.0, clampf(t * 7.5, 0.0, 1.0)) * tone_scale
			sub_phase += TAU * sub_freq * inv_sr
			sub_punch = sin(sub_phase) * sub_env * 0.72

		var crack: float = (n_crack * 1.15 + n * 0.28) * crack_env
		var blast_body: float = (n_low * 0.85 + n_sub * 0.78) * blast_env
		var powder_roar: float = (n_mid * 0.52 + (n_mid - n_low * 0.55) * 0.45) * roar_env * flicker
		var deep_rumble: float = (n_sub * 0.62 + n_low * 0.34) * rumble_env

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

		var alpha_echo: float = lerpf(alpha_echo_hi, alpha_echo_lo, clampf(t / 1.45, 0.0, 1.0))
		echo_lp += ((echo_sum + diffuse_thunder) - echo_lp) * alpha_echo

		var mixed: float = dry_sample + echo_lp * 1.28

		var dc_y: float = mixed - dc_prev_x + 0.9955 * dc_prev_y
		dc_prev_x = mixed
		dc_prev_y = dc_y

		if i >= end_fade_start:
			dc_y *= clampf(float(count - i) * end_fade_inv, 0.0, 1.0)

		samples[i] = dc_y
		var abs_v: float = absf(dc_y)
		if abs_v > peak:
			peak = abs_v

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

static func _get_sound_spec(sound_id: String) -> Dictionary:
	var specs: Dictionary = {
		"cannon": {"duration": 0.82, "low": 48.0, "mid": 190.0, "transient": 0.72, "body": 0.82, "crack": 0.38, "tail": 0.48, "decay": 2.3, "transient_decay": 24.0, "tail_curve": 1.25},
		"missile": {"duration": 0.92, "low": 68.0, "mid": 340.0, "transient": 0.25, "body": 0.42, "crack": 0.26, "tail": 0.42, "decay": 2.6, "transient_decay": 12.0, "tail_curve": 1.15},
		"autocannon": {"duration": 0.48, "low": 62.0, "mid": 310.0, "transient": 0.82, "body": 0.72, "crack": 0.62, "tail": 0.24, "decay": 3.8, "transient_decay": 34.0, "tail_curve": 1.7},
		"flakvierling": {"duration": 0.36, "low": 74.0, "mid": 390.0, "transient": 0.86, "body": 0.70, "crack": 0.68, "tail": 0.18, "decay": 4.8, "transient_decay": 42.0, "tail_curve": 1.9},
		"explosion": {"duration": 1.18, "low": 38.0, "mid": 130.0, "transient": 0.58, "body": 0.82, "crack": 0.42, "tail": 0.72, "decay": 1.7, "transient_decay": 18.0, "tail_curve": 0.85},
		"enemy_fire": {"duration": 0.15, "low": 145.0, "mid": 880.0, "transient": 0.36, "body": 0.42, "crack": 0.25, "tail": 0.10, "decay": 6.8, "transient_decay": 48.0, "tail_curve": 2.2},
		"bunker_hit": {"duration": 0.48, "low": 72.0, "mid": 520.0, "transient": 0.62, "body": 0.48, "crack": 0.48, "tail": 0.38, "decay": 3.0, "transient_decay": 30.0, "tail_curve": 1.25},
		"empty": {"duration": 0.13, "low": 210.0, "mid": 1250.0, "transient": 0.34, "body": 0.10, "crack": 0.48, "tail": 0.02, "decay": 8.0, "transient_decay": 70.0, "tail_curve": 3.0},
		"switch": {"duration": 0.22, "low": 160.0, "mid": 920.0, "transient": 0.30, "body": 0.18, "crack": 0.42, "tail": 0.08, "decay": 6.0, "transient_decay": 36.0, "tail_curve": 2.4},
		"jet_flyby": {"duration": 1.65, "low": 52.0, "mid": 240.0, "transient": 0.12, "body": 0.32, "crack": 0.10, "tail": 0.58, "decay": 1.15, "transient_decay": 5.0, "tail_curve": 0.75}
	}
	var spec: Dictionary = specs.get(sound_id, specs["autocannon"]).duplicate()
	return spec


static func _create_wav_normalized(samples: PackedFloat32Array, target_peak: float, keep_loop: bool = false) -> AudioStreamWAV:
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


static func _create_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	return _create_wav_normalized(samples, 0.72)


static func make_switch_click() -> AudioStreamWAV:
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


static func make_beep(duration: float, frequency: float, volume: float) -> AudioStreamWAV:
	var count := maxi(16, int(duration * SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(count - 1)
		var envelope := minf(1.0, t * 24.0) * pow(maxf(0.0, 1.0 - t), 1.7)
		samples[i] = sin(TAU * frequency * t) * envelope * volume
	return _create_wav_normalized(samples, 0.55)


static func make_chime(duration: float, frequency_a: float, frequency_b: float, volume: float) -> AudioStreamWAV:
	var count := maxi(16, int(duration * SAMPLE_RATE))
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(count - 1)
		var frequency := frequency_a if t < 0.45 else frequency_b
		var envelope := minf(1.0, t * 20.0) * pow(maxf(0.0, 1.0 - t), 1.5)
		samples[i] = sin(TAU * frequency * t) * envelope * volume
	return _create_wav_normalized(samples, 0.52)


static func make_ricochet_clip(variant_index: int) -> AudioStreamWAV:
	const DURATION: float = 0.62
	var count := int(DURATION * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("steel_ricochet_%d" % variant_index)
	var f_start: float = 2750.0 if variant_index == 0 else 2420.0
	var f_end: float = 760.0 if variant_index == 0 else 640.0
	var phase_whiz := 0.0
	var phase_ring1 := 0.0
	var phase_ring2 := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var norm := t / DURATION
		var strike_env := exp(-t * 62.0) * clampf(t * 950.0, 0.0, 1.0)
		var ring_env := exp(-t * 9.5) * clampf(t * 420.0, 0.0, 1.0)
		var whiz_env := clampf((t - 0.015) * 45.0, 0.0, 1.0) * exp(-maxf(0.0, t - 0.015) * 5.2)
		var whiz_freq := lerpf(f_start, f_end, pow(norm, 0.55))
		phase_whiz += TAU * whiz_freq / float(SAMPLE_RATE)
		phase_ring1 += TAU * (1480.0 + float(variant_index) * 190.0) / float(SAMPLE_RATE)
		phase_ring2 += TAU * (2310.0 - float(variant_index) * 140.0) / float(SAMPLE_RATE)
		var strike := rng.randf_range(-1.0, 1.0) * strike_env * 0.85
		var metallic := (sin(phase_ring1) * 0.55 + sin(phase_ring2) * 0.35) * ring_env * 0.55
		var whiz := (sin(phase_whiz) * 0.72 + sin(phase_whiz * 1.98) * 0.22) * whiz_env * 0.68
		samples[i] = tanh((strike + metallic + whiz) * 1.35)
	return _create_wav_normalized(samples, 0.86)


static func make_breech_reload_clip() -> AudioStreamWAV:
	const DURATION: float = 0.42
	var count := int(DURATION * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x88B3EE
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.16)
		var slide_env := clampf(t * 28.0, 0.0, 1.0) * exp(-maxf(0.0, t - 0.05) * 18.0)
		var slide := (lp * 0.5 + sin(TAU * 310.0 * t) * 0.28) * slide_env
		var clank_t := t - 0.19
		var clank := 0.0
		if clank_t > 0.0:
			var clank_env := clampf(clank_t * 650.0, 0.0, 1.0) * exp(-clank_t * 26.0)
			clank = (sin(TAU * 185.0 * clank_t) * 0.65 + sin(TAU * 740.0 * clank_t) * 0.45 + sin(TAU * 1620.0 * clank_t) * 0.25 + (n - lp) * 0.35) * clank_env
		samples[i] = tanh((slide + clank * 1.3) * 1.2)
	return _create_wav_normalized(samples, 0.78)


static func make_ammo_rack_clip() -> AudioStreamWAV:
	const DURATION: float = 1.65
	var count := int(DURATION * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xAA4402
	var lp_sub := 0.0
	var lp_mid := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var n := rng.randf_range(-1.0, 1.0)
		lp_sub = lerpf(lp_sub, n, 0.022)
		lp_mid = lerpf(lp_mid, n, 0.15)
		var burst1 := exp(-t * 4.2) * clampf(t * 140.0, 0.0, 1.0)
		var burst2_t := maxf(0.0, t - 0.22)
		var burst2 := (exp(-burst2_t * 2.4) * clampf(burst2_t * 85.0, 0.0, 1.0)) if t >= 0.22 else 0.0
		var sub_f := lerpf(64.0, 26.0, clampf(t / 0.85, 0.0, 1.0))
		phase += TAU * sub_f / float(SAMPLE_RATE)
		var rumble := (lp_sub * 5.2 + sin(phase) * 0.65) * (burst1 * 0.9 + burst2 * 1.15)
		var blast := (lp_mid * 1.8 + (n - lp_mid) * 0.65) * (burst1 + burst2 * 0.75)
		samples[i] = tanh((rumble + blast) * 1.45)
	return _create_wav_normalized(samples, 0.92)
