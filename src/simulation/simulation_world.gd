class_name SimulationWorld
extends RefCounted

const UNIT_DEF_PATHS: Array[String] = ["res://src/data/unit_shield.tres", "res://src/data/unit_spear.tres", "res://src/data/unit_archer.tres", "res://src/data/unit_cavalry.tres", "res://src/data/unit_crossbow.tres", "res://src/data/unit_mystic.tres", "res://src/data/unit_heavy_cav.tres", "res://src/data/unit_siege.tres"]
var events: SimEvents = SimEvents.new()
var units: Array[SimTypes.UnitState] = []
var squads: Array[SimTypes.SquadState] = []
var obstacles: Array[SimTypes.ObstacleDef] = []
var spatial_hash: SpatialHash = SpatialHash.new()
var flow_field: FlowField = FlowField.new()
var steering: SteeringSolver = SteeringSolver.new()
var combat: CombatResolver = CombatResolver.new()
var projectile_sim: ProjectileSim = ProjectileSim.new()
var squad_ctrl: SquadController = SquadController.new()
var is_full_match: bool = false
var economy: EconomySystem = EconomySystem.new()
var fog: FogGrid = FogGrid.new()
var tactics: UnitTacticsStep = UnitTacticsStep.new()
var terrain_zones: Array[SimTypes.TerrainZone] = []
var neighbor_scratch: Array[int] = []
var sim_time: float = 0.0
var last_step_usec: int = 0
var _static_obstacles: Array[SimTypes.ObstacleDef] = []
var _in_skill_cast: bool = false

func _init() -> void:
	units.resize(SimTypes.MAX_TOTAL_UNITS)
	for i: int in range(SimTypes.MAX_TOTAL_UNITS):
		var u: SimTypes.UnitState = SimTypes.UnitState.new(); u.reset(i); units[i] = u
	for r: int in range(10):
		var res: Resource = ResourceLoader.load(UNIT_DEF_PATHS[r]) if (r < UNIT_DEF_PATHS.size() and ResourceLoader.exists(UNIT_DEF_PATHS[r])) else null
		var d: UnitDef = (res as UnitDef) if res is UnitDef else combat.get_unit_def(r)
		if d == null:
			d = UnitDef.new(); d.role = r; d.squad_size = 1; d.unit_radius = 18.0 if r == SimTypes.UnitRole.HERO else 11.5; d.max_hp = 520.0 if r == SimTypes.UnitRole.HERO else 65.0
		register_unit_def(d)
	events.unit_died.connect(_on_unit_died); events.building_destroyed.connect(_on_building_destroyed)
func register_unit_def(def: UnitDef) -> void:
	if def != null:
		combat.register_unit_def(def)
func set_obstacles(p_obstacles: Array[SimTypes.ObstacleDef]) -> void:
	obstacles.assign(p_obstacles); flow_field.set_obstacles(obstacles)
	for sq: SimTypes.SquadState in squads:
		if sq.active:
			flow_field.invalidate_squad_cache(sq.squad_id)
func reset_world() -> void:
	for i: int in range(units.size()):
		units[i].reset(i)
	squads.clear(); obstacles.clear(); terrain_zones.clear(); _static_obstacles.clear(); neighbor_scratch.clear()
	spatial_hash.clear(); flow_field.clear_obstacles(); projectile_sim.clear_all()
	var empty_socks: Array[EconomyTypes.SocketState] = []
	projectile_sim.sockets_ref = empty_socks; projectile_sim.bloodlust_flag = false
	fog.reset(); is_full_match = false; _in_skill_cast = false; sim_time = 0.0; last_step_usec = 0; events.emit_world_reset()
func start_full_match(blue_cmd: int, red_cmd: int) -> void:
	reset_world(); is_full_match = true
	terrain_zones = MapLayout1v1.create_terrain_zones(); _static_obstacles = MapLayout1v1.create_obstacles()
	economy.setup_match(blue_cmd, red_cmd, MapLayout1v1.create_sockets(), MapLayout1v1.create_relic())
	projectile_sim.sockets_ref = economy.sockets; projectile_sim.bloodlust_flag = false; _sync_match_obstacles(); fog.reset()
	_apply_squad_spawn_bonuses(spawn_squad(SimTypes.Team.BLUE, SimTypes.UnitRole.SHIELD, Vector2(500.0, 840.0), Vector2.RIGHT), SimTypes.Team.BLUE)
	_apply_squad_spawn_bonuses(spawn_squad(SimTypes.Team.RED, SimTypes.UnitRole.SHIELD, Vector2(2380.0, 840.0), Vector2.LEFT), SimTypes.Team.RED)
	fog.step(0.0, units, economy.sockets, economy.relic, terrain_zones, true)
