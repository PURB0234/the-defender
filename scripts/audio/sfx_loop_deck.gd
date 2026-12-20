extends RefCounted

# ==============================================================================
# AUDIO — DUAL-DECK CROSSFADE LOOP CONTROLLER FOR AUTOMATIC WEAPONS
# ==============================================================================

const AUTO_LOOP_RELEASE_SEC: float = 0.065
const AUTO_LOOP_WINDOWS: Dictionary = {}

var _weapon_loop_decks: Dictionary = {}
var _weapon_loop_streams: Dictionary = {}
var _loop_active_deck: Dictionary = {}
var _loop_crossfades: Dictionary = {}
var _loop_release_timers: Dictionary = {}
var _loop_release_start_db: Dictionary = {}
var _loop_resume_timers: Dictionary = {}
var _loop_resume_start_db: Dictionary = {}
var _loop_base_db: Dictionary = {}

func setup(owner_node: Node, loop_sound_ids: Array[String]) -> void:
	for sound_id: String in loop_sound_ids:
		var decks: Array[AudioStreamPlayer] = []
		for _deck_index in range(2):
			var deck := AudioStreamPlayer.new()
			deck.volume_db = -34.0
			deck.max_polyphony = 1
			deck.bus = "CombatSFX"
			owner_node.add_child(deck)
			decks.append(deck)
		_weapon_loop_decks[sound_id] = decks
		_loop_active_deck[sound_id] = 0
		_loop_release_timers[sound_id] = 0.0
		_loop_resume_timers[sound_id] = 0.0
		_loop_base_db[sound_id] = -9.0

func register_stream(sound_id: String, stream: AudioStream) -> void:
	if stream != null:
		_weapon_loop_streams[sound_id] = stream

func has_deck(sound_id: String) -> bool:
	return _weapon_loop_decks.has(sound_id)

func step(delta: float) -> void:
	for id_variant in _weapon_loop_decks.keys():
		var sound_id: String = str(id_variant)
		var decks: Array = _weapon_loop_decks[sound_id]
		var active_index: int = int(_loop_active_deck.get(sound_id, 0))
		var active_deck: AudioStreamPlayer = decks[active_index] as AudioStreamPlayer
		var inactive_index: int = 1 - active_index
		var inactive_deck: AudioStreamPlayer = decks[inactive_index] as AudioStreamPlayer

		var prev_release: float = float(_loop_release_timers.get(sound_id, 0.0))
		var release_left: float = maxf(0.0, prev_release - delta)
		if release_left > 0.0 or prev_release > 0.0:
			_loop_release_timers[sound_id] = release_left
			var starts: Array = _loop_release_start_db.get(sound_id, [-9.0, -9.0])
			var ratio: float = clampf(release_left / AUTO_LOOP_RELEASE_SEC, 0.0, 1.0)
			for i in range(2):
				var deck: AudioStreamPlayer = decks[i] as AudioStreamPlayer
				if is_instance_valid(deck) and deck.playing:
					deck.volume_db = lerpf(-34.0, float(starts[i]), ratio)
			if release_left <= 0.0:
				for deck_variant in decks:
					(deck_variant as AudioStreamPlayer).stop()
				_loop_crossfades.erase(sound_id)
			continue

		var prev_resume: float = float(_loop_resume_timers.get(sound_id, 0.0))
		var resume_left: float = maxf(0.0, prev_resume - delta)
		if resume_left > 0.0 or prev_resume > 0.0:
			_loop_resume_timers[sound_id] = resume_left
			var ratio: float = 1.0 - clampf(resume_left / AUTO_LOOP_RELEASE_SEC, 0.0, 1.0)
			if active_deck.playing:
				active_deck.volume_db = lerpf(float(_loop_resume_start_db.get(sound_id, -34.0)), float(_loop_base_db[sound_id]), ratio)

		if _loop_crossfades.has(sound_id):
			var fade: Dictionary = _loop_crossfades[sound_id]
			var elapsed: float = minf(float(fade["elapsed"]) + delta, float(fade["duration"]))
			fade["elapsed"] = elapsed
			var ratio: float = clampf(elapsed / maxf(0.001, float(fade["duration"])), 0.0, 1.0)
			var angle: float = ratio * PI * 0.5
			var base_db: float = float(fade["base_db"])
			var old_deck: AudioStreamPlayer = decks[int(fade["old_index"])] as AudioStreamPlayer
			var new_deck: AudioStreamPlayer = decks[int(fade["new_index"])] as AudioStreamPlayer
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
		var window: Dictionary = _get_auto_loop_window(sound_id, active_deck.stream)
		if active_deck.get_playback_position() >= float(window["end"]) - float(window["fade"]):
			inactive_deck.stop()
			inactive_deck.stream = _weapon_loop_streams[sound_id] as AudioStream
			inactive_deck.pitch_scale = active_deck.pitch_scale
			inactive_deck.volume_db = -30.0
			inactive_deck.play(float(window["start"]))
			_loop_crossfades[sound_id] = {
				"old_index": active_index,
				"new_index": inactive_index,
				"elapsed": 0.0,
				"duration": float(window["fade"]),
				"base_db": float(_loop_base_db[sound_id])
			}

