class_name ProjectileSim
extends RefCounted

# Mo phong quy dao dan ban parabol (Cung, No, Phap Su, May Ban Da, Thap Canh) va Object Pool tai su dung 100%.
# Hoan toan thuan du lieu tren tang Simulation (Headless-Pure, M1 + M2).

const MIN_FLIGHT_DURATION: float = 0.18
const MIN_FLIGHT_SPEED: float = 120.0
const HIT_CHECK_THRESHOLD: float = 0.85
const BUILDING_HIT_THRESHOLD: float = 0.95
const GROUND_STICK_DURATION: float = 1.25
const MYSTIC_SLOW_DURATION: float = 2.2
const SIEGE_BUILDING_MULT: float = 3.0

var projectiles: Array[SimTypes.ProjectileState] = []
var sockets_ref: Array[EconomyTypes.SocketState] = []
var bloodlust_flag: bool = false
var _pool_cursor: int = 0

func _init(p_max_projectiles: int = SimTypes.MAX_PROJECTILES) -> void:
	var capacity: int = maxi(1, p_max_projectiles)
	projectiles.clear(); projectiles.resize(capacity)
	for i: int in range(capacity):
		var p: SimTypes.ProjectileState = SimTypes.ProjectileState.new()
		p.reset(i); projectiles[i] = p
	_pool_cursor = 0

func clear_all() -> void:
	for i: int in range(projectiles.size()):
		projectiles[i].reset(i)
	_pool_cursor = 0

func spawn_arrow(team: int, shooter_uid: int, shooter_role: int, start_pos: Vector2, target_pos: Vector2, intended_target_uid: int, base_damage: float, speed: float, arc_peak: float, hit_radius: float, events: SimEvents) -> int:
	return spawn_ballistic(team, shooter_uid, shooter_role, start_pos, target_pos, intended_target_uid, -1, base_damage, speed, arc_peak, hit_radius, 0.0, false, false, events)

func spawn_ballistic(team: int, shooter_uid: int, shooter_role: int, start_pos: Vector2, target_pos: Vector2, intended_target_uid: int, target_socket_id: int, base_damage: float, speed: float, arc_peak: float, hit_radius: float, aoe_radius: float, applies_slow: bool, shooter_high_ground: bool, events: SimEvents) -> int:
	var slot_idx: int = _acquire_slot()
	if slot_idx < 0:
		return -1

	var p: SimTypes.ProjectileState = projectiles[slot_idx]
	p.reset(slot_idx); p.active = true
	p.team = team; p.shooter_uid = shooter_uid; p.shooter_role = shooter_role
	p.intended_target_uid = intended_target_uid; p.target_socket_id = target_socket_id
	p.start_pos = start_pos; p.target_pos = target_pos; p.pos = start_pos; p.prev_pos = start_pos

	var delta: Vector2 = target_pos - start_pos
	p.dir_2d = delta.normalized() if delta.length_squared() > 0.0001 else (Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT)
	var effective_speed: float = maxf(MIN_FLIGHT_SPEED, speed)
	p.flight_duration = maxf(MIN_FLIGHT_DURATION, start_pos.distance_to(target_pos) / effective_speed)
	p.flight_elapsed = 0.0; p.height_z = 0.0
	p.arc_peak = maxf(0.0, arc_peak); p.base_damage = maxf(0.0, base_damage)
	p.hit_radius = maxf(1.0, hit_radius); p.aoe_radius = maxf(0.0, aoe_radius)
	p.applies_slow = applies_slow; p.shooter_high_ground = shooter_high_ground

	if events != null:
		events.emit_projectile_spawned(p.proj_id, p.team, p.start_pos, p.target_pos, p.arc_peak)
	return p.proj_id

