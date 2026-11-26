class_name EconomySystem
extends RefCounted
# Hệ thống Kinh tế "Tinh thần AOE" Mobile (100% Headless-Pure): Thu nhập căn cứ, Dân phu tự động, Xây dựng, Lên Đời & Thánh Tích.
var team_econ: Array[EconomyTypes.TeamEconomy] = []
var sockets: Array[EconomyTypes.SocketState] = []
var relic: EconomyTypes.RelicPoint = EconomyTypes.RelicPoint.new()
var bloodlust_active: bool = false
var match_over: bool = false
var winner_team: int = -1
var win_reason: String = ""
func _init() -> void:
	var blue: EconomyTypes.TeamEconomy = EconomyTypes.TeamEconomy.new(); var red: EconomyTypes.TeamEconomy = EconomyTypes.TeamEconomy.new()
	blue.reset(SimTypes.Team.BLUE, SimTypes.CommanderId.VAELOR); red.reset(SimTypes.Team.RED, SimTypes.CommanderId.VAELOR)
	team_econ = [blue, red]; relic = EconomyTypes.RelicPoint.new()
func setup_match(blue_cmd: int, red_cmd: int, p_sockets: Array[EconomyTypes.SocketState], p_relic: EconomyTypes.RelicPoint) -> void:
	if team_econ.size() < 2: _init()
	for t: int in range(2):
		var cmd: int = blue_cmd if t == 0 else red_cmd
		team_econ[t].reset(t, cmd); team_econ[t].skill_max_cooldown = CommanderRules.get_skill_cooldown(cmd, team_econ[t])
	sockets.assign(p_sockets); relic = p_relic if p_relic != null else EconomyTypes.RelicPoint.new()
	bloodlust_active = false; match_over = false; winner_team = -1; win_reason = ""
func get_econ(team: int) -> EconomyTypes.TeamEconomy:
	return team_econ[team] if (team >= 0 and team < team_econ.size()) else null
func find_socket_at(world_pos: Vector2, max_dist: float = 68.0) -> int:
	var best_id: int = -1; var best_d2: float = maxf(0.0, max_dist) * maxf(0.0, max_dist)
	for sock: EconomyTypes.SocketState in sockets:
		if sock != null and sock.pos.distance_squared_to(world_pos) <= best_d2: best_d2 = sock.pos.distance_squared_to(world_pos); best_id = sock.socket_id
	return best_id
func can_build_on_socket(team: int, socket_id: int, building_type: int) -> bool:
	var econ: EconomyTypes.TeamEconomy = get_econ(team); var sock: EconomyTypes.SocketState = _get_socket(socket_id)
	if match_over or econ == null or sock == null or sock.building_type != EconomyTypes.BuildingType.NONE: return false
	var ok: bool = false
	if sock.kind == EconomyTypes.SocketKind.BASE_BUILD: ok = sock.team_owner == team and ((building_type == EconomyTypes.BuildingType.BARRACKS or building_type == EconomyTypes.BuildingType.ARCHERY_RANGE or building_type == EconomyTypes.BuildingType.WATCHTOWER) or ((building_type == EconomyTypes.BuildingType.STABLE or building_type == EconomyTypes.BuildingType.SANCTUM_SIEGE) and econ.age >= 2))
	elif sock.kind == EconomyTypes.SocketKind.RESOURCE_MINE: ok = (sock.team_owner == team or sock.team_owner == -1) and building_type == EconomyTypes.BuildingType.MINE_CAMP
	elif sock.kind == EconomyTypes.SocketKind.HIGH_OUTPOST: ok = building_type == EconomyTypes.BuildingType.WATCHTOWER
	var cost: Vector2i = EconomyTypes.get_building_cost(building_type)
	return ok and econ.rations >= float(cost.x) and econ.gold >= float(cost.y)
