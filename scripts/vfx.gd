extends Node3D

# ==============================================================================
# VFX PUBLIC FACADE (MODULAR ARCHITECTURE -> res://scripts/vfx/)
# ==============================================================================

const VfxCommon = preload("res://scripts/vfx/vfx_common.gd")
const VfxExplosions = preload("res://scripts/vfx/vfx_explosions.gd")
const VfxWaterImpacts = preload("res://scripts/vfx/vfx_water_and_impacts.gd")
const VfxMuzzle = preload("res://scripts/vfx/vfx_muzzle.gd")

static func spawn_flak88_explosion(parent: Node, pos: Vector3, radius: float = 12.0) -> void:
	VfxExplosions.spawn_flak88_explosion(parent, pos, radius)

static func spawn_explosion(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	VfxExplosions.spawn_explosion(parent, pos, radius)

static func prepare_helicopter_damage_pool(parent: Node) -> void:
	VfxExplosions.prepare_helicopter_damage_pool(parent)

static func spawn_helicopter_damage_puff(parent: Node, pos: Vector3, critical: bool = false) -> void:
	VfxExplosions.spawn_helicopter_damage_puff(parent, pos, critical)

static func prewarm_helicopter_explosion() -> void:
	VfxExplosions.prewarm_helicopter_explosion()

static func spawn_helicopter_explosion(parent: Node, world_pos: Vector3, scale_mult: float = 1.0, is_midair: bool = true, initial_velocity: Vector3 = Vector3.ZERO) -> void:
	VfxExplosions.spawn_helicopter_explosion(parent, world_pos, scale_mult, is_midair, initial_velocity)

static func spawn_helicopter_crash(parent: Node, pos: Vector3, radius: float = 10.5, initial_velocity: Vector3 = Vector3.ZERO) -> void:
	VfxExplosions.spawn_helicopter_crash(parent, pos, radius, initial_velocity)

static func spawn_flak_burst(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	VfxExplosions.spawn_flak_burst(parent, pos, radius)

static func spawn_burning_wreck(parent: Node, pos: Vector3) -> void:
	VfxExplosions.spawn_burning_wreck(parent, pos)

static func spawn_smoke_puff(parent: Node, pos: Vector3) -> void:
	VfxExplosions.spawn_smoke_puff(parent, pos)

static func spawn_boat_wake_puff(parent: Node, pos: Vector3, dir: Vector3) -> void:
	VfxWaterImpacts.spawn_boat_wake_puff(parent, pos, dir)

static func spawn_water_splash(parent: Node, pos: Vector3, scale_mult: float = 1.0) -> void:
	VfxWaterImpacts.spawn_water_splash(parent, pos, scale_mult)

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.85, 0.3)) -> void:
	VfxWaterImpacts.spawn_tracer(parent, from_pos, to_pos, color)

static func prepare_impact_pool(parent: Node) -> void:
	VfxWaterImpacts.prepare_impact_pool(parent)

static func spawn_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false) -> void:
	VfxWaterImpacts.spawn_impact(parent, pos, normal, armored)

static func spawn_flak_heli_hit_puff(parent: Node, pos: Vector3) -> void:
	VfxWaterImpacts.spawn_flak_heli_hit_puff(parent, pos)

static func spawn_kinetic_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false, is_flakvierling: bool = false) -> void:
	VfxWaterImpacts.spawn_kinetic_impact(parent, pos, normal, armored, is_flakvierling)

static func get_muzzle_star_texture() -> Texture2D:
	return VfxMuzzle.get_muzzle_star_texture()

static func get_muzzle_plume_texture() -> Texture2D:
	return VfxMuzzle.get_muzzle_plume_texture()

static func get_soft_glow_texture() -> Texture2D:
	return VfxMuzzle.get_soft_glow_texture()

static func build_player_muzzle_flash(parent: Node3D) -> Node3D:
	return VfxMuzzle.build_player_muzzle_flash(parent)

static func build_heavy_aa_muzzle_flash(parent: Node3D) -> Node3D:
	return VfxMuzzle.build_heavy_aa_muzzle_flash(parent)

static func spawn_muzzle_sparks(parent: Node, pos: Vector3, forward_dir: Vector3, weapon_id: String = "") -> void:
	VfxMuzzle.spawn_muzzle_sparks(parent, pos, forward_dir, weapon_id)

static func spawn_muzzle_smoke(parent: Node, pos: Vector3) -> void:
	VfxMuzzle.spawn_muzzle_smoke(parent, pos)

static func spawn_enemy_muzzle(parent: Node, pos: Vector3, tint: Color) -> void:
	VfxMuzzle.spawn_enemy_muzzle(parent, pos, tint)

static func clear_transient_effects(parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	VfxCommon.clear_scorch_refs()
	VfxExplosions.clear_state()
	VfxWaterImpacts.clear_state()
	VfxMuzzle.clear_state(parent)
	var tree := parent.get_tree()
	if tree == null:
		return
	for effect_node in tree.get_nodes_in_group("transient_vfx"):
		if is_instance_valid(effect_node):
			effect_node.queue_free()

static func clear_scorch_decals() -> void:
	VfxCommon.clear_scorch_decals()
