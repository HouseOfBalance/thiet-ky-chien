extends SceneTree

# Kịch bản kiểm thử tự động tầng Simulation 100% Headless-Pure & Benchmark 140 quân.
# Chạy trực tiếp: godot --headless --script res://tests/test_simulation_headless.gd

const SIM_DIR: String = "res://src/simulation"
const BENCH_TICKS: int = 200
const FIXED_DT: float = 1.0 / 60.0
const BASE_TEST_DAMAGE: float = 100.0


func _init() -> void:
	if not _run_purity_audit():
		quit(1)
		return
	var world: SimulationWorld = SimulationWorld.new()
	if not _run_combat_matrix_checks(world):
		quit(1)
		return
	if not _run_full_battle_benchmark(world):
		quit(1)
		return
	print("[PASS] test_simulation_headless ALL CHECKS PASSED")
	quit(0)


func _fail(reason: String) -> bool:
	print("[FAIL] " + reason)
	return false


func _run_purity_audit() -> bool:
	var dir: DirAccess = DirAccess.open(SIM_DIR)
	if dir == null:
		return _fail("Cannot open simulation directory: " + SIM_DIR)

	var forbidden_tokens: PackedStringArray = PackedStringArray([
		"extends Node2D",
		"Sprite2D",
		"CharacterBody2D",
		"Area2D",
		"CollisionShape2D",
		"Tween",
		"AudioStreamPlayer",
		"ShaderMaterial",
		"GPUParticles2D",
	])

	var scanned_files: int = 0
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".gd"):
			var full_path: String = SIM_DIR + "/" + file_name
			var file: FileAccess = FileAccess.open(full_path, FileAccess.READ)
			if file == null:
				dir.list_dir_end()
				return _fail("Cannot read simulation script: " + full_path)
			var src_text: String = file.get_as_text()
			file.close()
			scanned_files += 1
			var lines: PackedStringArray = src_text.split("\n")
			for line_idx: int in range(lines.size()):
				var code_line: String = _strip_comment_line(lines[line_idx])
				if code_line.is_empty():
					continue
				for token: String in forbidden_tokens:
					if code_line.contains(token):
						dir.list_dir_end()
						return _fail("Forbidden token '%s' in %s:%d" % [token, full_path, line_idx + 1])
		file_name = dir.get_next()
	dir.list_dir_end()

	if scanned_files <= 0:
		return _fail("No .gd files found inside " + SIM_DIR)
	return true


func _strip_comment_line(raw_line: String) -> String:
	var trimmed: String = raw_line.strip_edges()
	if trimmed.is_empty() or trimmed.begins_with("#"):
		return ""
	var in_quotes: bool = false
	for i: int in range(trimmed.length()):
		var ch: String = trimmed[i]
		if ch == "\"":
			in_quotes = not in_quotes
		elif ch == "#" and not in_quotes:
			return trimmed.substr(0, i).strip_edges()
	return trimmed


