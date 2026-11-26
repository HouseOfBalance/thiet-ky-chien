class_name StrategicBotAI
extends RefCounted

# AI Chiến thuật & Kinh tế 1v1 hỗ trợ 3 mức độ khó (EASY / NORMAL / HARD) — 100% Headless-Pure, Static Typing.
const THINK_EASY: float = 3.2
const THINK_NORMAL: float = 1.6
const THINK_HARD: float = 0.85
const DEFAULT_RELIC_POS: Vector2 = Vector2(1440.0, 840.0)
const SKILL_MIN_ENEMIES: int = 6
const SKILL_CLUSTER_R2: float = 44100.0
const SKILL_ENGAGE_R2: float = 108900.0

var enabled: bool = true
var difficulty: int = SimTypes.BotDifficulty.NORMAL
var _think_timer: float = 0.25
var _train_serial: int = 0

func _init(p_difficulty: int = SimTypes.BotDifficulty.NORMAL) -> void:
	setup(p_difficulty)

func setup(p_difficulty: int = SimTypes.BotDifficulty.NORMAL) -> void:
	difficulty = clampi(p_difficulty, SimTypes.BotDifficulty.EASY, SimTypes.BotDifficulty.HARD)
	reset()

func reset() -> void:
	_think_timer = 0.25
	_train_serial = 0

func step(dt: float, world: SimulationWorld, bot_team: int = SimTypes.Team.RED) -> void:
	if not enabled or world == null or dt <= 0.0: return
	_think_timer -= dt
	if _think_timer > 0.0: return
	_think_timer = THINK_EASY if difficulty == SimTypes.BotDifficulty.EASY else (THINK_HARD if difficulty == SimTypes.BotDifficulty.HARD else THINK_NORMAL)
	var econ_sys: EconomySystem = world.economy
	if econ_sys == null or econ_sys.match_over: return
	var enemy_team: int = SimTypes.Team.BLUE if bot_team == SimTypes.Team.RED else SimTypes.Team.RED
	var sockets: Array[EconomyTypes.SocketState] = econ_sys.sockets
	var econ: EconomyTypes.TeamEconomy = econ_sys.get_econ(bot_team)
	var home_sid: int = 1 if bot_team == SimTypes.Team.RED else 0; var enemy_keep_sid: int = 1 - home_sid
	var home_pos: Vector2 = Vector2(2620.0 if home_sid == 1 else 260.0, 840.0)
	var enemy_keep_pos: Vector2 = Vector2(260.0 if home_sid == 1 else 2620.0, 840.0)
	for s: EconomyTypes.SocketState in sockets:
		if s.socket_id == home_sid: home_pos = s.pos
		elif s.socket_id == enemy_keep_sid: enemy_keep_pos = s.pos
		if (s.socket_id == home_sid or s.socket_id == enemy_keep_sid) and s.kind == EconomyTypes.SocketKind.KEEP_MAIN and not s.is_alive(): return
	var own_squads: Array[SimTypes.SquadState] = []; var enemy_squads: Array[SimTypes.SquadState] = []
	var own_cnt: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]; var e_cnt: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var trained_squads: int = 0; var under_atk: bool = false
	for sq: SimTypes.SquadState in world.get_team_squads(bot_team):
		if sq.alive_count > 0 and sq.role != SimTypes.UnitRole.WORKER:
			own_squads.append(sq)
			if sq.role >= 0 and sq.role < own_cnt.size(): own_cnt[sq.role] += 1
			if sq.role != SimTypes.UnitRole.HERO: trained_squads += 1
	for esq: SimTypes.SquadState in world.get_team_squads(enemy_team):
		if esq.alive_count > 0 and esq.role != SimTypes.UnitRole.WORKER:
			enemy_squads.append(esq)
			if esq.center_pos.distance_squared_to(home_pos) <= 291600.0: under_atk = true
			if esq.role >= 0 and esq.role < e_cnt.size(): e_cnt[esq.role] += clampf(float(esq.alive_count) / float(maxi(1, esq.initial_count)), 0.4, 1.0)
	var hc_w: float = 1.6 if difficulty == SimTypes.BotDifficulty.HARD else 1.15
	var t_armor: float = e_cnt[SimTypes.UnitRole.SHIELD] + e_cnt[SimTypes.UnitRole.HEAVY_CAV] * hc_w
	var t_cav: float = e_cnt[SimTypes.UnitRole.CAVALRY] + e_cnt[SimTypes.UnitRole.HEAVY_CAV] * hc_w
	var t_ranged: float = e_cnt[SimTypes.UnitRole.ARCHER] + e_cnt[SimTypes.UnitRole.CROSSBOW] + e_cnt[SimTypes.UnitRole.SIEGE] * 1.4
	var b_cnt: Array[int] = _step_economy(world, bot_team, econ, sockets, home_pos, enemy_keep_pos, trained_squads, under_atk, t_armor, t_cav, t_ranged)
	_step_training(world, bot_team, econ, b_cnt, own_cnt, trained_squads, under_atk, t_armor, t_cav, t_ranged, e_cnt[SimTypes.UnitRole.SPEAR])
	_step_tactics(world, bot_team, enemy_team, econ, sockets, own_squads, enemy_squads, trained_squads, under_atk, home_pos, enemy_keep_sid, enemy_keep_pos)

