class_name CombatResolver
extends RefCounted

# Bộ giải quyết sát thương M1 + M2: 10 vai trò (8 binh chủng + Dân phu + Tướng),
# xuyên khiên Nỏ Thủ, Trận Đồ Khiên Thép Lyra, nổ lan AoE & phá hủy công trình (100% Headless-Pure).

const ROLE_COUNT: int = 10
const COUNTER_MULT_THRESHOLD: float = 1.35
const SHIELD_BLOCK_THRESHOLD: float = 0.25
const MAX_DAMAGE_REDUCTION: float = 0.95
const HIT_FLASH_DURATION: float = 0.11
const AEGIS_ARROW_REDUCTION: float = 0.60
const CROSSBOW_VS_SHIELD_MULT: float = 2.0
const AOE_MIN_FALLOFF: float = 0.55
const BLOODLUST_BUILDING_MULT: float = 1.50
const DEFAULT_CAVALRY_CHARGE_MULT: float = 1.80
const DEFAULT_SHIELD_ARROW_REDUCTION: float = 0.45

var _role_defs: Array[UnitDef] = []
var _fallback_defs: Array[UnitDef] = []
var _extra_defs: Dictionary = {}
var _aoe_uids: Array[int] = []

var _out_is_counter: bool = false
var _out_shield_blocked: bool = false
var _out_is_charge_hit: bool = false

func _init() -> void:
	_role_defs.resize(ROLE_COUNT)
	for i: int in range(ROLE_COUNT):
		_role_defs[i] = null
	_build_fallback_defs()

func register_unit_def(def: UnitDef) -> void:
	if def != null:
		_store_def_for_role(def.role, def)

func register_unit_defs(defs_by_role: Dictionary) -> void:
	var keys: Array = defs_by_role.keys()
	for i: int in range(keys.size()):
		var key: Variant = keys[i]
		var val: Variant = defs_by_role[key]
		if val is UnitDef:
			var def: UnitDef = val as UnitDef
			_store_def_for_role(int(key) if typeof(key) == TYPE_INT else def.role, def)

func get_unit_def(role: int) -> UnitDef:
	if role >= 0 and role < ROLE_COUNT:
		return _role_defs[role] if _role_defs[role] != null else _fallback_defs[role]
	var extra: Variant = _extra_defs.get(role, null)
	return (extra as UnitDef) if extra is UnitDef else null

func clear_unit_defs() -> void:
	for i: int in range(ROLE_COUNT):
		_role_defs[i] = null
	_extra_defs.clear()

func get_counter_multiplier(attacker_role: int, victim_role: int) -> float:
	var attacker_def: UnitDef = get_unit_def(attacker_role)
	var mult: float = attacker_def.get_counter_multiplier(victim_role) if attacker_def != null else 1.0
	if attacker_role == SimTypes.UnitRole.CROSSBOW and victim_role == SimTypes.UnitRole.SHIELD:
		mult = maxf(CROSSBOW_VS_SHIELD_MULT, mult)
	return maxf(0.0, mult)

func is_counter_matchup(attacker_role: int, victim_role: int) -> bool:
	return get_counter_multiplier(attacker_role, victim_role) >= COUNTER_MULT_THRESHOLD

func compute_damage(attacker_role: int, victim_role: int, base_damage: float, is_arrow: bool, is_charge: bool) -> Dictionary:
	var final_dmg: float = _evaluate_hit(attacker_role, victim_role, base_damage, is_arrow, is_charge)
	return {
		"damage": final_dmg,
		"is_counter": _out_is_counter,
		"shield_blocked": _out_shield_blocked,
		"is_charge_hit": _out_is_charge_hit,
	}

