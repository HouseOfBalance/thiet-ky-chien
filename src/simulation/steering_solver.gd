class_name SteeringSolver
extends RefCounted

# Bộ giải Steering & Va chạm thuần dữ liệu cho tầng Simulation (100% Headless-Pure).
# Tách đàn inverse-square (GSAISeparation), bám Flow + Arrive đội hình, bao vây & né vật cản.

const STOP_RADIUS: float = 5.0
const ARRIVE_RADIUS: float = 90.0
const FLOW_BLEND_RADIUS: float = 175.0
const OBSTACLE_BUFFER: float = 6.0
const OBSTACLE_FEELER: float = 18.0
const MAP_EDGE_MARGIN: float = 24.0
const WALL_SOFT_MARGIN: float = 38.0
const RANGED_HOLD_RATIO: float = 0.92
const ALLY_SOFT_SEP_MULT: float = 1.42
const ENEMY_HARD_SEP_MULT: float = 0.95
const ACCEL_MULT: float = 11.0
const DECEL_MULT: float = 15.0
const GOLDEN_RATIO_CONJ: float = 0.6180339887
const SILVER_RATIO_CONJ: float = 0.3819660113


func compute_velocity(
	unit: SimTypes.UnitState, flow_dir: Vector2, slot_world_pos: Vector2,
	neighbor_uids: Array[int], all_units: Array[SimTypes.UnitState],
	obstacles: Array[SimTypes.ObstacleDef], target_unit: SimTypes.UnitState,
	speed_mult: float, dt: float
) -> Vector2:
	if unit == null or not unit.active or unit.behavior == SimTypes.UnitBehaviorState.DEAD:
		return Vector2.ZERO
	var max_speed: float = unit.move_speed * maxf(speed_mult, 0.0)
	if max_speed <= 0.001:
		return Vector2.ZERO

	var safe_dt: float = clampf(dt, 0.001, 0.1)
	var has_target: bool = target_unit != null and target_unit.active and target_unit.behavior != SimTypes.UnitBehaviorState.DEAD
	var is_ranged_unit: bool = unit.is_ranged or unit.role == SimTypes.UnitRole.ARCHER
	var desired_vel: Vector2 = Vector2.ZERO
	var soft_sep_weight: float = 1.0
	var is_at_slot_rest: bool = false

	if has_target:
		desired_vel = _compute_engagement_velocity(unit, target_unit, flow_dir, max_speed, is_ranged_unit)
		if is_ranged_unit and desired_vel.length_squared() < 0.01:
			soft_sep_weight = 0.2
		elif not is_ranged_unit:
			soft_sep_weight = 1.35
	else:
		var dist_to_slot: float = unit.pos.distance_to(slot_world_pos)
		var is_calm: bool = unit.behavior == SimTypes.UnitBehaviorState.IDLE or unit.behavior == SimTypes.UnitBehaviorState.MOVING
		if is_calm and dist_to_slot <= STOP_RADIUS:
			is_at_slot_rest = true
			soft_sep_weight = 0.0
		else:
			desired_vel = _compute_slot_arrive_velocity(unit, flow_dir, slot_world_pos, dist_to_slot, max_speed, safe_dt)
			soft_sep_weight = clampf((dist_to_slot - STOP_RADIUS) / 28.0, 0.0, 1.0)

	var sep_vel: Vector2 = _compute_separation(unit, neighbor_uids, all_units, max_speed, soft_sep_weight)
	if has_target and not is_ranged_unit:
		var to_target: Vector2 = target_unit.pos - unit.pos
		var target_dist: float = to_target.length()
		var engage_ring: float = _get_melee_ring_radius(unit, target_unit)
		if target_dist > engage_ring + 2.5 and target_dist < engage_ring + 75.0 and target_dist > 0.001:
			var dir_to_t: Vector2 = to_target / target_dist
			if sep_vel.dot(dir_to_t) < -0.18 * max_speed:
				var flank_sign: float = -1.0 if (unit.uid % 2 == 0) else 1.0
				desired_vel += Vector2(-dir_to_t.y, dir_to_t.x) * (flank_sign * 0.62 * max_speed)

	var avoid_vel: Vector2 = _compute_obstacle_and_wall_avoidance(unit, obstacles, desired_vel, max_speed, is_at_slot_rest)
	if is_at_slot_rest and sep_vel.length_squared() < 0.25 and avoid_vel.length_squared() < 0.25:
		return Vector2.ZERO

	var combined_vel: Vector2 = desired_vel + sep_vel + avoid_vel
	var speed_cap: float = (max_speed * 1.15) if sep_vel.length_squared() > max_speed * max_speed * 0.64 else max_speed
	combined_vel = combined_vel.limit_length(speed_cap)

	var rate: float = ACCEL_MULT if combined_vel.length_squared() >= unit.vel.length_squared() else DECEL_MULT
	var next_vel: Vector2 = unit.vel.move_toward(combined_vel, max_speed * rate * safe_dt)
	return Vector2.ZERO if (combined_vel.length_squared() < 0.5 and next_vel.length_squared() < 9.0) else next_vel