func _step_economy(world: SimulationWorld, bot_team: int, econ: EconomyTypes.TeamEconomy, sockets: Array[EconomyTypes.SocketState], home_pos: Vector2, enemy_keep_pos: Vector2, squads: int, under_atk: bool, t_armor: float, t_cav: float, t_ranged: float) -> Array[int]:
	var b_cnt: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]; var e_towers: int = 0
	var mine_sid: int = -1; var mine_d2: float = 1e18; var base_sid: int = -1; var base_d2: float = 1e18; var twr_sid: int = -1; var twr_sc: float = 1e18
	for s: EconomyTypes.SocketState in sockets:
		if s.is_alive():
			if s.team_owner == bot_team and s.building_type >= 0 and s.building_type < 8: b_cnt[s.building_type] += 1
			elif s.team_owner != bot_team and s.building_type == EconomyTypes.BuildingType.WATCHTOWER: e_towers += 1
		elif s.kind == EconomyTypes.SocketKind.RESOURCE_MINE and (s.team_owner == -1 or s.team_owner == bot_team) and s.pos.distance_squared_to(enemy_keep_pos) > 336400.0 and home_pos.distance_squared_to(s.pos) < mine_d2:
			mine_d2 = home_pos.distance_squared_to(s.pos); mine_sid = s.socket_id
		elif s.kind == EconomyTypes.SocketKind.BASE_BUILD or s.kind == EconomyTypes.SocketKind.HIGH_OUTPOST:
			var d2: float = home_pos.distance_squared_to(s.pos); var is_hi: bool = s.kind == EconomyTypes.SocketKind.HIGH_OUTPOST
			if s.kind == EconomyTypes.SocketKind.BASE_BUILD and s.team_owner == bot_team and d2 < base_d2: base_d2 = d2; base_sid = s.socket_id
			if (s.team_owner == bot_team or (is_hi and s.team_owner == -1 and d2 < enemy_keep_pos.distance_squared_to(s.pos))) and d2 - (350000.0 if is_hi else 0.0) < twr_sc:
				twr_sc = d2 - (350000.0 if is_hi else 0.0); twr_sid = s.socket_id
	var age: int = econ.age if econ != null else 1
	var rax: int = b_cnt[EconomyTypes.BuildingType.BARRACKS]; var arch: int = b_cnt[EconomyTypes.BuildingType.ARCHERY_RANGE]
	var stab: int = b_cnt[EconomyTypes.BuildingType.STABLE]; var sanc: int = b_cnt[EconomyTypes.BuildingType.SANCTUM_SIEGE]
	if econ != null and econ.researching_age == 0:
		if age == 1 and econ.rations >= 280.0 and econ.gold >= 140.0 and (rax > 0 or base_sid < 0 or econ.rations >= 380.0):
			var _ok2: bool = world.try_age_up(bot_team, EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD if (t_ranged >= 1.5 or t_cav >= 1.8) else EconomyTypes.AgeDoctrine.AGE2_SWIFT_RAIDERS)
		elif age == 2 and econ.rations >= 460.0 and econ.gold >= 310.0 and (stab > 0 or arch > 0 or base_sid < 0 or econ.rations >= 590.0):
			var _ok3: bool = world.try_age_up(bot_team, EconomyTypes.AgeDoctrine.AGE3_SIEGE_MASTERY if (t_armor >= 1.4 or e_towers > 0) else EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR)
	var min_sq: int = 2 if difficulty == SimTypes.BotDifficulty.HARD else 3
	var save_age: int = 1 if (econ != null and econ.researching_age == 0 and not under_atk and ((age == 1 and rax > 0 and arch > 0 and squads >= min_sq and econ.gold >= 105.0 and econ.rations < 380.0) or (age == 2 and stab > 0 and sanc > 0 and squads >= 3 and econ.gold >= 225.0 and econ.rations < 590.0))) else 0
	b_cnt[8] = save_age
	var b_sids: PackedInt32Array = PackedInt32Array(); var b_types: PackedInt32Array = PackedInt32Array()
	if b_cnt[EconomyTypes.BuildingType.MINE_CAMP] == 0 and mine_sid >= 0: b_sids.append(mine_sid); b_types.append(EconomyTypes.BuildingType.MINE_CAMP)
	if rax == 0 and base_sid >= 0: b_sids.append(base_sid); b_types.append(EconomyTypes.BuildingType.BARRACKS)
	if b_cnt[EconomyTypes.BuildingType.MINE_CAMP] < 2 and mine_sid >= 0: b_sids.append(mine_sid); b_types.append(EconomyTypes.BuildingType.MINE_CAMP)
	if arch == 0 and base_sid >= 0: b_sids.append(base_sid); b_types.append(EconomyTypes.BuildingType.ARCHERY_RANGE)
	if age >= 2 and stab == 0 and base_sid >= 0: b_sids.append(base_sid); b_types.append(EconomyTypes.BuildingType.STABLE)
	if age >= 2 and sanc == 0 and base_sid >= 0: b_sids.append(base_sid); b_types.append(EconomyTypes.BuildingType.SANCTUM_SIEGE)
	if mine_sid >= 0 and save_age == 0: b_sids.append(mine_sid); b_types.append(EconomyTypes.BuildingType.MINE_CAMP)
	if age >= 2 and twr_sid >= 0 and save_age == 0: b_sids.append(twr_sid); b_types.append(EconomyTypes.BuildingType.WATCHTOWER)
	for i: int in range(b_sids.size()):
		if world.try_build_structure(bot_team, b_sids[i], b_types[i]): b_cnt[b_types[i]] += 1; break
	return b_cnt

