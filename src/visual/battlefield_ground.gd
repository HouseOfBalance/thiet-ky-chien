class_name BattlefieldGround
extends Node2D

# Nền chiến trường Stylized 2D Top-Down 3/4 (2560x1520, 1 Draw Call gl_compatibility) + Flow Debug.

const RNG_SEED: int = 20261126
const TILE_SIZE: float = 160.0
const BORDER_W: float = 24.0

const COL_ROAD_EDGE: Color = Color(0.54, 0.47, 0.34)
const COL_ROAD_SAND: Color = Color(0.76, 0.68, 0.50)
const COL_ROAD_LIGHT: Color = Color(0.81, 0.73, 0.56)
const COL_STONE_DARK: Color = Color(0.28, 0.32, 0.38)
const COL_STONE_MID: Color = Color(0.46, 0.51, 0.57)
const COL_STONE_LIGHT: Color = Color(0.64, 0.69, 0.74)
const COL_ROCK_SHADOW: Color = Color(0.08, 0.13, 0.08, 0.34)
const COL_GOLD: Color = Color(0.92, 0.77, 0.30)

var flow_debug_enabled: bool = false
var _flow_field: FlowField = null
var _debug_goal: Vector2 = SimTypes.MAP_SIZE * 0.5
var _is_setup: bool = false
var _obstacles: Array[SimTypes.ObstacleDef] = []
var _poly_pts: Array[PackedVector2Array] = []
var _poly_cols: PackedColorArray = PackedColorArray()
var _grid_lines: PackedVector2Array = PackedVector2Array()
var _arrow_lines: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	if not _is_setup:
		setup()

func setup() -> void:
	_is_setup = true
	_obstacles.clear()
	_obstacles.append(SimTypes.ObstacleDef.new(0, Vector2(1280.0, 760.0), 85.0))
	_obstacles.append(SimTypes.ObstacleDef.new(1, Vector2(1020.0, 440.0), 68.0))
	_obstacles.append(SimTypes.ObstacleDef.new(2, Vector2(1540.0, 1080.0), 68.0))
	_poly_pts.clear()
	_poly_cols.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = RNG_SEED
	_build_meadow_and_roads(rng)
	_build_deployment_zone(true)
	_build_deployment_zone(false)
	_build_foliage_and_pebbles(rng)
	for obs: SimTypes.ObstacleDef in _obstacles:
		_build_rock_cluster(obs, rng)
	_build_border_frame()
	_build_debug_grid_lines()
	queue_redraw()

func get_obstacles() -> Array[SimTypes.ObstacleDef]:
	if not _is_setup:
		setup()
	return _obstacles

func set_flow_debug(enabled: bool, flow_field: FlowField, debug_goal: Vector2) -> void:
	if flow_debug_enabled == enabled and _flow_field == flow_field and _debug_goal.is_equal_approx(debug_goal):
		return
	flow_debug_enabled = enabled
	_flow_field = flow_field
	_debug_goal = debug_goal
	queue_redraw()

func _draw() -> void:
	var count: int = _poly_pts.size()
	for i: int in range(count):
		draw_colored_polygon(_poly_pts[i], _poly_cols[i])
	if flow_debug_enabled and _flow_field != null:
		_draw_flow_debug()

func _draw_flow_debug() -> void:
	var cs: float = SimTypes.CELL_SIZE
	_arrow_lines.clear()
	for row: int in range(SimTypes.GRID_ROWS):
		var py: float = float(row) * cs
		for col: int in range(SimTypes.GRID_COLS):
			var px: float = float(col) * cs
			if _flow_field.is_cell_blocked(col, row):
				draw_rect(Rect2(px, py, cs, cs), Color(0.95, 0.18, 0.18, 0.42), true)
				continue
			var vec: Vector2 = _flow_field.get_cached_flow_vector_at_cell(_debug_goal, col, row)
			if vec.length_squared() > 0.001:
				var dir: Vector2 = vec.normalized()
				var center: Vector2 = Vector2(px + cs * 0.5, py + cs * 0.5)
				var tip: Vector2 = center + dir * 12.0
				var wing: Vector2 = tip - dir * 6.0
				var perp: Vector2 = Vector2(-dir.y, dir.x) * 4.5
				_arrow_lines.append_array(PackedVector2Array([center - dir * 11.0, tip, tip, wing + perp, tip, wing - perp]))
	draw_multiline(_grid_lines, Color(1.0, 1.0, 1.0, 0.16))
	if not _arrow_lines.is_empty():
		draw_multiline(_arrow_lines, Color(0.12, 0.96, 1.0, 0.86), 1.8)
	draw_circle(_debug_goal, 10.0, Color(0.12, 0.96, 1.0, 0.35))
	draw_circle(_debug_goal, 4.5, Color(0.95, 1.0, 1.0, 0.95))

