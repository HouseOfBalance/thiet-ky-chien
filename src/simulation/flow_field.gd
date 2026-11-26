class_name FlowField
extends RefCounted

# Lưới điều hướng Flow Field 64x38 thuần dữ liệu (100% Headless-Pure, Precomputed Neighbor BFS + Cache O(1)).

const COLS: int = SimTypes.GRID_COLS
const ROWS: int = SimTypes.GRID_ROWS
const CELL_W: float = SimTypes.MAP_WIDTH / float(COLS)
const CELL_H: float = SimTypes.MAP_HEIGHT / float(ROWS)
const INV_CELL_W: float = 1.0 / CELL_W
const INV_CELL_H: float = 1.0 / CELL_H
const TOTAL_CELLS: int = COLS * ROWS
const INF_COST: int = 1000000000
const OBSTACLE_PADDING: float = 14.0
const MAX_CACHED_FIELDS: int = 64

var _blocked: PackedByteArray = PackedByteArray()
var _snap_cache: PackedInt32Array = PackedInt32Array()
var _costs: PackedInt32Array = PackedInt32Array()
var _queue: PackedInt32Array = PackedInt32Array()
var _nbr8: PackedInt32Array = PackedInt32Array()
var _cell_col: PackedInt32Array = PackedInt32Array()
var _cell_row: PackedInt32Array = PackedInt32Array()
var _cell_center: PackedVector2Array = PackedVector2Array()
var _dir_x: PackedInt32Array = PackedInt32Array([1, -1, 0, 0, 1, 1, -1, -1])
var _dir_y: PackedInt32Array = PackedInt32Array([0, 0, 1, -1, 1, -1, 1, -1])
var _dir_vec: PackedVector2Array = PackedVector2Array()

var _field_cache: Dictionary = {}
var _squad_raw_cell: Dictionary = {}
var _squad_goal_cell: Dictionary = {}
var _cache_hits: int = 0
var _compute_count: int = 0

func _init() -> void:
	_blocked.resize(TOTAL_CELLS); _snap_cache.resize(TOTAL_CELLS)
	_costs.resize(TOTAL_CELLS); _queue.resize(TOTAL_CELLS); _nbr8.resize(TOTAL_CELLS * 8)
	_cell_col.resize(TOTAL_CELLS); _cell_row.resize(TOTAL_CELLS); _cell_center.resize(TOTAL_CELLS)
	for r: int in range(ROWS):
		for c: int in range(COLS):
			var idx: int = r * COLS + c
			_cell_col[idx] = c; _cell_row[idx] = r
			_cell_center[idx] = Vector2((float(c) + 0.5) * CELL_W, (float(r) + 0.5) * CELL_H)
	_dir_vec.resize(8)
	for d: int in range(8):
		_dir_vec[d] = Vector2(float(_dir_x[d]), float(_dir_y[d])).normalized()
	clear_obstacles()

func clear_obstacles() -> void:
	_blocked.fill(0); _snap_cache.fill(-1)
	_field_cache.clear(); _squad_raw_cell.clear(); _squad_goal_cell.clear()
	_rebuild_neighbor_table()

func set_obstacles(obstacles: Array[SimTypes.ObstacleDef]) -> void:
	_blocked.fill(0); _snap_cache.fill(-1)
	_field_cache.clear(); _squad_raw_cell.clear(); _squad_goal_cell.clear()
	for obs: SimTypes.ObstacleDef in obstacles:
		if obs == null:
			continue
		var reach: float = obs.radius + OBSTACLE_PADDING
		var reach_sq: float = reach * reach
		var min_col: int = clampi(int(floorf((obs.center.x - reach) * INV_CELL_W)), 0, COLS - 1)
		var max_col: int = clampi(int(floorf((obs.center.x + reach) * INV_CELL_W)), 0, COLS - 1)
		var min_row: int = clampi(int(floorf((obs.center.y - reach) * INV_CELL_H)), 0, ROWS - 1)
		var max_row: int = clampi(int(floorf((obs.center.y + reach) * INV_CELL_H)), 0, ROWS - 1)
		for r: int in range(min_row, max_row + 1):
			var row_off: int = r * COLS
			for c: int in range(min_col, max_col + 1):
				if obs.center.distance_squared_to(_cell_center[row_off + c]) <= reach_sq:
					_blocked[row_off + c] = 1
	_rebuild_neighbor_table()

