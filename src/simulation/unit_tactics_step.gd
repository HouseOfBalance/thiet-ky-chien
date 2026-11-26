class_name UnitTacticsStep
extends RefCounted

# Bộ xử lý chiến thuật từng đơn vị mỗi bước mô phỏng cho 8 Binh chủng + Dân phu + Tướng (100% Headless-Pure).
var _neighbor_uids: Array[int] = []
var _query_uids: Array[int] = []
func step_single_unit(u: SimTypes.UnitState, dt: float, world: SimulationWorld) -> void:
	if u == null or not u.active or u.hp <= 0.0 or world == null:
		return
	var cd_dt: float = dt * (1.25 if u.warcry_timer > 0.0 else 1.0)
	u.prev_pos = u.pos; u.attack_cooldown = maxf(0.0, u.attack_cooldown - cd_dt); u.anim_swing_timer = maxf(0.0, u.anim_swing_timer - dt)
	u.hit_flash_timer = maxf(0.0, u.hit_flash_timer - dt); u.charge_cooldown = maxf(0.0, u.charge_cooldown - dt); u.slow_timer = maxf(0.0, u.slow_timer - dt)
	u.warcry_timer = maxf(0.0, u.warcry_timer - dt); u.aegis_timer = maxf(0.0, u.aegis_timer - dt); u.stun_timer = maxf(0.0, u.stun_timer - dt)
	u.heal_cooldown = maxf(0.0, u.heal_cooldown - dt)
	if u.stun_timer > 0.0:
		u.vel = Vector2.ZERO
		return
	var w_obj: Object = world; var econ_var: Variant = w_obj.get(&"economy")
	var econ: Object = (econ_var as Object) if econ_var is Object else null
	var full_match: bool = bool(w_obj.get(&"is_full_match")); var bloodlust: bool = bool(econ.get(&"bloodlust_active")) if econ != null else false
	if u.role == SimTypes.UnitRole.WORKER:
		_step_worker(u, dt, world, econ, bloodlust)
		return
	var def: UnitDef = world.combat.get_unit_def(u.role)
	if def != null and def.heal_per_sec > 0.0 and u.heal_cooldown <= 0.0:
		_step_mystic_heal(u, def.heal_per_sec, world)
	var base_rng: float = u.attack_range * (SimTypes.HIGH_GROUND_RANGE_MULT if (u.is_ranged and u.on_high_ground) else 1.0)
	var eff_dmg: float = u.attack_damage * (SimTypes.HIGH_GROUND_DMG_MULT if (u.is_ranged and u.on_high_ground) else 1.0)
	var min_rng: float = maxf(u.min_attack_range, def.min_attack_range if def != null else 0.0)
	var charge_spd: float = (def.charge_speed_bonus if def != null else 1.38) if (u.has_charge and u.charge_ready) else 1.0
	var buff_spd_mult: float = (0.80 if u.slow_timer > 0.0 else 1.0) * (1.35 if u.warcry_timer > 0.0 else 1.0) * charge_spd
	var sq: SimTypes.SquadState = world.get_squad(u.squad_id); var sq_active: bool = sq != null and sq.active
	var sq_goal: Vector2 = sq.order_pos if sq_active else u.pos
	var slot_pos: Vector2 = _clamp_map(sq_goal + u.slot_offset, u.radius); u.goal_pos = slot_pos
	var marching: bool = sq_active and (sq.order_type == SimTypes.OrderType.MOVE or sq.order_type == SimTypes.OrderType.FORMATION_MOVE) and u.pos.distance_squared_to(slot_pos) > 1024.0
	var target_sock: EconomyTypes.SocketState = _get_ordered_enemy_socket(econ, sq, u.team) if (sq_active and sq.order_type == SimTypes.OrderType.ATTACK_BUILDING) else null
	var target: SimTypes.UnitState = _find_nearest_enemy_unit(u, maxf(def.aggro_radius if def != null else 210.0, base_rng + 20.0), world) if (not marching and target_sock == null) else null
	if target_sock == null and target == null and not marching and full_match and econ != null:
		target_sock = _find_nearest_enemy_socket(econ, u.pos, u.team, 170.0)
	u.target_uid = target.uid if target != null else -1; u.target_socket_id = target_sock.socket_id if target_sock != null else -1
	if target_sock != null:
		_step_attack_building(u, def, target_sock, base_rng, eff_dmg, buff_spd_mult, bloodlust, econ, dt, world)
		return
	var unit_eff_rng: float = base_rng if (target == null or u.is_ranged) else maxf(base_rng, u.radius + target.radius + 6.0)
	var dist_u: float = u.pos.distance_to(target.pos) if target != null else INF
	var blind_spot: bool = target != null and min_rng > 0.0 and dist_u < min_rng; var in_range: bool = target != null and dist_u <= unit_eff_rng and not blind_spot
	var flow_dir: Vector2 = Vector2.ZERO
	if target != null and not in_range and not blind_spot:
		flow_dir = world.flow_field.sample_flow_for_squad(u.squad_id, sq_goal, u.pos) if (sq_active and sq.order_type == SimTypes.OrderType.ATTACK_TARGET and u.pos.distance_squared_to(target.pos) > 14400.0) else (target.pos - u.pos).normalized()
	elif target == null and sq_active and u.pos.distance_squared_to(slot_pos) > 16.0:
		flow_dir = world.flow_field.sample_flow_for_squad(u.squad_id, sq_goal, u.pos)
	_neighbor_uids.clear(); var _nq: int = world.spatial_hash.query_radius(u.pos, 56.0, world.units, -1, _neighbor_uids)
	var hold_ranged: bool = (in_range and u.is_ranged) or blind_spot
	var vel: Vector2 = world.steering.compute_velocity(u, flow_dir, u.pos if hold_ranged else slot_pos, _neighbor_uids, world.units, world.obstacles, null if hold_ranged else target, 0.0 if hold_ranged else buff_spd_mult, dt)
	u.vel = Vector2.ZERO if hold_ranged else (vel * 0.2 if in_range else vel); u.pos = world.steering.clamp_and_resolve_position(u.pos + u.vel * dt, u.radius, world.obstacles)
	_update_run_and_charge(u, def, dt, in_range)
	var dist_after: float = u.pos.distance_to(target.pos) if target != null else INF
	if target != null and dist_after <= unit_eff_rng and (min_rng <= 0.0 or dist_after >= min_rng):
		u.behavior = SimTypes.UnitBehaviorState.ATTACKING; u.facing = (target.pos - u.pos).normalized() if u.pos.distance_squared_to(target.pos) > 0.001 else u.facing
		if u.attack_cooldown <= 0.0:
			u.attack_cooldown = maxf(u.attack_interval, 0.1); u.anim_swing_timer = 0.28
			if u.is_ranged:
				var p_spd: float = def.projectile_speed if def != null else 400.0
				var aim_pos: Vector2 = _clamp_map(target.pos + target.vel * clampf(dist_after / maxf(p_spd, 1.0) * 0.45, 0.0, 0.4), 8.0)
				var proj_id: int = _fire_ballistic(world, econ, bloodlust, u, def, aim_pos, target.uid, -1, eff_dmg)
				if proj_id >= 0:
					world.events.emit_ranged_shot(u.uid, proj_id, u.team, u.pos, aim_pos)
			else:
				var is_charge_hit: bool = u.has_charge and u.charge_ready; var target_thorns: bool = target.aegis_timer > 0.0
				var kb_dir: Vector2 = (target.pos - u.pos).normalized() if u.pos.distance_squared_to(target.pos) > 0.0001 else u.facing
				world.events.emit_melee_swing(u.uid, target.uid, u.team, u.role, u.pos, target.pos, is_charge_hit)
				var _dmg: float = world.combat.apply_damage(target, u.role, eff_dmg, false, is_charge_hit, world.events)
				var has_kb: bool = (def != null and def.knockback_distance > 0.0) or u.role == SimTypes.UnitRole.HEAVY_CAV
				if target.active and target.hp > 0.0 and has_kb and (is_charge_hit or u.warcry_timer > 0.0) and target.role != SimTypes.UnitRole.HERO and target.role != SimTypes.UnitRole.SIEGE:
					target.pos = world.steering.clamp_and_resolve_position(target.pos + kb_dir * 24.0, target.radius, world.obstacles)
				if target_thorns and u.active and u.hp > 0.0:
					var _ref: float = world.combat.apply_damage(u, target.role, eff_dmg * 0.25, false, false, world.events)
				if is_charge_hit:
					u.charge_ready = false; u.charge_timer = 0.0; u.charge_cooldown = def.charge_cooldown_time if def != null else 5.5
	else:
		var spd_now: float = u.vel.length()
		u.behavior = SimTypes.UnitBehaviorState.ENGAGING if (target != null and not blind_spot) else (SimTypes.UnitBehaviorState.MOVING if spd_now > 5.0 else SimTypes.UnitBehaviorState.IDLE)
		u.facing = u.vel.normalized() if spd_now > 5.0 else (sq.order_facing if (target == null and sq_active and sq.order_facing.length_squared() > 0.001) else u.facing)
