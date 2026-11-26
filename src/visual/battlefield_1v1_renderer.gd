class_name Battlefield1v1Renderer
extends Node2D

# Stylized 2D Top-Down 3/4 1v1 Map Renderer (2880x1680) — Single-Node _draw() for 60 FPS Mobile.
const COL_SAND_EDGE: Color = Color(0.47, 0.37, 0.23)
const COL_SAND_FILL: Color = Color(0.77, 0.67, 0.45)
const COL_CLIFF_DARK: Color = Color(0.19, 0.21, 0.25)
const COL_CLIFF_MID: Color = Color(0.34, 0.36, 0.41)
const COL_CLIFF_RIM: Color = Color(0.57, 0.59, 0.62)
const COL_BLUE_ROOF: Color = Color(0.18, 0.48, 0.89)
const COL_RED_ROOF: Color = Color(0.86, 0.22, 0.20)
const COL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.28)

var world: SimulationWorld = null
var viewer_team: int = SimTypes.Team.BLUE
var _anim_time: float = 0.0
var _fog_mode: int = 3
var _skill_radii: Array[float] = [160.0, 160.0]
var _lane_north: PackedVector2Array = PackedVector2Array()
var _lane_center: PackedVector2Array = PackedVector2Array()
var _lane_south: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	_build_static_lanes(); queue_redraw()

func setup(p_world: SimulationWorld, p_viewer_team: int = SimTypes.Team.BLUE) -> void:
	world = p_world; viewer_team = p_viewer_team
	_build_static_lanes(); _fog_mode = _detect_fog_mode()
	if world != null and world.events != null and not world.events.commander_skill_cast.is_connected(_on_skill_cast):
		world.events.commander_skill_cast.connect(_on_skill_cast)
	queue_redraw()

func tick_visuals(dt: float) -> void:
	_anim_time += maxf(dt, 0.0); queue_redraw()

func _on_skill_cast(team: int, _cmd_id: int, _pos: Vector2, radius: float) -> void:
	if team >= 0 and team < _skill_radii.size() and radius > 20.0:
		_skill_radii[team] = radius
func _build_static_lanes() -> void:
	if not _lane_center.is_empty():
		return
	_lane_center = PackedVector2Array([Vector2(250.0, 840.0), Vector2(920.0, 840.0), Vector2(1440.0, 840.0), Vector2(1960.0, 840.0), Vector2(2630.0, 840.0)])
	_lane_north = PackedVector2Array([Vector2(340.0, 760.0), Vector2(640.0, 310.0), Vector2(1080.0, 250.0), Vector2(1800.0, 250.0), Vector2(2240.0, 310.0), Vector2(2540.0, 760.0)])
	_lane_south = PackedVector2Array([Vector2(340.0, 920.0), Vector2(640.0, 1370.0), Vector2(1080.0, 1430.0), Vector2(1800.0, 1430.0), Vector2(2240.0, 1370.0), Vector2(2540.0, 920.0)])
func _detect_fog_mode() -> int:
	if world == null or world.fog == null:
		return 0
	for m: Dictionary in (world.fog as RefCounted).get_method_list():
		if String(m.get("name", "")) == "get_cell_state":
			var args: Array = m.get("args", [])
			if args.size() == 2:
				var t: int = int((args[1] as Dictionary).get("type", TYPE_VECTOR2I))
				return 1 if t == TYPE_VECTOR2 else (2 if t == TYPE_VECTOR2I else 4)
			return 3
	return 3
func _get_fog_state(pos: Vector2) -> int:
	if world == null or world.fog == null or _fog_mode == 0:
		return 2
	var col: int = clampi(int(pos.x / SimTypes.CELL_SIZE), 0, SimTypes.GRID_COLS - 1)
	var row: int = clampi(int(pos.y / SimTypes.CELL_HEIGHT), 0, SimTypes.GRID_ROWS - 1)
	var fog_ref: RefCounted = world.fog
	if _fog_mode == 3:
		return int(fog_ref.call(&"get_cell_state", viewer_team, col, row))
	if _fog_mode == 2:
		return int(fog_ref.call(&"get_cell_state", viewer_team, Vector2i(col, row)))
	if _fog_mode == 1:
		return int(fog_ref.call(&"get_cell_state", viewer_team, pos))
	return int(fog_ref.call(&"get_cell_state", viewer_team, row * SimTypes.GRID_COLS + col))
