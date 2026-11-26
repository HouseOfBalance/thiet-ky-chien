class_name SpatialHash
extends RefCounted

# Lưới băm không gian 2D O(1) dùng danh sách liên kết mảng phẳng (Intrusive Cell Head + Next Array).
# 0% cấp phát bộ nhớ động mỗi frame, kèm dải UID theo phe giúp quét aggro rộng cực nhanh.

const MIN_CELL_SIZE: float = 8.0
const DEFAULT_UNIT_RADIUS_PAD: float = 24.0

var cell_size: float = 64.0
var max_units: int = SimTypes.MAX_TOTAL_UNITS
var cols: int = 0
var rows: int = 0

var _inv_cell_size: float = 1.0 / 64.0
var _total_cells: int = 0
var _max_unit_radius: float = DEFAULT_UNIT_RADIUS_PAD

var _cell_head: PackedInt32Array = PackedInt32Array()
var _next_in_cell: PackedInt32Array = PackedInt32Array()
var _active_cells: PackedInt32Array = PackedInt32Array()
var _active_cell_count: int = 0

var _blue_uids: PackedInt32Array = PackedInt32Array()
var _red_uids: PackedInt32Array = PackedInt32Array()
var _blue_count: int = 0
var _red_count: int = 0


func _init(p_cell_size: float = 64.0, p_max_units: int = SimTypes.MAX_TOTAL_UNITS) -> void:
	cell_size = maxf(p_cell_size, MIN_CELL_SIZE)
	_inv_cell_size = 1.0 / cell_size
	max_units = maxi(32, p_max_units)
	cols = maxi(1, ceili(SimTypes.MAP_WIDTH / cell_size))
	rows = maxi(1, ceili(SimTypes.MAP_HEIGHT / cell_size))
	_total_cells = cols * rows

	_cell_head.resize(_total_cells)
	_cell_head.fill(-1)
	_next_in_cell.resize(max_units)
	_next_in_cell.fill(-1)
	_active_cells.resize(_total_cells)
	_blue_uids.resize(max_units)
	_red_uids.resize(max_units)


func clear() -> void:
	for i: int in range(_active_cell_count):
		_cell_head[_active_cells[i]] = -1
	_active_cell_count = 0
	_blue_count = 0
	_red_count = 0
	_max_unit_radius = DEFAULT_UNIT_RADIUS_PAD


func insert(uid: int, pos: Vector2, team: int) -> void:
	if uid < 0:
		return
	if uid >= _next_in_cell.size():
		var new_cap: int = uid + 32
		_next_in_cell.resize(new_cap)
		_blue_uids.resize(new_cap)
		_red_uids.resize(new_cap)

	var cx: int = clampi(floori(pos.x * _inv_cell_size), 0, cols - 1)
	var cy: int = clampi(floori(pos.y * _inv_cell_size), 0, rows - 1)
	var cell_idx: int = cy * cols + cx
	var prev_head: int = _cell_head[cell_idx]
	if prev_head == -1:
		_active_cells[_active_cell_count] = cell_idx
		_active_cell_count += 1
	_next_in_cell[uid] = prev_head
	_cell_head[cell_idx] = uid

	if team == SimTypes.Team.BLUE:
		_blue_uids[_blue_count] = uid
		_blue_count += 1
	elif team == SimTypes.Team.RED:
		_red_uids[_red_count] = uid
		_red_count += 1


func rebuild_from_units(units: Array[SimTypes.UnitState]) -> void:
	clear()
	var n: int = units.size()
	for i: int in range(n):
		var u: SimTypes.UnitState = units[i]
		if u != null and u.active and u.hp > 0.0 and u.uid >= 0:
			if u.radius > _max_unit_radius:
				_max_unit_radius = u.radius
			insert(u.uid, u.pos, u.team)