func apply_damage(victim: SimTypes.UnitState, attacker_role: int, base_damage: float, is_arrow: bool, is_charge: bool, events: SimEvents) -> float:
	if victim == null or not victim.active or victim.hp <= 0.0:
		return 0.0
	var final_dmg: float = _evaluate_hit(attacker_role, victim.role, base_damage, is_arrow, is_charge)
	var is_counter: bool = _out_is_counter
	var shield_blocked: bool = _out_shield_blocked
	var is_charge_hit: bool = _out_is_charge_hit
	if is_arrow and victim.aegis_timer > 0.0:
		final_dmg *= (1.0 - AEGIS_ARROW_REDUCTION)
		shield_blocked = true

	victim.hp = maxf(0.0, victim.hp - final_dmg)
	victim.hit_flash_timer = HIT_FLASH_DURATION
	if events != null:
		events.emit_unit_damaged(victim.uid, victim.team, victim.role, attacker_role, victim.pos, final_dmg, is_counter, shield_blocked, is_charge_hit)

	if victim.hp <= 0.0:
		victim.hp = 0.0; victim.active = false; victim.behavior = SimTypes.UnitBehaviorState.DEAD
		victim.vel = Vector2.ZERO; victim.target_uid = -1; victim.charge_ready = false
		if events != null:
			events.emit_unit_died(victim.uid, victim.squad_id, victim.team, victim.role, victim.pos)
	return final_dmg

func apply_aoe_damage(center: Vector2, aoe_radius: float, attacker_team: int, attacker_role: int, base_damage: float, units: Array[SimTypes.UnitState], spatial_hash: SpatialHash, events: SimEvents) -> int:
	if aoe_radius <= 0.0 or base_damage <= 0.0 or units.is_empty():
		return 0
	var enemy_team: int = SimTypes.Team.RED if attacker_team == SimTypes.Team.BLUE else (SimTypes.Team.BLUE if attacker_team == SimTypes.Team.RED else -1)
	if spatial_hash != null and spatial_hash._active_cell_count > 0:
		spatial_hash.query_radius(center, aoe_radius, units, enemy_team, _aoe_uids)
	else:
		_aoe_uids.clear()
		for i: int in range(units.size()):
			_aoe_uids.append(i)
	var rad_sq: float = aoe_radius * aoe_radius
	var is_arrow_aoe: bool = (attacker_role == SimTypes.UnitRole.ARCHER)
	var hit_count: int = 0
	for i: int in range(_aoe_uids.size()):
		var uid: int = _aoe_uids[i]
		if uid >= 0 and uid < units.size():
			var u: SimTypes.UnitState = units[uid]
			if u != null and u.active and u.hp > 0.0 and u.team != attacker_team:
				var d2: float = center.distance_squared_to(u.pos)
				if d2 <= rad_sq:
					var falloff: float = lerpf(1.0, AOE_MIN_FALLOFF, clampf(sqrt(d2) / aoe_radius, 0.0, 1.0))
					apply_damage(u, attacker_role, base_damage * falloff, is_arrow_aoe, false, events)
					hit_count += 1
	return hit_count

func apply_building_damage(sock: EconomyTypes.SocketState, attacker_team: int, attacker_role: int, base_damage: float, vs_building_mult: float, bloodlust: bool, events: SimEvents) -> float:
	if sock == null or sock.building_type == EconomyTypes.BuildingType.NONE or sock.hp <= 0.0:
		return 0.0
	if attacker_team >= 0 and sock.team_owner == attacker_team:
		return 0.0
	var bldg_mult: float = vs_building_mult
	if bldg_mult < 0.0:
		var def: UnitDef = get_unit_def(attacker_role)
		bldg_mult = def.vs_building_mult if def != null else 1.0
	var final_dmg: float = maxf(0.0, base_damage) * bldg_mult * (BLOODLUST_BUILDING_MULT if bloodlust else 1.0)
	if final_dmg <= 0.0:
		return 0.0
	var prev_team: int = sock.team_owner
	var prev_btype: int = sock.building_type
	sock.hp = maxf(0.0, sock.hp - final_dmg)
	var destroyed: bool = (sock.hp <= 0.0 and prev_btype != EconomyTypes.BuildingType.NONE)
	if destroyed:
		sock.hp = 0.0
		if prev_btype != EconomyTypes.BuildingType.KEEP:
			sock.building_type = EconomyTypes.BuildingType.NONE
			if sock.kind == EconomyTypes.SocketKind.RESOURCE_MINE or sock.kind == EconomyTypes.SocketKind.HIGH_OUTPOST or prev_btype == EconomyTypes.BuildingType.MINE_CAMP:
				sock.team_owner = -1
	if events != null:
		events.emit_building_changed(sock.socket_id, sock.team_owner, sock.building_type, sock.hp, sock.max_hp)
		if destroyed:
			events.emit_building_destroyed(sock.socket_id, prev_team, prev_btype, sock.pos)
	return final_dmg