func clamp_and_resolve_position(pos: Vector2, unit_radius: float, obstacles: Array[SimTypes.ObstacleDef]) -> Vector2:
	var r: float = maxf(unit_radius, 0.0)
	var resolved: Vector2 = Vector2(
		clampf(pos.x, MAP_EDGE_MARGIN, SimTypes.MAP_WIDTH - MAP_EDGE_MARGIN),
		clampf(pos.y, MAP_EDGE_MARGIN, SimTypes.MAP_HEIGHT - MAP_EDGE_MARGIN)
	)
	for _pass_idx: int in range(2):
		var pushed: bool = false
		for i: int in range(obstacles.size()):
			var obs: SimTypes.ObstacleDef = obstacles[i]
			if obs == null:
				continue
			var min_dist: float = obs.radius + r
			var diff: Vector2 = resolved - obs.center
			var dist_sq: float = diff.length_squared()
			if dist_sq < min_dist * min_dist:
				var dist: float = sqrt(dist_sq)
				resolved = obs.center + (Vector2(min_dist, 0.0) if dist < 0.0001 else (diff / dist) * min_dist)
				pushed = true
		if not pushed:
			break
	resolved.x = clampf(resolved.x, MAP_EDGE_MARGIN, SimTypes.MAP_WIDTH - MAP_EDGE_MARGIN)
	resolved.y = clampf(resolved.y, MAP_EDGE_MARGIN, SimTypes.MAP_HEIGHT - MAP_EDGE_MARGIN)
	return resolved


func _compute_slot_arrive_velocity(unit: SimTypes.UnitState, flow_dir: Vector2, slot_world_pos: Vector2, dist_to_slot: float, max_speed: float, dt: float) -> Vector2:
	if dist_to_slot <= 0.001:
		return Vector2.ZERO
	var slot_dir: Vector2 = (slot_world_pos - unit.pos) / dist_to_slot
	if dist_to_slot < ARRIVE_RADIUS:
		var t: float = clampf((dist_to_slot - STOP_RADIUS) / (ARRIVE_RADIUS - STOP_RADIUS), 0.12, 1.0)
		return slot_dir * minf(max_speed * t, dist_to_slot / maxf(dt, 0.016) * 0.65)
	if flow_dir.length_squared() > 0.001:
		var flow_w: float = clampf((dist_to_slot - ARRIVE_RADIUS) / (FLOW_BLEND_RADIUS - ARRIVE_RADIUS), 0.0, 1.0)
		var blended: Vector2 = slot_dir.lerp(flow_dir.normalized(), flow_w)
		if blended.length_squared() > 0.001:
			return blended.normalized() * max_speed
	return slot_dir * max_speed