func _rebuild_neighbor_table() -> void:
	for idx: int in range(TOTAL_CELLS):
		var c: int = _cell_col[idx]; var r: int = _cell_row[idx]; var base: int = idx << 3
		for d: int in range(8):
			var nc: int = c + _dir_x[d]; var nr: int = r + _dir_y[d]
			if nc < 0 or nc >= COLS or nr < 0 or nr >= ROWS:
				_nbr8[base + d] = -1
			else:
				var n_idx: int = nr * COLS + nc
				var cut: bool = d >= 4 and (_blocked[r * COLS + nc] != 0 or _blocked[nr * COLS + c] != 0)
				_nbr8[base + d] = -1 if (_blocked[n_idx] != 0 or cut) else n_idx

func is_cell_blocked(col: int, row: int) -> bool:
	return col < 0 or col >= COLS or row < 0 or row >= ROWS or _blocked[row * COLS + col] != 0

func is_world_blocked(world_pos: Vector2) -> bool:
	if world_pos.x < 0.0 or world_pos.y < 0.0 or world_pos.x > SimTypes.MAP_WIDTH or world_pos.y > SimTypes.MAP_HEIGHT:
		return true
	var cell: Vector2i = world_to_cell(world_pos)
	return _blocked[cell.y * COLS + cell.x] != 0

func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(clampi(int(floorf(world_pos.x * INV_CELL_W)), 0, COLS - 1), clampi(int(floorf(world_pos.y * INV_CELL_H)), 0, ROWS - 1))

func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2((float(cell.x) + 0.5) * CELL_W, (float(cell.y) + 0.5) * CELL_H)

func sample_flow_for_squad(squad_id: int, goal_world: Vector2, sample_pos: Vector2) -> Vector2:
	var raw_cell: Vector2i = world_to_cell(goal_world)
	var raw_idx: int = raw_cell.y * COLS + raw_cell.x
	var goal_idx: int = int(_squad_goal_cell.get(squad_id, -1)) if squad_id >= 0 and int(_squad_raw_cell.get(squad_id, -1)) == raw_idx else -1
	var field: PackedVector2Array
	if goal_idx >= 0 and _field_cache.has(goal_idx):
		_cache_hits += 1
		field = _field_cache[goal_idx]
	else:
		goal_idx = _resolve_goal_idx(raw_cell)
		if squad_id >= 0:
			_squad_raw_cell[squad_id] = raw_idx; _squad_goal_cell[squad_id] = goal_idx
		field = _get_or_compute_field(goal_idx)
	var sc: Vector2i = world_to_cell(sample_pos)
	var s_idx: int = sc.y * COLS + sc.x
	if s_idx == goal_idx:
		var to_t: Vector2 = (goal_world if goal_idx == raw_idx else _cell_center[goal_idx]) - sample_pos
		return to_t.normalized() if to_t.length_squared() > 1.0 else Vector2.ZERO
	if _blocked[s_idx] != 0:
		var esc: int = _resolve_goal_idx(sc)
		return (_cell_center[esc] - sample_pos).normalized() if esc != s_idx else Vector2.ZERO
	return _sample_field_smooth(field, goal_idx, sample_pos, s_idx)

func get_cached_flow_vector_at_cell(goal_world: Vector2, col: int, row: int) -> Vector2:
	if col < 0 or col >= COLS or row < 0 or row >= ROWS:
		return Vector2.ZERO
	return _get_or_compute_field(_resolve_goal_idx(world_to_cell(goal_world)))[row * COLS + col]

func invalidate_squad_cache(squad_id: int) -> void:
	_squad_raw_cell.erase(squad_id); _squad_goal_cell.erase(squad_id)

func get_cache_hit_count() -> int:
	return _cache_hits

func get_compute_count() -> int:
	return _compute_count

func _get_or_compute_field(goal_idx: int) -> PackedVector2Array:
	if _field_cache.has(goal_idx):
		_cache_hits += 1
		return _field_cache[goal_idx]
	if _field_cache.size() >= MAX_CACHED_FIELDS:
		_field_cache.erase(_field_cache.keys()[0])
	_compute_count += 1
	var computed: PackedVector2Array = _compute_field(goal_idx)
	_field_cache[goal_idx] = computed
	return computed

