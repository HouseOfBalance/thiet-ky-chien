class_name SandboxBot
extends RefCounted
# AI chiến thuật phe Đỏ cho trận Sandbox 140 quân (100% Headless-Pure, không phụ thuộc Node/Visual/Audio).

const EVAL_INTERVAL: float = 0.65
const MAP_MARGIN: float = 68.0
const ARCHER_BACKLINE_DIST: float = 180.0
const ARCHER_KITE_TRIGGER_DIST: float = 95.0
const ARCHER_KITE_STEP_DIST: float = 125.0
const ARCHER_LATERAL_SPACING: float = 110.0
const ARCHER_ENGAGE_DIST: float = 305.0
const FRONTLINE_CLASH_DIST: float = 215.0
const CAVALRY_FLANK_Y_OFFSET: float = 260.0
const CAVALRY_ARC_STEP_X: float = 420.0
const CAVALRY_DIVE_DIST: float = 350.0
const CAVALRY_DIVE_KEEP_DIST: float = 450.0
const CAVALRY_DIVE_X_GAP: float = 190.0
const MOVE_REISSUE_DIST_SQ: float = 324.0
const MASK_ALL: int = 15
const MASK_FRONTLINE: int = (1 << SimTypes.UnitRole.SHIELD) | (1 << SimTypes.UnitRole.SPEAR)
const MASK_ARCHER_FOCUS: int = (1 << SimTypes.UnitRole.SPEAR) | (1 << SimTypes.UnitRole.ARCHER)
const MASK_CAVALRY: int = 1 << SimTypes.UnitRole.CAVALRY
const MASK_MELEE: int = MASK_FRONTLINE | MASK_CAVALRY

var enabled: bool = true
var _eval_timer: float = EVAL_INTERVAL
var _flank_squad_ids: PackedInt32Array = PackedInt32Array()
var _flank_signs: PackedFloat32Array = PackedFloat32Array()
var _diving_squad_ids: PackedInt32Array = PackedInt32Array()
var _tmp_ids: PackedInt32Array = PackedInt32Array()

func reset() -> void:
	_eval_timer = EVAL_INTERVAL
	_flank_squad_ids.clear()
	_flank_signs.clear()
	_diving_squad_ids.clear()

func step(dt: float, world: SimulationWorld, bot_team: int = SimTypes.Team.RED) -> void:
	if not enabled or world == null or dt <= 0.0:
		return
	_eval_timer += dt
	if _eval_timer < EVAL_INTERVAL:
		return
	_eval_timer = fmod(_eval_timer, EVAL_INTERVAL)
	_evaluate_tactics(world, bot_team)

