extends RefCounted

# ==============================================================================
# 8.8 CM FLAK 36 — KONFIGURASI TERPUSAT (SINGLE SOURCE OF TRUTH)
# Memuat seluruh parameter balistik 155mm BONUS, audio, elevasi, optik, & VFX.
# ==============================================================================

const AIM_SENSITIVITY := 0.0021
const FIRE_INTERVAL := 1.85
const FLAK88_HELI_KILL_RADIUS := 9.0
const FLAK88_EFFECTIVE_SPLASH_FALLOFF := 0.34

# --- KONFIGURASI PELURU TUNGGAL: 155MM BONUS ---
const BONUS_SHELL_NAME := "155mm BONUS"
const BONUS_SHELL_ICON_PATH := "res://assets/icons/ammo/flak88_155mm_bonus.png"
const BONUS_SHELL_FALLBACK_ICON_PATH := "res://assets/icons/ammo/flak88_he.png"
const BONUS_FIRE_SFX_PATHS: Array[String] = [
	"res://assets/audio/flak88_155mm_bonus_fire_v4_heavy.wav",
	"res://assets/audio/flak88_155mm_bonus_fire_2.wav",
	"res://assets/audio/flak88_155mm_bonus_fire.wav",
	"res://assets/audio/flak88_155mm_bonus_fire_v4.wav",
]
const BONUS_FIRE_SFX_DB := 0.0
const BONUS_SHELL_SPEED := 780.0
const BONUS_SHELL_GRAVITY := 0.22
const BONUS_SPLASH_RADIUS := 10.5
const BONUS_SOFT_DAMAGE := 520.0
const BONUS_TANK_PEN_CHANCE := 0.90        # 90% (dalam rentang 80-100%) tembus di segala sudut!
const BONUS_TANK_ONE_HIT_CHANCE := 0.32    # 32% peluang 1-hit kill (Top-Attack / Ammo Rack)
const BONUS_TANK_PEN_DMG_MIN := 980.0      # 2-3 hit hancurkan M4 Sherman (2600 HP)
const BONUS_TANK_PEN_DMG_MAX := 1420.0
const BONUS_TANK_PARTIAL_DMG := 680.0      # Tetap memberi damage ledak tinggi meski kena pelat tebal
const BONUS_TRACER_COLOR := Color(1.0, 0.72, 0.22)
const BACKING_AMMO_KEY := "BONUS_155"      # Sinkron dengan stok 155mm BONUS di player_bunker.gd

# --- BATAS ELEVASI MERIAM ---
const PITCH_MIN_DEG := -45.0
const PITCH_MAX_DEG := 76.0

# --- WAR THUNDER HEAVY TRAVERSE & DUAL RETICLE TUNING ---
const TURRET_YAW_SPEED_HIP := 1.25
const ELEVATION_PITCH_SPEED_HIP := 1.05
const TURRET_YAW_SPEED_ADS := 0.72
const ELEVATION_PITCH_SPEED_ADS := 0.58

# --- SCOPED RECOIL & VARIABLE ZOOM TUNING ---
const SCOPE_FOV_BASE := 19.0
const HIP_FOV_BASE := 72.0
const SCOPE_ZOOM_MIN := 2.0
const SCOPE_ZOOM_MAX := 15.0
const SCOPE_ZOOM_DEFAULT := 4.0
const SCOPE_ZOOM_STEP := 1.0
const SCOPE_ZOOM_LERP_SPEED := 12.0
const SCOPE_FOV_KICK := 0.90
const SCOPE_EYE_PUNCH_Z := 0.14
const SCOPE_RECOIL_STIFFNESS := 76.0
const SCOPE_RECOIL_DAMPING := 9.0
const SCOPE_PITCH_KICK_DEG_MIN := 1.15
const SCOPE_PITCH_KICK_DEG_MAX := 1.65
const SCOPE_YAW_KICK_DEG_MIN := 0.60
const SCOPE_YAW_KICK_DEG_MAX := 1.15
const SCOPE_ROLL_KICK_DEG_MIN := 0.60
const SCOPE_ROLL_KICK_DEG_MAX := 1.15
const SCOPE_BLAST_SHAKE_DURATION := 0.18

# --- OPTIMIZED GPU-INSTANCED ARTILLERY MUZZLE BLAST & VOLUMETRIC SMOKE ---
const BARREL_SMOKE_DURATION := 3.20
const BARREL_SMOKE_INTERVAL_MIN := 0.16
const BARREL_SMOKE_INTERVAL_MAX := 0.26
const SMOKE_WIND_DRIFT := Vector3(0.85, 1.45, -0.30)
const FIRE_LIGHT_PEAK_ENERGY := 44.0
const FIRE_LIGHT_DECAY_RATE := 18.0
const MAX_ACTIVE_SMOKE_PUFFS := 64
const MAX_ACTIVE_FIRE_PUFFS := 20
const MAX_ACTIVE_LANCES := 8
const MAX_ACTIVE_SHOCKWAVES := 4
const MAX_ACTIVE_SPARKS := 32