func get_team_alive_count(team: int) -> int:
	var count: int = 0
	for u: SimTypes.UnitState in units:
		if u.active and u.hp > 0.0 and (team < 0 or u.team == team):
			count += 1
	return count
func get_total_alive_count() -> int:
	return get_team_alive_count(-1)
func spawn_squad(team: int, role: int, world_pos: Vector2, facing: Vector2 = Vector2.RIGHT) -> int:
	var def: UnitDef = combat.get_unit_def(role)
	var spawn_count: int = mini(def.squad_size, mini(SimTypes.MAX_UNITS_PER_TEAM - get_team_alive_count(team), SimTypes.MAX_TOTAL_UNITS - get_total_alive_count())) if def != null else 0
	var sq: SimTypes.SquadState = _acquire_squad_slot() if spawn_count > 0 else null
	if sq == null:
		return -1
	var clean_face: Vector2 = facing.normalized() if facing.length_squared() > 0.0001 else Vector2.RIGHT
	var center: Vector2 = _clamp_map(world_pos, 36.0)
	var slots: Array[Vector2] = squad_ctrl.compute_unit_slots(spawn_count, role, clean_face, def.formation_spacing)
	var uids: PackedInt32Array = PackedInt32Array()
	for u: SimTypes.UnitState in units:
		if not u.active and uids.size() < spawn_count:
			var idx: int = uids.size()
			u.reset(u.uid); u.squad_id = sq.squad_id; u.slot_index = idx; u.team = team; u.role = role; u.active = true
			u.behavior = SimTypes.UnitBehaviorState.IDLE; u.facing = clean_face; u.slot_offset = slots[idx] if idx < slots.size() else Vector2.ZERO
			u.pos = steering.clamp_and_resolve_position(center + u.slot_offset, def.unit_radius, obstacles); u.prev_pos = u.pos; u.goal_pos = u.pos
			u.hp = def.max_hp; u.max_hp = def.max_hp; u.radius = def.unit_radius; u.move_speed = def.move_speed; u.attack_range = def.attack_range
			u.min_attack_range = def.min_attack_range; u.attack_damage = def.attack_damage; u.attack_interval = def.attack_interval; u.is_ranged = def.is_ranged
			u.aoe_radius = def.aoe_radius; u.vs_building_mult = def.vs_building_mult; u.has_charge = def.has_charge; u.run_phase = float(idx) * 0.75
			uids.append(u.uid); events.emit_unit_spawned(u.uid, sq.squad_id, team, role, u.pos)
	sq.team = team; sq.role = role; sq.active = true; sq.unit_uids = uids; sq.initial_count = uids.size(); sq.max_total_hp = def.max_hp * float(uids.size())
	_apply_squad_order(sq, SimTypes.OrderType.NONE, center, clean_face, -1, -1); squad_ctrl.refresh_squad_metrics(sq, units, events)
	return sq.squad_id
func spawn_single_special_unit(team: int, role: int, world_pos: Vector2, home_socket: int = -1) -> int:
	return WorldMatchHelper.spawn_special_unit(self, team, role, world_pos, home_socket)
func try_build_structure(team: int, socket_id: int, building_type: int) -> bool:
	if not economy.try_build_on_socket(team, socket_id, building_type, events):
		return false
	if is_full_match:
		_sync_match_obstacles(); fog.step(0.0, units, economy.sockets, economy.relic, terrain_zones, true)
	return true