func _get_team_econ(team: int) -> EconomyTypes.TeamEconomy:
	if world == null or world.economy == null:
		return null
	var ec: RefCounted = world.economy
	if ec.has_method(&"get_team"):
		return ec.call(&"get_team", team) as EconomyTypes.TeamEconomy
	if ec.has_method(&"get_team_econ"):
		return ec.call(&"get_team_econ", team) as EconomyTypes.TeamEconomy
	for prop: StringName in [&"teams", &"team_econ", &"team_economies"]:
		if ec.get(prop) is Array and team >= 0 and team < (ec.get(prop) as Array).size():
			return (ec.get(prop) as Array)[team] as EconomyTypes.TeamEconomy
	return null

func _draw() -> void:
	_build_static_lanes(); _draw_ground_and_lanes()
	if world == null:
		return
	for z: SimTypes.TerrainZone in world.terrain_zones:
		if z != null and z.is_high_ground:
			_draw_high_ground(z)
	if world.economy != null and world.economy.relic != null:
		_draw_relic_shrine(world.economy.relic)
	for ob: SimTypes.ObstacleDef in world.obstacles:
		if ob != null:
			_draw_boulder(ob)
	if world.economy != null:
		for sock: EconomyTypes.SocketState in world.economy.sockets:
			if sock != null:
				_draw_socket(sock)
	for z: SimTypes.TerrainZone in world.terrain_zones:
		if z != null and z.is_brush:
			_draw_brush_zone(z)
	for t: int in [SimTypes.Team.BLUE, SimTypes.Team.RED]:
		var econ: EconomyTypes.TeamEconomy = _get_team_econ(t)
		if econ != null and econ.active_skill_zone_timer > 0.0:
			_draw_skill_zone(econ, _skill_radii[t])

func _draw_ground_and_lanes() -> void:
	var w: float = SimTypes.MAP_WIDTH; var h: float = SimTypes.MAP_HEIGHT
	draw_rect(Rect2(-140.0, -140.0, w + 280.0, h + 280.0), Color(0.11, 0.14, 0.16)); draw_rect(Rect2(0.0, 0.0, w, h), Color(0.24, 0.43, 0.21))
	for r: int in range(12):
		for c: int in range(16):
			var tr: Rect2 = Rect2(float(c) * 180.0, float(r) * 140.0, 180.0, 140.0)
			draw_rect(tr, Color(0.28, 0.48, 0.24, 0.48) if ((r + c) & 1) == 0 else Color(0.19, 0.37, 0.18, 0.42))
			var tf: Vector2 = tr.position + Vector2(float(((c * 37 + r * 19) % 120) + 30), float(((r * 53 + c * 23) % 90) + 25))
			draw_line(tf, tf + Vector2(-4.0, -7.0), Color(0.34, 0.56, 0.26, 0.55), 2.0); draw_line(tf, tf + Vector2(4.0, -6.0), Color(0.18, 0.33, 0.16, 0.55), 2.0)
	draw_circle(Vector2(330.0, 840.0), 235.0, Color(0.42, 0.45, 0.49, 0.34)); draw_circle(Vector2(2550.0, 840.0), 235.0, Color(0.47, 0.42, 0.42, 0.34))
	for lane: PackedVector2Array in [_lane_north, _lane_south, _lane_center]:
		var lw: float = 84.0 if lane == _lane_center else 66.0
		draw_polyline(lane, COL_SAND_EDGE, lw + 12.0); draw_polyline(lane, COL_SAND_FILL, lw); draw_polyline(lane, Color(0.86, 0.78, 0.57, 0.55), lw * 0.42)
	draw_circle(Vector2(1440.0, 840.0), 156.0, COL_SAND_EDGE); draw_circle(Vector2(1440.0, 840.0), 144.0, COL_SAND_FILL)
	draw_rect(Rect2(0.0, 0.0, w, 34.0), COL_CLIFF_DARK); draw_rect(Rect2(0.0, 26.0, w, 8.0), COL_CLIFF_RIM)
	draw_rect(Rect2(0.0, h - 30.0, w, 30.0), COL_CLIFF_DARK); draw_rect(Rect2(0.0, h - 34.0, w, 6.0), COL_CLIFF_RIM)
	draw_rect(Rect2(0.0, 0.0, 26.0, h), COL_CLIFF_MID); draw_rect(Rect2(w - 26.0, 0.0, 26.0, h), COL_CLIFF_MID)
