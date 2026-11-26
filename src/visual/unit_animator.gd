class_name UnitAnimator
extends RefCounted

# Procedural math animator for Node2D unit rigs ("Shadow", "BodyPivot", "BodyPivot/WeaponPivot").
# Zero per-frame Tween or Object allocations across all 140 active units.

const META_CACHE: StringName = &"_unit_anim_cache"
const MOVE_SPEED_SQ_THRESHOLD: float = 25.0
const FLIP_DEADZONE: float = 0.08
const FLIP_SPEED: float = 16.0
const MIN_SCALE_X: float = 0.06
const MAX_LEAN_RAD: float = 0.11
const LEAN_SMOOTH_RATE: float = 16.0
const RUN_TRACK_RATE: float = 32.0
const IDLE_SETTLE_RATE: float = 14.0
const SWING_DURATION: float = 0.26
const ARCHER_RECOIL_PX: float = -4.0
const HIT_FLASH_MODULATE: Color = Color(3.2, 3.2, 3.2, 1.0)

class _RigCache extends RefCounted:
	var shadow: Node2D = null
	var body_pivot: Node2D = null
	var weapon_pivot: Node2D = null
	var shadow_base_pos: Vector2 = Vector2.ZERO
	var shadow_base_scale: Vector2 = Vector2.ONE
	var body_base_pos: Vector2 = Vector2.ZERO
	var body_base_rot: float = 0.0
	var body_base_scale: Vector2 = Vector2.ONE
	var weapon_base_pos: Vector2 = Vector2.ZERO
	var weapon_base_rot: float = 0.0
	var weapon_base_scale: Vector2 = Vector2.ONE
	var initialized: bool = false
	var target_flip: float = 1.0
	var flip_x: float = 1.0
	var lean_rot: float = 0.0
	var hop_y: float = 0.0
	var squash_x: float = 1.0
	var squash_y: float = 1.0
	var phase_seeded: bool = false
	var initial_run_phase: float = 0.0
	var sim_drives_phase: bool = false