func _step_worker(u: SimTypes.UnitState, dt: float, world: SimulationWorld, econ: Object, bloodlust: bool) -> void:
	u.target_uid = -1; u.target_socket_id = -1
	var home_sock: EconomyTypes.SocketState = _get_socket(econ, u.home_socket_id)
	if home_sock == null:
		u.vel = Vector2.ZERO; u.behavior = SimTypes.UnitBehaviorState.IDLE
		return
	var mine_pos: Vector2 = home_sock.pos; var keep_pos: Vector2 = MapLayout1v1.get_keep_pos(u.team)
	var goal: Vector2 = keep_pos if u.carrying_resource else mine_pos; u.goal_pos = goal
	var flow_dir: Vector2 = world.flow_field.sample_flow_for_squad(-1, goal, u.pos) if u.pos.distance_squared_to(goal) > 2500.0 else (goal - u.pos).normalized()
	_neighbor_uids.clear(); var _nq: int = world.spatial_hash.query_radius(u.pos, 48.0, world.units, -1, _neighbor_uids)
	var spd_mult: float = (0.80 if u.slow_timer > 0.0 else 1.0) * (1.35 if u.warcry_timer > 0.0 else 1.0)
	u.vel = world.steering.compute_velocity(u, flow_dir, goal, _neighbor_uids, world.units, world.obstacles, null, spd_mult, dt)
	u.pos = world.steering.clamp_and_resolve_position(u.pos + u.vel * dt, u.radius, world.obstacles)
	var spd: float = u.vel.length()
	u.run_phase = fmod(u.run_phase + dt * (spd / maxf(u.move_speed, 1.0)) * 9.5, TAU) if spd > 8.0 else u.run_phase
	u.behavior = SimTypes.UnitBehaviorState.MOVING if spd > 5.0 else SimTypes.UnitBehaviorState.IDLE; u.facing = u.vel.normalized() if spd > 5.0 else u.facing
	if not u.carrying_resource and u.pos.distance_to(mine_pos) <= _reach_radius(mine_pos, 52.0, u.radius, world.obstacles):
		u.carrying_resource = true
	elif u.carrying_resource and u.pos.distance_to(keep_pos) <= _reach_radius(keep_pos, 76.0, u.radius, world.obstacles):
		u.carrying_resource = false
		var te: EconomyTypes.TeamEconomy = _resolve_team_econ(econ, u.team)
		var is_aldric: bool = u.commander_id == SimTypes.CommanderId.ALDRIC or (te != null and te.commander_id == SimTypes.CommanderId.ALDRIC)
		var gain: float = (12.0 if home_sock.is_gold_mine else 14.0) * (1.15 if is_aldric else 1.0) * (0.50 if bloodlust else 1.0)
		if te != null and home_sock.is_gold_mine:
			te.gold += gain; te.total_gold_gathered += gain
		elif te != null:
			te.rations += gain; te.total_rations_gathered += gain