func _step_training(world: SimulationWorld, bot_team: int, econ: EconomyTypes.TeamEconomy, b_cnt: Array[int], own_cnt: Array[int], squads: int, under_atk: bool, t_armor: float, t_cav: float, t_ranged: float, e_spear: float) -> void:
	if b_cnt[8] == 1 or world.get_team_alive_count(bot_team) >= SimTypes.MAX_UNITS_PER_TEAM - 1: return
	var age: int = econ.age if econ != null else 1; var has_arch: bool = b_cnt[EconomyTypes.BuildingType.ARCHERY_RANGE] > 0
	var has_stab: bool = b_cnt[EconomyTypes.BuildingType.STABLE] > 0; var has_sanc: bool = b_cnt[EconomyTypes.BuildingType.SANCTUM_SIEGE] > 0
	var chosen_role: int = SimTypes.UnitRole.SHIELD; var max_t: float = maxf(t_armor, maxf(t_cav, t_ranged))
	if age >= 3 and has_sanc and own_cnt[SimTypes.UnitRole.SIEGE] < (2 if difficulty == SimTypes.BotDifficulty.HARD else 1) and (own_cnt[SimTypes.UnitRole.SIEGE] == 0 or _train_serial % 3 == 0): chosen_role = SimTypes.UnitRole.SIEGE
	elif age >= 3 and has_stab and own_cnt[SimTypes.UnitRole.HEAVY_CAV] < 2 and e_spear < 1.8 and _train_serial % 2 == 1: chosen_role = SimTypes.UnitRole.HEAVY_CAV
	elif age >= 2 and has_sanc and squads >= 2 and own_cnt[SimTypes.UnitRole.MYSTIC] < (2 if (difficulty == SimTypes.BotDifficulty.HARD and squads >= 5) else 1): chosen_role = SimTypes.UnitRole.MYSTIC
	elif max_t >= 0.45:
		if t_cav >= t_armor and t_cav >= t_ranged: chosen_role = SimTypes.UnitRole.SPEAR
		elif t_armor >= t_ranged: chosen_role = SimTypes.UnitRole.SPEAR if (t_cav >= 0.8 and own_cnt[SimTypes.UnitRole.SPEAR] == 0) else (SimTypes.UnitRole.CROSSBOW if (age >= 2 and has_arch) else SimTypes.UnitRole.SHIELD)
		else: chosen_role = SimTypes.UnitRole.SIEGE if (age >= 3 and has_sanc and own_cnt[SimTypes.UnitRole.SIEGE] < 2) else (SimTypes.UnitRole.CAVALRY if has_stab else SimTypes.UnitRole.SHIELD)
	elif difficulty >= SimTypes.BotDifficulty.NORMAL and has_stab and own_cnt[SimTypes.UnitRole.CAVALRY] == 0: chosen_role = SimTypes.UnitRole.CAVALRY
	else:
		var cyc: int = _train_serial % 3
		chosen_role = SimTypes.UnitRole.SHIELD if cyc == 0 else ((SimTypes.UnitRole.CROSSBOW if age >= 2 else SimTypes.UnitRole.ARCHER) if (cyc == 1 and has_arch) else SimTypes.UnitRole.SPEAR)
	if world.try_train_squad(bot_team, chosen_role) >= 0: _train_serial += 1
	elif squads < 2 or under_atk or (econ != null and econ.rations >= 250.0):
		var fb: int = SimTypes.UnitRole.SPEAR if t_cav > t_ranged else SimTypes.UnitRole.SHIELD
		if chosen_role != fb and world.try_train_squad(bot_team, fb) >= 0: _train_serial += 1

