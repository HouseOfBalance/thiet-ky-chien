class_name CommanderRules
extends RefCounted

# Quy tắc 3 Vị Tướng (Vaelor, Lyra, Aldric), Kỹ năng Chủ động, Nội tại & Học thuyết Lên Đời (100% Headless-Pure).

const VAELOR_RATION_MULT: float = 0.90
const VAELOR_SPEED_MULT: float = 1.08
const VAELOR_SKILL_CD: float = 35.0
const VAELOR_SKILL_RADIUS: float = 220.0
const VAELOR_WARCRY_DURATION: float = 5.0

const LYRA_INFANTRY_HP_MULT: float = 1.15
const LYRA_BUILDING_REPAIR_PER_SEC: float = 8.0
const LYRA_SKILL_CD: float = 40.0
const LYRA_SKILL_RADIUS: float = 200.0
const LYRA_ZONE_DURATION: float = 6.0
const AEGIS_AOE_DMG_MULT: float = 0.40

const ALDRIC_GOLD_GATHER_MULT: float = 1.15
const ALDRIC_AGE_DURATION_MULT: float = 0.80
const ALDRIC_SIEGE_RANGE_MULT: float = 1.10
const ALDRIC_SKILL_CD: float = 44.0
const ALDRIC_SKILL_RADIUS: float = 160.0
const ALDRIC_BUILDING_RADIUS: float = 175.0
const ALDRIC_UNIT_DAMAGE: float = 95.0
const ALDRIC_STUN_DURATION: float = 1.0
const ALDRIC_BUILDING_DAMAGE: float = 260.0

const AGE2_BASE_DURATION: float = 18.0
const AGE3_BASE_DURATION: float = 25.0
const DOCTRINE_SWIFT_CAV_SPEED_MULT: float = 1.15
const DOCTRINE_SIEGE_MASTERY_MULT: float = 1.20
const DOCTRINE_ROYAL_VALOR_HP_MULT: float = 1.20
const DOCTRINE_ROYAL_VALOR_CD_MULT: float = 0.75

static func get_commander_title(cmd_id: int) -> String:
	match cmd_id:
		SimTypes.CommanderId.VAELOR: return "Thống Chế Vaelor"
		SimTypes.CommanderId.LYRA: return "Nữ Tướng Lyra"
		SimTypes.CommanderId.ALDRIC: return "Đại Công Tước Aldric"
		_: return "Thống Chế Vaelor"

static func get_commander_subtitle(cmd_id: int) -> String:
	match cmd_id:
		SimTypes.CommanderId.VAELOR: return "Xung kích thần tốc • -10% Lương quân Đời 1 & Kỵ, +8% tốc chạy"
		SimTypes.CommanderId.LYRA: return "Phòng thủ thép • Khiên & Giáo +15% máu, công trình tự hồi phục"
		SimTypes.CommanderId.ALDRIC: return "Kinh tế & Pháo kích • +15% Vàng, lên Đời nhanh 20%, +10% tầm Nỏ & Pháo"
		_: return "Xung kích thần tốc"

static func get_skill_title(cmd_id: int) -> String:
	match cmd_id:
		SimTypes.CommanderId.VAELOR: return "Hiệu Lệnh Xung Phong"
		SimTypes.CommanderId.LYRA: return "Trận Đồ Khiên Thép"
		SimTypes.CommanderId.ALDRIC: return "Pháo Kích Hoàng Gia"
		_: return "Hiệu Lệnh Xung Phong"

static func get_skill_cooldown(cmd_id: int, econ: EconomyTypes.TeamEconomy) -> float:
	var base_cd: float = VAELOR_SKILL_CD
	match cmd_id:
		SimTypes.CommanderId.VAELOR: base_cd = VAELOR_SKILL_CD
		SimTypes.CommanderId.LYRA: base_cd = LYRA_SKILL_CD
		SimTypes.CommanderId.ALDRIC: base_cd = ALDRIC_SKILL_CD
	if econ != null and econ.doctrine_age3 == EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR:
		base_cd *= DOCTRINE_ROYAL_VALOR_CD_MULT
	return base_cd

