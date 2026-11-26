class_name SquadController
extends RefCounted

# Bộ điều khiển đội hình đơn vị trong Squad (4–10 lính) và dàn trận nhiều Squad theo đường kéo.
# Thuần tính toán hình học Vector2 trên dữ liệu SimTypes (100% Headless-Pure, không Node2D/Physics/Visual).

const DEFAULT_UNIT_SPACING: float = 30.0
const ARCHER_SPACING_MULT: float = 1.15
const CAVALRY_SPACING_MULT: float = 1.3
const CAVALRY_WEDGE_DEPTH_RATIO: float = 0.65

const MIN_LINE_DRAG_LEN: float = 24.0
const MIN_SQUAD_LINE_SPACING: float = 135.0
const BACK_ROW_OFFSET: float = 85.0
const MAP_BORDER_MARGIN: float = 60.0
const BANNER_OFFSET: Vector2 = Vector2(0.0, -26.0)


func compute_unit_slots(unit_count: int, role: int, facing: Vector2, spacing: float = 30.0) -> Array[Vector2]:
	var slots: Array[Vector2] = []
	if unit_count <= 0:
		return slots
	if unit_count == 1:
		slots.append(Vector2.ZERO)
		return slots

	var fwd: Vector2 = facing.normalized() if facing.length_squared() > 0.0001 else Vector2.RIGHT
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var base_spacing: float = spacing if spacing > 0.0 else DEFAULT_UNIT_SPACING

	var local_offsets: Array[Vector2] = []
	if role == SimTypes.UnitRole.CAVALRY:
		_build_cavalry_wedge_local(unit_count, base_spacing * CAVALRY_SPACING_MULT, local_offsets)
	elif role == SimTypes.UnitRole.ARCHER:
		var arch_spacing: float = base_spacing * ARCHER_SPACING_MULT
		_build_two_rank_local(unit_count, arch_spacing, arch_spacing * 0.95, local_offsets)
	else:
		_build_two_rank_local(unit_count, base_spacing, base_spacing, local_offsets)

	var centroid: Vector2 = Vector2.ZERO
	for lp: Vector2 in local_offsets:
		centroid += lp
	centroid /= float(local_offsets.size())

	for lp: Vector2 in local_offsets:
		var centered: Vector2 = lp - centroid
		slots.append(fwd * centered.x + right * centered.y)
	return slots


func assign_unit_slots_to_squad(squad: SimTypes.SquadState, units: Array[SimTypes.UnitState], spacing: float = 30.0) -> void:
	if squad == null:
		return

	var active_units: Array[SimTypes.UnitState] = []
	for uid: int in squad.unit_uids:
		var u: SimTypes.UnitState = _resolve_unit(uid, units)
		if u != null and u.active:
			active_units.append(u)

	var count: int = active_units.size()
	if count == 0:
		return

	var facing: Vector2 = squad.order_facing if squad.order_facing.length_squared() > 0.0001 else squad.avg_facing
	var slots: Array[Vector2] = compute_unit_slots(count, squad.role, facing, spacing)
	for i: int in range(count):
		var unit: SimTypes.UnitState = active_units[i]
		var offset: Vector2 = slots[i]
		unit.slot_index = i
		unit.slot_offset = offset
		unit.goal_pos = squad.order_pos + offset


func assign_line_formation(
	squads: Array[SimTypes.SquadState],
	line_start: Vector2,
	line_end: Vector2,
	out_goals: Dictionary,
	out_facing: Dictionary
) -> Vector2:
	out_goals.clear()
	out_facing.clear()

	var valid_squads: Array[SimTypes.SquadState] = []
	for sq: SimTypes.SquadState in squads:
		if sq != null and (sq.active or sq.initial_count == 0):
			valid_squads.append(sq)

	var line_vec: Vector2 = line_end - line_start
	var line_len: float = line_vec.length()
	if valid_squads.is_empty():
		if line_len >= MIN_LINE_DRAG_LEN:
			var empty_tan: Vector2 = line_vec / line_len
			return Vector2(-empty_tan.y, empty_tan.x)
		return Vector2.RIGHT

	var sum_center: Vector2 = Vector2.ZERO
	for sq: SimTypes.SquadState in valid_squads:
		sum_center += sq.center_pos
	var avg_squad_center: Vector2 = sum_center / float(valid_squads.size())

	var line_mid: Vector2 = (line_start + line_end) * 0.5
	var facing: Vector2 = Vector2.RIGHT
	var tangent: Vector2 = Vector2.DOWN

	if line_len >= MIN_LINE_DRAG_LEN:
		tangent = line_vec / line_len
		facing = Vector2(-tangent.y, tangent.x)
		var proj: float = facing.dot(line_mid - avg_squad_center)
		if absf(proj) > 0.001:
			if proj < 0.0:
				facing = -facing
		else:
			var enemy_dir: Vector2 = Vector2.RIGHT if valid_squads[0].team == SimTypes.Team.BLUE else Vector2.LEFT
			if facing.dot(enemy_dir) < 0.0:
				facing = -facing
	else:
		var to_end: Vector2 = line_end - avg_squad_center
		if to_end.length_squared() > 0.0001:
			facing = to_end.normalized()
		elif valid_squads[0].avg_facing.length_squared() > 0.0001:
			facing = valid_squads[0].avg_facing.normalized()
		else:
			facing = Vector2.RIGHT if valid_squads[0].team == SimTypes.Team.BLUE else Vector2.LEFT
		tangent = Vector2(-facing.y, facing.x)

	var front_squads: Array[SimTypes.SquadState] = []
	var back_squads: Array[SimTypes.SquadState] = []
	for sq: SimTypes.SquadState in valid_squads:
		if sq.role == SimTypes.UnitRole.ARCHER:
			back_squads.append(sq)
		else:
			front_squads.append(sq)

	if not front_squads.is_empty():
		_distribute_row(front_squads, line_mid, tangent, line_len, facing, out_goals, out_facing)
	if not back_squads.is_empty():
		_distribute_row(back_squads, line_mid - facing * BACK_ROW_OFFSET, tangent, line_len, facing, out_goals, out_facing)

	return facing