func _run_combat_matrix_checks(world: SimulationWorld) -> bool:
	if world == null or world.combat == null:
		return _fail("SimulationWorld or CombatResolver failed to initialize")

	var spear_neutral: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.SPEAR, SimTypes.UnitRole.SPEAR, BASE_TEST_DAMAGE, false, false
	)
	var spear_vs_cav: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.SPEAR, SimTypes.UnitRole.CAVALRY, BASE_TEST_DAMAGE, false, false
	)
	var spear_ratio: float = float(spear_vs_cav.get("damage", 0.0)) / maxf(float(spear_neutral.get("damage", 0.0)), 0.001)
	if spear_ratio < 2.3 or not bool(spear_vs_cav.get("is_counter", false)):
		return _fail("SPEAR vs CAVALRY check failed: ratio=%.3f is_counter=%s" % [spear_ratio, str(spear_vs_cav.get("is_counter", false))])

	var unshielded_arrow_base: float = BASE_TEST_DAMAGE * world.combat.get_counter_multiplier(
		SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.SHIELD
	)
	var shield_arrow_hit: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.SHIELD, BASE_TEST_DAMAGE, true, false
	)
	var arrow_dmg: float = float(shield_arrow_hit.get("damage", 0.0))
	var arrow_reduction: float = 1.0 - (arrow_dmg / maxf(unshielded_arrow_base, 0.001))
	if not bool(shield_arrow_hit.get("shield_blocked", false)) or arrow_reduction < 0.40 or arrow_reduction > 0.55:
		return _fail("SHIELD arrow block check failed: blocked=%s reduction=%.3f" % [str(shield_arrow_hit.get("shield_blocked", false)), arrow_reduction])

	var archer_neutral: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.ARCHER, BASE_TEST_DAMAGE, true, false
	)
	var archer_vs_spear: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.SPEAR, BASE_TEST_DAMAGE, true, false
	)
	var archer_mult: float = float(archer_vs_spear.get("damage", 0.0)) / maxf(float(archer_neutral.get("damage", 0.0)), 0.001)
	if not bool(archer_vs_spear.get("is_counter", false)) or archer_mult < 1.5:
		return _fail("ARCHER vs SPEAR check failed: mult=%.3f is_counter=%s" % [archer_mult, str(archer_vs_spear.get("is_counter", false))])

	var cav_normal: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.CAVALRY, SimTypes.UnitRole.ARCHER, BASE_TEST_DAMAGE, false, false
	)
	var cav_charge: Dictionary = world.combat.compute_damage(
		SimTypes.UnitRole.CAVALRY, SimTypes.UnitRole.ARCHER, BASE_TEST_DAMAGE, false, true
	)
	var cav_charge_dmg: float = float(cav_charge.get("damage", 0.0))
	var cav_normal_dmg: float = float(cav_normal.get("damage", 0.0))
	if not bool(cav_charge.get("is_charge_hit", false)) or not bool(cav_charge.get("is_counter", false)) or cav_charge_dmg <= cav_normal_dmg * 1.5:
		return _fail("CAVALRY charge vs ARCHER check failed: dmg=%.2f charge=%s counter=%s" % [
			cav_charge_dmg, str(cav_charge.get("is_charge_hit", false)), str(cav_charge.get("is_counter", false))
		])
	return true