func try_build_on_socket(team: int, socket_id: int, building_type: int, events: SimEvents) -> bool:
	if not can_build_on_socket(team, socket_id, building_type): return false
	var econ: EconomyTypes.TeamEconomy = get_econ(team); var sock: EconomyTypes.SocketState = _get_socket(socket_id); var cost: Vector2i = EconomyTypes.get_building_cost(building_type)
	var max_hp: float = EconomyTypes.get_building_max_hp(building_type) * (1.15 if econ.doctrine_age2 == EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD else 1.0)
	econ.rations -= float(cost.x); econ.gold -= float(cost.y); sock.team_owner = team; sock.building_type = building_type; sock.max_hp = max_hp; sock.hp = max_hp; sock.attack_cooldown = 0.0
	if building_type == EconomyTypes.BuildingType.MINE_CAMP:
		sock.worker_uids = PackedInt32Array([-1, -1, -1]); sock.worker_respawn_timers = [0.0, 0.0, 0.0]
	if events != null: events.emit_building_changed(sock.socket_id, team, building_type, sock.hp, sock.max_hp)
	return true
func has_building(team: int, building_type: int) -> bool:
	for sock: EconomyTypes.SocketState in sockets:
		if sock != null and sock.team_owner == team and sock.building_type == building_type and sock.hp > 0.0: return true
	return false
func can_train_role(team: int, role: int, def: UnitDef) -> bool:
	var econ: EconomyTypes.TeamEconomy = get_econ(team)
	var req: int = EconomyTypes.BuildingType.BARRACKS if (role == SimTypes.UnitRole.SHIELD or role == SimTypes.UnitRole.SPEAR) else (EconomyTypes.BuildingType.ARCHERY_RANGE if (role == SimTypes.UnitRole.ARCHER or role == SimTypes.UnitRole.CROSSBOW) else (EconomyTypes.BuildingType.STABLE if (role == SimTypes.UnitRole.CAVALRY or role == SimTypes.UnitRole.HEAVY_CAV) else (EconomyTypes.BuildingType.SANCTUM_SIEGE if (role == SimTypes.UnitRole.MYSTIC or role == SimTypes.UnitRole.SIEGE) else EconomyTypes.BuildingType.NONE)))
	if match_over or def == null or econ == null or req == EconomyTypes.BuildingType.NONE or econ.age < def.required_age or not has_building(team, req): return false
	var cost: Vector2i = CommanderRules.get_adjusted_unit_cost(def, econ)
	return econ.rations >= float(cost.x) and econ.gold >= float(cost.y)
func try_spend_unit_cost(team: int, role: int, def: UnitDef) -> bool:
	if not can_train_role(team, role, def): return false
	var econ: EconomyTypes.TeamEconomy = get_econ(team); var cost: Vector2i = CommanderRules.get_adjusted_unit_cost(def, econ)
	econ.rations -= float(cost.x); econ.gold -= float(cost.y); econ.units_trained += maxi(1, def.squad_size)
	return true
func can_start_age_up(team: int) -> bool:
	var econ: EconomyTypes.TeamEconomy = get_econ(team)
	if match_over or econ == null or econ.age >= 3 or econ.researching_age != 0: return false
	var cost: Vector2i = EconomyTypes.get_age_up_cost(econ.age + 1)
	return econ.rations >= float(cost.x) and econ.gold >= float(cost.y)
func start_age_up(team: int, doctrine_id: int) -> bool:
	if not can_start_age_up(team): return false
	var econ: EconomyTypes.TeamEconomy = get_econ(team); var target: int = econ.age + 1; var doc: int = doctrine_id
	if target == 2 and doc != EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD and doc != EconomyTypes.AgeDoctrine.AGE2_SWIFT_RAIDERS: doc = EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD
	elif target == 3 and doc != EconomyTypes.AgeDoctrine.AGE3_SIEGE_MASTERY and doc != EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR: doc = EconomyTypes.AgeDoctrine.AGE3_SIEGE_MASTERY
	var cost: Vector2i = EconomyTypes.get_age_up_cost(target)
	econ.rations -= float(cost.x); econ.gold -= float(cost.y); econ.researching_age = target; econ.pending_doctrine = doc
	econ.age_duration = CommanderRules.get_age_research_duration(target, econ.commander_id); econ.age_timer = econ.age_duration
	return true