func query_radius(
	center: Vector2,
	radius: float,
	units: Array[SimTypes.UnitState],
	filter_team: int,
	out_uids: Array[int]
) -> int:
	out_uids.clear()
	var units_count: int = units.size()
	if _active_cell_count == 0 or units_count == 0:
		return 0

	var eff_radius: float = maxf(0.0, radius)
	var r_pad: float = eff_radius + _max_unit_radius
	var min_cx: int = clampi(floori((center.x - r_pad) * _inv_cell_size), 0, cols - 1)
	var max_cx: int = clampi(floori((center.x + r_pad) * _inv_cell_size), 0, cols - 1)
	var min_cy: int = clampi(floori((center.y - r_pad) * _inv_cell_size), 0, rows - 1)
	var max_cy: int = clampi(floori((center.y + r_pad) * _inv_cell_size), 0, rows - 1)

	for cy: int in range(min_cy, max_cy + 1):
		var row_off: int = cy * cols
		for cx: int in range(min_cx, max_cx + 1):
			var uid: int = _cell_head[row_off + cx]
			while uid != -1:
				if uid < units_count:
					var u: SimTypes.UnitState = units[uid]
					if u != null and u.active and u.hp > 0.0 and (filter_team == -1 or u.team == filter_team):
						var comb: float = eff_radius + u.radius
						if u.pos.distance_squared_to(center) <= comb * comb:
							out_uids.append(uid)
				uid = _next_in_cell[uid]
	return out_uids.size()


func find_nearest_enemy(
	center: Vector2,
	search_radius: float,
	enemy_team: int,
	units: Array[SimTypes.UnitState]
) -> int:
	var units_count: int = units.size()
	if _active_cell_count == 0 or units_count == 0:
		return -1

	var eff_radius: float = maxf(0.0, search_radius)
	var r_pad: float = eff_radius + _max_unit_radius
	var best_uid: int = -1
	var best_dist_sq: float = r_pad * r_pad

	# Với bán kính quét lớn (> 128px), duyệt mảng phẳng <= 70 quân địch nhanh hơn quét hàng chục ô lưới.
	if r_pad > 128.0 and (enemy_team == SimTypes.Team.BLUE or enemy_team == SimTypes.Team.RED):
		var list_count: int = _blue_count if enemy_team == SimTypes.Team.BLUE else _red_count
		if enemy_team == SimTypes.Team.BLUE:
			for i: int in range(list_count):
				var uid: int = _blue_uids[i]
				var u: SimTypes.UnitState = units[uid]
				if u != null and u.active and u.hp > 0.0:
					var d2: float = u.pos.distance_squared_to(center)
					var lim: float = eff_radius + u.radius
					if d2 <= lim * lim and (d2 < best_dist_sq or (d2 == best_dist_sq and (best_uid < 0 or uid < best_uid))):
						best_dist_sq = d2; best_uid = uid
		else:
			for i: int in range(list_count):
				var uid: int = _red_uids[i]
				var u: SimTypes.UnitState = units[uid]
				if u != null and u.active and u.hp > 0.0:
					var d2: float = u.pos.distance_squared_to(center)
					var lim: float = eff_radius + u.radius
					if d2 <= lim * lim and (d2 < best_dist_sq or (d2 == best_dist_sq and (best_uid < 0 or uid < best_uid))):
						best_dist_sq = d2; best_uid = uid
		return best_uid

	var min_cx: int = clampi(floori((center.x - r_pad) * _inv_cell_size), 0, cols - 1)
	var max_cx: int = clampi(floori((center.x + r_pad) * _inv_cell_size), 0, cols - 1)
	var min_cy: int = clampi(floori((center.y - r_pad) * _inv_cell_size), 0, rows - 1)
	var max_cy: int = clampi(floori((center.y + r_pad) * _inv_cell_size), 0, rows - 1)
	for cy: int in range(min_cy, max_cy + 1):
		var row_off: int = cy * cols
		for cx: int in range(min_cx, max_cx + 1):
			var uid: int = _cell_head[row_off + cx]
			while uid != -1:
				if uid < units_count:
					var u: SimTypes.UnitState = units[uid]
					if u != null and u.active and u.hp > 0.0 and u.team == enemy_team:
						var d2: float = u.pos.distance_squared_to(center)
						var lim: float = eff_radius + u.radius
						if d2 <= lim * lim and (d2 < best_dist_sq or (d2 == best_dist_sq and (best_uid < 0 or uid < best_uid))):
							best_dist_sq = d2; best_uid = uid
				uid = _next_in_cell[uid]
	return best_uid
