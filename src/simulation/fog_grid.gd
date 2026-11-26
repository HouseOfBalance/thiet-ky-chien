class_name FogGrid
extends RefCounted

# Luoi Suong Mu (Fog of War) 64x38 100% Headless-Pure cho ca 2 phe BLUE (0) va RED (1).
# Cap nhat 5Hz (0.20s), dong dau tam nhin hinh tron, tang hinh Bui Ram & dong goi RG8.

const UNEXPLORED: int = 0
const EXPLORED: int = 1
const VISIBLE: int = 2

const REFRESH_INTERVAL: float = 0.20
const TIMER_EPSILON: float = 0.00001
const COLS: int = SimTypes.GRID_COLS
const ROWS: int = SimTypes.GRID_ROWS
const TOTAL_CELLS: int = COLS * ROWS
const RG8_BYTE_SIZE: int = TOTAL_CELLS * 2
const CELL_W: float = SimTypes.CELL_SIZE
const CELL_H: float = SimTypes.CELL_HEIGHT

const SIGHT_UNIT_DEFAULT: float = 270.0
const SIGHT_UNIT_RANGED_HERO: float = 320.0
const SIGHT_UNIT_HIGH_GROUND: float = 340.0
const SIGHT_SOCKET_TOWER_KEEP: float = 420.0
const SIGHT_SOCKET_OTHER: float = 260.0
const SIGHT_RELIC_OWNED: float = 380.0
const BRUSH_REVEAL_SQ: float = SimTypes.BRUSH_REVEAL_DIST * SimTypes.BRUSH_REVEAL_DIST

var enabled: bool = true

var _accum: float = 0.0
var _was_enabled: bool = true
var _cells_blue: PackedByteArray = PackedByteArray()
var _cells_red: PackedByteArray = PackedByteArray()
var _rg8_blue: PackedByteArray = PackedByteArray()
var _rg8_red: PackedByteArray = PackedByteArray()
var _rg8_full: PackedByteArray = PackedByteArray()

func _init() -> void:
	_cells_blue.resize(TOTAL_CELLS)
	_cells_red.resize(TOTAL_CELLS)
	_rg8_blue.resize(RG8_BYTE_SIZE)
	_rg8_red.resize(RG8_BYTE_SIZE)
	_rg8_full.resize(RG8_BYTE_SIZE)
	_rg8_full.fill(255)
	reset()

func reset() -> void:
	_accum = 0.0
	_was_enabled = enabled
	_cells_blue.fill(UNEXPLORED)
	_cells_red.fill(UNEXPLORED)
	_rg8_blue.fill(0)
	_rg8_red.fill(0)

func force_refresh(units: Array[SimTypes.UnitState], sockets: Array[EconomyTypes.SocketState], relic: EconomyTypes.RelicPoint, zones: Array[SimTypes.TerrainZone]) -> bool:
	return step(0.0, units, sockets, relic, zones, true)

func step(dt: float, units: Array[SimTypes.UnitState], sockets: Array[EconomyTypes.SocketState], relic: EconomyTypes.RelicPoint, zones: Array[SimTypes.TerrainZone], force: bool = false) -> bool:
	_update_unit_terrain_flags(units, zones)
	var toggled: bool = (enabled != _was_enabled)
	_was_enabled = enabled
	_accum += maxf(0.0, dt)
	if not force and not toggled and (_accum + TIMER_EPSILON) < REFRESH_INTERVAL:
		return false
	if force or toggled:
		_accum = 0.0
	elif _accum >= REFRESH_INTERVAL * 2.0:
		_accum = fmod(_accum, REFRESH_INTERVAL)
	else:
		_accum = maxf(0.0, _accum - REFRESH_INTERVAL)
	_refresh_team_sight(SimTypes.Team.BLUE, units, sockets, relic)
	_refresh_team_sight(SimTypes.Team.RED, units, sockets, relic)
	_pack_rg8_team(SimTypes.Team.BLUE)
	_pack_rg8_team(SimTypes.Team.RED)
	return true

func get_cell_state(team: int, col: int, row: int) -> int:
	if col < 0 or col >= COLS or row < 0 or row >= ROWS:
		return UNEXPLORED
	if team != SimTypes.Team.BLUE and team != SimTypes.Team.RED:
		return UNEXPLORED
	if not enabled:
		return VISIBLE
	var idx: int = row * COLS + col
	return _cells_blue[idx] if team == SimTypes.Team.BLUE else _cells_red[idx]

func is_world_visible(team: int, world_pos: Vector2) -> bool:
	if team != SimTypes.Team.BLUE and team != SimTypes.Team.RED:
		return false
	if not enabled:
		return true
	var col: int = clampi(int(floorf(world_pos.x / CELL_W)), 0, COLS - 1)
	var row: int = clampi(int(floorf(world_pos.y / CELL_H)), 0, ROWS - 1)
	var idx: int = row * COLS + col
	return (_cells_blue[idx] if team == SimTypes.Team.BLUE else _cells_red[idx]) == VISIBLE

func is_unit_visible_to_team(viewer_team: int, target: SimTypes.UnitState, all_units: Array[SimTypes.UnitState]) -> bool:
	if target == null:
		return false
	if target.team == viewer_team or not enabled:
		return true
	if not is_world_visible(viewer_team, target.pos):
		return false
	if not target.hidden_in_brush:
		return true
	for u: SimTypes.UnitState in all_units:
		if u != null and u.active and u.team == viewer_team:
			if u.pos.distance_squared_to(target.pos) <= BRUSH_REVEAL_SQ:
				return true
	return false