func step_economy(dt: float, sim_time: float, units: Array[SimTypes.UnitState], spatial_hash: SpatialHash, projectile_sim: ProjectileSim, events: SimEvents, spawn_unit_cb: Callable) -> void:
	if match_over or _check_victory(sim_time, events): return
	if not bloodlust_active and sim_time >= EconomyTypes.BLOODLUST_START_SEC:
		bloodlust_active = true
		if events != null: events.emit_bloodlust_started()
	if dt <= 0.0: return
	for econ: EconomyTypes.TeamEconomy in team_econ: _step_team_econ(econ, dt, units, events, spawn_unit_cb)
	_step_sockets(dt, units, spatial_hash, projectile_sim, events, spawn_unit_cb)
	_step_relic(dt, units); _check_victory(sim_time, events)
func _step_team_econ(econ: EconomyTypes.TeamEconomy, dt: float, units: Array[SimTypes.UnitState], events: SimEvents, spawn_unit_cb: Callable) -> void:
	econ.rations += 3.5 * dt; econ.total_rations_gathered += 3.5 * dt; econ.gold += 2.0 * dt; econ.total_gold_gathered += 2.0 * dt
	var spawn_hero_now: bool = false
	if econ.researching_age > 0:
		econ.age_timer -= dt
		if econ.age_timer <= 0.0:
			var new_age: int = econ.researching_age; var doc: int = econ.pending_doctrine
			econ.age = new_age; econ.researching_age = 0; econ.pending_doctrine = EconomyTypes.AgeDoctrine.NONE; econ.age_timer = 0.0
			_apply_doctrine(econ, new_age, doc, units, events); spawn_hero_now = (new_age == 2)
			if events != null: events.emit_age_up_completed(econ.team, new_age, doc)
	if econ.age >= 2 and econ.hero_uid >= 0 and not _unit_ok(units, econ.hero_uid, econ.team, SimTypes.UnitRole.HERO): econ.hero_uid = -1; econ.hero_respawn_timer = 28.0
	elif econ.age >= 2 and econ.hero_uid < 0 and econ.hero_respawn_timer > 0.0: econ.hero_respawn_timer -= dt; spawn_hero_now = spawn_hero_now or econ.hero_respawn_timer <= 0.0
	if spawn_hero_now:
		econ.hero_respawn_timer = 0.0
		var hid: int = _spawn_unit(spawn_unit_cb, econ.team, SimTypes.UnitRole.HERO, MapLayout1v1.get_rally_pos(econ.team, MapLayout1v1.get_keep_pos(econ.team)), -1, econ.commander_id, units, events)
		if hid >= 0: econ.hero_uid = hid; CommanderRules.configure_hero_state(units[hid], econ.team, econ.commander_id, units[hid].pos); CommanderRules.apply_spawn_bonuses(units[hid], econ)
func _apply_doctrine(econ: EconomyTypes.TeamEconomy, new_age: int, doc: int, units: Array[SimTypes.UnitState], events: SimEvents) -> void:
	if new_age == 2:
		econ.doctrine_age2 = doc
		if doc == EconomyTypes.AgeDoctrine.AGE2_SWIFT_RAIDERS: econ.gold += 70.0; econ.total_gold_gathered += 70.0
		elif doc == EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD:
			for sock: EconomyTypes.SocketState in sockets:
				if sock != null and sock.team_owner == econ.team and sock.is_alive():
					sock.max_hp *= 1.15; sock.hp *= 1.15
					if events != null: events.emit_building_changed(sock.socket_id, econ.team, sock.building_type, sock.hp, sock.max_hp)
	elif new_age == 3:
		econ.doctrine_age3 = doc; econ.skill_max_cooldown = CommanderRules.get_skill_cooldown(econ.commander_id, econ); econ.skill_cooldown = minf(econ.skill_cooldown, econ.skill_max_cooldown)
	for u: SimTypes.UnitState in units:
		if u != null and u.active and u.hp > 0.0 and u.team == econ.team:
			if doc == EconomyTypes.AgeDoctrine.AGE2_SWIFT_RAIDERS and (u.role == SimTypes.UnitRole.CAVALRY or u.role == SimTypes.UnitRole.HEAVY_CAV): u.move_speed *= CommanderRules.DOCTRINE_SWIFT_CAV_SPEED_MULT
			elif doc == EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR and u.role != SimTypes.UnitRole.WORKER: u.max_hp *= CommanderRules.DOCTRINE_ROYAL_VALOR_HP_MULT; u.hp *= CommanderRules.DOCTRINE_ROYAL_VALOR_HP_MULT
			elif doc == EconomyTypes.AgeDoctrine.AGE3_SIEGE_MASTERY and (u.role == SimTypes.UnitRole.CROSSBOW or u.role == SimTypes.UnitRole.SIEGE): u.attack_range *= CommanderRules.DOCTRINE_SIEGE_MASTERY_MULT; u.attack_damage *= CommanderRules.DOCTRINE_SIEGE_MASTERY_MULT