func step(dt: float, spatial_hash: SpatialHash, units: Array[SimTypes.UnitState], combat: CombatResolver, events: SimEvents) -> void:
	if dt <= 0.0:
		return

	var count: int = projectiles.size()
	var unit_count: int = units.size()

	for i: int in range(count):
		var p: SimTypes.ProjectileState = projectiles[i]
		if not p.active:
			continue
		if p.stuck_in_ground:
			p.prev_pos = p.pos; p.ground_timer -= dt
			if p.ground_timer <= 0.0:
				p.reset(p.proj_id)
			continue

		p.prev_pos = p.pos; p.flight_elapsed += dt
		var t: float = clampf(p.flight_elapsed / maxf(0.001, p.flight_duration), 0.0, 1.0)
		p.pos = p.start_pos.lerp(p.target_pos, t)
		p.height_z = 4.0 * p.arc_peak * t * (1.0 - t)
		if t < HIT_CHECK_THRESHOLD:
			continue

		var enemy_team: int = SimTypes.Team.RED if p.team == SimTypes.Team.BLUE else SimTypes.Team.BLUE
		var target_sock: EconomyTypes.SocketState = _find_target_socket(p.target_socket_id, p.team) if p.target_socket_id >= 0 else null
		var lock_building: bool = target_sock != null and p.target_pos.distance_to(target_sock.pos) <= target_sock.radius + p.hit_radius + 40.0

		if p.aoe_radius > 1.0:
			var aoe_hit_uid: int = -1 if lock_building else _find_enemy_unit(p.pos, p.hit_radius, enemy_team, spatial_hash, units)
			var bldg_ready: bool = p.target_socket_id >= 0 and t >= BUILDING_HIT_THRESHOLD and _find_nearby_enemy_socket(p.pos, p.hit_radius + p.aoe_radius + 20.0, p.team, p.target_socket_id) != null
			if aoe_hit_uid >= 0 or bldg_ready or t >= 1.0:
				if t >= 1.0:
					p.pos = p.target_pos; p.height_z = 0.0
				_detonate_aoe(p, aoe_hit_uid, enemy_team, units, spatial_hash, combat, events)
				p.reset(p.proj_id)
			continue

		if p.target_socket_id >= 0 and t >= BUILDING_HIT_THRESHOLD:
			var hit_sock: EconomyTypes.SocketState = _find_nearby_enemy_socket(p.pos, p.hit_radius + 24.0, p.team, p.target_socket_id)
			if hit_sock != null:
				if combat != null:
					var b_mult: float = SIEGE_BUILDING_MULT if p.shooter_role == SimTypes.UnitRole.SIEGE else -1.0
					combat.apply_building_damage(hit_sock, p.team, p.shooter_role, p.base_damage, b_mult, bloodlust_flag, events)
				if events != null:
					events.emit_projectile_hit(p.proj_id, -1, p.pos, false)
				p.reset(p.proj_id)
				continue

		if not lock_building:
			var hit_uid: int = _find_enemy_unit(p.pos, p.hit_radius, enemy_team, spatial_hash, units)
			if hit_uid >= 0 and hit_uid < unit_count:
				var victim: SimTypes.UnitState = units[hit_uid]
				if victim != null and victim.active and victim.hp > 0.0:
					if victim.on_high_ground and not p.shooter_high_ground:
						if ((p.proj_id * 37 + int(p.flight_elapsed * 1000.0)) & 3) == 0:
							p.height_z = 0.0; p.stuck_in_ground = true; p.ground_timer = GROUND_STICK_DURATION
							if events != null:
								events.emit_projectile_missed_elevation(p.pos)
								events.emit_projectile_hit(p.proj_id, -1, p.pos, true)
							continue
					if combat != null:
						combat.apply_damage(victim, p.shooter_role, p.base_damage, true, false, events)
					if p.applies_slow:
						victim.slow_timer = maxf(victim.slow_timer, MYSTIC_SLOW_DURATION)
					if events != null:
						events.emit_projectile_hit(p.proj_id, hit_uid, p.pos, false)
					p.reset(p.proj_id)
					continue

		if t >= 1.0:
			p.pos = p.target_pos; p.height_z = 0.0
			p.stuck_in_ground = true; p.ground_timer = GROUND_STICK_DURATION
			if events != null:
				events.emit_projectile_hit(p.proj_id, -1, p.pos, true)

func get_active_count() -> int:
	var active_count: int = 0
	for i: int in range(projectiles.size()):
		if projectiles[i].active:
			active_count += 1
	return active_count

func get_flying_count() -> int:
	var flying_count: int = 0
	for i: int in range(projectiles.size()):
		var p: SimTypes.ProjectileState = projectiles[i]
		if p.active and not p.stuck_in_ground:
			flying_count += 1
	return flying_count