func try_train_squad(team: int, role: int) -> int:
	var def: UnitDef = combat.get_unit_def(role)
	if def == null or not economy.can_train_role(team, role, def) or get_team_alive_count(team) >= SimTypes.MAX_UNITS_PER_TEAM or get_total_alive_count() >= SimTypes.MAX_TOTAL_UNITS:
		return -1
	var sq_id: int = spawn_squad(team, role, WorldMatchHelper.get_train_rally_pos(self, team, role), Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT)
	if sq_id >= 0:
		economy.try_spend_unit_cost(team, role, def); _apply_squad_spawn_bonuses(sq_id, team)
	return sq_id
func try_age_up(team: int, doctrine_id: int) -> bool:
	return economy.start_age_up(team, doctrine_id)
func try_cast_commander_skill(team: int, target_pos: Vector2) -> bool:
	var econ: EconomyTypes.TeamEconomy = economy.get_econ(team)
	if economy.match_over or econ == null:
		return false
	_in_skill_cast = true
	var ok: bool = CommanderRules.execute_skill(econ, _clamp_map(target_pos, 16.0), units, economy.sockets, events)
	_in_skill_cast = false; return ok
func issue_move_order(team: int, squad_ids: PackedInt32Array, target_pos: Vector2) -> void:
	var valid: Array[SimTypes.SquadState] = []; var ids: PackedInt32Array = _collect_valid_squads(team, squad_ids, valid)
	if valid.size() == 1:
		var goal: Vector2 = _clamp_map(target_pos, 28.0); var dir: Vector2 = (goal - valid[0].center_pos).normalized() if goal.distance_squared_to(valid[0].center_pos) > 1.0 else valid[0].order_facing
		_apply_squad_order(valid[0], SimTypes.OrderType.MOVE, goal, dir, -1, -1); events.emit_order_committed(team, SimTypes.OrderType.MOVE, ids, goal, dir)
	elif valid.size() > 1:
		var goal: Vector2 = _clamp_map(target_pos, 28.0); var dir: Vector2 = (goal - valid[0].center_pos).normalized() if goal.distance_squared_to(valid[0].center_pos) > 1.0 else valid[0].order_facing
		var perp: Vector2 = Vector2(-dir.y, dir.x) * (float(valid.size() - 1) * 52.0); _issue_line_impl(team, valid, ids, goal - perp, goal + perp, goal, SimTypes.OrderType.MOVE)
func issue_formation_order(team: int, squad_ids: PackedInt32Array, drag_start: Vector2, drag_end: Vector2) -> void:
	var valid: Array[SimTypes.SquadState] = []; var ids: PackedInt32Array = _collect_valid_squads(team, squad_ids, valid)
	if not valid.is_empty():
		_issue_line_impl(team, valid, ids, drag_start, drag_end, _clamp_map((drag_start + drag_end) * 0.5, 28.0), SimTypes.OrderType.FORMATION_MOVE)
func _issue_line_impl(team: int, valid: Array[SimTypes.SquadState], ids: PackedInt32Array, p_start: Vector2, p_end: Vector2, emit_pos: Vector2, o_type: int) -> void:
	var goals: Dictionary = {}; var facings: Dictionary = {}
	var form_face: Vector2 = squad_ctrl.assign_line_formation(valid, p_start, p_end, goals, facings)
	for sq: SimTypes.SquadState in valid:
		_apply_squad_order(sq, o_type, _clamp_map(goals[sq.squad_id] if goals.has(sq.squad_id) else emit_pos, 28.0), facings[sq.squad_id] if facings.has(sq.squad_id) else form_face, -1, -1)
	events.emit_order_committed(team, o_type, ids, emit_pos, form_face)
func issue_attack_squad_order(team: int, squad_ids: PackedInt32Array, enemy_squad_id: int) -> void:
	var enemy_sq: SimTypes.SquadState = get_squad(enemy_squad_id)
	if enemy_sq != null and enemy_sq.active and enemy_sq.team != team:
		_issue_target_order(team, squad_ids, enemy_sq.center_pos, SimTypes.OrderType.ATTACK_TARGET, enemy_squad_id, -1)
func issue_attack_building_order(team: int, squad_ids: PackedInt32Array, socket_id: int) -> void:
	var sock: EconomyTypes.SocketState = _get_socket(socket_id)
	if sock != null and sock.is_alive() and sock.team_owner >= 0 and sock.team_owner != team:
		_issue_target_order(team, squad_ids, sock.pos, SimTypes.OrderType.ATTACK_BUILDING, -1, socket_id)