func _run_full_battle_benchmark(world: SimulationWorld) -> bool:
	world.reset_world()
	world.events.record_log = true
	world.events.clear_log()

	var rocks: Array[SimTypes.ObstacleDef] = [
		SimTypes.ObstacleDef.new(0, Vector2(1280.0, 420.0), 44.0),
		SimTypes.ObstacleDef.new(1, Vector2(1280.0, 760.0), 48.0),
		SimTypes.ObstacleDef.new(2, Vector2(1280.0, 1100.0), 44.0),
	]
	world.set_obstacles(rocks)
	if world.obstacles.size() != 3:
		return _fail("Expected 3 central ObstacleDef rocks")

	_populate_team_army(world, SimTypes.Team.BLUE)
	_populate_team_army(world, SimTypes.Team.RED)

	var blue_units: int = world.get_team_alive_count(SimTypes.Team.BLUE)
	var red_units: int = world.get_team_alive_count(SimTypes.Team.RED)
	var total_units: int = world.get_total_alive_count()
	if blue_units != 70 or red_units != 70 or total_units != 140:
		return _fail("Expected 70 Blue + 70 Red = 140 units, got blue=%d red=%d total=%d" % [blue_units, red_units, total_units])
	if not _team_has_all_roles(world, SimTypes.Team.BLUE) or not _team_has_all_roles(world, SimTypes.Team.RED):
		return _fail("Both teams must include all 4 UnitRole types")

	var extra_blue: int = world.spawn_squad(SimTypes.Team.BLUE, SimTypes.UnitRole.SHIELD, Vector2(820.0, 760.0), Vector2.RIGHT)
	var extra_red: int = world.spawn_squad(SimTypes.Team.RED, SimTypes.UnitRole.CAVALRY, Vector2(1740.0, 760.0), Vector2.LEFT)
	if extra_blue != -1 or extra_red != -1:
		return _fail("140-unit hard cap violated: extra_blue=%d extra_red=%d" % [extra_blue, extra_red])

	var bot: SandboxBot = SandboxBot.new()
	var step_ms_samples: Array[float] = []
	step_ms_samples.resize(BENCH_TICKS)
	for tick_idx: int in range(BENCH_TICKS):
		bot.step(FIXED_DT, world, SimTypes.Team.RED)
		var t0_usec: int = Time.get_ticks_usec()
		world.step(FIXED_DT)
		var elapsed_usec: int = Time.get_ticks_usec() - t0_usec
		step_ms_samples[tick_idx] = float(maxi(elapsed_usec, 0)) / 1000.0

	var arrows_spawned: int = int(world.events.event_counts.get(&"projectile_spawned", 0))
	var damage_events: int = int(world.events.event_counts.get(&"unit_damaged", 0))
	var deaths: int = int(world.events.event_counts.get(&"unit_died", 0))
	var alive_after: int = world.get_total_alive_count()
	if arrows_spawned <= 0:
		return _fail("Expected arrows to be spawned during 140-unit battle")
	if damage_events <= 0:
		return _fail("Expected combat damage events during 140-unit battle")
	if deaths <= 0 or alive_after >= total_units:
		return _fail("Expected casualties during 140-unit battle (deaths=%d alive=%d)" % [deaths, alive_after])

	var sum_ms: float = 0.0
	for sample_ms: float in step_ms_samples:
		sum_ms += sample_ms
	var avg_ms: float = sum_ms / float(BENCH_TICKS)
	step_ms_samples.sort()
	var p95_idx: int = clampi(int(floor(float(BENCH_TICKS - 1) * 0.95)), 0, BENCH_TICKS - 1)
	var p95_ms: float = step_ms_samples[p95_idx]
	var max_ms: float = step_ms_samples[BENCH_TICKS - 1]

	print("[BENCHMARK] units=%d ticks=%d avg_ms=%.3f p95_ms=%.3f max_ms=%.3f" % [
		total_units, BENCH_TICKS, avg_ms, p95_ms, max_ms
	])
	return true


func _populate_team_army(world: SimulationWorld, team: int) -> void:
	var roles: Array[int] = [
		SimTypes.UnitRole.SHIELD,
		SimTypes.UnitRole.SPEAR,
		SimTypes.UnitRole.ARCHER,
		SimTypes.UnitRole.CAVALRY,
	]
	var lanes_y: Array[float] = [180.0, 320.0, 460.0, 600.0, 760.0, 920.0, 1060.0, 1200.0, 1340.0]
	var is_blue: bool = (team == SimTypes.Team.BLUE)
	var facing: Vector2 = Vector2.RIGHT if is_blue else Vector2.LEFT
	var front_x: float = 1185.0 if is_blue else 1375.0
	var back_x: float = 1120.0 if is_blue else 1440.0
	var march_x: float = 1320.0 if is_blue else 1240.0
	var idx: int = 0
	while world.get_team_alive_count(team) < SimTypes.MAX_UNITS_PER_TEAM and idx < 24:
		var role: int = roles[idx % roles.size()]
		var lane_y: float = lanes_y[idx % lanes_y.size()]
		var spawn_x: float = back_x if role == SimTypes.UnitRole.ARCHER else front_x
		var sid: int = world.spawn_squad(team, role, Vector2(spawn_x, lane_y), facing)
		if sid < 0:
			break
		var order_ids: PackedInt32Array = PackedInt32Array()
		order_ids.append(sid)
		world.issue_move_order(team, order_ids, Vector2(march_x, lane_y))
		idx += 1


func _team_has_all_roles(world: SimulationWorld, team: int) -> bool:
	var mask: int = 0
	for sq: SimTypes.SquadState in world.get_team_squads(team):
		if sq.active and sq.alive_count > 0:
			mask |= (1 << sq.role)
	return (mask & 15) == 15