func _build_meadow_and_roads(rng: RandomNumberGenerator) -> void:
	_add_rect(Rect2(Vector2.ZERO, SimTypes.MAP_SIZE), Color(0.41, 0.62, 0.32))
	var cols: int = ceili(SimTypes.MAP_WIDTH / TILE_SIZE)
	var rows: int = ceili(SimTypes.MAP_HEIGHT / TILE_SIZE)
	for ry: int in range(rows):
		var y: float = float(ry) * TILE_SIZE
		var h: float = minf(TILE_SIZE, SimTypes.MAP_HEIGHT - y)
		for cx: int in range(cols):
			if (cx + ry) % 2 == 1:
				_add_rect(Rect2(float(cx) * TILE_SIZE, y, TILE_SIZE, h), Color(0.44, 0.65, 0.34))

	for i: int in range(26):
		var pc: Vector2 = Vector2(rng.randf_range(120.0, 2440.0), rng.randf_range(100.0, 1420.0))
		var rx: float = rng.randf_range(65.0, 135.0)
		var pcol: Color = Color(0.37, 0.58, 0.29) if i % 2 == 0 else Color(0.47, 0.68, 0.36)
		_add_poly(_make_ngon(pc, rx, rx * 0.68, 8, 0.18, rng), pcol)

	var mid: Vector2 = SimTypes.MAP_SIZE * 0.5
	_add_rect(Rect2(252.0, mid.y - 86.0, 2056.0, 170.0), COL_ROAD_EDGE)
	_add_rect(Rect2(mid.x - 62.0, 24.0, 124.0, 1472.0), COL_ROAD_EDGE)
	_add_poly(_make_ngon(mid + Vector2(0.0, -2.0), 214.0, 198.0, 20, 0.03, rng), COL_ROAD_EDGE)
	_add_rect(Rect2(260.0, mid.y - 76.0, 2040.0, 152.0), COL_ROAD_SAND)
	_add_rect(Rect2(mid.x - 54.0, 24.0, 108.0, 1472.0), COL_ROAD_SAND)
	_add_poly(_make_ngon(mid, 204.0, 188.0, 20, 0.03, rng), COL_ROAD_SAND)
	_add_rect(Rect2(340.0, mid.y - 38.0, 1880.0, 20.0), COL_ROAD_LIGHT)
	_add_rect(Rect2(340.0, mid.y + 18.0, 1880.0, 20.0), COL_ROAD_LIGHT)
	_add_rect(Rect2(mid.x - 16.0, 80.0, 32.0, 1360.0), COL_ROAD_LIGHT)
	_add_poly(_make_ngon(mid, 166.0, 152.0, 18, 0.02, rng), COL_ROAD_LIGHT)
	_add_poly(_make_ngon(mid, 122.0, 110.0, 16, 0.02, rng), COL_ROAD_EDGE)