func _draw_high_ground(z: SimTypes.TerrainZone) -> void:
	var c: Vector2 = z.center; var r: float = z.radius
	draw_circle(c + Vector2(6.0, 30.0), r + 8.0, COL_SHADOW); draw_circle(c + Vector2(0.0, 24.0), r + 3.0, COL_CLIFF_DARK)
	for i: int in range(-4, 5):
		draw_line(Vector2(c.x + float(i) * r * 0.2, c.y + r * 0.65), Vector2(c.x + float(i) * r * 0.2, c.y + r + 20.0), COL_CLIFF_MID, 4.0)
	draw_circle(c, r, Color(0.35, 0.56, 0.27)); draw_circle(c - Vector2(0.0, 5.0), r * 0.86, Color(0.41, 0.63, 0.31)); draw_arc(c, r, 0.0, TAU, 40, COL_CLIFF_RIM, 5.0)
	for side: float in [-1.0, 1.0]:
		for st: int in range(4):
			draw_rect(Rect2(c.x + side * (r - 14.0 + float(st) * 8.0) - 6.0, c.y - 16.0 + float(st) * 3.0, 12.0, 28.0), Color(0.64, 0.63, 0.58).darkened(float(st) * 0.08))
	draw_arc(c, r - 10.0, 0.0, TAU, 36, Color(0.98, 0.86, 0.36, 0.42), 2.5)
	if ThemeDB.fallback_font != null:
		draw_string(ThemeDB.fallback_font, c + Vector2(-60.0, -r + 22.0), "+20% RNG", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, Color(1.0, 0.93, 0.55, 0.92))
func _draw_brush_zone(z: SimTypes.TerrainZone) -> void:
	draw_circle(z.center, z.radius, Color(0.10, 0.29, 0.16, 0.45)); draw_arc(z.center, z.radius - 4.0, 0.0, TAU, 32, Color(0.28, 0.82, 0.48, 0.30), 2.0)
	for i: int in range(18):
		var ang: float = float(i) * 2.39996 + float(z.zone_id); var sw: float = sin(_anim_time * 2.4 + float(i) * 0.9) * 5.0
		var bp: Vector2 = z.center + Vector2(cos(ang), sin(ang)) * (sqrt((float(i) + 0.5) / 18.0) * (z.radius - 16.0))
		var col: Color = Color(0.09, 0.40, 0.21, 0.78) if (i & 1) == 0 else Color(0.18, 0.58, 0.30, 0.74)
		draw_colored_polygon(PackedVector2Array([bp + Vector2(-9.0, 4.0), bp + Vector2(-3.0 + sw, -20.0), bp + Vector2(3.0, 4.0)]), col); draw_colored_polygon(PackedVector2Array([bp + Vector2(-2.0, 5.0), bp + Vector2(6.0 + sw, -17.0), bp + Vector2(10.0, 5.0)]), col.lightened(0.10))
