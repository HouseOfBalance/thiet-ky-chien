class_name MapLayout1v1
extends RefCounted

# Bố cục bản đồ 1v1 đối xứng tâm 180 độ (2880x1680, tâm 1440x840) — 100% Headless-Pure.
# Gồm: 2 Nhà Chính, 12 Ô Xây Căn Cứ (6/bên), 4 Ô Mỏ Tài Nguyên, 2 Ô Cao Điểm,
# 2 Vùng Đồi Cao, 4 Bụi Cỏ Phục Kích, 4 Mỏm Đá Chắn Chiến Thuật và 1 Thánh Tích Trung Tâm.

const MAP_CENTER: Vector2 = Vector2(1440.0, 840.0)
const BLUE_KEEP_POS: Vector2 = Vector2(260.0, 840.0)
const RED_KEEP_POS: Vector2 = Vector2(2620.0, 840.0)

const BLUE_KEEP_SOCKET_ID: int = 0
const RED_KEEP_SOCKET_ID: int = 1
const BLUE_STARTER_MINE_ID: int = 14
const RED_STARTER_MINE_ID: int = 15

const KEEP_RADIUS: float = 64.0
const BASE_SOCKET_RADIUS: float = 44.0
const MINE_SOCKET_RADIUS: float = 46.0
const OUTPOST_SOCKET_RADIUS: float = 44.0
const HIGH_GROUND_RADIUS: float = 165.0
const BRUSH_RADIUS: float = 105.0
const RELIC_RADIUS: float = 110.0
const RALLY_FORWARD_DIST: float = 104.0
const MAP_EDGE_MARGIN: float = 96.0


static func mirror_pos(pos: Vector2) -> Vector2:
	return Vector2(SimTypes.MAP_WIDTH - pos.x, SimTypes.MAP_HEIGHT - pos.y)