func _step_sockets(dt: float, units: Array[SimTypes.UnitState], spatial_hash: SpatialHash, projectile_sim: ProjectileSim, events: SimEvents, spawn_unit_cb: Callable) -> void:
	for sock: EconomyTypes.SocketState in sockets:
		if sock == null: continue
		if not sock.is_alive():
			for k: int in range(sock.worker_uids.size()):
				var wid: int = sock.worker_uids[k]; sock.worker_uids[k] = -1
				if _unit_ok(units, wid, -1, SimTypes.UnitRole.WORKER) and units[wid].home_socket_id == sock.socket_id:
					units[wid].active = false; units[wid].hp = 0.0; units[wid].behavior = SimTypes.UnitBehaviorState.DEAD
					if events != null: events.emit_unit_died(wid, -1, units[wid].team, SimTypes.UnitRole.WORKER, units[wid].pos)
			if sock.building_type != EconomyTypes.BuildingType.NONE and sock.kind != EconomyTypes.SocketKind.KEEP_MAIN:
				var old_t: int = sock.team_owner; var old_b: int = sock.building_type; sock.building_type = EconomyTypes.BuildingType.NONE
				if events != null: events.emit_building_changed(sock.socket_id, old_t, 0, 0.0, sock.max_hp); events.emit_building_destroyed(sock.socket_id, old_t, old_b, sock.pos)
			if sock.kind == EconomyTypes.SocketKind.HIGH_OUTPOST or (sock.kind == EconomyTypes.SocketKind.RESOURCE_MINE and sock.is_gold_mine): sock.team_owner = -1
			continue
		var econ: EconomyTypes.TeamEconomy = get_econ(sock.team_owner)
		if econ != null and econ.commander_id == SimTypes.CommanderId.LYRA and sock.hp < sock.max_hp: sock.hp = minf(sock.max_hp, sock.hp + CommanderRules.LYRA_BUILDING_REPAIR_PER_SEC * dt)
		if sock.building_type == EconomyTypes.BuildingType.MINE_CAMP and econ != null: _step_mine_camp(sock, econ, dt, units, events, spawn_unit_cb)
		elif sock.building_type == EconomyTypes.BuildingType.KEEP or sock.building_type == EconomyTypes.BuildingType.WATCHTOWER: _step_defensive_fire(sock, dt, units, spatial_hash, projectile_sim, events)
