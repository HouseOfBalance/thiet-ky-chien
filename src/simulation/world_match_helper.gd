class_name WorldMatchHelper
extends RefCounted

# Bộ trợ giúp dữ liệu trận 1v1 cho SimulationWorld (100% Headless-Pure, Static Typing).

static func sync_match_obstacles(world: SimulationWorld, static_obstacles: Array[SimTypes.ObstacleDef]) -> void:
	var merged: Array[SimTypes.ObstacleDef] = []
	merged.assign(static_obstacles)
	for sock: EconomyTypes.SocketState in world.economy.sockets:
		if sock != null and sock.is_alive() and sock.building_type != EconomyTypes.BuildingType.MINE_CAMP:
			merged.append(SimTypes.ObstacleDef.new(100 + sock.socket_id, sock.pos, sock.radius * 0.85))
	world.set_obstacles(merged)

static func apply_squad_spawn_bonuses(world: SimulationWorld, squad_id: int, team: int) -> void:
	var sq: SimTypes.SquadState = world.get_squad(squad_id)
	var econ: EconomyTypes.TeamEconomy = world.economy.get_econ(team)
	if sq != null and sq.active and econ != null:
		var max_sum: float = 0.0
		for uid: int in sq.unit_uids:
			if uid >= 0 and uid < world.units.size() and world.units[uid].active:
				CommanderRules.apply_spawn_bonuses(world.units[uid], econ)
				max_sum += world.units[uid].max_hp
		sq.max_total_hp = maxf(1.0, max_sum)
		world.squad_ctrl.refresh_squad_metrics(sq, world.units, world.events)

static func get_train_rally_pos(world: SimulationWorld, team: int, role: int) -> Vector2:
	var req: int = EconomyTypes.BuildingType.BARRACKS
	if role == SimTypes.UnitRole.ARCHER or role == SimTypes.UnitRole.CROSSBOW:
		req = EconomyTypes.BuildingType.ARCHERY_RANGE
	elif role == SimTypes.UnitRole.CAVALRY or role == SimTypes.UnitRole.HEAVY_CAV:
		req = EconomyTypes.BuildingType.STABLE
	elif role == SimTypes.UnitRole.MYSTIC or role == SimTypes.UnitRole.SIEGE:
		req = EconomyTypes.BuildingType.SANCTUM_SIEGE
	for sock: EconomyTypes.SocketState in world.economy.sockets:
		if sock != null and sock.team_owner == team and sock.building_type == req and sock.is_alive():
			return MapLayout1v1.get_rally_pos(team, sock.pos)
	return MapLayout1v1.get_rally_pos(team, MapLayout1v1.get_keep_pos(team))

static func get_socket(world: SimulationWorld, socket_id: int) -> EconomyTypes.SocketState:
	for sock: EconomyTypes.SocketState in world.economy.sockets:
		if sock != null and sock.socket_id == socket_id:
			return sock
	return null

static func spawn_special_unit(world: SimulationWorld, team: int, role: int, world_pos: Vector2, home_socket: int) -> int:
	var econ: EconomyTypes.TeamEconomy = world.economy.get_econ(team)
	var cmd_id: int = econ.commander_id if econ != null else SimTypes.CommanderId.VAELOR
	if role == SimTypes.UnitRole.HERO:
		var sq_id: int = world.spawn_squad(team, role, world_pos, Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT)
		if sq_id < 0:
			if econ != null and econ.hero_uid < 0 and econ.hero_respawn_timer <= 0.0:
				econ.hero_respawn_timer = 1.0
			return -1
		var sq: SimTypes.SquadState = world.squads[sq_id]
		var hu: SimTypes.UnitState = world.units[sq.unit_uids[0]]
		CommanderRules.configure_hero_state(hu, team, cmd_id, hu.pos)
		CommanderRules.apply_spawn_bonuses(hu, econ)
		sq.max_total_hp = hu.max_hp
		world.squad_ctrl.refresh_squad_metrics(sq, world.units, world.events)
		return hu.uid
	if world.get_team_alive_count(team) >= SimTypes.MAX_UNITS_PER_TEAM or world.get_total_alive_count() >= SimTypes.MAX_TOTAL_UNITS:
		return -1
	for u: SimTypes.UnitState in world.units:
		if not u.active:
			var def: UnitDef = world.combat.get_unit_def(role)
			var p: Vector2 = Vector2(clampf(world_pos.x, 24.0, SimTypes.MAP_WIDTH - 24.0), clampf(world_pos.y, 24.0, SimTypes.MAP_HEIGHT - 24.0))
			u.reset(u.uid); u.squad_id = -1; u.team = team; u.role = role; u.commander_id = cmd_id; u.active = true; u.behavior = SimTypes.UnitBehaviorState.IDLE
			u.pos = p; u.prev_pos = p; u.goal_pos = p; u.home_socket_id = home_socket; u.facing = Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT
			u.max_hp = def.max_hp if def != null else 65.0; u.hp = u.max_hp; u.radius = def.unit_radius if def != null else 11.5; u.move_speed = def.move_speed if def != null else 86.0
			u.attack_damage = def.attack_damage if def != null else 5.0; u.attack_range = def.attack_range if def != null else 26.0; u.attack_interval = def.attack_interval if def != null else 1.35
			world.events.emit_unit_spawned(u.uid, -1, team, role, p)
			return u.uid
	return -1
