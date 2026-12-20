extends RefCounted

const MISSION_BRIEFING := [
	"DEFEND THE BUNKER",
	"[1] Flakvierling 38 ideal untuk menyapu infanteri & serangan udara cepat.",
	"[2] Dual AA-Cannon efektif menghancurkan helikopter, pesawat, & kapal pendarat.",
	"[3] Flak 88 (155mm BONUS) & [T] Leopard 2A7A1 untuk menghancurkan tank baja berat.",
	"Tembak Supply Airdrop berparasut hijau untuk bonus Koin, HP, atau Amunisi!"
]

static func get_recommendation(enemy_type: int) -> String:
	match enemy_type:
		0:
			return "FLAKVIERLING 38 / DUAL AA"
		1:
			return "FLAK 88 (155mm BONUS) / LEOPARD 2A7A1"
		3:
			return "DUAL AA-CANNON / FLAKVIERLING 38"
		4:
			return "FLAKVIERLING 38"
		6:
			return "DUAL AA-CANNON / FLAK 88"
	return "Pilih unit sesuai ancaman."