func _step_mine_camp(sock: EconomyTypes.SocketState, econ: EconomyTypes.TeamEconomy, dt: float, units: Array[SimTypes.UnitState], events: SimEvents, spawn_unit_cb: Callable) -> void:
	if sock.worker_uids.size() < 3 or sock.worker_respawn_timers.size() < 3: sock.worker_uids = PackedInt32Array([-1, -1, -1]); sock.worker_respawn_timers = [0.0, 0.0, 0.0]
	var drop_base: Vector2 = _get_dropoff_pos(sock); var pad: Vector2 = Vector2(24.0, 24.0)
	var dir: Vector2 = (drop_base - sock.pos).normalized() if drop_base.distance_squared_to(sock.pos) > 1.0 else Vector2.RIGHT
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	for k: int in range(EconomyTypes.WORKERS_PER_MINE):
		var mine_pt: Vector2 = (sock.pos + perp * (float(k - 1) * 14.0)).clamp(pad, SimTypes.MAP_SIZE - pad)
		var drop_pt: Vector2 = (drop_base + perp * (float(k - 1) * 14.0) - dir * (float(k) * 14.0)).clamp(pad, SimTypes.MAP_SIZE - pad)
		var uid: int = sock.worker_uids[k]
		if uid >= 0 and not (_unit_ok(units, uid, econ.team, SimTypes.UnitRole.WORKER) and units[uid].home_socket_id == sock.socket_id):
			sock.worker_uids[k] = -1; sock.worker_respawn_timers[k] = EconomyTypes.WORKER_RESPAWN_SEC; uid = -1
		if uid < 0:
			sock.worker_respawn_timers[k] = maxf(0.0, sock.worker_respawn_timers[k] - dt)
			if sock.worker_respawn_timers[k] <= 0.0:
				uid = _spawn_unit(spawn_unit_cb, econ.team, SimTypes.UnitRole.WORKER, mine_pt, sock.socket_id, econ.commander_id, units, events)
				if uid >= 0: sock.worker_uids[k] = uid; units[uid].home_socket_id = sock.socket_id; units[uid].carrying_resource = true; units[uid].pos = mine_pt; units[uid].prev_pos = mine_pt; units[uid].goal_pos = drop_pt
				else: sock.worker_respawn_timers[k] = 1.0
			if uid < 0: continue
		var u: SimTypes.UnitState = units[uid]; var goal: Vector2 = drop_pt if u.carrying_resource else mine_pt
		u.prev_pos = u.pos; u.goal_pos = goal; u.hit_flash_timer = maxf(0.0, u.hit_flash_timer - dt); u.slow_timer = maxf(0.0, u.slow_timer - dt); u.stun_timer = maxf(0.0, u.stun_timer - dt)
		if u.stun_timer <= 0.0:
			var spd: float = maxf(u.move_speed, 80.0) * (0.55 if u.slow_timer > 0.0 else 1.0)
			if u.pos.distance_squared_to(goal) > 0.01: u.facing = (goal - u.pos).normalized(); u.vel = u.facing * spd; u.pos = u.pos.move_toward(goal, spd * dt)
			u.behavior = SimTypes.UnitBehaviorState.MOVING; u.run_phase = fmod(u.run_phase + dt * 8.5, TAU)
		if u.pos.distance_squared_to(goal) <= 324.0:
			if u.carrying_resource:
				var amt: float = ((12.0 * (CommanderRules.ALDRIC_GOLD_GATHER_MULT if econ.commander_id == SimTypes.CommanderId.ALDRIC else 1.0)) if sock.is_gold_mine else 14.0) * (0.5 if bloodlust_active else 1.0)
				if sock.is_gold_mine: econ.gold += amt; econ.total_gold_gathered += amt
				else: econ.rations += amt; econ.total_rations_gathered += amt
			u.carrying_resource = not u.carrying_resource; u.goal_pos = drop_pt if u.carrying_resource else mine_pt
func _step_defensive_fire(sock: EconomyTypes.SocketState, dt: float, units: Array[SimTypes.UnitState], spatial_hash: SpatialHash, projectile_sim: ProjectileSim, events: SimEvents) -> void:
	sock.attack_cooldown = maxf(0.0, sock.attack_cooldown - dt)
	if sock.attack_cooldown > 0.0 or projectile_sim == null: return
	var is_keep: bool = sock.building_type == EconomyTypes.BuildingType.KEEP
	var rng: float = 340.0 if is_keep else (310.0 * (SimTypes.HIGH_GROUND_RANGE_MULT if sock.is_high_ground else 1.0))
	var dmg: float = 22.0 if is_keep else (16.0 * (SimTypes.HIGH_GROUND_DMG_MULT if sock.is_high_ground else 1.0))
	var enemy: int = SimTypes.Team.RED if sock.team_owner == SimTypes.Team.BLUE else SimTypes.Team.BLUE
	var tid: int = spatial_hash.find_nearest_enemy(sock.pos, rng, enemy, units) if spatial_hash != null else -1
	if tid >= 0 and tid < units.size() and units[tid] != null and units[tid].hidden_in_brush and sock.pos.distance_squared_to(units[tid].pos) > SimTypes.BRUSH_REVEAL_DIST * SimTypes.BRUSH_REVEAL_DIST: tid = -1
	if tid < 0:
		var best_d2: float = rng * rng
		for u: SimTypes.UnitState in units:
			if u != null and u.active and u.hp > 0.0 and u.team == enemy and (not u.hidden_in_brush or sock.pos.distance_squared_to(u.pos) <= SimTypes.BRUSH_REVEAL_DIST * SimTypes.BRUSH_REVEAL_DIST) and sock.pos.distance_squared_to(u.pos) <= best_d2:
				best_d2 = sock.pos.distance_squared_to(u.pos); tid = u.uid
	if tid >= 0 and tid < units.size() and units[tid] != null and units[tid].active:
		var t: SimTypes.UnitState = units[tid]; sock.attack_cooldown = 1.15 if is_keep else 1.25
		var aim: Vector2 = (t.pos + t.vel * clampf(sock.pos.distance_to(t.pos) / 455.0 * 0.35, 0.0, 0.3)).clamp(Vector2(8.0, 8.0), SimTypes.MAP_SIZE - Vector2(8.0, 8.0))
		projectile_sim.spawn_arrow(sock.team_owner, -1, SimTypes.UnitRole.ARCHER, sock.pos, aim, t.uid, dmg, 455.0, 62.0, 18.0, events)
