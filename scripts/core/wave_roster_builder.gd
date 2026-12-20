extends RefCounted

# ==============================================================================
# CORE — WAVE ROSTER BUILDER (KOMPOSISI MUSUH & MANIFEST BEACHHEAD)
# ==============================================================================

const EnemyScript = preload("res://scripts/enemy.gd")

static func build_wave_plan(wave_number: int, beachhead_only: bool) -> Dictionary:
	var enemies_to_spawn: Array[int] = []
	var boat_manifests: Array[Dictionary] = []
	var lcm_manifests: Array[Dictionary] = []

	var infantry_count := 6 + wave_number * 4
	var scout_count := maxi(0, (wave_number - 1) * 2)
	var sherman_count := maxi(0, int(wave_number / 2))
	var heli_count := mini(6, 2 + int(wave_number / 2))

	if beachhead_only:
		for _i in range(sherman_count):
			lcm_manifests.append({"vehicle": "M4_SHERMAN"})

		var troop_types: Array[int] = []
		var beachhead_infantry_count := maxi(infantry_count, 12)
		for _i in range(beachhead_infantry_count):
			troop_types.append(EnemyScript.EnemyType.INFANTRY)
		for _i in range(scout_count):
			troop_types.append(EnemyScript.EnemyType.SCOUT)
		troop_types.shuffle()

		var boat_count := maxi(1, ceili(float(troop_types.size()) / 8.0))
		while boat_count > 1 and int(troop_types.size() / boat_count) < 6:
			boat_count -= 1
		var base_load := int(troop_types.size() / boat_count)
		var extra_troops := troop_types.size() % boat_count
		var troop_cursor := 0
		for boat_index in range(boat_count):
			var load_size := base_load + (1 if boat_index < extra_troops else 0)
			var troop_manifest: Array[int] = []
			for _troop_index in range(load_size):
				troop_manifest.append(troop_types[troop_cursor])
				troop_cursor += 1
			boat_manifests.append({"troops": troop_manifest})
	else:
		for _i in range(infantry_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.INFANTRY)
		for _i in range(scout_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.SCOUT)
		for _i in range(sherman_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.SHERMAN)

	for _i in range(heli_count):
		enemies_to_spawn.append(EnemyScript.EnemyType.HELICOPTER)

	if wave_number % 10 == 0:
		enemies_to_spawn.append(EnemyScript.EnemyType.BOSS_JET)

	enemies_to_spawn.shuffle()
	return {
		"enemies_to_spawn": enemies_to_spawn,
		"boat_manifests": boat_manifests,
		"lcm_manifests": lcm_manifests,
	}