func _draw_relic_shrine(relic: EconomyTypes.RelicPoint) -> void:
	var p: Vector2 = relic.pos; var pulse: float = 0.5 + 0.5 * sin(_anim_time * 3.0)
	var own_col: Color = COL_BLUE_ROOF if relic.owner_team == SimTypes.Team.BLUE else (COL_RED_ROOF if relic.owner_team == SimTypes.Team.RED else Color(0.95, 0.78, 0.26))
	draw_circle(p, relic.radius, Color(own_col.r, own_col.g, own_col.b, 0.14 + 0.08 * pulse)); draw_arc(p, relic.radius, 0.0, TAU, 48, Color(own_col.r, own_col.g, own_col.b, 0.55), 3.0)
	draw_circle(p, 52.0, Color(0.36, 0.35, 0.38)); draw_arc(p, 74.0, 0.0, TAU, 36, Color(0.98, 0.84, 0.35, 0.55 + 0.25 * pulse), 2.5)
	for i: int in range(8):
		var ra: float = _anim_time * 0.45 + float(i) * (TAU / 8.0)
		draw_circle(p + Vector2(cos(ra), sin(ra)) * 74.0, 4.5, Color(1.0, 0.90, 0.45, 0.85))
	if relic.capture_progress > 0.005:
		var cap_ratio: float = clampf(relic.capture_progress / EconomyTypes.RELIC_CAPTURE_SEC if relic.capture_progress > 1.0 else relic.capture_progress, 0.0, 1.0)
		var cap_col: Color = COL_BLUE_ROOF if relic.capture_team == SimTypes.Team.BLUE else (COL_RED_ROOF if relic.capture_team == SimTypes.Team.RED else Color(1.0, 0.92, 0.55))
		draw_arc(p, relic.radius - 6.0, -PI * 0.5, -PI * 0.5 + TAU * cap_ratio, 40, cap_col.lightened(0.2), 6.0)
	draw_circle(p + Vector2(5.0, 8.0), 22.0, COL_SHADOW); draw_circle(p + Vector2(0.0, -60.0 - 3.0 * pulse), 7.0, own_col.lightened(0.35))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-14.0, 8.0), p + Vector2(-6.0, -44.0), p + Vector2(0.0, -54.0), p + Vector2(0.0, 10.0)]), Color(1.0, 0.86, 0.34))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0.0, 10.0), p + Vector2(0.0, -54.0), p + Vector2(6.0, -44.0), p + Vector2(14.0, 8.0)]), Color(0.78, 0.58, 0.14))
func _draw_boulder(ob: SimTypes.ObstacleDef) -> void:
	draw_set_transform(ob.center + Vector2(6.0, 10.0), 0.0, Vector2(1.05, 0.72)); draw_circle(Vector2.ZERO, ob.radius, COL_SHADOW); draw_set_transform(ob.center, 0.0, Vector2.ONE)
	var base_pts: PackedVector2Array = PackedVector2Array(); var mid_pts: PackedVector2Array = PackedVector2Array(); var top_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(7):
		var a: float = float(i) * (TAU / 7.0) + float(ob.obstacle_id) * 0.7; var wob: float = ob.radius * (0.86 + 0.14 * sin(float(i * 3 + ob.obstacle_id)))
		base_pts.append(Vector2(cos(a) * wob, sin(a) * wob * 0.82)); mid_pts.append(Vector2(cos(a) * wob * 0.88 - 1.5, sin(a) * wob * 0.70 - 6.0)); top_pts.append(Vector2(cos(a) * wob * 0.66 - 3.5, sin(a) * wob * 0.52 - 12.0))
	draw_colored_polygon(base_pts, COL_CLIFF_DARK); draw_colored_polygon(mid_pts, COL_CLIFF_MID); draw_colored_polygon(top_pts, COL_CLIFF_RIM); draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