func _step_mystic_heal(u: SimTypes.UnitState, heal_amt: float, world: SimulationWorld) -> void:
	_query_uids.clear()
	if world.spatial_hash._active_cell_count > 0:
		var _hq: int = world.spatial_hash.query_radius(u.pos, 165.0, world.units, u.team, _query_uids)
	else:
		for i: int in range(world.units.size()):
			_query_uids.append(i)
	var best_ally: SimTypes.UnitState = null; var best_ratio: float = 1.0; var rad_sq: float = 165.0 * 165.0
	for i: int in range(_query_uids.size()):
		var uid: int = _query_uids[i]
		if uid >= 0 and uid < world.units.size():
			var ally: SimTypes.UnitState = world.units[uid]
			if ally != null and ally.active and ally.hp > 0.0 and ally.team == u.team and ally.hp < ally.max_hp and u.pos.distance_squared_to(ally.pos) <= rad_sq:
				var ratio: float = ally.hp / maxf(ally.max_hp, 1.0)
				if ratio < best_ratio or best_ally == null:
					best_ratio = ratio; best_ally = ally
	if best_ally != null:
		var healed: float = minf(heal_amt, best_ally.max_hp - best_ally.hp)
		best_ally.hp += healed; u.heal_cooldown = 1.0; world.events.emit_unit_healed(best_ally.uid, best_ally.team, best_ally.pos, healed)
