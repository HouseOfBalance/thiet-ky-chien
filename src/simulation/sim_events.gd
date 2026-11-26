class_name SimEvents
extends RefCounted

# Kênh giao tiếp sự kiện thuần dữ liệu (RefCounted) từ Simulation ra Client Visual/Audio/UI (M1 + M2 + M3).

signal unit_spawned(uid: int, squad_id: int, team: int, role: int, world_pos: Vector2)
signal unit_melee_swing(attacker_uid: int, target_uid: int, team: int, role: int, attacker_pos: Vector2, target_pos: Vector2, is_charge: bool)
signal unit_ranged_shot(shooter_uid: int, proj_id: int, team: int, shooter_pos: Vector2, target_pos: Vector2)
signal unit_damaged(victim_uid: int, victim_team: int, victim_role: int, attacker_role: int, world_pos: Vector2, amount: float, is_counter: bool, shield_blocked: bool, is_charge_hit: bool)
signal unit_healed(target_uid: int, team: int, world_pos: Vector2, amount: float)
signal unit_died(uid: int, squad_id: int, team: int, role: int, world_pos: Vector2)

signal projectile_spawned(proj_id: int, team: int, start_pos: Vector2, target_pos: Vector2, arc_peak: float)
signal projectile_hit(proj_id: int, hit_uid: int, world_pos: Vector2, stuck_ground: bool)
signal projectile_missed_elevation(world_pos: Vector2)

signal squad_changed(squad_id: int, team: int, alive_count: int, total_hp: float, max_total_hp: float)
signal squad_wiped(squad_id: int, team: int)
signal order_committed(team: int, order_type: int, squad_ids: PackedInt32Array, world_pos: Vector2, facing: Vector2)

signal building_changed(socket_id: int, team: int, building_type: int, hp: float, max_hp: float)
signal building_destroyed(socket_id: int, team: int, building_type: int, world_pos: Vector2)
signal age_up_completed(team: int, new_age: int, doctrine_id: int)
signal commander_skill_cast(team: int, commander_id: int, world_pos: Vector2, radius: float)
signal bloodlust_started()
signal match_ended(winner_team: int, reason: String)
signal world_reset()

var record_log: bool = false
var event_counts: Dictionary = {}

func _bump_count(key: StringName) -> void:
	if record_log:
		event_counts[key] = int(event_counts.get(key, 0)) + 1

func clear_log() -> void:
	event_counts.clear()

func emit_unit_spawned(uid: int, squad_id: int, team: int, role: int, world_pos: Vector2) -> void:
	_bump_count(&"unit_spawned"); unit_spawned.emit(uid, squad_id, team, role, world_pos)

func emit_melee_swing(attacker_uid: int, target_uid: int, team: int, role: int, attacker_pos: Vector2, target_pos: Vector2, is_charge: bool) -> void:
	_bump_count(&"unit_melee_swing"); unit_melee_swing.emit(attacker_uid, target_uid, team, role, attacker_pos, target_pos, is_charge)

func emit_ranged_shot(shooter_uid: int, proj_id: int, team: int, shooter_pos: Vector2, target_pos: Vector2) -> void:
	_bump_count(&"unit_ranged_shot"); unit_ranged_shot.emit(shooter_uid, proj_id, team, shooter_pos, target_pos)

func emit_unit_damaged(victim_uid: int, victim_team: int, victim_role: int, attacker_role: int, world_pos: Vector2, amount: float, is_counter: bool, shield_blocked: bool, is_charge_hit: bool) -> void:
	_bump_count(&"unit_damaged"); unit_damaged.emit(victim_uid, victim_team, victim_role, attacker_role, world_pos, amount, is_counter, shield_blocked, is_charge_hit)

func emit_unit_healed(target_uid: int, team: int, world_pos: Vector2, amount: float) -> void:
	_bump_count(&"unit_healed"); unit_healed.emit(target_uid, team, world_pos, amount)

func emit_unit_died(uid: int, squad_id: int, team: int, role: int, world_pos: Vector2) -> void:
	_bump_count(&"unit_died"); unit_died.emit(uid, squad_id, team, role, world_pos)

func emit_projectile_spawned(proj_id: int, team: int, start_pos: Vector2, target_pos: Vector2, arc_peak: float) -> void:
	_bump_count(&"projectile_spawned"); projectile_spawned.emit(proj_id, team, start_pos, target_pos, arc_peak)

func emit_projectile_hit(proj_id: int, hit_uid: int, world_pos: Vector2, stuck_ground: bool) -> void:
	_bump_count(&"projectile_hit"); projectile_hit.emit(proj_id, hit_uid, world_pos, stuck_ground)

func emit_projectile_missed_elevation(world_pos: Vector2) -> void:
	_bump_count(&"projectile_missed_elevation"); projectile_missed_elevation.emit(world_pos)

func emit_squad_changed(squad_id: int, team: int, alive_count: int, total_hp: float, max_total_hp: float) -> void:
	_bump_count(&"squad_changed"); squad_changed.emit(squad_id, team, alive_count, total_hp, max_total_hp)

func emit_squad_wiped(squad_id: int, team: int) -> void:
	_bump_count(&"squad_wiped"); squad_wiped.emit(squad_id, team)

func emit_order_committed(team: int, order_type: int, squad_ids: PackedInt32Array, world_pos: Vector2, facing: Vector2) -> void:
	_bump_count(&"order_committed"); order_committed.emit(team, order_type, squad_ids, world_pos, facing)

func emit_building_changed(socket_id: int, team: int, building_type: int, hp: float, max_hp: float) -> void:
	_bump_count(&"building_changed"); building_changed.emit(socket_id, team, building_type, hp, max_hp)

func emit_building_destroyed(socket_id: int, team: int, building_type: int, world_pos: Vector2) -> void:
	_bump_count(&"building_destroyed"); building_destroyed.emit(socket_id, team, building_type, world_pos)

func emit_age_up_completed(team: int, new_age: int, doctrine_id: int) -> void:
	_bump_count(&"age_up_completed"); age_up_completed.emit(team, new_age, doctrine_id)

func emit_commander_skill_cast(team: int, commander_id: int, world_pos: Vector2, radius: float) -> void:
	_bump_count(&"commander_skill_cast"); commander_skill_cast.emit(team, commander_id, world_pos, radius)

func emit_bloodlust_started() -> void:
	_bump_count(&"bloodlust_started"); bloodlust_started.emit()

func emit_match_ended(winner_team: int, reason: String) -> void:
	_bump_count(&"match_ended"); match_ended.emit(winner_team, reason)

func emit_world_reset() -> void:
	_bump_count(&"world_reset"); world_reset.emit()
