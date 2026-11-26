class_name NetProtocol
extends RefCounted

# Giao thuc nhi phan WebSocket nhe va bo loc Chong Gian Lan Suong Mu (Anti-Maphack) cho RTS 1v1 (Headless-Pure).
const OP_CREATE_ROOM: int = 1
const OP_JOIN_ROOM: int = 2
const OP_ROOM_STATUS: int = 3
const OP_MATCH_START: int = 4
const OP_PLAYER_CMD: int = 5
const OP_WORLD_DELTA: int = 6
const OP_RECONNECT: int = 7
const OP_FULL_SNAPSHOT: int = 8
const OP_ERROR: int = 9

const CMD_MOVE: int = 1
const CMD_FORMATION: int = 2
const CMD_ATTACK_SQUAD: int = 3
const CMD_ATTACK_BUILDING: int = 4
const CMD_BUILD: int = 5
const CMD_TRAIN: int = 6
const CMD_AGE_UP: int = 7
const CMD_CAST_SKILL: int = 8

static func encode_packet(op: int, body: Dictionary) -> PackedByteArray:
	var payload: Dictionary = {"op": op, "body": body}
	return var_to_bytes(payload)

static func decode_packet(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 4:
		return {}
	var decoded: Variant = bytes_to_var(raw)
	if decoded is Dictionary:
		var d: Dictionary = decoded
		if d.has("op") and typeof(d["op"]) == TYPE_INT and (d.get("body", {}) is Dictionary):
			return {"op": int(d["op"]), "body": _as_dict(d.get("body", {}))}
	elif decoded is Array:
		var arr: Array = decoded
		if arr.size() >= 2 and typeof(arr[0]) == TYPE_INT and (arr[1] is Dictionary):
			return {"op": int(arr[0]), "body": _as_dict(arr[1])}
	return {}

static func pack_world_delta_for_team(world: SimulationWorld, viewer_team: int, tick: int, ack_seq: int) -> PackedByteArray:
	return encode_packet(OP_WORLD_DELTA, _build_world_body(world, viewer_team, tick, ack_seq, false))

static func pack_full_snapshot(world: SimulationWorld, viewer_team: int, tick: int) -> PackedByteArray:
	return encode_packet(OP_FULL_SNAPSHOT, _build_world_body(world, viewer_team, tick, 0, true))

static func _build_world_body(world: SimulationWorld, viewer_team: int, tick: int, ack_seq: int, include_fog: bool) -> Dictionary:
	if world == null:
		return {}
	var fog: FogGrid = _get_fog(world)
	var vis_units: Array = []
	var vis_squad_uids: Dictionary = {}
	var vis_squad_hp: Dictionary = {}
	for u: SimTypes.UnitState in world.units:
		if u != null and u.active and u.hp > 0.0 and (u.team == viewer_team or fog == null or fog.is_unit_visible_to_team(viewer_team, u, world.units)):
			vis_units.append([u.uid, u.squad_id, u.team, u.role, u.commander_id, u.pos, u.vel, u.facing, u.hp, u.max_hp, u.anim_swing_timer, u.hit_flash_timer, u.on_high_ground, u.hidden_in_brush, u.carrying_resource, u.warcry_timer, u.aegis_timer])
			if u.squad_id >= 0:
				var list_uids: PackedInt32Array = _as_pia(vis_squad_uids.get(u.squad_id, PackedInt32Array()))
				list_uids.append(u.uid); vis_squad_uids[u.squad_id] = list_uids
				vis_squad_hp[u.squad_id] = float(vis_squad_hp.get(u.squad_id, 0.0)) + u.hp
	var packed_squads: Array = []
	for sq: SimTypes.SquadState in world.squads:
		if sq != null and sq.active and sq.alive_count > 0 and (sq.team == viewer_team or vis_squad_uids.has(sq.squad_id)):
			var is_ally: bool = (sq.team == viewer_team)
			var send_uids: PackedInt32Array = sq.unit_uids if is_ally else _as_pia(vis_squad_uids.get(sq.squad_id, PackedInt32Array()))
			var send_alive: int = sq.alive_count if is_ally else send_uids.size()
			var send_hp: float = sq.total_hp if is_ally else float(vis_squad_hp.get(sq.squad_id, sq.total_hp))
			packed_squads.append([sq.squad_id, sq.team, sq.role, send_uids, sq.center_pos, sq.banner_pos, sq.avg_facing, sq.order_type if is_ally else SimTypes.OrderType.NONE, sq.order_pos if is_ally else sq.center_pos, sq.order_facing if is_ally else sq.avg_facing, sq.target_enemy_squad_id if is_ally else -1, sq.target_socket_id if is_ally else -1, send_alive, sq.initial_count, send_hp, sq.max_total_hp])
	var packed_projs: Array = []
	for p: SimTypes.ProjectileState in world.projectile_sim.projectiles:
		if p != null and p.active:
			var proj_vis: bool = fog == null or not fog.enabled or p.team == viewer_team or fog.is_world_visible(viewer_team, p.pos) or fog.is_world_visible(viewer_team, p.target_pos) or fog.is_world_visible(viewer_team, p.start_pos)
			if proj_vis:
				packed_projs.append([p.proj_id, p.team, p.shooter_role, p.stuck_in_ground, p.ground_timer, p.start_pos, p.target_pos, p.pos, p.dir_2d, p.height_z, p.arc_peak, p.flight_elapsed, p.flight_duration, p.aoe_radius])
	var body: Dictionary = {"tick": tick, "ack_seq": ack_seq, "viewer_team": viewer_team, "sim_time": world.sim_time, "bloodlust_active": bool(_read_prop(world, &"bloodlust_active", false)), "match_over": bool(_read_prop(world, &"match_over", false)), "winner_team": int(_read_prop(world, &"winner_team", -1)), "win_reason": String(_read_prop(world, &"win_reason", "")), "econ": _pack_econ(_get_team_econ(world, viewer_team), viewer_team), "relic": _pack_relic(_get_relic(world)), "sockets": _pack_sockets(_get_sockets(world), fog, viewer_team), "units": vis_units, "squads": packed_squads, "projectiles": packed_projs}
	if include_fog:
		body["fog_bytes"] = fog.get_rg8_bytes(viewer_team).duplicate() if fog != null else PackedByteArray()
	return body

static func apply_snapshot_to_client_world(world: SimulationWorld, viewer_team: int, pkt_body: Dictionary, is_full: bool) -> void:
	if world == null or pkt_body.is_empty():
		return
	var prev_time: float = world.sim_time
	world.sim_time = float(pkt_body.get("sim_time", world.sim_time))
	var dt_est: float = clampf(world.sim_time - prev_time, 0.0, 0.25)
	_write_prop(world, &"bloodlust_active", bool(pkt_body.get("bloodlust_active", false))); _write_prop(world, &"match_over", bool(pkt_body.get("match_over", false)))
	_write_prop(world, &"winner_team", int(pkt_body.get("winner_team", -1))); _write_prop(world, &"win_reason", String(pkt_body.get("win_reason", "")))
	var fog: FogGrid = _get_fog(world)
	if is_full and fog != null and (pkt_body.get("fog_bytes") is PackedByteArray):
		fog.load_rg8_bytes(viewer_team, _as_pba(pkt_body["fog_bytes"]))
	_apply_econ(_get_team_econ(world, viewer_team), _as_dict(pkt_body.get("econ", {}))); _apply_relic(_get_relic(world), _as_dict(pkt_body.get("relic", {}))); _apply_sockets(_get_sockets(world), _as_arr(pkt_body.get("sockets", [])))
	var unit_cap: int = world.units.size()
	var seen_units: PackedByteArray = PackedByteArray()
	seen_units.resize(unit_cap); seen_units.fill(0)
	for row_v: Variant in _as_arr(pkt_body.get("units", [])):
		var r: Array = _as_arr(row_v)
		var uid: int = int(r[0]) if r.size() >= 17 else -1
		if uid >= 0 and uid < unit_cap:
			seen_units[uid] = 1
			var u: SimTypes.UnitState = world.units[uid]
			var in_pos: Vector2 = _vec2(r[5], u.pos)
			u.prev_pos = u.pos if u.active else in_pos; u.pos = in_pos; u.active = true
			u.squad_id = int(r[1]); u.team = int(r[2]); u.role = int(r[3]); u.commander_id = int(r[4])
			u.vel = _vec2(r[6], Vector2.ZERO); u.facing = _vec2(r[7], Vector2.RIGHT); u.hp = float(r[8]); u.max_hp = float(r[9])
			u.anim_swing_timer = float(r[10]); u.hit_flash_timer = float(r[11])
			u.on_high_ground = bool(r[12]); u.hidden_in_brush = bool(r[13]); u.carrying_resource = bool(r[14])
			u.warcry_timer = float(r[15]); u.aegis_timer = float(r[16])
			var def: UnitDef = world.combat.get_unit_def(u.role)
			if def != null:
				u.radius = def.unit_radius; u.move_speed = def.move_speed; u.is_ranged = def.is_ranged
			var spd: float = u.vel.length()
			if spd > 8.0 and dt_est > 0.0:
				u.run_phase = fmod(u.run_phase + dt_est * (spd / maxf(u.move_speed, 1.0)) * 9.5, TAU)
			u.behavior = SimTypes.UnitBehaviorState.ATTACKING if u.anim_swing_timer > 0.0 else (SimTypes.UnitBehaviorState.MOVING if spd > 5.0 else SimTypes.UnitBehaviorState.IDLE)
	for i: int in range(unit_cap):
		if seen_units[i] == 0:
			world.units[i].active = false; world.units[i].behavior = SimTypes.UnitBehaviorState.DEAD
	for sq_old: SimTypes.SquadState in world.squads:
		if sq_old != null:
			sq_old.active = false; sq_old.alive_count = 0
	for sq_v: Variant in _as_arr(pkt_body.get("squads", [])):
		var sr: Array = _as_arr(sq_v)
		var sid: int = int(sr[0]) if sr.size() >= 16 else -1
		if sid >= 0 and sid < SimTypes.MAX_SQUADS * 2:
			while world.squads.size() <= sid:
				var nsq: SimTypes.SquadState = SimTypes.SquadState.new()
				nsq.squad_id = world.squads.size(); world.squads.append(nsq)
			var sq: SimTypes.SquadState = world.squads[sid]
			sq.squad_id = sid; sq.active = true; sq.team = int(sr[1]); sq.role = int(sr[2]); sq.unit_uids = _as_pia(sr[3])
			sq.center_pos = _vec2(sr[4], Vector2.ZERO); sq.banner_pos = _vec2(sr[5], sq.center_pos); sq.avg_facing = _vec2(sr[6], Vector2.RIGHT)
			sq.order_type = int(sr[7]); sq.order_pos = _vec2(sr[8], sq.center_pos); sq.order_facing = _vec2(sr[9], Vector2.RIGHT)
			sq.target_enemy_squad_id = int(sr[10]); sq.target_socket_id = int(sr[11])
			sq.alive_count = int(sr[12]); sq.initial_count = int(sr[13]); sq.total_hp = float(sr[14]); sq.max_total_hp = float(sr[15])
	var projs: Array[SimTypes.ProjectileState] = world.projectile_sim.projectiles
	var seen_projs: PackedByteArray = PackedByteArray()
	seen_projs.resize(projs.size()); seen_projs.fill(0)
	for pr_v: Variant in _as_arr(pkt_body.get("projectiles", [])):
		var pr: Array = _as_arr(pr_v)
		var pid: int = int(pr[0]) if pr.size() >= 14 else -1
		if pid >= 0 and pid < projs.size():
			seen_projs[pid] = 1
			var p: SimTypes.ProjectileState = projs[pid]
			var in_ppos: Vector2 = _vec2(pr[7], p.pos)
			p.prev_pos = p.pos if p.active else in_ppos; p.pos = in_ppos; p.active = true; p.team = int(pr[1]); p.shooter_role = int(pr[2])
			p.stuck_in_ground = bool(pr[3]); p.ground_timer = float(pr[4]); p.start_pos = _vec2(pr[5], in_ppos); p.target_pos = _vec2(pr[6], in_ppos)
			p.dir_2d = _vec2(pr[8], Vector2.RIGHT); p.height_z = float(pr[9]); p.arc_peak = float(pr[10])
			p.flight_elapsed = float(pr[11]); p.flight_duration = float(pr[12]); p.aoe_radius = float(pr[13])
	for i: int in range(projs.size()):
		if seen_projs[i] == 0:
			projs[i].active = false

static func _pack_econ(ec: EconomyTypes.TeamEconomy, team: int) -> Dictionary:
	if ec == null:
		return {"team": team}
	var st: Dictionary = {"total_rations_gathered": ec.total_rations_gathered, "total_gold_gathered": ec.total_gold_gathered, "units_trained": ec.units_trained, "units_killed": ec.units_killed, "buildings_destroyed": ec.buildings_destroyed}
	return {"team": ec.team, "commander_id": ec.commander_id, "rations": ec.rations, "gold": ec.gold, "age": ec.age, "researching_age": ec.researching_age, "pending_doctrine": ec.pending_doctrine, "age_timer": ec.age_timer, "age_duration": ec.age_duration, "doctrine_age2": ec.doctrine_age2, "doctrine_age3": ec.doctrine_age3, "hero_uid": ec.hero_uid, "hero_respawn_timer": ec.hero_respawn_timer, "skill_cooldown": ec.skill_cooldown, "skill_max_cooldown": ec.skill_max_cooldown, "active_skill_zone_pos": ec.active_skill_zone_pos, "active_skill_zone_timer": ec.active_skill_zone_timer, "total_rations_gathered": ec.total_rations_gathered, "total_gold_gathered": ec.total_gold_gathered, "units_trained": ec.units_trained, "units_killed": ec.units_killed, "buildings_destroyed": ec.buildings_destroyed, "stats": st}
static func _apply_econ(ec: EconomyTypes.TeamEconomy, d: Dictionary) -> void:
	if ec == null or d.is_empty():
		return
	ec.commander_id = int(d.get("commander_id", ec.commander_id)); ec.rations = float(d.get("rations", ec.rations)); ec.gold = float(d.get("gold", ec.gold))
	ec.age = int(d.get("age", ec.age)); ec.researching_age = int(d.get("researching_age", ec.researching_age)); ec.pending_doctrine = int(d.get("pending_doctrine", ec.pending_doctrine))
	ec.age_timer = float(d.get("age_timer", ec.age_timer)); ec.age_duration = float(d.get("age_duration", ec.age_duration))
	ec.doctrine_age2 = int(d.get("doctrine_age2", ec.doctrine_age2)); ec.doctrine_age3 = int(d.get("doctrine_age3", ec.doctrine_age3))
	ec.hero_uid = int(d.get("hero_uid", ec.hero_uid)); ec.hero_respawn_timer = float(d.get("hero_respawn_timer", ec.hero_respawn_timer))
	ec.skill_cooldown = float(d.get("skill_cooldown", ec.skill_cooldown)); ec.skill_max_cooldown = float(d.get("skill_max_cooldown", ec.skill_max_cooldown))
	ec.active_skill_zone_pos = _vec2(d.get("active_skill_zone_pos", ec.active_skill_zone_pos), ec.active_skill_zone_pos); ec.active_skill_zone_timer = float(d.get("active_skill_zone_timer", ec.active_skill_zone_timer))
	ec.total_rations_gathered = float(d.get("total_rations_gathered", ec.total_rations_gathered)); ec.total_gold_gathered = float(d.get("total_gold_gathered", ec.total_gold_gathered))
	ec.units_trained = int(d.get("units_trained", ec.units_trained)); ec.units_killed = int(d.get("units_killed", ec.units_killed)); ec.buildings_destroyed = int(d.get("buildings_destroyed", ec.buildings_destroyed))
static func _pack_relic(r: EconomyTypes.RelicPoint) -> Dictionary:
	return {} if r == null else {"pos": r.pos, "radius": r.radius, "owner_team": r.owner_team, "capture_team": r.capture_team, "capture_progress": r.capture_progress, "hold_time_blue": r.hold_time_blue, "hold_time_red": r.hold_time_red}
static func _apply_relic(r: EconomyTypes.RelicPoint, d: Dictionary) -> void:
	if r != null and not d.is_empty():
		r.pos = _vec2(d.get("pos", r.pos), r.pos); r.radius = float(d.get("radius", r.radius)); r.owner_team = int(d.get("owner_team", r.owner_team))
		r.capture_team = int(d.get("capture_team", r.capture_team)); r.capture_progress = float(d.get("capture_progress", r.capture_progress))
		r.hold_time_blue = float(d.get("hold_time_blue", r.hold_time_blue)); r.hold_time_red = float(d.get("hold_time_red", r.hold_time_red))
static func _pack_sockets(sockets: Array, fog: FogGrid, viewer_team: int) -> Array:
	var out: Array = []
	for sv: Variant in sockets:
		if sv is EconomyTypes.SocketState:
			var s: EconomyTypes.SocketState = sv as EconomyTypes.SocketState
			var col: int = clampi(int(floorf(s.pos.x / SimTypes.CELL_SIZE)), 0, SimTypes.GRID_COLS - 1)
			var row: int = clampi(int(floorf(s.pos.y / SimTypes.CELL_HEIGHT)), 0, SimTypes.GRID_ROWS - 1)
			var hide_enemy: bool = fog != null and fog.enabled and s.team_owner != viewer_team and s.kind != EconomyTypes.SocketKind.KEEP_MAIN and fog.get_cell_state(viewer_team, col, row) == FogGrid.UNEXPLORED
			var neutral_kind: bool = (s.kind == EconomyTypes.SocketKind.RESOURCE_MINE or s.kind == EconomyTypes.SocketKind.HIGH_OUTPOST)
			out.append({"socket_id": s.socket_id, "kind": s.kind, "team_owner": (-1 if neutral_kind else s.team_owner) if hide_enemy else s.team_owner, "building_type": EconomyTypes.BuildingType.NONE if hide_enemy else s.building_type, "is_gold_mine": s.is_gold_mine, "is_high_ground": s.is_high_ground, "pos": s.pos, "radius": s.radius, "hp": 0.0 if hide_enemy else s.hp, "max_hp": 0.0 if hide_enemy else s.max_hp})
	return out
static func _apply_sockets(sockets: Array, arr: Array) -> void:
	for dv: Variant in arr:
		var d: Dictionary = _as_dict(dv)
		var sid: int = int(d.get("socket_id", -1))
		if sid >= 0:
			while sockets.size() <= sid:
				var ns: EconomyTypes.SocketState = EconomyTypes.SocketState.new()
				ns.socket_id = sockets.size(); sockets.append(ns)
			if sockets[sid] is EconomyTypes.SocketState:
				var s: EconomyTypes.SocketState = sockets[sid] as EconomyTypes.SocketState
				s.socket_id = sid; s.kind = int(d.get("kind", s.kind)); s.team_owner = int(d.get("team_owner", s.team_owner)); s.building_type = int(d.get("building_type", s.building_type))
				s.is_gold_mine = bool(d.get("is_gold_mine", s.is_gold_mine)); s.is_high_ground = bool(d.get("is_high_ground", s.is_high_ground))
				s.pos = _vec2(d.get("pos", s.pos), s.pos); s.radius = float(d.get("radius", s.radius)); s.hp = float(d.get("hp", s.hp)); s.max_hp = float(d.get("max_hp", s.max_hp))
static func _get_fog(world: SimulationWorld) -> FogGrid:
	var f: Variant = world.get(&"fog")
	return (f as FogGrid) if (f is FogGrid) else null
static func _get_team_econ(world: SimulationWorld, team: int) -> EconomyTypes.TeamEconomy:
	var ec: Variant = world.get(&"economy")
	for src: Variant in [ec, (ec as Object).get(&"teams") if (ec is Object) else null, (ec as Object).get(&"economies") if (ec is Object) else null]:
		var arr: Array = _as_arr(src)
		if team >= 0 and team < arr.size() and (arr[team] is EconomyTypes.TeamEconomy):
			return arr[team] as EconomyTypes.TeamEconomy
	if ec is Object and (ec as Object).has_method(&"get_team_economy"):
		var r: Variant = (ec as Object).call(&"get_team_economy", team)
		return (r as EconomyTypes.TeamEconomy) if (r is EconomyTypes.TeamEconomy) else null
	return null
static func _get_sockets(world: SimulationWorld) -> Array:
	return _as_arr(_read_prop(world, &"sockets", []))
static func _get_relic(world: SimulationWorld) -> EconomyTypes.RelicPoint:
	var r: Variant = _read_prop(world, &"relic", null)
	return (r as EconomyTypes.RelicPoint) if (r is EconomyTypes.RelicPoint) else null
static func _read_prop(world: SimulationWorld, key: StringName, fallback: Variant) -> Variant:
	var v: Variant = world.get(key)
	if v != null:
		return v
	var ec: Variant = world.get(&"economy")
	if ec is Object and (ec as Object).get(key) != null:
		return (ec as Object).get(key)
	return fallback
static func _write_prop(world: SimulationWorld, key: StringName, val: Variant) -> void:
	world.set(key, val)
	var ec: Variant = world.get(&"economy")
	if ec is Object:
		(ec as Object).set(key, val)
static func _vec2(v: Variant, fallback: Vector2) -> Vector2:
	return v if (v is Vector2) else fallback
static func _as_dict(v: Variant) -> Dictionary:
	return v if (v is Dictionary) else {}
static func _as_arr(v: Variant) -> Array:
	return v if (v is Array) else []
static func _as_pia(v: Variant) -> PackedInt32Array:
	return v if (v is PackedInt32Array) else PackedInt32Array()
static func _as_pba(v: Variant) -> PackedByteArray:
	return v if (v is PackedByteArray) else PackedByteArray()