static func get_skill_radius(cmd_id: int) -> float:
	match cmd_id:
		SimTypes.CommanderId.VAELOR: return VAELOR_SKILL_RADIUS
		SimTypes.CommanderId.LYRA: return LYRA_SKILL_RADIUS
		SimTypes.CommanderId.ALDRIC: return ALDRIC_SKILL_RADIUS
		_: return VAELOR_SKILL_RADIUS

static func is_ground_targeted(cmd_id: int) -> bool:
	return cmd_id == SimTypes.CommanderId.ALDRIC

static func get_adjusted_unit_cost(def: UnitDef, econ: EconomyTypes.TeamEconomy) -> Vector2i:
	if def == null:
		return Vector2i.ZERO
	var rations: int = def.cost_rations
	var gold: int = def.cost_gold
	if econ != null and econ.commander_id == SimTypes.CommanderId.VAELOR and _is_vaelor_discount_role(def.role):
		rations = maxi(0, int(roundf(float(rations) * VAELOR_RATION_MULT)))
	return Vector2i(rations, gold)

static func get_age_research_duration(target_age: int, cmd_id: int) -> float:
	var base_dur: float = AGE2_BASE_DURATION if target_age <= 2 else AGE3_BASE_DURATION
	if cmd_id == SimTypes.CommanderId.ALDRIC:
		base_dur *= ALDRIC_AGE_DURATION_MULT
	return base_dur

static func apply_spawn_bonuses(u: SimTypes.UnitState, econ: EconomyTypes.TeamEconomy) -> void:
	if u == null or econ == null:
		return
	u.commander_id = econ.commander_id
	if u.role == SimTypes.UnitRole.WORKER:
		return
	if u.role != SimTypes.UnitRole.HERO:
		match econ.commander_id:
			SimTypes.CommanderId.VAELOR:
				u.move_speed *= VAELOR_SPEED_MULT
			SimTypes.CommanderId.LYRA:
				if u.role == SimTypes.UnitRole.SHIELD or u.role == SimTypes.UnitRole.SPEAR:
					u.max_hp *= LYRA_INFANTRY_HP_MULT
					u.hp = u.max_hp
			SimTypes.CommanderId.ALDRIC:
				if u.role == SimTypes.UnitRole.CROSSBOW or u.role == SimTypes.UnitRole.SIEGE:
					u.attack_range *= ALDRIC_SIEGE_RANGE_MULT
		if econ.doctrine_age2 == EconomyTypes.AgeDoctrine.AGE2_SWIFT_RAIDERS:
			if u.role == SimTypes.UnitRole.CAVALRY or u.role == SimTypes.UnitRole.HEAVY_CAV:
				u.move_speed *= DOCTRINE_SWIFT_CAV_SPEED_MULT
		if econ.doctrine_age3 == EconomyTypes.AgeDoctrine.AGE3_SIEGE_MASTERY:
			if u.role == SimTypes.UnitRole.CROSSBOW or u.role == SimTypes.UnitRole.SIEGE:
				u.attack_range *= DOCTRINE_SIEGE_MASTERY_MULT
				u.attack_damage *= DOCTRINE_SIEGE_MASTERY_MULT
	if econ.doctrine_age3 == EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR:
		u.max_hp *= DOCTRINE_ROYAL_VALOR_HP_MULT
		u.hp = u.max_hp

