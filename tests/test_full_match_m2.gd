extends SceneTree

# Kịch bản kiểm thử tự động Headless toàn diện Milestone 2 (100% Static Typing, <= 240 dòng).

const FIXED_DT: float = 0.1
const BOT_STEPS: int = 600
const BRUSH_POS: Vector2 = Vector2(980.0, 840.0)
const HILL_POS: Vector2 = Vector2(1140.0, 520.0)

var _failed: bool = false


func _init() -> void:
	var ok: bool = _run_all()
	if not ok or _failed:
		quit(1)
		return
	print("[PASS] test_full_match_m2 ALL MILESTONE 2 CHECKS PASSED")
	quit(0)


func _run_all() -> bool:
	var world: SimulationWorld = SimulationWorld.new()
	if not _test_defs_and_commanders(world):
		return false
	if not _test_economy_ages_and_skills(world):
		return false
	if not _test_fog_brush_and_bots(world):
		return false
	return true


func _test_defs_and_commanders(world: SimulationWorld) -> bool:
	world.start_full_match(SimTypes.CommanderId.VAELOR, SimTypes.CommanderId.ALDRIC)
	for role_id: int in range(8):
		var def: UnitDef = world.combat.get_unit_def(role_id)
		if not _expect(def != null and def.max_hp > 0.0 and def.squad_size > 0, "Invalid UnitDef role=" + str(role_id)):
			return false
	var xbow: UnitDef = world.combat.get_unit_def(SimTypes.UnitRole.CROSSBOW)
	var siege: UnitDef = world.combat.get_unit_def(SimTypes.UnitRole.SIEGE)
	var mystic: UnitDef = world.combat.get_unit_def(SimTypes.UnitRole.MYSTIC)
	if not _expect(xbow.get_counter_multiplier(SimTypes.UnitRole.SHIELD) >= 1.9, "Crossbow vs Shield < 1.9"):
		return false
	if not _expect(siege.vs_building_mult >= 2.9 and siege.min_attack_range >= 85.0, "Siege stats invalid"):
		return false
	if not _expect(mystic.heal_per_sec > 0.0, "Mystic heal_per_sec <= 0"):
		return false
	var b_econ: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.BLUE)
	var r_econ: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.RED)
	if not _expect(b_econ != null and r_econ != null, "Missing TeamEconomy"):
		return false
	if not _expect(b_econ.commander_id == SimTypes.CommanderId.VAELOR and r_econ.commander_id == SimTypes.CommanderId.ALDRIC, "Commander IDs mismatch"):
		return false
	return _expect(not CommanderRules.get_commander_title(SimTypes.CommanderId.LYRA).is_empty(), "Missing Lyra CommanderRules")


func _test_economy_ages_and_skills(world: SimulationWorld) -> bool:
	var b_econ: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.BLUE)
	var init_rations: float = b_econ.rations
	_step_duration(world, 4.0)
	if not _expect(_count_role(world, SimTypes.Team.BLUE, SimTypes.UnitRole.WORKER) >= 3, "Auto-Workers not spawned within 4.0s"):
		return false
	if not _expect(b_econ.rations > init_rations and b_econ.total_rations_gathered > 20.0, "Auto-Workers did not gather resources"):
		return false

	b_econ.rations = 2000.0
	b_econ.gold = 2000.0
	if not _expect(world.try_build_structure(SimTypes.Team.BLUE, 2, EconomyTypes.BuildingType.BARRACKS), "Build BARRACKS failed"):
		return false
	if not _expect(world.try_build_structure(SimTypes.Team.BLUE, 3, EconomyTypes.BuildingType.ARCHERY_RANGE), "Build ARCHERY_RANGE failed"):
		return false

	b_econ.rations = 2000.0
	b_econ.gold = 2000.0
	if not _expect(world.try_age_up(SimTypes.Team.BLUE, EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD), "try_age_up Age II failed"):
		return false
	_step_duration(world, 22.0)
	if not _expect(b_econ.age == 2, "Expected Blue econ.age == 2, got " + str(b_econ.age)):
		return false
	if not _expect(b_econ.hero_uid >= 0 and _count_role(world, SimTypes.Team.BLUE, SimTypes.UnitRole.HERO) >= 1, "Blue HERO did not spawn at Age II"):
		return false

	if not _expect(world.try_build_structure(SimTypes.Team.BLUE, 4, EconomyTypes.BuildingType.STABLE), "Build STABLE failed"):
		return false
	b_econ.rations = 2500.0
	b_econ.gold = 2500.0
	if not _expect(world.try_age_up(SimTypes.Team.BLUE, EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR), "try_age_up Age III failed"):
		return false
	_step_duration(world, 26.0)
	if not _expect(b_econ.age == 3, "Expected Blue econ.age == 3, got " + str(b_econ.age)):
		return false

	var cast_pos: Vector2 = Vector2(920.0, 840.0)
	var _sq_b: int = world.spawn_squad(SimTypes.Team.BLUE, SimTypes.UnitRole.SHIELD, cast_pos, Vector2.RIGHT)
	var _sq_r: int = world.spawn_squad(SimTypes.Team.RED, SimTypes.UnitRole.SHIELD, cast_pos + Vector2(30.0, 0.0), Vector2.LEFT)
	var hero_u: SimTypes.UnitState = world.units[b_econ.hero_uid]
	hero_u.active = true
	hero_u.hp = hero_u.max_hp
	hero_u.pos = cast_pos

	b_econ.commander_id = SimTypes.CommanderId.VAELOR
	b_econ.skill_cooldown = 0.0
	if not _expect(world.try_cast_commander_skill(SimTypes.Team.BLUE, cast_pos) and b_econ.skill_cooldown > 0.0 and hero_u.warcry_timer > 0.0, "Vaelor skill failed"):
		return false
	b_econ.commander_id = SimTypes.CommanderId.LYRA
	b_econ.skill_cooldown = 0.0
	if not _expect(world.try_cast_commander_skill(SimTypes.Team.BLUE, cast_pos) and b_econ.skill_cooldown > 0.0 and hero_u.aegis_timer > 0.0, "Lyra skill failed"):
		return false
	b_econ.commander_id = SimTypes.CommanderId.ALDRIC
	b_econ.skill_cooldown = 0.0
	if not _expect(world.try_cast_commander_skill(SimTypes.Team.BLUE, cast_pos + Vector2(30.0, 0.0)) and b_econ.skill_cooldown > 0.0, "Aldric skill failed"):
		return false
	world.step(0.2)
	return true