static func create_sockets() -> Array[EconomyTypes.SocketState]:
	var sockets: Array[EconomyTypes.SocketState] = []
	var keep_hp: float = EconomyTypes.get_building_max_hp(EconomyTypes.BuildingType.KEEP)
	var base_hp: float = EconomyTypes.get_building_max_hp(EconomyTypes.BuildingType.BARRACKS)
	var mine_hp: float = EconomyTypes.get_building_max_hp(EconomyTypes.BuildingType.MINE_CAMP)
	var tower_hp: float = EconomyTypes.get_building_max_hp(EconomyTypes.BuildingType.WATCHTOWER)

	# Sockets 0..1: Nhà Chính (KEEP_MAIN) cho Đội Xanh (0) và Đội Đỏ (1)
	sockets.append(_make_socket(
		BLUE_KEEP_SOCKET_ID, EconomyTypes.SocketKind.KEEP_MAIN,
		SimTypes.Team.BLUE, EconomyTypes.BuildingType.KEEP,
		BLUE_KEEP_POS, KEEP_RADIUS, keep_hp, keep_hp
	))
	sockets.append(_make_socket(
		RED_KEEP_SOCKET_ID, EconomyTypes.SocketKind.KEEP_MAIN,
		SimTypes.Team.RED, EconomyTypes.BuildingType.KEEP,
		mirror_pos(BLUE_KEEP_POS), KEEP_RADIUS, keep_hp, keep_hp
	))

	# Sockets 2..7: 6 Ô xây dựng căn cứ Đội Xanh
	var blue_base_positions: Array[Vector2] = [
		Vector2(450.0, 560.0),
		Vector2(450.0, 1120.0),
		Vector2(580.0, 400.0),
		Vector2(580.0, 1280.0),
		Vector2(650.0, 680.0),
		Vector2(650.0, 1000.0),
	]
	for i: int in range(blue_base_positions.size()):
		sockets.append(_make_socket(
			2 + i, EconomyTypes.SocketKind.BASE_BUILD,
			SimTypes.Team.BLUE, EconomyTypes.BuildingType.NONE,
			blue_base_positions[i], BASE_SOCKET_RADIUS, 0.0, base_hp
		))

	# Sockets 8..13: 6 Ô xây dựng căn cứ Đội Đỏ (đối xứng tâm 180 độ)
	for i: int in range(blue_base_positions.size()):
		sockets.append(_make_socket(
			8 + i, EconomyTypes.SocketKind.BASE_BUILD,
			SimTypes.Team.RED, EconomyTypes.BuildingType.NONE,
			mirror_pos(blue_base_positions[i]), BASE_SOCKET_RADIUS, 0.0, base_hp
		))

	# Sockets 14..17: 4 Ô Mỏ Tài Nguyên (2 Trại Lương khởi đầu xây sẵn + 2 Mỏ Vàng tranh chấp)
	var blue_rations_pos: Vector2 = Vector2(420.0, 300.0)
	var sw_gold_pos: Vector2 = Vector2(980.0, 1340.0)
	sockets.append(_make_socket(
		BLUE_STARTER_MINE_ID, EconomyTypes.SocketKind.RESOURCE_MINE,
		SimTypes.Team.BLUE, EconomyTypes.BuildingType.MINE_CAMP,
		blue_rations_pos, MINE_SOCKET_RADIUS, mine_hp, mine_hp, false, false
	))
	sockets.append(_make_socket(
		RED_STARTER_MINE_ID, EconomyTypes.SocketKind.RESOURCE_MINE,
		SimTypes.Team.RED, EconomyTypes.BuildingType.MINE_CAMP,
		mirror_pos(blue_rations_pos), MINE_SOCKET_RADIUS, mine_hp, mine_hp, false, false
	))
	sockets.append(_make_socket(
		16, EconomyTypes.SocketKind.RESOURCE_MINE,
		-1, EconomyTypes.BuildingType.NONE,
		sw_gold_pos, MINE_SOCKET_RADIUS, 0.0, mine_hp, true, false
	))
	sockets.append(_make_socket(
		17, EconomyTypes.SocketKind.RESOURCE_MINE,
		-1, EconomyTypes.BuildingType.NONE,
		mirror_pos(sw_gold_pos), MINE_SOCKET_RADIUS, 0.0, mine_hp, true, false
	))

	# Sockets 18..19: 2 Ô Cao Điểm trung lập trên Đồi Cao
	var nw_hill_pos: Vector2 = Vector2(1140.0, 520.0)
	sockets.append(_make_socket(
		18, EconomyTypes.SocketKind.HIGH_OUTPOST,
		-1, EconomyTypes.BuildingType.NONE,
		nw_hill_pos, OUTPOST_SOCKET_RADIUS, 0.0, tower_hp, false, true
	))
	sockets.append(_make_socket(
		19, EconomyTypes.SocketKind.HIGH_OUTPOST,
		-1, EconomyTypes.BuildingType.NONE,
		mirror_pos(nw_hill_pos), OUTPOST_SOCKET_RADIUS, 0.0, tower_hp, false, true
	))

	return sockets


static func create_terrain_zones() -> Array[SimTypes.TerrainZone]:
	var zones: Array[SimTypes.TerrainZone] = []
	var nw_hill: Vector2 = Vector2(1140.0, 520.0)
	var west_brush: Vector2 = Vector2(980.0, 840.0)
	var north_brush: Vector2 = Vector2(1440.0, 440.0)

	zones.append(SimTypes.TerrainZone.new(0, nw_hill, HIGH_GROUND_RADIUS, true, false))
	zones.append(SimTypes.TerrainZone.new(1, mirror_pos(nw_hill), HIGH_GROUND_RADIUS, true, false))
	zones.append(SimTypes.TerrainZone.new(2, west_brush, BRUSH_RADIUS, false, true))
	zones.append(SimTypes.TerrainZone.new(3, mirror_pos(west_brush), BRUSH_RADIUS, false, true))
	zones.append(SimTypes.TerrainZone.new(4, north_brush, BRUSH_RADIUS, false, true))
	zones.append(SimTypes.TerrainZone.new(5, mirror_pos(north_brush), BRUSH_RADIUS, false, true))
	return zones