func _step_tactics(world: SimulationWorld, bot_team: int, enemy_team: int, econ: EconomyTypes.TeamEconomy, sockets: Array[EconomyTypes.SocketState], own_squads: Array[SimTypes.SquadState], enemy_squads: Array[SimTypes.SquadState], trained_squads: int, under_atk: bool, home_pos: Vector2, enemy_keep_sid: int, enemy_keep_pos: Vector2) -> void:
	if econ == null or econ.skill_cooldown <= 0.0:
		var target_pos: Vector2 = _find_skill_cluster(world, bot_team, enemy_team)
		if target_pos.x >= 0.0:
			var _sk: bool = world.try_cast_commander_skill(bot_team, target_pos)
	if own_squads.is_empty(): return
	var raider_id: int = -1
	if difficulty >= SimTypes.BotDifficulty.NORMAL and not under_atk:
		for sq: SimTypes.SquadState in own_squads:
			if sq.role == SimTypes.UnitRole.CAVALRY and sq.alive_count >= 2:
				if _assign_cavalry_flank(world, bot_team, enemy_team, sq, sockets, enemy_squads, enemy_keep_pos): raider_id = sq.squad_id
				break
	var main_squads: Array[SimTypes.SquadState] = []; var escort_squads: Array[SimTypes.SquadState] = []; var siege_squads: Array[SimTypes.SquadState] = []
	var main_ids: PackedInt32Array = PackedInt32Array(); var escort_ids: PackedInt32Array = PackedInt32Array(); var siege_ids: PackedInt32Array = PackedInt32Array()
	var army_center: Vector2 = Vector2.ZERO
	for sq: SimTypes.SquadState in own_squads:
		if sq.squad_id != raider_id or under_atk:
			main_squads.append(sq); main_ids.append(sq.squad_id); army_center += sq.center_pos
			if sq.role == SimTypes.UnitRole.SIEGE: siege_squads.append(sq); siege_ids.append(sq.squad_id)
			else: escort_squads.append(sq); escort_ids.append(sq.squad_id)
	if main_squads.is_empty(): return
	army_center /= float(main_squads.size())
	if under_atk:
		var def_id: int = _nearest_squad_id(enemy_squads, home_pos, 1e18)
		if def_id >= 0: _order_attack_squad(world, bot_team, main_squads, main_ids, def_id)
		return
	var push_req: int = 1 if world.sim_time >= EconomyTypes.BLOODLUST_START_SEC else (4 if difficulty == SimTypes.BotDifficulty.EASY else 3)
	var relic_pos: Vector2 = world.economy.relic.pos if world.economy.relic != null else DEFAULT_RELIC_POS
	var relic_owned: bool = world.economy.relic != null and world.economy.relic.owner_team == bot_team
	if trained_squads >= push_req:
		var near_e_id: int = _nearest_squad_id(enemy_squads, army_center, 313600.0)
		var bldg_sid: int = enemy_keep_sid; var bldg_d2: float = 176400.0
		for s: EconomyTypes.SocketState in sockets:
			if s.is_alive() and s.team_owner == enemy_team and s.building_type != EconomyTypes.BuildingType.MINE_CAMP and army_center.distance_squared_to(s.pos) < bldg_d2:
				bldg_d2 = army_center.distance_squared_to(s.pos); bldg_sid = s.socket_id
		var spread_sq: float = 0.0
		for msq: SimTypes.SquadState in main_squads: spread_sq = maxf(spread_sq, army_center.distance_squared_to(msq.center_pos))
		if near_e_id >= 0:
			if not siege_ids.is_empty() and bldg_sid >= 0 and army_center.distance_squared_to(enemy_keep_pos) <= 230400.0:
				_order_attack_bldg(world, bot_team, siege_squads, siege_ids, bldg_sid)
				if not escort_ids.is_empty(): _order_attack_squad(world, bot_team, escort_squads, escort_ids, near_e_id)
			else: _order_attack_squad(world, bot_team, main_squads, main_ids, near_e_id)
		elif spread_sq > 384400.0 and army_center.distance_squared_to(enemy_keep_pos) > 722500.0:
			_order_move(world, bot_team, main_squads, main_ids, army_center.lerp(enemy_keep_pos, 0.38))
		elif bldg_sid >= 0: _order_attack_bldg(world, bot_team, main_squads, main_ids, bldg_sid)
		else: _order_move(world, bot_team, main_squads, main_ids, enemy_keep_pos)
	else:
		var relic_e_id: int = _nearest_squad_id(enemy_squads, relic_pos, 115600.0)
		if relic_e_id >= 0 and main_squads.size() >= enemy_squads.size(): _order_attack_squad(world, bot_team, main_squads, main_ids, relic_e_id)
		elif not relic_owned: _order_move(world, bot_team, main_squads, main_ids, relic_pos)
		else: _order_move(world, bot_team, main_squads, main_ids, relic_pos.lerp(home_pos, 0.14))

