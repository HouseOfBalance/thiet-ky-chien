extends SceneTree

# Headless verification suite for FlowField (64x38) obstacle avoidance, squad cache,
# SimulationWorld fixed pools (140 units / 160 projectiles), and Visual Object Pools.

const FIXED_DT: float = 1.0 / 30.0
const VISUAL_DT: float = 1.0 / 60.0


func _initialize() -> void:
	if not _test_flowfield_avoidance_and_cache():
		quit(1)
		return
	if not _test_simulation_pools_zero_leak():
		quit(1)
		return
	if not _test_visual_pools_zero_leak():
		quit(1)
		return

	print("[PASS] test_flowfield_and_pool ALL CHECKS PASSED")
	quit(0)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[FAIL] test_flowfield_and_pool: " + msg)
		return false
	return true


func _test_flowfield_avoidance_and_cache() -> bool:
	if not _check(SimTypes.GRID_COLS == 64 and SimTypes.GRID_ROWS == 38, "FlowField grid must be 64x38"):
		return false

	var world: SimulationWorld = SimulationWorld.new()
	var rock_center: Vector2 = Vector2(1280.0, 760.0)
	var start_pos: Vector2 = Vector2(880.0, 760.0)
	var goal_pos: Vector2 = Vector2(1680.0, 760.0)
	var obstacles: Array[SimTypes.ObstacleDef] = [
		SimTypes.ObstacleDef.new(1, rock_center, 110.0),
	]
	world.set_obstacles(obstacles)

	if not _check(world.flow_field.is_world_blocked(rock_center), "Rock center cell must be marked blocked"):
		return false

	var sq_id: int = world.spawn_squad(SimTypes.Team.BLUE, SimTypes.UnitRole.SHIELD, start_pos, Vector2.RIGHT)
	if not _check(sq_id >= 0, "Failed to spawn SHIELD squad at start"):
		return false

	world.issue_move_order(SimTypes.Team.BLUE, PackedInt32Array([sq_id]), goal_pos)

	var reached_goal: bool = false
	for step_idx: int in range(420):
		world.step(FIXED_DT)
		for u: SimTypes.UnitState in world.units:
			if not u.active:
				continue
			var dist_to_rock: float = u.pos.distance_to(rock_center)
			if not _check(dist_to_rock >= 105.0, "Unit %d breached rock core at step %d (dist=%.2f)" % [u.uid, step_idx, dist_to_rock]):
				return false
		var sq_cur: SimTypes.SquadState = world.get_squad(sq_id)
		if sq_cur != null and sq_cur.active and sq_cur.center_pos.distance_to(goal_pos) <= 110.0:
			reached_goal = true

	var sq_end: SimTypes.SquadState = world.get_squad(sq_id)
	var end_dist: float = sq_end.center_pos.distance_to(goal_pos) if sq_end != null else INF
	if not _check(reached_goal and end_dist <= 110.0, "Squad failed to navigate around obstacle to goal (dist=%.2f)" % end_dist):
		return false

	var cache_hits: int = world.flow_field.get_cache_hit_count()
	if not _check(cache_hits > 0, "Expected FlowField squad cache hits > 0, got %d" % cache_hits):
		return false

	return true