static func configure_hero_state(u: SimTypes.UnitState, team: int, cmd_id: int, spawn_pos: Vector2) -> void:
	if u == null:
		return
	u.team = team; u.role = SimTypes.UnitRole.HERO; u.commander_id = cmd_id
	u.active = true; u.behavior = SimTypes.UnitBehaviorState.IDLE
	u.pos = spawn_pos; u.prev_pos = spawn_pos; u.goal_pos = spawn_pos; u.vel = Vector2.ZERO
	u.facing = Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT
	u.slot_offset = Vector2.ZERO; u.radius = 18.0; u.min_attack_range = 0.0
	u.attack_cooldown = 0.0; u.is_ranged = false; u.aoe_radius = 0.0
	u.target_uid = -1; u.target_socket_id = -1
	u.anim_swing_timer = 0.0; u.hit_flash_timer = 0.0
	u.charge_timer = 0.0; u.charge_ready = false; u.charge_cooldown = 0.0
	u.slow_timer = 0.0; u.warcry_timer = 0.0; u.aegis_timer = 0.0; u.stun_timer = 0.0
	u.heal_cooldown = 0.0; u.home_socket_id = -1; u.carrying_resource = false
	match cmd_id:
		SimTypes.CommanderId.VAELOR:
			u.max_hp = 540.0; u.hp = 540.0; u.move_speed = 110.0
			u.attack_damage = 34.0; u.attack_range = 38.0; u.attack_interval = 0.95
			u.has_charge = true; u.vs_building_mult = 1.15
		SimTypes.CommanderId.LYRA:
			u.max_hp = 650.0; u.hp = 650.0; u.move_speed = 92.0
			u.attack_damage = 28.0; u.attack_range = 36.0; u.attack_interval = 1.00
			u.has_charge = false; u.vs_building_mult = 1.00
		_:
			u.max_hp = 500.0; u.hp = 500.0; u.move_speed = 95.0
			u.attack_damage = 31.0; u.attack_range = 40.0; u.attack_interval = 1.00
			u.has_charge = false; u.vs_building_mult = 1.35

static func execute_skill(econ: EconomyTypes.TeamEconomy, target_pos: Vector2, units: Array[SimTypes.UnitState], sockets: Array[EconomyTypes.SocketState], events: SimEvents) -> bool:
	if econ == null or econ.skill_cooldown > 0.0:
		return false
	var center: Vector2 = _resolve_skill_center(econ, target_pos, units)
	var cd: float = get_skill_cooldown(econ.commander_id, econ)
	var radius: float = get_skill_radius(econ.commander_id)
	var r_sq: float = radius * radius
	econ.skill_max_cooldown = cd
	econ.skill_cooldown = cd
	if events != null:
		events.emit_commander_skill_cast(econ.team, econ.commander_id, center, radius)
	match econ.commander_id:
		SimTypes.CommanderId.VAELOR:
			for u: SimTypes.UnitState in units:
				if _is_unit_alive(u) and u.team == econ.team and center.distance_squared_to(u.pos) <= r_sq:
					u.warcry_timer = VAELOR_WARCRY_DURATION
					u.slow_timer = 0.0
		SimTypes.CommanderId.LYRA:
			econ.active_skill_zone_pos = center
			econ.active_skill_zone_timer = LYRA_ZONE_DURATION
			for u: SimTypes.UnitState in units:
				if _is_unit_alive(u) and u.team == econ.team and center.distance_squared_to(u.pos) <= r_sq:
					u.aegis_timer = LYRA_ZONE_DURATION
		SimTypes.CommanderId.ALDRIC:
			_execute_aldric_barrage(econ, center, units, sockets, events)
	return true

static func tick_commander_zones(econ: EconomyTypes.TeamEconomy, units: Array[SimTypes.UnitState], dt: float) -> void:
	if econ == null or dt <= 0.0 or econ.active_skill_zone_timer <= 0.0:
		return
	econ.active_skill_zone_timer = maxf(0.0, econ.active_skill_zone_timer - dt)
	if econ.commander_id == SimTypes.CommanderId.LYRA and econ.active_skill_zone_timer > 0.0:
		var r_sq: float = LYRA_SKILL_RADIUS * LYRA_SKILL_RADIUS
		for u: SimTypes.UnitState in units:
			if _is_unit_alive(u) and u.team == econ.team and econ.active_skill_zone_pos.distance_squared_to(u.pos) <= r_sq:
				u.aegis_timer = maxf(u.aegis_timer, econ.active_skill_zone_timer)