func _assign_cavalry_flank(world: SimulationWorld, bot_team: int, enemy_team: int, cav_sq: SimTypes.SquadState, sockets: Array[EconomyTypes.SocketState], enemy_squads: Array[SimTypes.SquadState], enemy_keep_pos: Vector2) -> bool:
	var c_ids: PackedInt32Array = PackedInt32Array([cav_sq.squad_id]); var c_arr: Array[SimTypes.SquadState] = [cav_sq]
	if difficulty == SimTypes.BotDifficulty.HARD:
		for u: SimTypes.UnitState in world.units:
			if u.active and u.hp > 0.0 and u.team == enemy_team and u.role == SimTypes.UnitRole.WORKER and u.pos.distance_squared_to(enemy_keep_pos) > 129600.0 and not _has_spear_near(enemy_squads, u.pos, 36100.0):
				_order_move(world, bot_team, c_arr, c_ids, u.pos); return true
	var best_back_id: int = -1; var best_d2: float = 1e18
	for esq: SimTypes.SquadState in enemy_squads:
		if esq.is_ranged_squad() and (difficulty == SimTypes.BotDifficulty.NORMAL or not _has_spear_near(enemy_squads, esq.center_pos, 25600.0)):
			var d2: float = cav_sq.center_pos.distance_squared_to(esq.center_pos) * (0.5 if esq.role == SimTypes.UnitRole.SIEGE else 1.0)
			if d2 < best_d2: best_d2 = d2; best_back_id = esq.squad_id
	if best_back_id >= 0: _order_attack_squad(world, bot_team, c_arr, c_ids, best_back_id); return true
	for s: EconomyTypes.SocketState in sockets:
		if s.is_alive() and s.team_owner == enemy_team and s.building_type == EconomyTypes.BuildingType.MINE_CAMP and not _has_spear_near(enemy_squads, s.pos, 36100.0):
			_order_attack_bldg(world, bot_team, c_arr, c_ids, s.socket_id); return true
	return false

