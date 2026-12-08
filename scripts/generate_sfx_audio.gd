extends SceneTree

const SFXGenerator = preload("res://scripts/sfx_generator.gd")


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	var force_overwrite := arguments.has("--force")
	var generator := SFXGenerator.new()
	var result: Dictionary = generator.generate_audio_assets(force_overwrite)

	print("=== The Defender SFX Generator ===")
	print("WAV dibuat: %d" % int(result.get("written", 0)))
	print("Dilewati: %d" % int(result.get("skipped", 0)))
	print("Error: %d" % int(result.get("errors", 0)))
	if force_overwrite:
		print("Mode: REGENERATE (overwrite aktif)")
	else:
		print("Mode: SAFE (file yang sudah ada tidak ditimpa)")
	quit(1 if int(result.get("errors", 0)) > 0 else 0)