func _compute_engagement_velocity(unit: SimTypes.UnitState, target_unit: SimTypes.UnitState, flow_dir: Vector2, max_speed: float, is_ranged_unit: bool) -> Vector2:
	var to_target: Vector2 = target_unit.pos - unit.pos
	var dist: float = to_target.length()
	if is_ranged_unit:
		var hold_dist: float = unit.attack_range * RANGED_HOLD_RATIO
		if dist <= hold_dist or dist <= 0.001:
			return Vector2.ZERO
		return (to_target / dist) * (max_speed * clampf((dist - hold_dist) / 24.0, 0.3, 1.0))

	var ring_r: float = _get_melee_ring_radius(unit, target_unit)
	if dist <= ring_r + 1.2:
		return Vector2.ZERO

	var dir_to_target: Vector2 = (to_target / dist) if dist > 0.001 else Vector2.RIGHT
	if dist > 150.0 and flow_dir.length_squared() > 0.001:
		var f_norm: Vector2 = flow_dir.normalized()
		if f_norm.dot(dir_to_target) > 0.05:
			var nav_dir: Vector2 = dir_to_target.lerp(f_norm, clampf((dist - 150.0) / 90.0, 0.0, 0.75))
			if nav_dir.length_squared() > 0.001:
				return nav_dir.normalized() * max_speed

	var uid_band: float = fposmod(float(unit.uid) * GOLDEN_RATIO_CONJ, 1.0)
	var flank_sign: float = -1.0 if (unit.uid % 2 == 0) else 1.0
	var surround_angle: float = flank_sign * (0.24 + 0.64 * uid_band) * clampf((dist - ring_r) / 52.0, 0.0, 1.0)
	var seek_pos: Vector2 = target_unit.pos + (-dir_to_target).rotated(surround_angle) * ring_r
	var to_seek: Vector2 = seek_pos - unit.pos
	var seek_dist: float = to_seek.length()
	if seek_dist <= 0.001:
		return Vector2.ZERO
	return (to_seek / seek_dist) * (max_speed * clampf(seek_dist / 18.0, 0.35, 1.0))


func _get_melee_ring_radius(unit: SimTypes.UnitState, target_unit: SimTypes.UnitState) -> float:
	var combined_r: float = unit.radius + target_unit.radius
	var radial_var: float = (fposmod(float(unit.uid) * SILVER_RATIO_CONJ, 1.0) - 0.5) * 2.4
	var max_reach: float = maxf(unit.attack_range * 0.90, combined_r * 0.96)
	return clampf(unit.attack_range * 0.85 + radial_var, combined_r * 0.96, max_reach)


func _compute_separation(unit: SimTypes.UnitState, neighbor_uids: Array[int], all_units: Array[SimTypes.UnitState], max_speed: float, soft_weight: float) -> Vector2:
	var accum: Vector2 = Vector2.ZERO
	var total_units: int = all_units.size()
	for i: int in range(neighbor_uids.size()):
		var n_uid: int = neighbor_uids[i]
		if n_uid < 0 or n_uid >= total_units or n_uid == unit.uid:
			continue
		var other: SimTypes.UnitState = all_units[n_uid]
		if other == null or not other.active or other.behavior == SimTypes.UnitBehaviorState.DEAD:
			continue
		var combined_r: float = unit.radius + other.radius
		var diff: Vector2 = unit.pos - other.pos
		var dist_sq: float = diff.length_squared()
		var same_team: bool = other.team == unit.team
		var check_r: float = combined_r * (ALLY_SOFT_SEP_MULT if same_team else ENEMY_HARD_SEP_MULT)
		if dist_sq >= check_r * check_r:
			continue
		var dist: float = sqrt(dist_sq)
		var dir: Vector2 = Vector2.ZERO
		if dist < 0.001:
			var seed_idx: int = mini(unit.uid, other.uid) * 73 + maxi(unit.uid, other.uid) * 37
			var ang: float = float(seed_idx % 360) * (TAU / 360.0)
			dir = Vector2(cos(ang), sin(ang)) * (-1.0 if unit.uid < other.uid else 1.0)
			dist = 0.001
		else:
			dir = diff / dist
		var hard_r: float = combined_r * (0.99 if same_team else ENEMY_HARD_SEP_MULT)
		if dist < hard_r:
			var pen: float = (hard_r - dist) / maxf(hard_r, 1.0)
			var inv_sq: float = minf((combined_r * combined_r) / maxf(dist_sq, 36.0), 2.2)
			accum += dir * (max_speed * (0.55 + pen * 1.65 + inv_sq * 0.25))
		elif same_team and soft_weight > 0.001:
			var falloff: float = 1.0 - (dist / check_r)
			var gsai_strength: float = minf((combined_r * combined_r) / maxf(dist_sq, 64.0), 1.5)
			accum += dir * (max_speed * gsai_strength * falloff * 0.72 * soft_weight)
	return accum.limit_length(max_speed * 1.35)