func get_rg8_bytes(team: int) -> PackedByteArray:
	if not enabled:
		return _rg8_full
	if team == SimTypes.Team.BLUE:
		return _rg8_blue
	if team == SimTypes.Team.RED:
		return _rg8_red
	return PackedByteArray()

func load_rg8_bytes(team: int, data: PackedByteArray) -> void:
	if data.size() < RG8_BYTE_SIZE or (team != SimTypes.Team.BLUE and team != SimTypes.Team.RED):
		return
	var is_blue: bool = (team == SimTypes.Team.BLUE)
	for i: int in range(TOTAL_CELLS):
		var r_val: int = data[2 * i]
		var g_val: int = data[2 * i + 1]
		var st: int = VISIBLE if g_val >= 128 else (EXPLORED if r_val >= 128 else UNEXPLORED)
		var r_out: int = 255 if st >= EXPLORED else 0
		var g_out: int = 255 if st == VISIBLE else 0
		if is_blue:
			_cells_blue[i] = st
			_rg8_blue[2 * i] = r_out
			_rg8_blue[2 * i + 1] = g_out
		else:
			_cells_red[i] = st
			_rg8_red[2 * i] = r_out
			_rg8_red[2 * i + 1] = g_out

func _update_unit_terrain_flags(units: Array[SimTypes.UnitState], zones: Array[SimTypes.TerrainZone]) -> void:
	for u: SimTypes.UnitState in units:
		if u == null:
			continue
		if not u.active:
			u.on_high_ground = false
			u.hidden_in_brush = false
			continue
		var high: bool = false
		var in_brush: bool = false
		for z: SimTypes.TerrainZone in zones:
			if z == null or not z.contains(u.pos):
				continue
			if z.is_high_ground:
				high = true
			if z.is_brush:
				in_brush = true
		u.on_high_ground = high
		u.hidden_in_brush = in_brush and u.role != SimTypes.UnitRole.SIEGE and u.anim_swing_timer <= 0.0

func _refresh_team_sight(team: int, units: Array[SimTypes.UnitState], sockets: Array[EconomyTypes.SocketState], relic: EconomyTypes.RelicPoint) -> void:
	_demote_visible_cells(team)
	for u: SimTypes.UnitState in units:
		if u == null or not u.active or u.team != team:
			continue
		var radius: float = SIGHT_UNIT_DEFAULT
		if u.role == SimTypes.UnitRole.ARCHER or u.role == SimTypes.UnitRole.HERO:
			radius = SIGHT_UNIT_RANGED_HERO
		if u.on_high_ground:
			radius = SIGHT_UNIT_HIGH_GROUND
		_stamp_circle(team, u.pos, radius)
	for s: EconomyTypes.SocketState in sockets:
		if s == null or not s.is_alive() or s.team_owner != team:
			continue
		var is_tall: bool = s.building_type == EconomyTypes.BuildingType.KEEP or s.building_type == EconomyTypes.BuildingType.WATCHTOWER
		_stamp_circle(team, s.pos, SIGHT_SOCKET_TOWER_KEEP if is_tall else SIGHT_SOCKET_OTHER)
	if relic != null and relic.owner_team == team:
		_stamp_circle(team, relic.pos, SIGHT_RELIC_OWNED)

func _demote_visible_cells(team: int) -> void:
	if team == SimTypes.Team.BLUE:
		for i: int in range(TOTAL_CELLS):
			if _cells_blue[i] == VISIBLE:
				_cells_blue[i] = EXPLORED
	else:
		for i: int in range(TOTAL_CELLS):
			if _cells_red[i] == VISIBLE:
				_cells_red[i] = EXPLORED

func _stamp_circle(team: int, center: Vector2, radius: float) -> void:
	var min_col: int = clampi(int(floorf((center.x - radius) / CELL_W)), 0, COLS - 1)
	var max_col: int = clampi(int(floorf((center.x + radius) / CELL_W)), 0, COLS - 1)
	var min_row: int = clampi(int(floorf((center.y - radius) / CELL_H)), 0, ROWS - 1)
	var max_row: int = clampi(int(floorf((center.y + radius) / CELL_H)), 0, ROWS - 1)
	var r_sq: float = radius * radius
	var is_blue: bool = (team == SimTypes.Team.BLUE)
	for row: int in range(min_row, max_row + 1):
		var dy: float = (float(row) + 0.5) * CELL_H - center.y
		var dy_sq: float = dy * dy
		var row_offset: int = row * COLS
		for col: int in range(min_col, max_col + 1):
			var dx: float = (float(col) + 0.5) * CELL_W - center.x
			if dx * dx + dy_sq <= r_sq:
				if is_blue:
					_cells_blue[row_offset + col] = VISIBLE
				else:
					_cells_red[row_offset + col] = VISIBLE

func _pack_rg8_team(team: int) -> void:
	if team == SimTypes.Team.BLUE:
		for i: int in range(TOTAL_CELLS):
			var st: int = _cells_blue[i]
			_rg8_blue[2 * i] = 255 if st >= EXPLORED else 0
			_rg8_blue[2 * i + 1] = 255 if st == VISIBLE else 0
	else:
		for i: int in range(TOTAL_CELLS):
			var st: int = _cells_red[i]
			_rg8_red[2 * i] = 255 if st >= EXPLORED else 0
			_rg8_red[2 * i + 1] = 255 if st == VISIBLE else 0