func _store_def_for_role(role: int, def: UnitDef) -> void:
	if role >= 0 and role < ROLE_COUNT:
		_role_defs[role] = def
	else:
		_extra_defs[role] = def

func _evaluate_hit(attacker_role: int, victim_role: int, base_damage: float, is_arrow: bool, is_charge: bool) -> float:
	var raw_base: float = maxf(0.0, base_damage)
	var counter_mult: float = get_counter_multiplier(attacker_role, victim_role)
	var charge_mult: float = 1.0
	var charge_hit: bool = false
	if is_charge and not is_arrow and _can_role_charge(attacker_role):
		var candidate_charge: float = _get_charge_multiplier(attacker_role)
		if candidate_charge > 1.0:
			charge_mult = candidate_charge; charge_hit = true
	var defense_mult: float = 1.0
	var blocked_by_shield: bool = false
	if is_arrow:
		var pierces_shield: bool = (attacker_role == SimTypes.UnitRole.CROSSBOW and victim_role == SimTypes.UnitRole.SHIELD)
		var arrow_red: float = 0.0 if pierces_shield else _get_arrow_reduction(victim_role)
		blocked_by_shield = arrow_red >= SHIELD_BLOCK_THRESHOLD
		defense_mult = 1.0 - arrow_red
	else:
		defense_mult = 1.0 - _get_melee_reduction(victim_role)
	var cav_charge_vs_archer: bool = charge_hit and (attacker_role == SimTypes.UnitRole.CAVALRY or attacker_role == SimTypes.UnitRole.HEAVY_CAV) and (victim_role == SimTypes.UnitRole.ARCHER or victim_role == SimTypes.UnitRole.CROSSBOW)
	_out_is_counter = (counter_mult >= COUNTER_MULT_THRESHOLD) or cav_charge_vs_archer
	_out_shield_blocked = blocked_by_shield
	_out_is_charge_hit = charge_hit
	return raw_base * counter_mult * charge_mult * defense_mult

func _can_role_charge(attacker_role: int) -> bool:
	var d: UnitDef = get_unit_def(attacker_role)
	return (d != null and d.has_charge) or attacker_role == SimTypes.UnitRole.CAVALRY or attacker_role == SimTypes.UnitRole.HEAVY_CAV

func _get_charge_multiplier(attacker_role: int) -> float:
	var d: UnitDef = get_unit_def(attacker_role)
	return maxf(1.0, d.charge_damage_mult) if d != null else (DEFAULT_CAVALRY_CHARGE_MULT if attacker_role == SimTypes.UnitRole.CAVALRY else 1.0)

func _get_arrow_reduction(victim_role: int) -> float:
	var d: UnitDef = get_unit_def(victim_role)
	return clampf(d.arrow_damage_reduction, 0.0, MAX_DAMAGE_REDUCTION) if d != null else (DEFAULT_SHIELD_ARROW_REDUCTION if victim_role == SimTypes.UnitRole.SHIELD else 0.0)