func set_fire_loop(
	sound_name: String,
	active: bool,
	sound_gain_db: Dictionary,
	default_pitch_variation: Dictionary,
	immediate_stop: bool = false
) -> void:
	if not _weapon_loop_decks.has(sound_name):
		return
	var decks: Array = _weapon_loop_decks[sound_name]
	if not active:
		if immediate_stop:
			_loop_release_timers[sound_name] = 0.0
			_loop_resume_timers[sound_name] = 0.0
			_loop_crossfades.erase(sound_name)
			for deck_variant in decks:
				var deck: AudioStreamPlayer = deck_variant as AudioStreamPlayer
				deck.stop()
				deck.volume_db = -34.0
		elif float(_loop_release_timers.get(sound_name, 0.0)) <= 0.0:
			var starts: Array[float] = []
			for deck_variant in decks:
				var deck: AudioStreamPlayer = deck_variant as AudioStreamPlayer
				starts.append(deck.volume_db)
			_loop_release_start_db[sound_name] = starts
			_loop_release_timers[sound_name] = AUTO_LOOP_RELEASE_SEC
		return

	for other_id_variant in _weapon_loop_decks.keys():
		var other_id: String = str(other_id_variant)
		if other_id == sound_name:
			continue
		for other_variant in _weapon_loop_decks[other_id]:
			(other_variant as AudioStreamPlayer).stop()
		_loop_release_timers[other_id] = 0.0
		_loop_resume_timers[other_id] = 0.0
		_loop_crossfades.erase(other_id)

	var was_releasing: bool = float(_loop_release_timers.get(sound_name, 0.0)) > 0.0
	_loop_release_timers[sound_name] = 0.0
	var active_index: int = int(_loop_active_deck.get(sound_name, 0))
	var active_deck: AudioStreamPlayer = decks[active_index] as AudioStreamPlayer
	if active_deck.playing:
		if was_releasing:
			_loop_resume_start_db[sound_name] = active_deck.volume_db
			_loop_resume_timers[sound_name] = AUTO_LOOP_RELEASE_SEC
		return
	if not _weapon_loop_streams.has(sound_name):
		return
	var stream: AudioStream = _weapon_loop_streams[sound_name] as AudioStream
	var window: Dictionary = _get_auto_loop_window(sound_name, stream)
	var base_db: float = clampf(-6.0 + float(sound_gain_db.get(sound_name, -4.0)), -30.0, -3.0)
	_loop_base_db[sound_name] = base_db
	active_deck.stream = stream
	active_deck.volume_db = base_db
	var jitter: float = float(default_pitch_variation.get(sound_name, 0.02)) * 0.5
	active_deck.pitch_scale = randf_range(1.0 - jitter, 1.0 + jitter)
	active_deck.play(float(window["start"]))

func stop_all() -> void:
	for id_variant in _weapon_loop_decks.keys():
		var sound_id: String = str(id_variant)
		_loop_release_timers[sound_id] = 0.0
		_loop_resume_timers[sound_id] = 0.0
		_loop_crossfades.erase(sound_id)
		for deck_variant in _weapon_loop_decks[sound_id]:
			var deck: AudioStreamPlayer = deck_variant as AudioStreamPlayer
			deck.stop()
			deck.volume_db = -34.0
		_loop_active_deck[sound_id] = 0

func _get_auto_loop_window(sound_id: String, stream: AudioStream) -> Dictionary:
	var requested: Dictionary = AUTO_LOOP_WINDOWS.get(sound_id, {"start": 0.0, "end": 0.0, "fade": 0.08})
	var length: float = stream.get_length() if stream != null else 0.0
	var start_time: float = float(requested["start"])
	var end_time: float = float(requested["end"])
	var fade_time: float = float(requested["fade"])
	if length <= end_time + 0.05:
		start_time = 0.0
		end_time = maxf(0.18, length - 0.04)
	fade_time = minf(fade_time, maxf(0.025, (end_time - start_time) * 0.35))
	return {"start": start_time, "end": end_time, "fade": fade_time}