func _find_skill_cluster(world: SimulationWorld, bot_team: int, enemy_team: int) -> Vector2:
	var e_pts: Array[Vector2] = []; var a_pts: Array[Vector2] = []
	for u: SimTypes.UnitState in world.units:
		if u.active and u.hp > 0.0:
			if u.team == enemy_team: e_pts.append(u.pos)
			elif u.team == bot_team and u.role != SimTypes.UnitRole.WORKER: a_pts.append(u.pos)
	if e_pts.size() < SKILL_MIN_ENEMIES or a_pts.is_empty(): return Vector2(-1.0, -1.0)
	var best_cnt: int = SKILL_MIN_ENEMIES - 1; var best_pos: Vector2 = Vector2(-1.0, -1.0)
	for ep: Vector2 in e_pts:
		var engaged: bool = false
		for ap: Vector2 in a_pts:
			if ap.distance_squared_to(ep) <= SKILL_ENGAGE_R2: engaged = true; break
		if engaged:
			var cnt: int = 0; var sum_p: Vector2 = Vector2.ZERO
			for ep2: Vector2 in e_pts:
				if ep.distance_squared_to(ep2) <= SKILL_CLUSTER_R2: cnt += 1; sum_p += ep2
			if cnt > best_cnt: best_cnt = cnt; best_pos = sum_p / float(cnt)
	return best_pos

func _nearest_squad_id(list: Array[SimTypes.SquadState], pt: Vector2, max_d2: float) -> int:
	var best_id: int = -1; var best_d2: float = max_d2
	for sq: SimTypes.SquadState in list:
		if pt.distance_squared_to(sq.center_pos) <= best_d2: best_d2 = pt.distance_squared_to(sq.center_pos); best_id = sq.squad_id
	return best_id
func _has_spear_near(enemy_squads: Array[SimTypes.SquadState], pt: Vector2, r2: float) -> bool:
	for esq: SimTypes.SquadState in enemy_squads:
		if esq.role == SimTypes.UnitRole.SPEAR and esq.center_pos.distance_squared_to(pt) <= r2: return true
	return false
func _order_move(world: SimulationWorld, team: int, squads: Array[SimTypes.SquadState], ids: PackedInt32Array, goal: Vector2) -> void:
	for sq: SimTypes.SquadState in squads:
		if sq.order_type != SimTypes.OrderType.MOVE or sq.order_pos.distance_squared_to(goal) > 2500.0: world.issue_move_order(team, ids, goal); return
func _order_attack_squad(world: SimulationWorld, team: int, squads: Array[SimTypes.SquadState], ids: PackedInt32Array, target_sq: int) -> void:
	for sq: SimTypes.SquadState in squads:
		if sq.order_type != SimTypes.OrderType.ATTACK_TARGET or sq.target_enemy_squad_id != target_sq: world.issue_attack_squad_order(team, ids, target_sq); return
func _order_attack_bldg(world: SimulationWorld, team: int, squads: Array[SimTypes.SquadState], ids: PackedInt32Array, sid: int) -> void:
	for sq: SimTypes.SquadState in squads:
		if sq.order_type != SimTypes.OrderType.ATTACK_BUILDING or sq.target_socket_id != sid: world.issue_attack_building_order(team, ids, sid); return
