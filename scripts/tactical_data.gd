extends RefCounted

const MISSION_BRIEFING := [
	"DEFEND THE BUNKER",
	"Prioritaskan infanteri sebelum mereka masuk jarak serang.",
	"Gunakan Cannon dan Missile untuk kendaraan lapis baja.",
	"Mortar efektif untuk kelompok musuh. PDA Strike untuk area padat.",
	"Setiap wave kelima menghadirkan komandan lapis baja."
]

static func get_recommendation(enemy_type: int) -> String:
	match enemy_type:
		0:
			return "LMG / SHOTGUN"
		1:
			return "MINIGUN / CANNON"
		2:
			return "CANNON / MISSILE / MORTAR"
		3:
			return "MISSILE / CANNON"
		4:
			return "LMG / SHOTGUN"
		5:
			return "CANNON / MORTAR / PDA"
	return "Pilih senjata sesuai ancaman."