func _step_attack_building(u: SimTypes.UnitState, def: UnitDef, sock: EconomyTypes.SocketState, base_rng: float, eff_dmg: float, buff_spd_mult: float, bloodlust: bool, econ: Object, dt: float, world: SimulationWorld) -> void:
	var bldg_reach: float = (base_rng if u.is_ranged else maxf(base_rng, u.radius + 8.0)) + sock.radius
	var in_bldg: bool = u.pos.distance_to(sock.pos) <= bldg_reach; var to_sock: Vector2 = sock.pos - u.pos
	var dir_from_sock: Vector2 = (-to_sock).normalized() if to_sock.length_squared() > 0.001 else Vector2.LEFT
	var stand_r: float = maxf(sock.radius + u.radius + 4.0, bldg_reach - 18.0) if u.is_ranged else (sock.radius + u.radius + 2.0)
	var spread: float = 0.0 if u.is_ranged else (float(u.uid % 7) - 3.0) * 0.22
	var approach_pos: Vector2 = _clamp_map(sock.pos + dir_from_sock.rotated(spread) * stand_r, u.radius)
	var flow_dir: Vector2 = Vector2.ZERO if in_bldg else (world.flow_field.sample_flow_for_squad(u.squad_id, sock.pos, u.pos) if to_sock.length_squared() > 14400.0 else to_sock.normalized())
	_neighbor_uids.clear(); var _nq: int = world.spatial_hash.query_radius(u.pos, 56.0, world.units, -1, _neighbor_uids)
	var hold: bool = in_bldg and u.is_ranged
	var vel: Vector2 = world.steering.compute_velocity(u, flow_dir, u.pos if hold else approach_pos, _neighbor_uids, world.units, world.obstacles, null, 0.0 if hold else buff_spd_mult, dt)
	u.vel = Vector2.ZERO if hold else (vel * 0.2 if in_bldg else vel); u.pos = world.steering.clamp_and_resolve_position(u.pos + u.vel * dt, u.radius, world.obstacles)
	_update_run_and_charge(u, def, dt, in_bldg)
	if u.pos.distance_to(sock.pos) <= bldg_reach:
		u.behavior = SimTypes.UnitBehaviorState.ATTACKING; u.facing = (sock.pos - u.pos).normalized() if u.pos.distance_squared_to(sock.pos) > 0.001 else u.facing
		if u.attack_cooldown <= 0.0:
			u.attack_cooldown = maxf(u.attack_interval, 0.1); u.anim_swing_timer = 0.28
			if u.is_ranged:
				var aim_b: Vector2 = _clamp_map(sock.pos, 8.0)
				var pid: int = _fire_ballistic(world, econ, bloodlust, u, def, aim_b, -1, sock.socket_id, eff_dmg)
				if pid >= 0:
					world.events.emit_ranged_shot(u.uid, pid, u.team, u.pos, aim_b)
			else:
				var chg_b: bool = u.has_charge and u.charge_ready
				world.events.emit_melee_swing(u.uid, -1, u.team, u.role, u.pos, sock.pos, chg_b)
				var b_mult: float = u.vs_building_mult if not is_equal_approx(u.vs_building_mult, 1.0) else (def.vs_building_mult if def != null else 1.0)
				var c_mult: float = (def.charge_damage_mult if def != null else 1.8) if chg_b else 1.0
				var _bd: float = world.combat.apply_building_damage(sock, u.team, u.role, eff_dmg * c_mult, b_mult, bloodlust, world.events)
				if chg_b:
					u.charge_ready = false; u.charge_timer = 0.0; u.charge_cooldown = def.charge_cooldown_time if def != null else 5.5
	else:
		u.behavior = SimTypes.UnitBehaviorState.ENGAGING; u.facing = u.vel.normalized() if u.vel.length_squared() > 25.0 else u.facing