func refresh_squad_metrics(squad: SimTypes.SquadState, units: Array[SimTypes.UnitState], events: SimEvents) -> void:
	if squad == null:
		return

	var alive_count: int = 0
	var total_hp: float = 0.0
	var sum_pos: Vector2 = Vector2.ZERO
	var sum_facing: Vector2 = Vector2.ZERO

	for uid: int in squad.unit_uids:
		var u: SimTypes.UnitState = _resolve_unit(uid, units)
		if u != null and u.active:
			alive_count += 1
			total_hp += maxf(0.0, u.hp)
			sum_pos += u.pos
			sum_facing += u.facing

	squad.alive_count = alive_count
	squad.total_hp = total_hp

	if alive_count > 0:
		squad.center_pos = sum_pos / float(alive_count)
		if sum_facing.length_squared() > 0.0001:
			squad.avg_facing = sum_facing.normalized()
	elif squad.active:
		squad.active = false
		if events != null:
			events.emit_squad_wiped(squad.squad_id, squad.team)

	squad.banner_pos = squad.center_pos + BANNER_OFFSET


func _build_two_rank_local(unit_count: int, col_spacing: float, row_spacing: float, out_local: Array[Vector2]) -> void:
	var cols: int = ceili(float(unit_count) / 2.0)
	var total_rows: int = ceili(float(unit_count) / float(cols))
	var placed: int = 0
	for row: int in range(total_rows):
		var row_count: int = mini(cols, unit_count - placed)
		var fwd_offset: float = (float(total_rows - 1) * 0.5 - float(row)) * row_spacing
		for col: int in range(row_count):
			var lat_offset: float = (float(col) - float(row_count - 1) * 0.5) * col_spacing
			out_local.append(Vector2(fwd_offset, lat_offset))
			placed += 1


func _build_cavalry_wedge_local(unit_count: int, cav_spacing: float, out_local: Array[Vector2]) -> void:
	var back_step: float = cav_spacing * CAVALRY_WEDGE_DEPTH_RATIO
	out_local.append(Vector2.ZERO)
	for i: int in range(1, unit_count):
		var rank: int = (i + 1) >> 1
		var side: float = -1.0 if (i % 2 == 1) else 1.0
		out_local.append(Vector2(-float(rank) * back_step, side * float(rank) * cav_spacing))


func _distribute_row(
	row_squads: Array[SimTypes.SquadState],
	row_center: Vector2,
	tangent: Vector2,
	line_len: float,
	facing: Vector2,
	out_goals: Dictionary,
	out_facing: Dictionary
) -> void:
	row_squads.sort_custom(func(a: SimTypes.SquadState, b: SimTypes.SquadState) -> bool:
		var pa: float = a.center_pos.dot(tangent)
		var pb: float = b.center_pos.dot(tangent)
		if not is_equal_approx(pa, pb):
			return pa < pb
		return a.squad_id < b.squad_id
	)

	var count: int = row_squads.size()
	var step: float = maxf(MIN_SQUAD_LINE_SPACING, line_len / float(count - 1)) if count > 1 else 0.0
	for i: int in range(count):
		var sq: SimTypes.SquadState = row_squads[i]
		var along: float = (float(i) - float(count - 1) * 0.5) * step
		var goal: Vector2 = row_center + tangent * along
		out_goals[sq.squad_id] = Vector2(
			clampf(goal.x, MAP_BORDER_MARGIN, SimTypes.MAP_WIDTH - MAP_BORDER_MARGIN),
			clampf(goal.y, MAP_BORDER_MARGIN, SimTypes.MAP_HEIGHT - MAP_BORDER_MARGIN)
		)
		out_facing[sq.squad_id] = facing


func _resolve_unit(uid: int, units: Array[SimTypes.UnitState]) -> SimTypes.UnitState:
	if uid >= 0 and uid < units.size():
		var direct: SimTypes.UnitState = units[uid]
		if direct != null and direct.uid == uid:
			return direct
	for u: SimTypes.UnitState in units:
		if u != null and u.uid == uid:
			return u
	return null