func _build_deployment_zone(is_blue: bool) -> void:
	var zone_x: float = 64.0 if is_blue else 2040.0
	var line_x: float = 520.0 if is_blue else 2040.0
	var pad_x: float = 280.0 if is_blue else 2280.0
	var sx: float = 1.0 if is_blue else -1.0
	var tint: Color = Color(0.16, 0.46, 0.88, 0.08) if is_blue else Color(0.88, 0.22, 0.20, 0.08)
	var cloth: Color = Color(0.18, 0.48, 0.88) if is_blue else Color(0.85, 0.23, 0.22)
	var inlay: Color = Color(0.20, 0.52, 0.90, 0.55) if is_blue else Color(0.88, 0.25, 0.24, 0.55)

	_add_rect(Rect2(zone_x, 150.0, 456.0, 1220.0), tint)
	for i: int in range(12):
		var sy: float = 175.0 + float(i) * 102.0
		if absf(sy + 34.0 - 760.0) < 95.0:
			continue
		_add_rect(Rect2(line_x - 8.0, sy, 16.0, 68.0), COL_STONE_DARK)
		_add_rect(Rect2(line_x - 6.0, sy - 2.0, 12.0, 64.0), COL_STONE_MID)
		_add_rect(Rect2(line_x - 2.0, sy + 8.0, 4.0, 44.0), inlay)

	var pad: Vector2 = Vector2(pad_x, 760.0)
	_add_poly(_make_ngon(pad + Vector2(0.0, 3.0), 66.0, 56.0, 8, 0.0, null), COL_STONE_DARK)
	_add_poly(_make_ngon(pad, 58.0, 48.0, 8, 0.0, null), COL_STONE_LIGHT)
	_add_poly(PackedVector2Array([pad + Vector2(-22.0 * sx, -24.0), pad + Vector2(30.0 * sx, 0.0), pad + Vector2(-22.0 * sx, 24.0), pad + Vector2(-8.0 * sx, 0.0)]), inlay)
	for by: float in PackedFloat32Array([200.0, 636.0, 884.0, 1320.0]):
		var bp: Vector2 = Vector2(line_x - sx * 22.0, by)
		_add_poly(_make_ngon(bp + Vector2(4.0, 5.0), 16.0, 9.0, 8, 0.0, null), COL_ROCK_SHADOW)
		_add_rect(Rect2(bp.x - 12.0, bp.y - 6.0, 24.0, 12.0), COL_STONE_DARK)
		_add_rect(Rect2(bp.x - 10.0, bp.y - 9.0, 20.0, 9.0), COL_STONE_LIGHT)
		_add_rect(Rect2(bp.x - 2.5, bp.y - 38.0, 5.0, 31.0), Color(0.42, 0.28, 0.16))
		_add_rect(Rect2(bp.x - 12.0, bp.y - 38.0, 24.0, 4.0), COL_GOLD)
		_add_poly(PackedVector2Array([bp + Vector2(-9.0, -34.0), bp + Vector2(9.0, -34.0), bp + Vector2(9.0, -11.0), bp + Vector2(0.0, -17.0), bp + Vector2(-9.0, -11.0)]), cloth)

func _build_foliage_and_pebbles(rng: RandomNumberGenerator) -> void:
	for i: int in range(76):
		var p: Vector2 = Vector2(rng.randf_range(56.0, 2504.0), rng.randf_range(56.0, 1464.0))
		if _is_near_rock(p, 14.0):
			continue
		var r: float = rng.randf_range(3.5, 6.5)
		var pcol: Color = Color(0.57, 0.54, 0.49) if i % 2 == 0 else Color(0.66, 0.62, 0.55)
		_add_poly(_make_ngon(p + Vector2(1.5, 2.0), r, r * 0.72, 5, 0.15, rng), COL_ROCK_SHADOW)
		_add_poly(_make_ngon(p, r, r * 0.72, 5, 0.15, rng), pcol)

	for i: int in range(112):
		var g: Vector2 = Vector2(rng.randf_range(64.0, 2496.0), rng.randf_range(64.0, 1456.0))
		if absf(g.y - 760.0) < 92.0 or absf(g.x - 1280.0) < 68.0 or _is_near_rock(g, 20.0):
			continue
		if g.distance_to(Vector2(1280.0, 760.0)) < 220.0:
			continue
		var s: float = rng.randf_range(0.85, 1.30)
		var gcol: Color = Color(0.30, 0.51, 0.23) if i % 2 == 0 else Color(0.50, 0.72, 0.37)
		_add_poly(PackedVector2Array([g + Vector2(-6.0, 0.0) * s, g + Vector2(-8.0, -9.0) * s, g + Vector2(-1.5, 0.0) * s]), gcol)
		_add_poly(PackedVector2Array([g + Vector2(-3.0, 0.0) * s, g + Vector2(0.5, -12.5) * s, g + Vector2(3.5, 0.0) * s]), gcol)
		_add_poly(PackedVector2Array([g + Vector2(1.5, 0.0) * s, g + Vector2(8.0, -8.5) * s, g + Vector2(6.0, 0.0) * s]), gcol)