func _draw_socket(sock: EconomyTypes.SocketState) -> void:
	var fog_st: int = _get_fog_state(sock.pos)
	if fog_st == 0 and sock.team_owner != viewer_team and (not sock.is_alive() or sock.building_type != EconomyTypes.BuildingType.KEEP):
		return
	var dim: float = 0.62 if (fog_st < 2 and sock.team_owner != viewer_team) else 1.0
	if sock.kind == EconomyTypes.SocketKind.RESOURCE_MINE:
		_draw_resource_patch(sock.pos + (Vector2(0.0, 18.0) if sock.is_alive() else Vector2.ZERO), sock.is_gold_mine, dim)
	if not sock.is_alive():
		if sock.kind != EconomyTypes.SocketKind.RESOURCE_MINE:
			draw_set_transform(sock.pos, 0.0, Vector2.ONE); draw_circle(Vector2.ZERO, 38.0, Color(0.46, 0.47, 0.50, 0.72 * dim)); draw_rect(Rect2(-24.0, -18.0, 48.0, 36.0), Color(0.35, 0.36, 0.40, 0.75 * dim), false, 2.0)
			if sock.team_owner == viewer_team or sock.kind == EconomyTypes.SocketKind.HIGH_OUTPOST:
				var gl: float = 0.55 + 0.30 * sin(_anim_time * 3.2 + float(sock.socket_id))
				draw_arc(Vector2.ZERO, 33.0, 0.0, TAU, 28, Color(0.95, 0.86, 0.42, gl * dim), 2.5)
				draw_line(Vector2(-9.0, 0.0), Vector2(9.0, 0.0), Color(1.0, 0.94, 0.60, gl * dim), 3.0); draw_line(Vector2(0.0, -9.0), Vector2(0.0, 9.0), Color(1.0, 0.94, 0.60, gl * dim), 3.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var roof_col: Color = (COL_BLUE_ROOF if sock.team_owner == SimTypes.Team.BLUE else COL_RED_ROOF).darkened(1.0 - dim)
	var team_econ: EconomyTypes.TeamEconomy = _get_team_econ(sock.team_owner)
	draw_set_transform(sock.pos, 0.0, Vector2.ONE); draw_circle(Vector2(5.0, 12.0), sock.radius * 0.92, COL_SHADOW)
	match sock.building_type:
		EconomyTypes.BuildingType.KEEP:
			_draw_keep(roof_col, team_econ.age if team_econ != null else 1, team_econ)
		EconomyTypes.BuildingType.BARRACKS:
			draw_rect(Rect2(2.0, -6.0, 34.0, 28.0), COL_SAND_FILL.darkened(0.12)); draw_rect(Rect2(-36.0, -26.0, 48.0, 40.0), Color(0.56, 0.55, 0.52).darkened(1.0 - dim))
			draw_colored_polygon(PackedVector2Array([Vector2(-40.0, -24.0), Vector2(-12.0, -48.0), Vector2(16.0, -24.0)]), roof_col); draw_line(Vector2(-20.0, -38.0), Vector2(-4.0, -22.0), Color(0.92, 0.95, 1.0), 3.0); draw_line(Vector2(-4.0, -38.0), Vector2(-20.0, -22.0), Color(0.92, 0.95, 1.0), 3.0)
		EconomyTypes.BuildingType.ARCHERY_RANGE:
			draw_rect(Rect2(-36.0, -26.0, 44.0, 36.0), Color(0.54, 0.37, 0.21).darkened(1.0 - dim)); draw_rect(Rect2(-40.0, -32.0, 50.0, 14.0), roof_col)
			draw_circle(Vector2(22.0, 0.0), 13.0, Color(0.96, 0.96, 0.96)); draw_circle(Vector2(22.0, 0.0), 8.5, COL_BLUE_ROOF); draw_circle(Vector2(22.0, 0.0), 4.0, COL_RED_ROOF)
		EconomyTypes.BuildingType.STABLE:
			draw_rect(Rect2(-34.0, 4.0, 68.0, 20.0), Color(0.45, 0.31, 0.17), false, 3.0); draw_rect(Rect2(-32.0, -26.0, 64.0, 32.0), Color(0.58, 0.34, 0.19).darkened(1.0 - dim))
			draw_colored_polygon(PackedVector2Array([Vector2(-36.0, -24.0), Vector2(0.0, -44.0), Vector2(36.0, -24.0)]), roof_col); draw_arc(Vector2(0.0, -30.0), 7.0, 0.2, PI - 0.2, 12, Color(1.0, 0.85, 0.28), 3.0)
		EconomyTypes.BuildingType.SANCTUM_SIEGE:
			draw_rect(Rect2(-36.0, -20.0, 72.0, 36.0), Color(0.46, 0.47, 0.54).darkened(1.0 - dim)); draw_circle(Vector2(-14.0, -24.0), 19.0, Color(0.24, 0.78, 0.96, 0.85)); draw_arc(Vector2(-14.0, -24.0), 23.0, 0.0, TAU, 20, roof_col.lightened(0.25), 2.5)
			draw_line(Vector2(10.0, 8.0), Vector2(30.0, -38.0), Color(0.55, 0.38, 0.20), 5.0); draw_line(Vector2(30.0, -38.0), Vector2(30.0, -14.0), Color(0.82, 0.82, 0.85), 2.0)
		EconomyTypes.BuildingType.WATCHTOWER:
			draw_colored_polygon(PackedVector2Array([Vector2(-16.0, 14.0), Vector2(-11.0, -48.0), Vector2(11.0, -48.0), Vector2(16.0, 14.0)]), Color(0.60, 0.61, 0.64).darkened(1.0 - dim))
			draw_rect(Rect2(-2.0, -32.0, 4.0, 14.0), COL_CLIFF_DARK); draw_rect(Rect2(-16.0, -54.0, 32.0, 8.0), COL_CLIFF_MID); draw_colored_polygon(PackedVector2Array([Vector2(-18.0, -54.0), Vector2(0.0, -76.0), Vector2(18.0, -54.0)]), roof_col)
		EconomyTypes.BuildingType.MINE_CAMP:
			draw_rect(Rect2(-26.0, -28.0, 52.0, 28.0), Color(0.52, 0.35, 0.19).darkened(1.0 - dim)); draw_colored_polygon(PackedVector2Array([Vector2(-30.0, -26.0), Vector2(0.0, -44.0), Vector2(30.0, -26.0)]), roof_col)
			var wa: float = _anim_time * 2.2; draw_arc(Vector2(24.0, -12.0), 10.0, 0.0, TAU, 16, Color(0.38, 0.25, 0.13), 2.5); draw_line(Vector2(24.0, -12.0) - Vector2(cos(wa), sin(wa)) * 9.0, Vector2(24.0, -12.0) + Vector2(cos(wa), sin(wa)) * 9.0, Color(0.85, 0.72, 0.48), 2.0)
	var bar_w: float = 68.0 if sock.building_type == EconomyTypes.BuildingType.KEEP else 46.0
	var bar_y: float = -88.0 if sock.building_type == EconomyTypes.BuildingType.KEEP else (-82.0 if sock.building_type == EconomyTypes.BuildingType.WATCHTOWER else -54.0)
	draw_rect(Rect2(-bar_w * 0.5 - 1.0, bar_y - 1.0, bar_w + 2.0, 7.0), Color(0.08, 0.09, 0.11, 0.88)); draw_rect(Rect2(-bar_w * 0.5, bar_y, bar_w * clampf(sock.hp / maxf(sock.max_hp, 1.0), 0.0, 1.0), 5.0), roof_col.lightened(0.22)); draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
func _draw_resource_patch(p: Vector2, is_gold: bool, dim: float) -> void:
	draw_set_transform(p, 0.0, Vector2.ONE); draw_circle(Vector2.ZERO, 30.0, (Color(0.27, 0.25, 0.22) if is_gold else Color(0.42, 0.30, 0.17)).darkened(1.0 - dim))
	for i: int in range(6):
		var a: float = float(i) * (TAU / 6.0) + 0.4; var o: Vector2 = Vector2(cos(a), sin(a)) * 15.0
		if is_gold:
			var sp: float = maxf(0.0, sin(_anim_time * 4.5 + float(i) * 1.3))
			draw_circle(o, 7.5, Color(0.98, 0.79, 0.16).darkened(1.0 - dim)); draw_circle(o + Vector2(-2.0, -2.0), 3.2 * sp, Color(1.0, 0.98, 0.78, sp * dim))
		else:
			draw_line(o + Vector2(0.0, 6.0), o + Vector2(sin(_anim_time * 2.6 + float(i)) * 3.0, -10.0), Color(0.94, 0.79, 0.24).darkened(1.0 - dim), 4.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
func _draw_keep(roof_col: Color, age: int, team_econ: EconomyTypes.TeamEconomy) -> void:
	var wall_col: Color = Color(0.55, 0.48, 0.39) if age == 1 else (Color(0.66, 0.67, 0.70) if age == 2 else Color(0.86, 0.85, 0.80))
	if age >= 3:
		draw_arc(Vector2.ZERO, 60.0, 0.0, TAU, 36, Color(1.0, 0.86, 0.32, 0.55), 3.0)
	draw_rect(Rect2(-42.0, -32.0, 84.0, 50.0), wall_col); draw_rect(Rect2(-11.0, -6.0, 22.0, 24.0), Color(0.22, 0.18, 0.15)); draw_colored_polygon(PackedVector2Array([Vector2(-36.0, -32.0), Vector2(0.0, -64.0 if age < 3 else -78.0), Vector2(36.0, -32.0)]), roof_col)
	if age >= 2:
		for sx: float in [-38.0, 38.0]:
			draw_rect(Rect2(sx - 11.0, -46.0, 22.0, 62.0), wall_col.lightened(0.06)); draw_colored_polygon(PackedVector2Array([Vector2(sx - 14.0, -46.0), Vector2(sx, -68.0), Vector2(sx + 14.0, -46.0)]), roof_col.lightened(0.10))
	if age >= 3:
		draw_line(Vector2(-36.0, -32.0), Vector2(0.0, -78.0), Color(1.0, 0.86, 0.28), 3.5); draw_line(Vector2(36.0, -32.0), Vector2(0.0, -78.0), Color(1.0, 0.86, 0.28), 3.5); draw_circle(Vector2(0.0, -22.0), 7.0, Color(1.0, 0.86, 0.28))
	if team_econ != null and team_econ.researching_age > 0:
		draw_arc(Vector2.ZERO, 56.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(1.0 - team_econ.age_timer / maxf(team_econ.age_duration, 1.0), 0.05, 1.0), 32, Color(1.0, 0.90, 0.36), 4.0)
func _draw_skill_zone(econ: EconomyTypes.TeamEconomy, radius: float) -> void:
	draw_set_transform(econ.active_skill_zone_pos, 0.0, Vector2.ONE)
	var alpha: float = clampf(econ.active_skill_zone_timer * 1.5, 0.25, 1.0); var pulse: float = 0.5 + 0.5 * sin(_anim_time * 7.0)
	if econ.commander_id == SimTypes.CommanderId.LYRA:
		draw_circle(Vector2.ZERO, radius, Color(1.0, 0.88, 0.36, (0.16 + 0.08 * pulse) * alpha)); draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(1.0, 0.92, 0.48, 0.85 * alpha), 4.0); draw_arc(Vector2.ZERO, radius * 0.65, _anim_time, _anim_time + PI * 1.4, 28, Color(1.0, 0.98, 0.78, 0.65 * alpha), 2.5)
	elif econ.commander_id == SimTypes.CommanderId.VAELOR:
		draw_circle(Vector2.ZERO, radius, Color(0.98, 0.34, 0.12, (0.15 + 0.08 * pulse) * alpha)); draw_arc(Vector2.ZERO, radius * (0.92 + 0.08 * pulse), 0.0, TAU, 44, Color(1.0, 0.48, 0.14, 0.88 * alpha), 4.5); draw_arc(Vector2.ZERO, radius * 0.55, 0.0, TAU, 32, Color(1.0, 0.78, 0.24, 0.65 * alpha), 2.5)
	else:
		draw_circle(Vector2.ZERO, radius, Color(0.95, 0.22, 0.14, 0.14 * alpha)); draw_arc(Vector2.ZERO, radius, 0.0, TAU, 44, Color(1.0, 0.36, 0.18, 0.90 * alpha), 3.5); draw_arc(Vector2.ZERO, radius * (0.35 + 0.55 * fmod(_anim_time * 1.8, 1.0)), 0.0, TAU, 32, Color(1.0, 0.82, 0.32, 0.75 * alpha), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