func _issue_target_order(team: int, squad_ids: PackedInt32Array, target_pos: Vector2, o_type: int, enemy_id: int, sock_id: int) -> void:
	var valid: Array[SimTypes.SquadState] = []; var ids: PackedInt32Array = _collect_valid_squads(team, squad_ids, valid)
	if not valid.is_empty():
		var face: Vector2 = Vector2.RIGHT
		for sq: SimTypes.SquadState in valid:
			var d: Vector2 = target_pos - sq.center_pos; face = d.normalized() if d.length_squared() > 0.001 else sq.order_facing
			_apply_squad_order(sq, o_type, target_pos, face, enemy_id, sock_id)
		events.emit_order_committed(team, o_type, ids, target_pos, face)
func find_squad_at_banner(world_pos: Vector2, team_filter: int, pick_radius: float = 46.0) -> int:
	var best_id: int = -1; var best_d2: float = pick_radius * pick_radius
	for sq: SimTypes.SquadState in squads:
		if sq.active and sq.alive_count > 0 and (team_filter < 0 or sq.team == team_filter):
			var d2: float = minf(sq.banner_pos.distance_squared_to(world_pos), sq.center_pos.distance_squared_to(world_pos))
			if d2 <= best_d2:
				best_d2 = d2; best_id = sq.squad_id
	return best_id
func get_squad(squad_id: int) -> SimTypes.SquadState:
	return squads[squad_id] if (squad_id >= 0 and squad_id < squads.size()) else null
func get_team_squads(team: int) -> Array[SimTypes.SquadState]:
	var res: Array[SimTypes.SquadState] = []
	for sq: SimTypes.SquadState in squads:
		if sq.active and sq.team == team:
			res.append(sq)
	return res
func step(dt: float) -> void:
	if is_full_match and economy.match_over:
		return
	var t0: int = Time.get_ticks_usec()
	if dt > 0.0:
		sim_time += dt; var spawn_cb: Callable = Callable(self, &"spawn_single_special_unit")
		if is_full_match:
			projectile_sim.sockets_ref = economy.sockets; projectile_sim.bloodlust_flag = economy.bloodlust_active
			for econ: EconomyTypes.TeamEconomy in economy.team_econ:
				econ.skill_cooldown = maxf(0.0, econ.skill_cooldown - dt); CommanderRules.tick_commander_zones(econ, units, dt)
			spatial_hash.rebuild_from_units(units); economy.step_economy(dt, sim_time, units, spatial_hash, projectile_sim, events, spawn_cb)
			projectile_sim.bloodlust_flag = economy.bloodlust_active; fog.step(dt, units, economy.sockets, economy.relic, terrain_zones, economy.match_over)
			if economy.match_over:
				last_step_usec = Time.get_ticks_usec() - t0; return
		_refresh_squad_orders(); spatial_hash.rebuild_from_units(units)
		for u: SimTypes.UnitState in units:
			if u.active and u.hp > 0.0:
				var ws: EconomyTypes.SocketState = _get_socket(u.home_socket_id) if (is_full_match and u.role == SimTypes.UnitRole.WORKER) else null
				if ws == null or not ws.is_alive() or not ws.worker_uids.has(u.uid):
					tactics.step_single_unit(u, dt, self)
		projectile_sim.step(dt, spatial_hash, units, combat, events)
		for sq: SimTypes.SquadState in squads:
			if sq.active:
				squad_ctrl.refresh_squad_metrics(sq, units, events); sq.max_total_hp = maxf(sq.max_total_hp, sq.total_hp)
		if is_full_match:
			economy.step_economy(0.0, sim_time, units, spatial_hash, projectile_sim, events, spawn_cb)
	last_step_usec = Time.get_ticks_usec() - t0
