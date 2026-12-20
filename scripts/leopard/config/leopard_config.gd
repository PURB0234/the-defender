extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 / 2A7+ — KONFIGURASI TERPUSAT
# ==============================================================================

# --- DRIVING & MOBILITY TUNING ---
const MAX_FORWARD_SPEED: float = 15.5
const MAX_REVERSE_SPEED: float = 7.5
const HULL_ACCEL: float = 5.2
const HULL_BRAKE: float = 9.5
const HULL_TURN_SPEED: float = 1.05
const ARENA_BOUND_XZ: float = 88.0
const BEACHHEAD_WATER_LIMIT_Z: float = 38.0

# --- TURRET, ELEVATION & WEAPON TUNING ---
const AIM_SENSITIVITY: float = 0.0021
const FIRE_INTERVAL: float = 2.15
const PITCH_MIN_DEG: float = -30.0
const PITCH_MAX_DEG: float = 45.0
const TURRET_YAW_SPEED_HIP: float = 1.55
const ELEVATION_PITCH_SPEED_HIP: float = 1.15
const TURRET_YAW_SPEED_ADS: float = 0.88
const ELEVATION_PITCH_SPEED_ADS: float = 0.65
const LEO_HELI_KILL_RADIUS: float = 8.5

# --- SCOPE & DYNAMIC RECOIL TUNING ---
const SCOPE_FOV_BASE: float = 19.0
const HIP_FOV_BASE: float = 62.0
const SCOPE_ZOOM_MIN: float = 2.0
const SCOPE_ZOOM_MAX: float = 15.0
const SCOPE_ZOOM_DEFAULT: float = 4.0
const SCOPE_ZOOM_STEP: float = 1.0
const SCOPE_ZOOM_LERP_SPEED: float = 12.0
const SCOPE_FOV_KICK: float = 0.95
const SCOPE_EYE_PUNCH_Z: float = 0.14
const SCOPE_RECOIL_STIFFNESS: float = 74.0
const SCOPE_RECOIL_DAMPING: float = 8.8
const SCOPE_BLAST_SHAKE_DURATION: float = 0.20

# --- POOLED VOLUMETRIC MUZZLE FIRE & SMOKE ---
const BARREL_SMOKE_DURATION: float = 1.85
const BARREL_SMOKE_INTERVAL_MIN: float = 0.16
const BARREL_SMOKE_INTERVAL_MAX: float = 0.28
const SMOKE_WIND_DRIFT: Vector3 = Vector3(0.55, 1.15, -0.20)
const FIRE_LIGHT_PEAK_ENERGY: float = 28.0
const FIRE_LIGHT_DECAY_RATE: float = 16.0
const MAX_ACTIVE_SMOKE_PUFFS: int = 44
const MAX_ACTIVE_FIRE_PUFFS: int = 52
const MAX_SHELL_POOL: int = 16