func _step_relic(dt: float, units: Array[SimTypes.UnitState]) -> void:
	if relic == null: return
	var blue_in: bool = false; var red_in: bool = false; var r2: float = relic.radius * relic.radius; var rate: float = dt / EconomyTypes.RELIC_CAPTURE_SEC
	for u: SimTypes.UnitState in units:
		if u != null and u.active and u.hp > 0.0 and u.role != SimTypes.UnitRole.WORKER and u.pos.distance_squared_to(relic.pos) <= r2:
			blue_in = blue_in or u.team == SimTypes.Team.BLUE; red_in = red_in or u.team == SimTypes.Team.RED
	if blue_in != red_in:
		var cap_t: int = SimTypes.Team.BLUE if blue_in else SimTypes.Team.RED
		if relic.owner_team == cap_t or relic.capture_team != cap_t:
			relic.capture_progress = maxf(0.0, relic.capture_progress - rate)
			if relic.capture_progress <= 0.0: relic.capture_team = -1 if relic.owner_team == cap_t else cap_t
		if relic.owner_team != cap_t and relic.capture_team == cap_t:
			relic.capture_progress = minf(1.0, relic.capture_progress + rate)
			if relic.capture_progress >= 1.0:
				relic.owner_team = cap_t; relic.capture_team = -1; relic.capture_progress = 0.0
	elif not blue_in and not red_in and relic.capture_progress > 0.0:
		relic.capture_progress = maxf(0.0, relic.capture_progress - rate * 0.5); relic.capture_team = -1 if relic.capture_progress <= 0.0 else relic.capture_team
	if relic.owner_team == SimTypes.Team.BLUE or relic.owner_team == SimTypes.Team.RED:
		var r_econ: EconomyTypes.TeamEconomy = get_econ(relic.owner_team); var g: float = EconomyTypes.RELIC_GOLD_PER_SEC * dt
		if r_econ != null:
			r_econ.gold += g; r_econ.total_gold_gathered += g
		if relic.owner_team == SimTypes.Team.BLUE: relic.hold_time_blue += dt
		else: relic.hold_time_red += dt