static func create_obstacles() -> Array[SimTypes.ObstacleDef]:
	var obstacles: Array[SimTypes.ObstacleDef] = []
	var nw_rock: Vector2 = Vector2(1240.0, 690.0)
	var sw_rock: Vector2 = Vector2(1240.0, 1060.0)

	obstacles.append(SimTypes.ObstacleDef.new(0, nw_rock, 46.0))
	obstacles.append(SimTypes.ObstacleDef.new(1, mirror_pos(nw_rock), 46.0))
	obstacles.append(SimTypes.ObstacleDef.new(2, sw_rock, 44.0))
	obstacles.append(SimTypes.ObstacleDef.new(3, mirror_pos(sw_rock), 44.0))
	return obstacles


static func create_relic() -> EconomyTypes.RelicPoint:
	var relic: EconomyTypes.RelicPoint = EconomyTypes.RelicPoint.new()
	relic.pos = MAP_CENTER
	relic.radius = RELIC_RADIUS
	relic.owner_team = -1
	relic.capture_team = -1
	relic.capture_progress = 0.0
	relic.hold_time_blue = 0.0
	relic.hold_time_red = 0.0
	return relic


static func is_pos_high_ground(pos: Vector2, zones: Array[SimTypes.TerrainZone]) -> bool:
	for i: int in range(zones.size()):
		var z: SimTypes.TerrainZone = zones[i]
		if z.is_high_ground and z.contains(pos):
			return true
	return false


static func is_pos_in_brush(pos: Vector2, zones: Array[SimTypes.TerrainZone]) -> bool:
	for i: int in range(zones.size()):
		var z: SimTypes.TerrainZone = zones[i]
		if z.is_brush and z.contains(pos):
			return true
	return false


static func get_keep_pos(team: int) -> Vector2:
	if team == SimTypes.Team.BLUE:
		return BLUE_KEEP_POS
	return RED_KEEP_POS


static func get_rally_pos(team: int, socket_pos: Vector2) -> Vector2:
	var dir_x: float = 1.0 if team == SimTypes.Team.BLUE else -1.0
	var nudge_y: float = clampf((MAP_CENTER.y - socket_pos.y) * 0.2, -32.0, 32.0)
	var raw_pos: Vector2 = Vector2(socket_pos.x + dir_x * RALLY_FORWARD_DIST, socket_pos.y + nudge_y)
	return Vector2(
		clampf(raw_pos.x, MAP_EDGE_MARGIN, SimTypes.MAP_WIDTH - MAP_EDGE_MARGIN),
		clampf(raw_pos.y, MAP_EDGE_MARGIN, SimTypes.MAP_HEIGHT - MAP_EDGE_MARGIN)
	)


static func _make_socket(
	p_id: int,
	p_kind: int,
	p_owner: int,
	p_btype: int,
	p_pos: Vector2,
	p_radius: float,
	p_hp: float,
	p_max_hp: float,
	p_gold_mine: bool = false,
	p_high_ground: bool = false
) -> EconomyTypes.SocketState:
	var s: EconomyTypes.SocketState = EconomyTypes.SocketState.new()
	s.socket_id = p_id
	s.kind = p_kind
	s.team_owner = p_owner
	s.building_type = p_btype
	s.is_gold_mine = p_gold_mine
	s.is_high_ground = p_high_ground
	s.pos = p_pos
	s.radius = p_radius
	s.hp = p_hp
	s.max_hp = p_max_hp
	s.attack_cooldown = 0.0
	var timers: Array[float] = [0.0, 0.0, 0.0]
	s.worker_uids = PackedInt32Array([-1, -1, -1])
	s.worker_respawn_timers = timers
	return s