func _detonate_aoe(p: SimTypes.ProjectileState, hit_uid: int, enemy_team: int, units: Array[SimTypes.UnitState], spatial_hash: SpatialHash, combat: CombatResolver, events: SimEvents) -> void:
	if combat != null:
		combat.apply_aoe_damage(p.pos, p.aoe_radius, p.team, p.shooter_role, p.base_damage, units, spatial_hash, events)
		var b_mult: float = SIEGE_BUILDING_MULT if p.shooter_role == SimTypes.UnitRole.SIEGE else -1.0
		for i: int in range(sockets_ref.size()):
			var sock: EconomyTypes.SocketState = sockets_ref[i]
			if sock != null and sock.is_alive() and sock.team_owner >= 0 and sock.team_owner != p.team:
				var reach: float = sock.radius + p.aoe_radius + p.hit_radius
				if p.pos.distance_squared_to(sock.pos) <= reach * reach:
					combat.apply_building_damage(sock, p.team, p.shooter_role, p.base_damage, b_mult, bloodlust_flag, events)
	if p.applies_slow:
		var rad_sq: float = p.aoe_radius * p.aoe_radius
		for i: int in range(units.size()):
			var u: SimTypes.UnitState = units[i]
			if u != null and u.active and u.hp > 0.0 and u.team == enemy_team and p.pos.distance_squared_to(u.pos) <= rad_sq:
				u.slow_timer = maxf(u.slow_timer, MYSTIC_SLOW_DURATION)
	if events != null:
		events.emit_projectile_hit(p.proj_id, hit_uid, p.pos, hit_uid < 0)

func _find_enemy_unit(center: Vector2, hit_radius: float, enemy_team: int, spatial_hash: SpatialHash, units: Array[SimTypes.UnitState]) -> int:
	if spatial_hash != null and spatial_hash._active_cell_count > 0:
		return spatial_hash.find_nearest_enemy(center, hit_radius, enemy_team, units)
	var best_uid: int = -1
	var best_d2: float = INF
	for i: int in range(units.size()):
		var u: SimTypes.UnitState = units[i]
		if u != null and u.active and u.hp > 0.0 and u.team == enemy_team:
			var lim: float = hit_radius + u.radius
			var d2: float = u.pos.distance_squared_to(center)
			if d2 <= lim * lim and d2 < best_d2:
				best_d2 = d2; best_uid = i
	return best_uid

func _find_target_socket(socket_id: int, shooter_team: int) -> EconomyTypes.SocketState:
	if socket_id < 0:
		return null
	for i: int in range(sockets_ref.size()):
		var sock: EconomyTypes.SocketState = sockets_ref[i]
		if sock != null and sock.socket_id == socket_id and sock.is_alive() and sock.team_owner >= 0 and sock.team_owner != shooter_team:
			return sock
	return null

func _find_nearby_enemy_socket(pos: Vector2, extra_radius: float, shooter_team: int, preferred_id: int) -> EconomyTypes.SocketState:
	var pref: EconomyTypes.SocketState = _find_target_socket(preferred_id, shooter_team)
	if pref != null and pos.distance_to(pref.pos) <= pref.radius + extra_radius:
		return pref
	var best: EconomyTypes.SocketState = null
	var best_d2: float = INF
	for i: int in range(sockets_ref.size()):
		var sock: EconomyTypes.SocketState = sockets_ref[i]
		if sock != null and sock.is_alive() and sock.team_owner >= 0 and sock.team_owner != shooter_team:
			var reach: float = sock.radius + extra_radius
			var d2: float = pos.distance_squared_to(sock.pos)
			if d2 <= reach * reach and d2 < best_d2:
				best_d2 = d2; best = sock
	return best

func _acquire_slot() -> int:
	var count: int = projectiles.size()
	if count == 0:
		return -1
	for offset: int in range(count):
		var idx: int = (_pool_cursor + offset) % count
		if not projectiles[idx].active:
			_pool_cursor = (idx + 1) % count
			return idx
	var oldest_ground_idx: int = -1
	var lowest_timer: float = INF
	for i: int in range(count):
		var cand: SimTypes.ProjectileState = projectiles[i]
		if cand.stuck_in_ground and cand.ground_timer < lowest_timer:
			lowest_timer = cand.ground_timer; oldest_ground_idx = i
	if oldest_ground_idx >= 0:
		_pool_cursor = (oldest_ground_idx + 1) % count
		return oldest_ground_idx
	return -1
