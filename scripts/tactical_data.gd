extends RefCounted

const MISSION_BRIEFING := [
	"DEFEND THE BUNKER",
	"Prioritaskan infanteri sebelum mereka masuk jarak serang.",
	"Gunakan Cannon dan Missile untuk kendaraan lapis baja & pesawat.",
	"Mortar efektif untuk kelompok musuh. PDA Strike untuk area padat.",
	"Tembak Supply Airdrop berparasut hijau untuk bonus Koin, HP, atau Amunisi!"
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
			return "MISSILE / MINIGUN"
		4:
			return "LMG / SHOTGUN"
		5:
			return "CANNON / MORTAR / PDA"
		6:
			return "MISSILE LOCK-ON / MINIGUN"
	return "Pilih senjata sesuai ancaman."