func _get_melee_reduction(victim_role: int) -> float:
	var d: UnitDef = get_unit_def(victim_role)
	return clampf(d.melee_damage_reduction, 0.0, MAX_DAMAGE_REDUCTION) if d != null else 0.0

func _make_def(role: int, key: StringName, name_vi: String, code: String, age: int, rations: int, gold: int, sq_size: int, spacing: float, hp: float, spd: float, rad: float, dmg: float, rng: float, intv: float, ranged: bool, bldg_mult: float) -> UnitDef:
	var d: UnitDef = UnitDef.new()
	d.role = role; d.unit_key = key; d.display_name = name_vi; d.short_code = code; d.required_age = age; d.cost_rations = rations; d.cost_gold = gold
	d.squad_size = sq_size; d.formation_spacing = spacing; d.max_hp = hp; d.move_speed = spd; d.unit_radius = rad
	d.attack_damage = dmg; d.attack_range = rng; d.attack_interval = intv; d.aggro_radius = 290.0 if ranged else 210.0; d.is_ranged = ranged; d.vs_building_mult = bldg_mult
	return d

func _build_fallback_defs() -> void:
	_fallback_defs.resize(ROLE_COUNT)
	var d0: UnitDef = _make_def(SimTypes.UnitRole.SHIELD, &"shield", "Bộ Binh Khiên", "KHIÊN", 1, 90, 0, 8, 28.0, 150.0, 82.0, 14.0, 13.0, 32.0, 1.05, false, 1.0)
	d0.aggro_radius = 200.0; d0.arrow_damage_reduction = 0.45; d0.melee_damage_reduction = 0.08; d0.vs_spear_mult = 1.35; d0.vs_archer_mult = 1.45; d0.vs_cavalry_mult = 0.85; d0.vs_crossbow_mult = 0.80
	var d1: UnitDef = _make_def(SimTypes.UnitRole.SPEAR, &"spear", "Giáo Binh Dài", "GIÁO", 1, 85, 0, 10, 26.0, 100.0, 86.0, 13.0, 11.0, 44.0, 1.15, false, 0.90)
	d1.vs_shield_mult = 0.85; d1.vs_archer_mult = 1.10; d1.vs_cavalry_mult = 2.50; d1.vs_heavy_cav_mult = 2.25
	var d2: UnitDef = _make_def(SimTypes.UnitRole.ARCHER, &"archer", "Cung Thủ", "CUNG", 1, 80, 25, 8, 32.0, 78.0, 88.0, 12.5, 12.0, 250.0, 1.30, true, 0.65)
	d2.projectile_speed = 390.0; d2.projectile_arc_height = 72.0; d2.projectile_hit_radius = 17.0; d2.vs_shield_mult = 0.90; d2.vs_spear_mult = 1.65; d2.vs_cavalry_mult = 0.95; d2.vs_mystic_mult = 1.50
	var d3: UnitDef = _make_def(SimTypes.UnitRole.CAVALRY, &"cavalry", "Kỵ Binh Đột Kích", "KỴ", 2, 110, 45, 5, 38.0, 175.0, 138.0, 17.0, 17.0, 36.0, 1.00, false, 1.0)
	d3.aggro_radius = 250.0; d3.arrow_damage_reduction = 0.10; d3.melee_damage_reduction = 0.05; d3.has_charge = true; d3.charge_windup_time = 1.35; d3.charge_speed_bonus = 1.38; d3.charge_damage_mult = 1.80; d3.charge_cooldown_time = 5.0
	d3.vs_shield_mult = 1.20; d3.vs_spear_mult = 0.70; d3.vs_archer_mult = 1.85; d3.vs_crossbow_mult = 1.85; d3.vs_mystic_mult = 1.75; d3.vs_siege_mult = 2.0
	var d4: UnitDef = _make_def(SimTypes.UnitRole.CROSSBOW, &"crossbow", "Nỏ Thủ Xuyên Giáp", "NỎ", 2, 95, 55, 6, 32.0, 88.0, 82.0, 13.0, 20.0, 240.0, 1.65, true, 0.75)
	d4.projectile_speed = 480.0; d4.projectile_arc_height = 24.0; d4.projectile_hit_radius = 16.0; d4.vs_shield_mult = 2.0; d4.vs_heavy_cav_mult = 1.75; d4.vs_cavalry_mult = 0.85
	var d5: UnitDef = _make_def(SimTypes.UnitRole.MYSTIC, &"mystic", "Pháp Sư Hỗ Trợ", "PHÁP", 2, 85, 75, 4, 34.0, 92.0, 84.0, 13.0, 14.0, 220.0, 1.45, true, 0.70)
	d5.aggro_radius = 265.0; d5.projectile_speed = 350.0; d5.projectile_arc_height = 38.0; d5.projectile_hit_radius = 18.0; d5.heal_per_sec = 10.0; d5.applies_slow = true; d5.vs_shield_mult = 1.35; d5.vs_heavy_cav_mult = 1.45
	var d6: UnitDef = _make_def(SimTypes.UnitRole.HEAVY_CAV, &"heavy_cav", "Thiết Kỵ", "THIẾT KỴ", 3, 140, 95, 4, 42.0, 260.0, 122.0, 18.5, 24.0, 40.0, 1.10, false, 1.25)
	d6.aggro_radius = 250.0; d6.arrow_damage_reduction = 0.35; d6.melee_damage_reduction = 0.18; d6.has_charge = true; d6.charge_windup_time = 1.45; d6.charge_speed_bonus = 1.35; d6.charge_damage_mult = 1.90; d6.charge_cooldown_time = 5.5
	d6.vs_shield_mult = 1.55; d6.vs_spear_mult = 0.65; d6.vs_archer_mult = 1.90; d6.vs_crossbow_mult = 1.65; d6.vs_mystic_mult = 1.85; d6.vs_siege_mult = 2.10
	var d7: UnitDef = _make_def(SimTypes.UnitRole.SIEGE, &"siege", "Máy Bắn Đá", "PHÁO", 3, 150, 120, 2, 48.0, 240.0, 56.0, 20.0, 42.0, 360.0, 3.20, true, 3.20)
	d7.min_attack_range = 95.0; d7.aggro_radius = 390.0; d7.projectile_speed = 270.0; d7.projectile_arc_height = 115.0; d7.projectile_hit_radius = 24.0; d7.aoe_radius = 68.0; d7.arrow_damage_reduction = 0.40
	d7.vs_shield_mult = 1.50; d7.vs_archer_mult = 1.60; d7.vs_crossbow_mult = 1.60; d7.vs_cavalry_mult = 0.75
	var d8: UnitDef = _make_def(SimTypes.UnitRole.WORKER, &"worker", "Dân Phu", "DÂN", 1, 50, 0, 1, 24.0, 65.0, 86.0, 11.5, 5.0, 26.0, 1.35, false, 0.50)
	d8.aggro_radius = 90.0
	var d9: UnitDef = _make_def(SimTypes.UnitRole.HERO, &"hero", "Tướng Lĩnh", "TƯỚNG", 1, 0, 0, 1, 32.0, 520.0, 104.0, 17.5, 28.0, 40.0, 0.95, false, 1.40)
	d9.aggro_radius = 250.0; d9.arrow_damage_reduction = 0.25; d9.melee_damage_reduction = 0.15; d9.vs_shield_mult = 1.25; d9.vs_spear_mult = 1.25; d9.vs_archer_mult = 1.35; d9.vs_cavalry_mult = 1.25; d9.vs_crossbow_mult = 1.35; d9.vs_mystic_mult = 1.35; d9.vs_heavy_cav_mult = 1.20; d9.vs_siege_mult = 1.50
	_fallback_defs = [d0, d1, d2, d3, d4, d5, d6, d7, d8, d9]