func _check_victory(sim_time: float, events: SimEvents) -> bool:
	var has_b: bool = false; var has_r: bool = false; var b_hp: float = 0.0; var r_hp: float = 0.0
	for sock: EconomyTypes.SocketState in sockets:
		if sock != null and (sock.kind == EconomyTypes.SocketKind.KEEP_MAIN or sock.building_type == EconomyTypes.BuildingType.KEEP):
			if sock.team_owner == SimTypes.Team.BLUE: has_b = true; b_hp = maxf(0.0, sock.hp)
			elif sock.team_owner == SimTypes.Team.RED: has_r = true; r_hp = maxf(0.0, sock.hp)
	var b_dead: bool = has_b and b_hp <= 0.0; var r_dead: bool = has_r and r_hp <= 0.0
	if not b_dead and not r_dead and sim_time < EconomyTypes.MATCH_HARD_LIMIT_SEC: return false
	var b: EconomyTypes.TeamEconomy = get_econ(0); var r: EconomyTypes.TeamEconomy = get_econ(1)
	var b_sc: float = (float(b.buildings_destroyed * 200 + b.units_killed * 20) + b.total_gold_gathered + b.total_rations_gathered) if b != null else 0.0
	var r_sc: float = (float(r.buildings_destroyed * 200 + r.units_killed * 20) + r.total_gold_gathered + r.total_rations_gathered) if r != null else 0.0
	var tie: int = (0 if relic.hold_time_blue > relic.hold_time_red else 1) if (relic != null and not is_equal_approx(relic.hold_time_blue, relic.hold_time_red)) else (0 if b_sc >= r_sc else 1)
	var win: int = 1 if (b_dead and not r_dead) else (0 if (r_dead and not b_dead) else ((0 if b_hp > r_hp else 1) if not is_equal_approx(b_hp, r_hp) else tie))
	match_over = true; winner_team = win; win_reason = "Phá hủy Nhà Chính!" if (b_dead or r_dead) else "Chiến thắng điểm hết giờ (10:00)!"
	if events != null: events.emit_match_ended(win, win_reason)
	return true
func _spawn_unit(cb: Callable, team: int, role: int, pos: Vector2, sock_id: int, cmd_id: int, units: Array[SimTypes.UnitState], events: SimEvents) -> int:
	if cb.is_valid():
		var argc: int = cb.get_argument_count()
		var res: Variant = cb.call(team, role, pos, sock_id) if argc >= 4 else (cb.call(team, role, pos) if argc == 3 else cb.call(team, role))
		var uid: int = int(res) if typeof(res) == TYPE_INT else -1
		return uid if (uid >= 0 and uid < units.size() and units[uid] != null and units[uid].active) else -1
	for u: SimTypes.UnitState in units:
		if u != null and not u.active:
			u.reset(u.uid); u.team = team; u.role = role; u.commander_id = cmd_id; u.active = true; u.behavior = SimTypes.UnitBehaviorState.MOVING; u.pos = pos; u.prev_pos = pos; u.goal_pos = pos; u.hp = 65.0; u.max_hp = 65.0; u.radius = 11.0; u.move_speed = 86.0; u.home_socket_id = sock_id
			if role == SimTypes.UnitRole.HERO: CommanderRules.configure_hero_state(u, team, cmd_id, pos)
			if events != null: events.emit_unit_spawned(u.uid, -1, team, role, pos)
			return u.uid
	return -1
func _get_dropoff_pos(sock: EconomyTypes.SocketState) -> Vector2:
	var keep_pos: Vector2 = MapLayout1v1.get_keep_pos(sock.team_owner); var best_pos: Vector2 = Vector2(-1.0, -1.0); var best_d2: float = 67600.0
	for s: EconomyTypes.SocketState in sockets:
		if s != null and s.is_alive() and s.team_owner == sock.team_owner and s.socket_id != sock.socket_id and s.building_type != EconomyTypes.BuildingType.MINE_CAMP and sock.pos.distance_squared_to(s.pos) >= 4900.0 and sock.pos.distance_squared_to(s.pos) <= best_d2:
			best_d2 = sock.pos.distance_squared_to(s.pos); best_pos = s.pos
	if best_pos.x >= 0.0: return best_pos
	var d: float = sock.pos.distance_to(keep_pos)
	return (sock.pos + (keep_pos - sock.pos) / d * 180.0) if d > 260.0 else (keep_pos if d >= 70.0 else sock.pos + Vector2(150.0 if sock.team_owner == SimTypes.Team.BLUE else -150.0, 0.0))
func _get_socket(socket_id: int) -> EconomyTypes.SocketState:
	for sock: EconomyTypes.SocketState in sockets:
		if sock != null and sock.socket_id == socket_id: return sock
	return null
func _unit_ok(units: Array[SimTypes.UnitState], uid: int, team: int, role: int) -> bool:
	return uid >= 0 and uid < units.size() and units[uid] != null and units[uid].active and units[uid].hp > 0.0 and (team < 0 or units[uid].team == team) and units[uid].role == role