func _evaluate_tactics(world: SimulationWorld, bot_team: int) -> void:
	var enemy_team: int = SimTypes.Team.BLUE if bot_team == SimTypes.Team.RED else SimTypes.Team.RED
	var raw_friends: Array[SimTypes.SquadState] = world.get_team_squads(bot_team)
	var raw_enemies: Array[SimTypes.SquadState] = world.get_team_squads(enemy_team)
	var my_frontline: Array[SimTypes.SquadState] = []
	var my_archers: Array[SimTypes.SquadState] = []
	var my_cavalry: Array[SimTypes.SquadState] = []
	var my_sum: Vector2 = Vector2.ZERO
	var my_count: int = 0
	var front_sum: Vector2 = Vector2.ZERO
	var cav_sum_y: float = 0.0
	for sq: SimTypes.SquadState in raw_friends:
		if sq == null or not sq.active or sq.alive_count <= 0:
			continue
		my_sum += sq.center_pos
		my_count += 1
		if sq.role == SimTypes.UnitRole.SHIELD or sq.role == SimTypes.UnitRole.SPEAR:
			my_frontline.append(sq)
			front_sum += sq.center_pos
		elif sq.role == SimTypes.UnitRole.ARCHER:
			my_archers.append(sq)
		elif sq.role == SimTypes.UnitRole.CAVALRY:
			my_cavalry.append(sq)
			cav_sum_y += sq.center_pos.y
	var enemies: Array[SimTypes.SquadState] = []
	var enemy_sum: Vector2 = Vector2.ZERO
	var enemy_bits: int = 0
	var min_melee_y: float = INF
	var max_melee_y: float = -INF
	for sq: SimTypes.SquadState in raw_enemies:
		if sq == null or not sq.active or sq.alive_count <= 0:
			continue
		enemies.append(sq)
		enemy_sum += sq.center_pos
		var bit: int = 1 << sq.role
		enemy_bits |= bit
		if (bit & MASK_MELEE) != 0:
			min_melee_y = minf(min_melee_y, sq.center_pos.y)
			max_melee_y = maxf(max_melee_y, sq.center_pos.y)
	if my_count == 0 or enemies.is_empty():
		return
	var my_center: Vector2 = my_sum / float(my_count)
	var enemy_center: Vector2 = enemy_sum / float(enemies.size())
	var eff_min_y: float = enemy_center.y if min_melee_y > max_melee_y else min_melee_y
	var eff_max_y: float = enemy_center.y if min_melee_y > max_melee_y else max_melee_y
	var forward_dir: Vector2 = (enemy_center - my_center).normalized() if my_center.distance_squared_to(enemy_center) > 1.0 else (Vector2.LEFT if bot_team == SimTypes.Team.RED else Vector2.RIGHT)
	var frontline_center: Vector2 = (front_sum / float(my_frontline.size())) if not my_frontline.is_empty() else my_center
	var cav_mid_y: float = (cav_sum_y / float(my_cavalry.size())) if not my_cavalry.is_empty() else my_center.y
	_command_frontline(world, bot_team, my_frontline, enemies, enemy_bits)
	_command_archers(world, bot_team, my_archers, not my_frontline.is_empty(), frontline_center, forward_dir, enemies, enemy_bits)
	_command_cavalry(world, bot_team, my_cavalry, cav_mid_y, my_center, forward_dir, enemies, enemy_bits, eff_min_y, eff_max_y)

func _command_frontline(world: SimulationWorld, bot_team: int, frontline: Array[SimTypes.SquadState], enemies: Array[SimTypes.SquadState], enemy_bits: int) -> void:
	var front_mask: int = MASK_FRONTLINE if (enemy_bits & MASK_FRONTLINE) != 0 else MASK_ALL
	var has_enemy_cav: bool = (enemy_bits & MASK_CAVALRY) != 0
	var claimed_cav_ids: PackedInt32Array = PackedInt32Array()
	for sq: SimTypes.SquadState in frontline:
		var target: SimTypes.SquadState = null
		if sq.role == SimTypes.UnitRole.SPEAR and has_enemy_cav:
			var best_score: float = INF
			for cand: SimTypes.SquadState in enemies:
				if cand.role != SimTypes.UnitRole.CAVALRY:
					continue
				var score: float = sq.center_pos.distance_to(cand.center_pos) + (160.0 if claimed_cav_ids.has(cand.squad_id) else 0.0)
				if score < best_score:
					best_score = score
					target = cand
			if target != null:
				claimed_cav_ids.append(target.squad_id)
		else:
			var front_t: SimTypes.SquadState = _find_nearest(sq.center_pos, enemies, front_mask)
			var any_t: SimTypes.SquadState = _find_nearest(sq.center_pos, enemies, MASK_ALL)
			target = any_t if (any_t != null and front_t != null and sq.center_pos.distance_squared_to(any_t.center_pos) < sq.center_pos.distance_squared_to(front_t.center_pos) * 0.45) else (front_t if front_t != null else any_t)
		if target != null:
			_order_attack(world, bot_team, sq, target)