func _resolve_goal_idx(raw_cell: Vector2i) -> int:
	var raw_idx: int = raw_cell.y * COLS + raw_cell.x
	if _blocked[raw_idx] == 0:
		return raw_idx
	if _snap_cache[raw_idx] >= 0:
		return _snap_cache[raw_idx]
	var best_idx: int = raw_idx; var best_dist_sq: int = INF_COST
	for ring: int in range(1, maxi(COLS, ROWS)):
		if ring * ring >= best_dist_sq:
			break
		for dy: int in range(-ring, ring + 1):
			var nr: int = raw_cell.y + dy
			if nr < 0 or nr >= ROWS:
				continue
			var step_x: int = 1 if absi(dy) == ring else ring * 2
			for dx: int in range(-ring, ring + 1, step_x):
				var nc: int = raw_cell.x + dx
				if nc >= 0 and nc < COLS and _blocked[nr * COLS + nc] == 0:
					var d_sq: int = dx * dx + dy * dy
					if d_sq < best_dist_sq:
						best_dist_sq = d_sq; best_idx = nr * COLS + nc
	_snap_cache[raw_idx] = best_idx
	return best_idx

func _sample_field_smooth(field: PackedVector2Array, goal_idx: int, sample_pos: Vector2, s_idx: int) -> Vector2:
	var fx: float = sample_pos.x * INV_CELL_W - 0.5; var fy: float = sample_pos.y * INV_CELL_H - 0.5
	var c0: int = clampi(int(floorf(fx)), 0, COLS - 1); var r0: int = clampi(int(floorf(fy)), 0, ROWS - 1)
	var i00: int = r0 * COLS + c0; var i10: int = r0 * COLS + mini(c0 + 1, COLS - 1)
	var i01: int = mini(r0 + 1, ROWS - 1) * COLS + c0; var i11: int = mini(r0 + 1, ROWS - 1) * COLS + mini(c0 + 1, COLS - 1)
	if (_blocked[i00] | _blocked[i10] | _blocked[i01] | _blocked[i11]) != 0 or i00 == goal_idx or i10 == goal_idx or i01 == goal_idx or i11 == goal_idx:
		return field[s_idx]
	var mix: Vector2 = field[i00].lerp(field[i10], clampf(fx - float(c0), 0.0, 1.0)).lerp(field[i01].lerp(field[i11], clampf(fx - float(c0), 0.0, 1.0)), clampf(fy - float(r0), 0.0, 1.0))
	return mix.normalized() if mix.length_squared() > 0.0001 else field[s_idx]

func _compute_field(goal_idx: int) -> PackedVector2Array:
	var field: PackedVector2Array = PackedVector2Array()
	field.resize(TOTAL_CELLS)
	if _blocked[goal_idx] != 0:
		return field
	_costs.fill(INF_COST); _costs[goal_idx] = 0; _queue[0] = goal_idx
	var head: int = 0; var tail: int = 1
	while head < tail:
		var curr_idx: int = _queue[head]; head += 1
		var next_cost: int = _costs[curr_idx] + 1; var base: int = curr_idx << 3
		for d: int in range(4):
			var n_idx: int = _nbr8[base + d]
			if n_idx >= 0 and _costs[n_idx] == INF_COST:
				_costs[n_idx] = next_cost; _queue[tail] = n_idx; tail += 1
	var gc: int = _cell_col[goal_idx]; var gr: int = _cell_row[goal_idx]
	for idx: int in range(TOTAL_CELLS):
		var my_cost: int = _costs[idx]
		if my_cost <= 0 or my_cost >= INF_COST:
			continue
		var best_score: int = (my_cost << 8) + absi(_cell_col[idx] - gc) + absi(_cell_row[idx] - gr)
		var best_d: int = -1; var base: int = idx << 3
		for d: int in range(8):
			var n_idx: int = _nbr8[base + d]
			if n_idx >= 0 and _costs[n_idx] <= my_cost:
				var score: int = (_costs[n_idx] << 8) + absi(_cell_col[n_idx] - gc) + absi(_cell_row[n_idx] - gr)
				if score < best_score:
					best_score = score; best_d = d
		if best_d >= 0:
			field[idx] = _dir_vec[best_d]
	return field