static func update_rig(rig: Node2D, unit: SimTypes.UnitState, sim_time: float, dt: float) -> void:
	if rig == null or unit == null:
		return
	var cache: _RigCache = _get_or_create_cache(rig)
	if cache.body_pivot == null:
		return

	var safe_dt: float = clampf(dt, 0.0, 0.1)

	# 1. Facing Flip & Directional Lean
	if not cache.initialized:
		cache.target_flip = -1.0 if unit.facing.x < -0.01 else 1.0
		cache.flip_x = cache.target_flip
	else:
		if unit.facing.x > FLIP_DEADZONE:
			cache.target_flip = 1.0
		elif unit.facing.x < -FLIP_DEADZONE:
			cache.target_flip = -1.0
		if safe_dt > 0.0:
			cache.flip_x = move_toward(cache.flip_x, cache.target_flip, safe_dt * FLIP_SPEED)

	var effective_flip: float = cache.flip_x
	if absf(effective_flip) < MIN_SCALE_X:
		effective_flip = MIN_SCALE_X * cache.target_flip

	var max_spd: float = maxf(unit.move_speed, 1.0)
	var target_lean: float = clampf(unit.vel.x / max_spd, -1.0, 1.0) * MAX_LEAN_RAD
	var lean_blend: float = 1.0 if not cache.initialized else (1.0 - exp(-LEAN_SMOOTH_RATE * safe_dt))
	cache.lean_rot = lerpf(cache.lean_rot, target_lean, lean_blend)

	# 2. Run Squash & Stretch + Hop
	var speed_sq: float = unit.vel.length_squared()
	var is_moving: bool = speed_sq > MOVE_SPEED_SQ_THRESHOLD
	var target_hop_y: float = 0.0
	var target_sx: float = 1.0
	var target_sy: float = 1.0

	if is_moving:
		var speed_norm: float = clampf(sqrt(speed_sq) / max_spd, 0.3, 1.25)
		var phase: float = _resolve_run_phase(cache, unit, sim_time)
		var hop_amp: float = _get_role_hop_amp(unit.role, unit.charge_ready)
		var squash_amp: float = (0.11 if unit.role == SimTypes.UnitRole.CAVALRY else 0.082) * speed_norm
		target_hop_y = -absf(sin(phase)) * hop_amp * speed_norm
		target_sy = 1.0 - cos(phase * 2.0) * squash_amp
		target_sx = 1.0 / target_sy

	var gait_rate: float = RUN_TRACK_RATE if is_moving else IDLE_SETTLE_RATE
	var gait_blend: float = 1.0 if not cache.initialized else (1.0 - exp(-gait_rate * safe_dt))
	cache.hop_y = lerpf(cache.hop_y, target_hop_y, gait_blend)
	cache.squash_x = lerpf(cache.squash_x, target_sx, gait_blend)
	cache.squash_y = lerpf(cache.squash_y, target_sy, gait_blend)
	cache.initialized = true

	# 3. Attack Swing / Bow Recoil
	var lunge_offset: Vector2 = Vector2.ZERO
	var atk_hop_y: float = 0.0
	var atk_lean: float = 0.0
	var atk_sx: float = 1.0
	var atk_sy: float = 1.0
	var weapon_pos_offset: Vector2 = Vector2.ZERO
	var weapon_rot_offset: float = 0.0

	if unit.anim_swing_timer > 0.0:
		var t: float = clampf(unit.anim_swing_timer / SWING_DURATION, 0.0, 1.0)
		var p: float = 1.0 - t
		var impulse: float = _eval_swing_impulse(p)
		var facing_dir: Vector2 = unit.facing.normalized() if unit.facing.length_squared() > 0.0001 else Vector2(cache.target_flip, 0.0)

		if unit.is_ranged or unit.role == SimTypes.UnitRole.ARCHER:
			lunge_offset = facing_dir * (ARCHER_RECOIL_PX * impulse)
			atk_lean = -0.05 * impulse * cache.target_flip
			atk_sx = 1.0 - 0.07 * impulse
			atk_sy = 1.0 / atk_sx
			weapon_pos_offset = Vector2(-2.4 * impulse, -1.2 * impulse)
			weapon_rot_offset = (-0.34 + facing_dir.y * 0.18) * impulse
		else:
			var is_charged: bool = unit.charge_ready or (unit.has_charge and unit.charge_cooldown > 2.0)
			var lunge_px: float = _get_melee_lunge_px(unit.role, is_charged)
			lunge_offset = facing_dir * (lunge_px * impulse)
			atk_hop_y = -1.6 * impulse
			atk_lean = 0.065 * impulse * cache.target_flip
			atk_sx = 1.0 + (0.16 if is_charged else 0.12) * impulse
			atk_sy = 1.0 / atk_sx

			match unit.role:
				SimTypes.UnitRole.SPEAR:
					weapon_pos_offset = Vector2(7.5 * impulse, facing_dir.y * 3.0 * impulse)
					weapon_rot_offset = (0.26 + facing_dir.y * 0.24) * impulse
				SimTypes.UnitRole.CAVALRY:
					var boost: float = 1.22 if is_charged else 1.0
					weapon_pos_offset = Vector2(6.5 * boost * impulse, 1.0 * impulse)
					weapon_rot_offset = 0.72 * boost * impulse
				_:
					weapon_pos_offset = Vector2(3.8 * impulse, 1.2 * impulse)
					weapon_rot_offset = 0.95 * _eval_chop_arc(p)

	# 4. Apply BodyPivot, WeaponPivot, Shadow & Hit Flash
	var body_pivot: Node2D = cache.body_pivot
	var total_hop_y: float = cache.hop_y + atk_hop_y
	body_pivot.position = cache.body_base_pos + Vector2(lunge_offset.x, lunge_offset.y + total_hop_y)
	body_pivot.rotation = cache.body_base_rot + cache.lean_rot + atk_lean
	body_pivot.scale = Vector2(cache.body_base_scale.x * effective_flip * cache.squash_x * atk_sx, cache.body_base_scale.y * cache.squash_y * atk_sy)
	body_pivot.modulate = HIT_FLASH_MODULATE if unit.hit_flash_timer > 0.0 else Color.WHITE

	if cache.weapon_pivot != null:
		cache.weapon_pivot.position = cache.weapon_base_pos + weapon_pos_offset
		cache.weapon_pivot.rotation = cache.weapon_base_rot + weapon_rot_offset
		cache.weapon_pivot.scale = cache.weapon_base_scale

	if cache.shadow != null:
		var shadow_shrink: float = clampf(1.0 + total_hop_y * 0.018, 0.82, 1.02)
		cache.shadow.position = cache.shadow_base_pos + lunge_offset
		cache.shadow.scale = cache.shadow_base_scale * shadow_shrink