func _build_rock_cluster(obs: SimTypes.ObstacleDef, rng: RandomNumberGenerator) -> void:
	var c: Vector2 = obs.center
	var r: float = obs.radius
	_add_poly(_make_ngon(c + Vector2(10.0, 14.0), r * 1.05, r * 0.86, 12, 0.08, rng), COL_ROCK_SHADOW)
	var sub_rocks: Array[Vector3] = [
		Vector3(0.32, -0.24, 0.50), Vector3(-0.05, -0.03, 0.76),
		Vector3(-0.35, 0.22, 0.46), Vector3(0.36, 0.25, 0.38),
	]
	for spec: Vector3 in sub_rocks:
		var bc: Vector2 = c + Vector2(spec.x, spec.y) * r
		var br: float = r * spec.z
		_add_poly(_make_ngon(bc + Vector2(0.0, br * 0.08), br * 1.02, br * 0.84, 10, 0.11, rng), Color(0.27, 0.31, 0.37))
		_add_poly(_make_ngon(bc + Vector2(-br * 0.04, -br * 0.02), br * 0.94, br * 0.75, 10, 0.10, rng), Color(0.38, 0.43, 0.49))
		_add_poly(_make_ngon(bc + Vector2(-br * 0.05, -br * 0.24), br * 0.80, br * 0.58, 9, 0.09, rng), Color(0.58, 0.63, 0.68))
		_add_poly(_make_ngon(bc + Vector2(-br * 0.16, -br * 0.32), br * 0.45, br * 0.29, 7, 0.08, rng), Color(0.71, 0.76, 0.80))

func _build_border_frame() -> void:
	var w: float = SimTypes.MAP_WIDTH
	var h: float = SimTypes.MAP_HEIGHT
	_add_rect(Rect2(0.0, 0.0, w, BORDER_W + 5.0), COL_ROCK_SHADOW)
	var outer_edges: Array[Rect2] = [Rect2(0.0, 0.0, w, BORDER_W), Rect2(0.0, h - BORDER_W, w, BORDER_W), Rect2(0.0, 0.0, BORDER_W, h), Rect2(w - BORDER_W, 0.0, BORDER_W, h)]
	var inner_edges: Array[Rect2] = [Rect2(6.0, 4.0, w - 12.0, 13.0), Rect2(6.0, h - 19.0, w - 12.0, 13.0), Rect2(6.0, 4.0, 13.0, h - 8.0), Rect2(w - 19.0, 4.0, 13.0, h - 8.0)]
	for r: Rect2 in outer_edges:
		_add_rect(r, COL_STONE_DARK)
	for r: Rect2 in inner_edges:
		_add_rect(r, COL_STONE_MID)
	for cp: Vector2 in PackedVector2Array([Vector2(0.0, 0.0), Vector2(w - 38.0, 0.0), Vector2(0.0, h - 38.0), Vector2(w - 38.0, h - 38.0)]):
		_add_rect(Rect2(cp, Vector2(38.0, 38.0)), COL_STONE_DARK)
		_add_rect(Rect2(cp + Vector2(5.0, 4.0), Vector2(28.0, 26.0)), COL_STONE_LIGHT)
		_add_rect(Rect2(cp + Vector2(13.0, 12.0), Vector2(12.0, 10.0)), COL_GOLD)

func _build_debug_grid_lines() -> void:
	_grid_lines.clear()
	for col: int in range(SimTypes.GRID_COLS + 1):
		var x: float = float(col) * SimTypes.CELL_SIZE
		_grid_lines.append_array(PackedVector2Array([Vector2(x, 0.0), Vector2(x, SimTypes.MAP_HEIGHT)]))
	for row: int in range(SimTypes.GRID_ROWS + 1):
		var y: float = float(row) * SimTypes.CELL_SIZE
		_grid_lines.append_array(PackedVector2Array([Vector2(0.0, y), Vector2(SimTypes.MAP_WIDTH, y)]))

func _add_poly(pts: PackedVector2Array, col: Color) -> void:
	_poly_pts.append(pts)
	_poly_cols.append(col)

func _add_rect(r: Rect2, col: Color) -> void:
	_add_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), col)

func _make_ngon(center: Vector2, rx: float, ry: float, sides: int, jitter: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(sides)
	for i: int in range(sides):
		var ang: float = TAU * float(i) / float(sides)
		var scale_j: float = 1.0 + (rng.randf_range(-jitter, jitter) if rng != null and jitter > 0.0 else 0.0)
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry) * scale_j
	return pts

func _is_near_rock(pos: Vector2, extra_pad: float) -> bool:
	for obs: SimTypes.ObstacleDef in _obstacles:
		if pos.distance_to(obs.center) < obs.radius + extra_pad:
			return true
	return false
