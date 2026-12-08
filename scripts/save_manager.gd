extends RefCounted

const SAVE_PATH := "user://save_data.json"
const LEGACY_SAVE_PATH := "user://the_last_defender_save.json"
const DEFAULT_DATA := {
	"high_score": 0,
	"highest_wave": 0,
	"total_kills": 0,
	"coins": 350,
	"mouse_sensitivity": 0.0024,
	"graphics_quality": "MEDIUM",
	"selected_map": "AIRFIELD",
	"selected_time": "DAY",
	"upgrades": {
		"bunker_armor": 0,
		"weapon_damage": 0,
		"reload_speed": 0
	}
}

static func load_data() -> Dictionary:
	var source_path := SAVE_PATH if FileAccess.file_exists(SAVE_PATH) else LEGACY_SAVE_PATH
	if not FileAccess.file_exists(source_path):
		return DEFAULT_DATA.duplicate(true)
	var file := FileAccess.open(source_path, FileAccess.READ)
	if file == null:
		push_warning("Save tidak dapat dibuka. Menggunakan data default.")
		return DEFAULT_DATA.duplicate(true)
	var raw_text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Format save tidak valid. Menggunakan data default.")
		return DEFAULT_DATA.duplicate(true)
	var data: Dictionary = DEFAULT_DATA.duplicate(true)
	for key in parsed:
		data[key] = parsed[key]

	# Pertahankan nilai default untuk upgrade yang belum ada pada save versi lama.
	var loaded_upgrades = data.get("upgrades", {})
	var merged_upgrades: Dictionary = DEFAULT_DATA["upgrades"].duplicate(true)
	if typeof(loaded_upgrades) == TYPE_DICTIONARY:
		for upgrade_id in merged_upgrades:
			if loaded_upgrades.has(upgrade_id):
				merged_upgrades[upgrade_id] = clampi(int(loaded_upgrades[upgrade_id]), 0, 5)
	data["upgrades"] = merged_upgrades
	data["coins"] = maxi(0, int(data.get("coins", 350)))
	data["high_score"] = maxi(0, int(data.get("high_score", 0)))
	data["highest_wave"] = maxi(0, int(data.get("highest_wave", 0)))
	data["total_kills"] = maxi(0, int(data.get("total_kills", 0)))
	return data

static func save_data(data: Dictionary) -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Gagal menyimpan progres: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var save_error := file.get_error()
	file.close()
	if save_error != OK:
		push_error("Gagal menyimpan progres: %s" % error_string(save_error))
		return false
	return true