static func reset_rig_pose(rig: Node2D) -> void:
	if rig == null:
		return
	var cache: _RigCache = _get_or_create_cache(rig)
	cache.initialized = false
	cache.target_flip = 1.0
	cache.flip_x = 1.0
	cache.lean_rot = 0.0
	cache.hop_y = 0.0
	cache.squash_x = 1.0
	cache.squash_y = 1.0
	cache.phase_seeded = false
	cache.sim_drives_phase = false

	if cache.body_pivot != null:
		cache.body_pivot.position = cache.body_base_pos
		cache.body_pivot.rotation = cache.body_base_rot
		cache.body_pivot.scale = cache.body_base_scale
		cache.body_pivot.modulate = Color.WHITE
	if cache.weapon_pivot != null:
		cache.weapon_pivot.position = cache.weapon_base_pos
		cache.weapon_pivot.rotation = cache.weapon_base_rot
		cache.weapon_pivot.scale = cache.weapon_base_scale
	if cache.shadow != null:
		cache.shadow.position = cache.shadow_base_pos
		cache.shadow.scale = cache.shadow_base_scale

static func _get_or_create_cache(rig: Node2D) -> _RigCache:
	if rig.has_meta(META_CACHE):
		var existing: _RigCache = rig.get_meta(META_CACHE) as _RigCache
		if existing != null and is_instance_valid(existing.body_pivot) and existing.body_pivot.get_parent() == rig:
			return existing

	var cache: _RigCache = _RigCache.new()
	cache.shadow = rig.get_node_or_null("Shadow") as Node2D
	cache.body_pivot = rig.get_node_or_null("BodyPivot") as Node2D
	if cache.body_pivot != null:
		cache.weapon_pivot = cache.body_pivot.get_node_or_null("WeaponPivot") as Node2D
		cache.body_base_pos = cache.body_pivot.position
		cache.body_base_rot = cache.body_pivot.rotation
		var bx: float = absf(cache.body_pivot.scale.x)
		var by: float = absf(cache.body_pivot.scale.y)
		cache.body_base_scale = Vector2(bx if bx > 0.001 else 1.0, by if by > 0.001 else 1.0)
	if cache.weapon_pivot != null:
		cache.weapon_base_pos = cache.weapon_pivot.position
		cache.weapon_base_rot = cache.weapon_pivot.rotation
		cache.weapon_base_scale = cache.weapon_pivot.scale
	if cache.shadow != null:
		cache.shadow_base_pos = cache.shadow.position
		cache.shadow_base_scale = cache.shadow.scale
	rig.set_meta(META_CACHE, cache)
	return cache

static func _resolve_run_phase(cache: _RigCache, unit: SimTypes.UnitState, sim_time: float) -> float:
	if not cache.phase_seeded:
		cache.phase_seeded = true
		cache.initial_run_phase = unit.run_phase
	elif absf(unit.run_phase - cache.initial_run_phase) > 0.001:
		cache.sim_drives_phase = true
	if cache.sim_drives_phase:
		return unit.run_phase
	var freq: float = 11.5 if unit.role == SimTypes.UnitRole.CAVALRY else 10.0
	return sim_time * freq + float(maxi(unit.uid, 0)) * 0.7


static func _get_role_hop_amp(role: int, charge_ready: bool) -> float:
	if role == SimTypes.UnitRole.CAVALRY:
		return 7.0 if charge_ready else 6.0
	if role == SimTypes.UnitRole.SPEAR:
		return 3.8
	return 3.2 if role == SimTypes.UnitRole.SHIELD else 3.5

static func _get_melee_lunge_px(role: int, is_charged: bool) -> float:
	if role == SimTypes.UnitRole.CAVALRY:
		return 11.0 if is_charged else 9.2
	return 8.5 if role == SimTypes.UnitRole.SPEAR else 6.5

static func _eval_swing_impulse(p: float) -> float:
	if p < 0.22:
		return sin((p / 0.22) * (PI * 0.5))
	var rec: float = (1.0 - p) / 0.78
	return rec * rec

static func _eval_chop_arc(p: float) -> float:
	if p < 0.10:
		return -0.22 * sin((p / 0.10) * PI)
	if p < 0.28:
		return sin(((p - 0.10) / 0.18) * (PI * 0.5))
	var rec: float = (1.0 - p) / 0.72
	return rec * rec