func _fire_ballistic(world: SimulationWorld, econ: Object, bloodlust: bool, u: SimTypes.UnitState, def: UnitDef, aim_pos: Vector2, target_uid: int, target_socket_id: int, dmg: float) -> int:
	world.projectile_sim.bloodlust_flag = bloodlust
	if econ != null and world.projectile_sim.sockets_ref.is_empty():
		var sv: Variant = econ.get(&"sockets")
		if sv is Array:
			var raw_s: Array = sv
			for i: int in range(raw_s.size()):
				var st: EconomyTypes.SocketState = raw_s[i] as EconomyTypes.SocketState
				if st != null:
					world.projectile_sim.sockets_ref.append(st)
	var p_spd: float = def.projectile_speed if def != null else 400.0; var arc_h: float = def.projectile_arc_height if def != null else 68.0
	var hit_r: float = def.projectile_hit_radius if def != null else 16.0; var aoe_r: float = maxf(u.aoe_radius, def.aoe_radius if def != null else 0.0)
	var slow: bool = def.applies_slow if def != null else (u.role == SimTypes.UnitRole.MYSTIC)
	return world.projectile_sim.spawn_ballistic(u.team, u.uid, u.role, u.pos, aim_pos, target_uid, target_socket_id, dmg, p_spd, arc_h, hit_r, aoe_r, slow, u.on_high_ground, world.events)
func _update_run_and_charge(u: SimTypes.UnitState, def: UnitDef, dt: float, in_range: bool) -> void:
	var spd: float = u.vel.length()
	u.run_phase = fmod(u.run_phase + dt * (spd / maxf(u.move_speed, 1.0)) * 9.5, TAU) if spd > 8.0 else u.run_phase
	if u.has_charge and def != null:
		if u.charge_cooldown <= 0.0 and spd >= u.move_speed * 0.55:
			u.charge_timer += dt; u.charge_ready = u.charge_timer >= def.charge_windup_time
		elif spd < u.move_speed * 0.35 and not in_range:
			u.charge_timer = maxf(0.0, u.charge_timer - dt * 2.0); u.charge_ready = u.charge_ready and u.charge_timer > 0.0