func _command_archers(world: SimulationWorld, bot_team: int, archers: Array[SimTypes.SquadState], has_frontline: bool, frontline_center: Vector2, forward_dir: Vector2, enemies: Array[SimTypes.SquadState], enemy_bits: int) -> void:
	if archers.is_empty():
		return
	var right_dir: Vector2 = Vector2(-forward_dir.y, forward_dir.x)
	var front_enemy: SimTypes.SquadState = _find_nearest(frontline_center, enemies, MASK_ALL)
	var front_to_enemy: float = frontline_center.distance_to(front_enemy.center_pos) if front_enemy != null else INF
	var focus_mask: int = MASK_ARCHER_FOCUS if (enemy_bits & MASK_ARCHER_FOCUS) != 0 else MASK_ALL
	for i: int in range(archers.size()):
		var archer: SimTypes.SquadState = archers[i]
		var nearest_melee: SimTypes.SquadState = _find_nearest(archer.center_pos, enemies, MASK_MELEE)
		var melee_dist: float = archer.center_pos.distance_to(nearest_melee.center_pos) if nearest_melee != null else INF
		if nearest_melee != null and melee_dist <= ARCHER_KITE_TRIGGER_DIST:
			var away: Vector2 = archer.center_pos - nearest_melee.center_pos
			var away_dir: Vector2 = away.normalized() if away.length_squared() > 0.01 else -forward_dir
			var kite_pos: Vector2 = _clamp_to_map(archer.center_pos + (away_dir * 0.75 - forward_dir * 0.25).normalized() * ARCHER_KITE_STEP_DIST)
			if archer.center_pos.distance_squared_to(kite_pos) < 1600.0:
				var tangent: Vector2 = Vector2(-away_dir.y, away_dir.x) * ARCHER_KITE_STEP_DIST
				var opt_a: Vector2 = _clamp_to_map(archer.center_pos + tangent)
				var opt_b: Vector2 = _clamp_to_map(archer.center_pos - tangent)
				kite_pos = opt_a if opt_a.distance_squared_to(nearest_melee.center_pos) >= opt_b.distance_squared_to(nearest_melee.center_pos) else opt_b
			_order_move(world, bot_team, archer, kite_pos)
			continue
		var focus_target: SimTypes.SquadState = _pick_archer_target(archer.center_pos, enemies, focus_mask)
		if focus_target == null:
			continue
		if has_frontline:
			var lateral: float = (float(i) - float(archers.size() - 1) * 0.5) * ARCHER_LATERAL_SPACING
			var backline_pos: Vector2 = _clamp_to_map(frontline_center - forward_dir * ARCHER_BACKLINE_DIST + right_dir * lateral)
			var depth_behind: float = (frontline_center - archer.center_pos).dot(forward_dir)
			if (front_to_enemy > FRONTLINE_CLASH_DIST and archer.center_pos.distance_to(focus_target.center_pos) > ARCHER_ENGAGE_DIST) or (depth_behind < 85.0 and melee_dist < 175.0):
				_order_move(world, bot_team, archer, backline_pos)
				continue
		_order_attack(world, bot_team, archer, focus_target)

func _command_cavalry(world: SimulationWorld, bot_team: int, cavalry: Array[SimTypes.SquadState], cav_mid_y: float, my_center: Vector2, forward_dir: Vector2, enemies: Array[SimTypes.SquadState], enemy_bits: int, min_melee_y: float, max_melee_y: float) -> void:
	var has_archers: bool = (enemy_bits & (1 << SimTypes.UnitRole.ARCHER)) != 0
	for i: int in range(cavalry.size()):
		var cav: SimTypes.SquadState = cavalry[i]
		var flank_sign: float = _resolve_flank_sign(cav, i, cavalry.size(), cav_mid_y, my_center.y)
		var target: SimTypes.SquadState = _pick_cavalry_target(cav.center_pos, flank_sign, my_center, forward_dir, enemies, has_archers)
		if target == null:
			continue
		var dist_to_target: float = cav.center_pos.distance_to(target.center_pos)
		var dx_to_target: float = absf(target.center_pos.x - cav.center_pos.x)
		var dive_idx: int = _diving_squad_ids.find(cav.squad_id)
		if dist_to_target <= CAVALRY_DIVE_DIST or dx_to_target <= CAVALRY_DIVE_X_GAP or (dive_idx >= 0 and dist_to_target <= CAVALRY_DIVE_KEEP_DIST):
			if dive_idx < 0:
				_diving_squad_ids.append(cav.squad_id)
			_order_attack(world, bot_team, cav, target)
			continue
		if dive_idx >= 0:
			_diving_squad_ids.remove_at(dive_idx)
		var low_y: float = minf(target.center_pos.y, min_melee_y)
		var high_y: float = maxf(target.center_pos.y, max_melee_y)
		var eff_sign: float = 1.0 if (flank_sign < 0.0 and low_y < 220.0) else (-1.0 if (flank_sign > 0.0 and high_y > SimTypes.MAP_HEIGHT - 220.0) else flank_sign)
		var x_step: float = (-1.0 if target.center_pos.x < cav.center_pos.x else 1.0) * minf(dx_to_target, CAVALRY_ARC_STEP_X)
		var waypoint: Vector2 = _clamp_to_map(Vector2(cav.center_pos.x + x_step, (low_y if eff_sign < 0.0 else high_y) + eff_sign * CAVALRY_FLANK_Y_OFFSET))
		_order_move(world, bot_team, cav, waypoint)