func _compute_obstacle_and_wall_avoidance(unit: SimTypes.UnitState, obstacles: Array[SimTypes.ObstacleDef], desired_vel: Vector2, max_speed: float, at_rest: bool) -> Vector2:
	var steer: Vector2 = Vector2.ZERO
	var feeler_extra: float = 0.0 if at_rest else OBSTACLE_FEELER
	for i: int in range(obstacles.size()):
		var obs: SimTypes.ObstacleDef = obstacles[i]
		if obs == null:
			continue
		var hard_r: float = obs.radius + unit.radius + OBSTACLE_BUFFER
		var outer_r: float = hard_r + feeler_extra
		var diff: Vector2 = unit.pos - obs.center
		var dist_sq: float = diff.length_squared()
		if dist_sq >= outer_r * outer_r:
			continue
		var dist: float = sqrt(dist_sq)
		var normal: Vector2 = (diff / dist) if dist > 0.001 else Vector2.RIGHT
		if dist < hard_r:
			var pen: float = (hard_r - dist) / maxf(hard_r, 1.0)
			steer += normal * (max_speed * (0.85 + pen * 1.9))
		elif feeler_extra > 0.0:
			var w: float = 1.0 - ((dist - hard_r) / feeler_extra)
			steer += normal * (max_speed * 0.55 * w * w)
		if desired_vel.dot(normal) < -0.05 * max_speed:
			var t_ccw: Vector2 = Vector2(-normal.y, normal.x)
			var t_dot: float = desired_vel.dot(t_ccw)
			var use_ccw: bool = (unit.uid % 2 == 0) if absf(t_dot) < 0.04 * max_speed else (t_dot >= 0.0)
			steer += (t_ccw if use_ccw else -t_ccw) * (max_speed * 0.65)

	var wall_span: float = WALL_SOFT_MARGIN - MAP_EDGE_MARGIN
	if unit.pos.x < WALL_SOFT_MARGIN:
		steer.x += max_speed * ((WALL_SOFT_MARGIN - unit.pos.x) / wall_span)
	elif unit.pos.x > SimTypes.MAP_WIDTH - WALL_SOFT_MARGIN:
		steer.x -= max_speed * ((unit.pos.x - (SimTypes.MAP_WIDTH - WALL_SOFT_MARGIN)) / wall_span)
	if unit.pos.y < WALL_SOFT_MARGIN:
		steer.y += max_speed * ((WALL_SOFT_MARGIN - unit.pos.y) / wall_span)
	elif unit.pos.y > SimTypes.MAP_HEIGHT - WALL_SOFT_MARGIN:
		steer.y -= max_speed * ((unit.pos.y - (SimTypes.MAP_HEIGHT - WALL_SOFT_MARGIN)) / wall_span)
	return steer.limit_length(max_speed * 1.4)