func _find_nearest_enemy_unit(u: SimTypes.UnitState, search_r: float, world: SimulationWorld) -> SimTypes.UnitState:
	var enemy_team: int = SimTypes.Team.RED if u.team == SimTypes.Team.BLUE else SimTypes.Team.BLUE
	if world.spatial_hash._active_cell_count > 0:
		var near_uid: int = world.spatial_hash.find_nearest_enemy(u.pos, search_r, enemy_team, world.units)
		if near_uid >= 0 and near_uid < world.units.size():
			var cand: SimTypes.UnitState = world.units[near_uid]
			if cand != null and cand.active and cand.hp > 0.0 and (not cand.hidden_in_brush or u.pos.distance_to(cand.pos) <= SimTypes.BRUSH_REVEAL_DIST):
				return cand
	var best: SimTypes.UnitState = null; var best_d2: float = INF
	for i: int in range(world.units.size()):
		var e: SimTypes.UnitState = world.units[i]
		if e != null and e.active and e.hp > 0.0 and e.team == enemy_team and (not e.hidden_in_brush or u.pos.distance_to(e.pos) <= SimTypes.BRUSH_REVEAL_DIST):
			var lim: float = search_r + e.radius; var d2: float = u.pos.distance_squared_to(e.pos)
			if d2 <= lim * lim and d2 < best_d2:
				best_d2 = d2; best = e
	return best
func _get_socket(econ: Object, socket_id: int) -> EconomyTypes.SocketState:
	var sv: Variant = econ.get(&"sockets") if (econ != null and socket_id >= 0) else null
	if sv is Array:
		var arr: Array = sv
		return (arr[socket_id] as EconomyTypes.SocketState) if socket_id < arr.size() else null
	return null
func _get_ordered_enemy_socket(econ: Object, sq: SimTypes.SquadState, team: int) -> EconomyTypes.SocketState:
	var sock: EconomyTypes.SocketState = _get_socket(econ, sq.target_socket_id)
	return sock if (sock != null and sock.is_alive() and sock.team_owner >= 0 and sock.team_owner != team) else _find_nearest_enemy_socket(econ, sq.order_pos, team, 96.0)
func _find_nearest_enemy_socket(econ: Object, pos: Vector2, team: int, max_dist: float) -> EconomyTypes.SocketState:
	var sv: Variant = econ.get(&"sockets") if econ != null else null
	if not (sv is Array):
		return null
	var arr: Array = sv; var best: EconomyTypes.SocketState = null; var best_d2: float = max_dist * max_dist
	for i: int in range(arr.size()):
		var s: EconomyTypes.SocketState = arr[i] as EconomyTypes.SocketState
		if s != null and s.is_alive() and s.team_owner >= 0 and s.team_owner != team and pos.distance_squared_to(s.pos) <= best_d2:
			best_d2 = pos.distance_squared_to(s.pos); best = s
	return best
func _resolve_team_econ(econ: Object, team: int) -> EconomyTypes.TeamEconomy:
	if econ == null:
		return null
	var props: Array[Dictionary] = econ.get_property_list()
	for i: int in range(props.size()):
		var pname: String = String(props[i].get("name", ""))
		var val: Variant = econ.get(StringName(pname)) if not pname.is_empty() else null
		if val is EconomyTypes.TeamEconomy and (val as EconomyTypes.TeamEconomy).team == team:
			return val as EconomyTypes.TeamEconomy
		if val is Array:
			var arr: Array = val
			for j: int in range(arr.size()):
				var item: Variant = arr[j]
				if item is EconomyTypes.TeamEconomy and (item as EconomyTypes.TeamEconomy).team == team:
					return item as EconomyTypes.TeamEconomy
	return null
func _reach_radius(goal: Vector2, base_reach: float, unit_r: float, obstacles: Array[SimTypes.ObstacleDef]) -> float:
	for i: int in range(obstacles.size()):
		var obs: SimTypes.ObstacleDef = obstacles[i]
		if obs != null and obs.center.distance_squared_to(goal) <= 16.0:
			return maxf(base_reach, obs.radius + unit_r + 8.0)
	return base_reach
func _clamp_map(p: Vector2, margin: float) -> Vector2:
	return Vector2(clampf(p.x, margin, SimTypes.MAP_WIDTH - margin), clampf(p.y, margin, SimTypes.MAP_HEIGHT - margin))