func _refresh_squad_orders() -> void:
	for sq: SimTypes.SquadState in squads:
		if sq.active and sq.order_type == SimTypes.OrderType.ATTACK_TARGET and sq.target_enemy_squad_id >= 0:
			var e_sq: SimTypes.SquadState = get_squad(sq.target_enemy_squad_id)
			if e_sq == null or not e_sq.active or e_sq.alive_count <= 0:
				_apply_squad_order(sq, SimTypes.OrderType.NONE, sq.center_pos, sq.avg_facing, -1, -1)
			else:
				var de: Vector2 = e_sq.center_pos - sq.center_pos; var fe: Vector2 = de.normalized() if de.length_squared() > 1.0 else sq.order_facing
				if int(sq.order_pos.x / SimTypes.CELL_SIZE) != int(e_sq.center_pos.x / SimTypes.CELL_SIZE) or int(sq.order_pos.y / SimTypes.CELL_SIZE) != int(e_sq.center_pos.y / SimTypes.CELL_SIZE):
					_apply_squad_order(sq, SimTypes.OrderType.ATTACK_TARGET, e_sq.center_pos, fe, sq.target_enemy_squad_id, -1)
				sq.order_pos = e_sq.center_pos; sq.order_facing = fe
		elif sq.active and sq.order_type == SimTypes.OrderType.ATTACK_BUILDING and sq.target_socket_id >= 0:
			var bs: EconomyTypes.SocketState = _get_socket(sq.target_socket_id)
			if bs == null or not bs.is_alive() or bs.team_owner < 0 or bs.team_owner == sq.team:
				_apply_squad_order(sq, SimTypes.OrderType.NONE, sq.center_pos, sq.avg_facing, -1, -1)
func _sync_match_obstacles() -> void:
	WorldMatchHelper.sync_match_obstacles(self, _static_obstacles)
func _acquire_squad_slot() -> SimTypes.SquadState:
	if squads.size() < SimTypes.MAX_SQUADS:
		var sq: SimTypes.SquadState = SimTypes.SquadState.new(); sq.squad_id = squads.size(); squads.append(sq); return sq
	for ex: SimTypes.SquadState in squads:
		if not ex.active:
			return ex
	return null
func _apply_squad_spawn_bonuses(squad_id: int, team: int) -> void:
	WorldMatchHelper.apply_squad_spawn_bonuses(self, squad_id, team)
func _get_socket(socket_id: int) -> EconomyTypes.SocketState:
	return WorldMatchHelper.get_socket(self, socket_id)
func _collect_valid_squads(team: int, squad_ids: PackedInt32Array, out_squads: Array[SimTypes.SquadState]) -> PackedInt32Array:
	var ids: PackedInt32Array = PackedInt32Array()
	for sid: int in squad_ids:
		var sq: SimTypes.SquadState = get_squad(sid)
		if sq != null and sq.active and sq.team == team and not out_squads.has(sq):
			out_squads.append(sq); ids.append(sid)
	return ids
func _apply_squad_order(sq: SimTypes.SquadState, o_type: int, pos: Vector2, face: Vector2, enemy_id: int, sock_id: int = -1) -> void:
	sq.order_type = o_type; sq.order_pos = pos; sq.target_enemy_squad_id = enemy_id; sq.target_socket_id = sock_id
	sq.order_facing = face.normalized() if face.length_squared() > 0.0001 else Vector2.RIGHT
	var def: UnitDef = combat.get_unit_def(sq.role)
	squad_ctrl.assign_unit_slots_to_squad(sq, units, def.formation_spacing if def != null else 30.0); flow_field.invalidate_squad_cache(sq.squad_id)
func _clamp_map(p: Vector2, margin: float) -> Vector2:
	return Vector2(clampf(p.x, margin, SimTypes.MAP_WIDTH - margin), clampf(p.y, margin, SimTypes.MAP_HEIGHT - margin))
func _on_unit_died(_uid: int, _sq_id: int, victim_team: int, _role: int, _pos: Vector2) -> void:
	var ke: EconomyTypes.TeamEconomy = economy.get_econ(1 - victim_team) if (is_full_match and not _in_skill_cast and (victim_team == 0 or victim_team == 1)) else null
	if ke != null:
		ke.units_killed += 1
func _on_building_destroyed(_socket_id: int, prev_team: int, _btype: int, _pos: Vector2) -> void:
	if is_full_match:
		var ke: EconomyTypes.TeamEconomy = economy.get_econ(1 - prev_team) if (not _in_skill_cast and (prev_team == 0 or prev_team == 1)) else null
		if ke != null:
			ke.buildings_destroyed += 1
		_sync_match_obstacles()