func _test_simulation_pools_zero_leak() -> bool:
	var world: SimulationWorld = SimulationWorld.new()
	var proj_cap: int = SimTypes.MAX_PROJECTILES
	if not _check(world.units.size() == 140, "Initial world.units.size() != 140"):
		return false
	if not _check(world.projectile_sim.projectiles.size() == proj_cap, "Initial projectiles.size() != MAX_PROJECTILES"):
		return false

	var unit_refs: Array[SimTypes.UnitState] = []
	unit_refs.assign(world.units)
	var proj_refs: Array[SimTypes.ProjectileState] = []
	proj_refs.assign(world.projectile_sim.projectiles)

	for cycle: int in range(3):
		world.reset_world()
		if not _check(world.get_total_alive_count() == 0, "Cycle %d: alive count not cleared on reset" % cycle):
			return false
		if not _check(world.units.size() == 140 and world.projectile_sim.projectiles.size() == proj_cap, "Cycle %d: pool array resized on reset" % cycle):
			return false

		_spawn_full_army(world, SimTypes.Team.BLUE, 1215.0, Vector2.RIGHT, cycle)
		_spawn_full_army(world, SimTypes.Team.RED, 1265.0, Vector2.LEFT, cycle + 1)

		var blue_alive: int = world.get_team_alive_count(SimTypes.Team.BLUE)
		var red_alive: int = world.get_team_alive_count(SimTypes.Team.RED)
		if not _check(blue_alive == 70 and red_alive == 70, "Cycle %d: expected 70v70, got %dv%d" % [cycle, blue_alive, red_alive]):
			return false
		if not _check(world.units.size() == 140 and world.projectile_sim.projectiles.size() == proj_cap, "Cycle %d: pool array resized on 70v70 spawn" % cycle):
			return false

		for tick: int in range(90):
			if tick % 25 == 0:
				_fire_arrow_volley(world, 64, tick + cycle * 17)
			world.step(FIXED_DT)
			if not _check(world.units.size() == 140 and world.projectile_sim.projectiles.size() == proj_cap, "Cycle %d tick %d: pool size mutated" % [cycle, tick]):
				return false

		var survivors: int = world.get_total_alive_count()
		if not _check(survivors < 140, "Cycle %d: expected combat deaths during 70v70 clash + arrow volleys" % cycle):
			return false

		world.spawn_squad(SimTypes.Team.BLUE, SimTypes.UnitRole.SHIELD, Vector2(1150.0, 760.0), Vector2.RIGHT)
		world.spawn_squad(SimTypes.Team.RED, SimTypes.UnitRole.SHIELD, Vector2(1330.0, 760.0), Vector2.LEFT)
		if not _check(world.units.size() == 140 and world.projectile_sim.projectiles.size() == proj_cap, "Cycle %d: pool size mutated on dead-slot reuse" % cycle):
			return false

		for i: int in range(140):
			if not _check(world.units[i] == unit_refs[i], "Cycle %d: unit slot %d reallocated" % [cycle, i]):
				return false
		for j: int in range(proj_cap):
			if not _check(world.projectile_sim.projectiles[j] == proj_refs[j], "Cycle %d: projectile slot %d reallocated" % [cycle, j]):
				return false

	return true


func _test_visual_pools_zero_leak() -> bool:
	var world: SimulationWorld = SimulationWorld.new()
	var unit_pool: UnitRendererPool = UnitRendererPool.new()
	var proj_pool: ProjectilePool = ProjectilePool.new()
	var vfx_pool: VFXPool = VFXPool.new()
	var dmg_pool: FloatingDamagePool = FloatingDamagePool.new()

	root.add_child(unit_pool)
	root.add_child(proj_pool)
	root.add_child(vfx_pool)
	root.add_child(dmg_pool)

	unit_pool.setup(world)
	proj_pool.setup(world)
	vfx_pool.setup()
	dmg_pool.setup()

	var unit_before: int = unit_pool.get_child_count()
	var proj_before: int = proj_pool.get_child_count()
	var vfx_before: int = vfx_pool.get_child_count()
	var dmg_before: int = dmg_pool.get_child_count()
	var orphan_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var ok: bool = true
	ok = ok and _check(unit_before == 140 and proj_before == SimTypes.MAX_PROJECTILES and vfx_before > 0 and dmg_before == 56, "Unexpected baseline visual pool capacities: %d/%d/%d/%d" % [unit_before, proj_before, vfx_before, dmg_before])

	_spawn_full_army(world, SimTypes.Team.BLUE, 1180.0, Vector2.RIGHT, 0)
	_spawn_full_army(world, SimTypes.Team.RED, 1360.0, Vector2.LEFT, 2)

	var dmg_spawned: int = 0
	for frame: int in range(60):
		if not ok:
			break
		if frame == 30:
			world.reset_world()
			_spawn_full_army(world, SimTypes.Team.BLUE, 1180.0, Vector2.RIGHT, 1)
			_spawn_full_army(world, SimTypes.Team.RED, 1360.0, Vector2.LEFT, 3)

		_fire_arrow_volley(world, 3, frame)
		if frame % 2 == 0:
			world.step(FIXED_DT)

		for b: int in range(2):
			var fx_pos: Vector2 = Vector2(960.0 + float((frame * 11 + b * 37) % 640), 420.0 + float((frame * 7 + b * 29) % 600))
			var team: int = (frame + b) % 2
			vfx_pool.play_slash(fx_pos, Vector2.RIGHT.rotated(float(frame) * 0.2), team, (b == 1))
			vfx_pool.play_shield_spark(fx_pos + Vector2(8.0, -4.0))
			vfx_pool.play_cavalry_dust(fx_pos + Vector2(-10.0, 6.0))
			vfx_pool.play_death_burst(fx_pos, team)

		var dmg_batch: int = 60 if frame == 0 else (1 if frame <= 40 else 0)
		for d: int in range(dmg_batch):
			var d_pos: Vector2 = Vector2(1020.0 + float((dmg_spawned * 13) % 520), 460.0 + float((dmg_spawned * 19) % 480))
			dmg_pool.spawn_damage(d_pos, 14.0 + float(dmg_spawned % 25), (dmg_spawned % 3 == 0), (dmg_spawned % 5 == 0), (dmg_spawned % 7 == 0))
			dmg_spawned += 1

		unit_pool.sync_visuals(0.5, VISUAL_DT)
		proj_pool.sync_projectiles(0.5, VISUAL_DT)
		vfx_pool.tick_pool(VISUAL_DT)
		dmg_pool.tick_pool(VISUAL_DT)

		ok = ok and _check(unit_pool.get_child_count() == unit_before, "UnitRendererPool child count mutated at frame %d" % frame)
		ok = ok and _check(proj_pool.get_child_count() == proj_before, "ProjectilePool child count mutated at frame %d" % frame)
		ok = ok and _check(vfx_pool.get_child_count() == vfx_before, "VFXPool child count mutated at frame %d" % frame)
		ok = ok and _check(dmg_pool.get_child_count() == dmg_before, "FloatingDamagePool child count mutated at frame %d" % frame)

	ok = ok and _check(dmg_spawned == 100, "Expected 100 spawn_damage() calls, got %d" % dmg_spawned)
	ok = ok and _check(unit_pool.get_child_count() == unit_before and proj_pool.get_child_count() == proj_before and vfx_pool.get_child_count() == vfx_before and dmg_pool.get_child_count() == dmg_before, "Pool child counts changed after 60 stress frames")
	var orphan_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	ok = ok and _check(orphan_after == orphan_before, "Orphan node leak detected: before=%d after=%d" % [orphan_before, orphan_after])

	_cleanup_visual_pools(unit_pool, proj_pool, vfx_pool, dmg_pool)
	return ok