static func _execute_aldric_barrage(econ: EconomyTypes.TeamEconomy, center: Vector2, units: Array[SimTypes.UnitState], sockets: Array[EconomyTypes.SocketState], events: SimEvents) -> void:
	var unit_r_sq: float = ALDRIC_SKILL_RADIUS * ALDRIC_SKILL_RADIUS
	for u: SimTypes.UnitState in units:
		if not _is_unit_alive(u) or u.team == econ.team or center.distance_squared_to(u.pos) > unit_r_sq:
			continue
		var aegis_mitigated: bool = u.aegis_timer > 0.0
		var dmg: float = ALDRIC_UNIT_DAMAGE * (AEGIS_AOE_DMG_MULT if aegis_mitigated else 1.0)
		u.hp = maxf(0.0, u.hp - dmg)
		u.stun_timer = maxf(u.stun_timer, ALDRIC_STUN_DURATION)
		u.hit_flash_timer = 0.18
		if events != null:
			events.emit_unit_damaged(u.uid, u.team, u.role, SimTypes.UnitRole.HERO, u.pos, dmg, false, aegis_mitigated, false)
		if u.hp <= 0.0:
			u.active = false; u.behavior = SimTypes.UnitBehaviorState.DEAD
			econ.units_killed += 1
			if events != null:
				events.emit_unit_died(u.uid, u.squad_id, u.team, u.role, u.pos)
	var bld_r_sq: float = ALDRIC_BUILDING_RADIUS * ALDRIC_BUILDING_RADIUS
	for sock: EconomyTypes.SocketState in sockets:
		if sock == null or not sock.is_alive() or sock.team_owner < 0 or sock.team_owner == econ.team:
			continue
		if center.distance_squared_to(sock.pos) > bld_r_sq:
			continue
		var old_team: int = sock.team_owner
		var old_btype: int = sock.building_type
		sock.hp = maxf(0.0, sock.hp - ALDRIC_BUILDING_DAMAGE)
		if sock.hp <= 0.0:
			econ.buildings_destroyed += 1
			if sock.kind != EconomyTypes.SocketKind.KEEP_MAIN:
				sock.building_type = EconomyTypes.BuildingType.NONE
				if sock.kind == EconomyTypes.SocketKind.HIGH_OUTPOST:
					sock.team_owner = -1
			if events != null:
				events.emit_building_changed(sock.socket_id, old_team, sock.building_type, 0.0, sock.max_hp)
				events.emit_building_destroyed(sock.socket_id, old_team, old_btype, sock.pos)
		elif events != null:
			events.emit_building_changed(sock.socket_id, old_team, old_btype, sock.hp, sock.max_hp)

static func _resolve_skill_center(econ: EconomyTypes.TeamEconomy, target_pos: Vector2, units: Array[SimTypes.UnitState]) -> Vector2:
	if not is_ground_targeted(econ.commander_id):
		if econ.hero_uid >= 0 and econ.hero_uid < units.size():
			var indexed_hero: SimTypes.UnitState = units[econ.hero_uid]
			if _is_unit_alive(indexed_hero) and indexed_hero.uid == econ.hero_uid and indexed_hero.team == econ.team:
				return indexed_hero.pos
		for u: SimTypes.UnitState in units:
			if _is_unit_alive(u) and u.team == econ.team and (u.uid == econ.hero_uid or u.role == SimTypes.UnitRole.HERO):
				return u.pos
	return target_pos

static func _is_vaelor_discount_role(role: int) -> bool:
	return role == SimTypes.UnitRole.SHIELD or role == SimTypes.UnitRole.SPEAR or role == SimTypes.UnitRole.ARCHER or role == SimTypes.UnitRole.CAVALRY

static func _is_unit_alive(u: SimTypes.UnitState) -> bool:
	return u != null and u.active and u.hp > 0.0 and u.behavior != SimTypes.UnitBehaviorState.DEAD