func _test_fog_brush_and_bots(world: SimulationWorld) -> bool:
	world.start_full_match(SimTypes.CommanderId.LYRA, SimTypes.CommanderId.ALDRIC)
	world.fog.enabled = true
	var ally_u: SimTypes.UnitState = _find_combat_unit(world, SimTypes.Team.BLUE)
	var enemy_u: SimTypes.UnitState = _find_combat_unit(world, SimTypes.Team.RED)
	if not _expect(ally_u != null and enemy_u != null, "Missing combat units for FogGrid test"):
		return false

	ally_u.pos = HILL_POS
	var _fhg: bool = world.fog.step(0.25, world.units, world.economy.sockets, world.economy.relic, world.terrain_zones, true)
	if not _expect(ally_u.on_high_ground, "High ground flag not set on hill zone"):
		return false

	ally_u.pos = Vector2(760.0, 840.0)
	enemy_u.pos = BRUSH_POS
	enemy_u.anim_swing_timer = 0.0
	var _f_far: bool = world.fog.step(0.25, world.units, world.economy.sockets, world.economy.relic, world.terrain_zones, true)
	if not _expect(enemy_u.hidden_in_brush and not world.fog.is_unit_visible_to_team(SimTypes.Team.BLUE, enemy_u, world.units), "Enemy in BrushZone should be hidden from far away"):
		return false

	ally_u.pos = BRUSH_POS + Vector2(-80.0, 0.0)
	var _f_near: bool = world.fog.step(0.25, world.units, world.economy.sockets, world.economy.relic, world.terrain_zones, true)
	if not _expect(world.fog.is_unit_visible_to_team(SimTypes.Team.BLUE, enemy_u, world.units), "Enemy in BrushZone should be revealed within 90px"):
		return false

	world.start_full_match(SimTypes.CommanderId.VAELOR, SimTypes.CommanderId.ALDRIC)
	world.events.record_log = true
	world.events.clear_log()
	var init_bldgs: int = _count_alive_buildings(world)
	var init_squads: int = world.squads.size()
	var blue_bot: StrategicBotAI = StrategicBotAI.new(SimTypes.BotDifficulty.HARD)
	var red_bot: StrategicBotAI = StrategicBotAI.new(SimTypes.BotDifficulty.NORMAL)
	for step_i: int in range(BOT_STEPS):
		blue_bot.step(FIXED_DT, world, SimTypes.Team.BLUE)
		red_bot.step(FIXED_DT, world, SimTypes.Team.RED)
		world.step(FIXED_DT)
	if not world.economy.match_over and world.sim_time < 60.0:
		world.step(0.05)

	var b_econ: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.BLUE)
	var r_econ: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.RED)
	var built: bool = _count_alive_buildings(world) > init_bldgs or int(world.events.event_counts.get(&"building_changed", 0)) > 0
	var trained: bool = (b_econ.units_trained + r_econ.units_trained) > 0 or world.squads.size() > init_squads
	var fought: bool = int(world.events.event_counts.get(&"unit_damaged", 0)) > 0 or (b_econ.units_killed + r_econ.units_killed) > 0
	if not _expect(built, "Bots did not build structures"):
		return false
	if not _expect(trained, "Bots did not train new squads"):
		return false
	if not _expect(fought, "Bots did not engage in combat"):
		return false
	return _expect(world.sim_time >= 60.0, "Expected world.sim_time >= 60.0, got " + str(world.sim_time))


func _step_duration(world: SimulationWorld, seconds: float) -> void:
	var steps: int = roundi(seconds / FIXED_DT)
	for i: int in range(steps):
		world.step(FIXED_DT)


func _count_alive_buildings(world: SimulationWorld) -> int:
	var cnt: int = 0
	for s: EconomyTypes.SocketState in world.economy.sockets:
		if s != null and s.is_alive():
			cnt += 1
	return cnt


func _count_role(world: SimulationWorld, team: int, role: int) -> int:
	var cnt: int = 0
	for u: SimTypes.UnitState in world.units:
		if u.active and u.hp > 0.0 and u.role == role and (team < 0 or u.team == team):
			cnt += 1
	return cnt


func _find_combat_unit(world: SimulationWorld, team: int) -> SimTypes.UnitState:
	for u: SimTypes.UnitState in world.units:
		if u.active and u.hp > 0.0 and u.team == team and u.role != SimTypes.UnitRole.WORKER and u.role != SimTypes.UnitRole.SIEGE:
			return u
	return null


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[FAIL] test_full_match_m2: " + msg)
		_failed = true
	return cond
