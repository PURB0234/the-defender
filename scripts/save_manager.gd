extends RefCounted

const SAVE_PATH := "user://save_data.json"
const LEGACY_SAVE_PATH := "user://the_last_defender_save.json"
const DEFAULT_DATA := {
	"high_score": 0,
	"highest_wave": 0,
	"total_kills": 0,
	"coins": 350,
	"mouse_sensitivity": 0.0024,
	"graphics_quality": "HIGH",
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
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Format save tidak valid. Menggunakan data default.")
		return DEFAULT_DATA.duplicate(true)
	var data: Dictionary = DEFAULT_DATA.duplicate(true)
	for key in parsed:
		data[key] = parsed[key]
	if typeof(data.get("upgrades")) != TYPE_DICTIONARY:
		data["upgrades"] = DEFAULT_DATA["upgrades"].duplicate(true)
	return data

static func save_data(data: Dictionary) -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Gagal menyimpan progres: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true