func _resolve_flank_sign(cav: SimTypes.SquadState, idx: int, total: int, cav_mid_y: float, army_mid_y: float) -> float:
	var existing_idx: int = _flank_squad_ids.find(cav.squad_id)
	if existing_idx >= 0:
		return _flank_signs[existing_idx]
	var sign_val: float = -1.0 if cav.center_pos.y <= army_mid_y else 1.0
	if total >= 2:
		sign_val = (-1.0 if cav.center_pos.y < cav_mid_y else 1.0) if absf(cav.center_pos.y - cav_mid_y) > 8.0 else (-1.0 if (idx % 2) == 0 else 1.0)
	_flank_squad_ids.append(cav.squad_id)
	_flank_signs.append(sign_val)
	return sign_val

func _pick_archer_target(origin: Vector2, enemies: Array[SimTypes.SquadState], role_mask: int) -> SimTypes.SquadState:
	var best: SimTypes.SquadState = null
	var best_score: float = INF
	for cand: SimTypes.SquadState in enemies:
		if ((1 << cand.role) & role_mask) == 0:
			continue
		var hp_ratio: float = clampf(cand.total_hp / maxf(cand.max_total_hp, 1.0), 0.0, 1.0)
		var dist: float = origin.distance_to(cand.center_pos)
		var score: float = dist - (1.0 - hp_ratio) * 42.0 - (24.0 if (cand.role == SimTypes.UnitRole.SPEAR and dist <= ARCHER_ENGAGE_DIST) else 0.0)
		if score < best_score:
			best_score = score
			best = cand
	return best

func _pick_cavalry_target(origin: Vector2, flank_sign: float, my_center: Vector2, forward_dir: Vector2, enemies: Array[SimTypes.SquadState], has_archers: bool) -> SimTypes.SquadState:
	var best: SimTypes.SquadState = null
	var best_score: float = INF
	for cand: SimTypes.SquadState in enemies:
		if has_archers and cand.role != SimTypes.UnitRole.ARCHER:
			continue
		var dist: float = origin.distance_to(cand.center_pos)
		var score: float = (dist + cand.center_pos.y * (-flank_sign) * 0.25) if has_archers else (-(cand.center_pos - my_center).dot(forward_dir) + dist * 0.15)
		if score < best_score:
			best_score = score
			best = cand
	return best

func _find_nearest(origin: Vector2, enemies: Array[SimTypes.SquadState], role_mask: int) -> SimTypes.SquadState:
	var best: SimTypes.SquadState = null
	var best_dist_sq: float = INF
	for sq: SimTypes.SquadState in enemies:
		if ((1 << sq.role) & role_mask) == 0:
			continue
		var d_sq: float = origin.distance_squared_to(sq.center_pos)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = sq
	return best

func _clamp_to_map(pos: Vector2) -> Vector2:
	return Vector2(clampf(pos.x, MAP_MARGIN, SimTypes.MAP_WIDTH - MAP_MARGIN), clampf(pos.y, MAP_MARGIN, SimTypes.MAP_HEIGHT - MAP_MARGIN))

func _order_move(world: SimulationWorld, team: int, squad: SimTypes.SquadState, target_pos: Vector2) -> void:
	if squad.order_type == SimTypes.OrderType.MOVE and squad.order_pos.distance_squared_to(target_pos) <= MOVE_REISSUE_DIST_SQ:
		return
	_tmp_ids.resize(1)
	_tmp_ids[0] = squad.squad_id
	world.issue_move_order(team, _tmp_ids, target_pos)

func _order_attack(world: SimulationWorld, team: int, squad: SimTypes.SquadState, target: SimTypes.SquadState) -> void:
	if squad.order_type == SimTypes.OrderType.ATTACK_TARGET and squad.target_enemy_squad_id == target.squad_id:
		return
	_tmp_ids.resize(1)
	_tmp_ids[0] = squad.squad_id
	world.issue_attack_squad_order(team, _tmp_ids, target.squad_id)