func _spawn_full_army(world: SimulationWorld, team: int, base_x: float, facing: Vector2, role_shift: int) -> void:
	var roles: Array[int] = [
		SimTypes.UnitRole.SPEAR,
		SimTypes.UnitRole.ARCHER,
		SimTypes.UnitRole.SHIELD,
		SimTypes.UnitRole.CAVALRY,
	]
	var idx: int = 0
	while world.get_team_alive_count(team) < SimTypes.MAX_UNITS_PER_TEAM and idx < 14:
		var role: int = roles[(idx + role_shift) % roles.size()]
		var y_pos: float = 220.0 + float(idx % 10) * 108.0
		var x_off: float = -36.0 if (idx >= 10 and team == SimTypes.Team.BLUE) else (36.0 if idx >= 10 else 0.0)
		var sq_id: int = world.spawn_squad(team, role, Vector2(base_x + x_off, y_pos), facing)
		if sq_id < 0:
			break
		idx += 1


func _fire_arrow_volley(world: SimulationWorld, count: int, seed_offset: int) -> void:
	for i: int in range(count):
		var is_blue: bool = ((i + seed_offset) % 2) == 0
		var team: int = SimTypes.Team.BLUE if is_blue else SimTypes.Team.RED
		var y_lane: float = 220.0 + float((i + seed_offset) % 10) * 108.0
		var start_pos: Vector2 = Vector2(1180.0 if is_blue else 1300.0, y_lane)
		var target_pos: Vector2 = Vector2(1265.0 if is_blue else 1215.0, y_lane)
		world.projectile_sim.spawn_arrow(team, -1, SimTypes.UnitRole.ARCHER, start_pos, target_pos, -1, 32.0, 420.0, 68.0, 22.0, world.events)


func _cleanup_visual_pools(unit_pool: UnitRendererPool, proj_pool: ProjectilePool, vfx_pool: VFXPool, dmg_pool: FloatingDamagePool) -> void:
	unit_pool.setup(null)
	proj_pool.setup(null)
	var pools: Array[Node2D] = [unit_pool, proj_pool, vfx_pool, dmg_pool]
	for pool_node: Node2D in pools:
		if is_instance_valid(pool_node):
			if pool_node.get_parent() != null:
				pool_node.get_parent().remove_child(pool_node)
			pool_node.free()
