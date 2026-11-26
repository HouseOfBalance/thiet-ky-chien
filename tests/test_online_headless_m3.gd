extends SceneTree

# Kiểm thử tích hợp mạng Loopback trực tiếp Milestone 3: Dedicated Server 12Hz, Lọc Sương Mù & Tự Kết Nối Lại.
# Chạy trực tiếp: godot --headless --script res://tests/test_online_headless_m3.gd

const SERVER_PORT: int = 19195
const SERVER_URL: String = "ws://127.0.0.1:19195"
const ROOM_CODE: String = "4829"
const BUILD_SOCKET_ID: int = 2
const TIMEOUT_SEC: float = 12.0
const MOVE_GOAL: Vector2 = Vector2(920.0, 840.0)

enum Phase {
	WAIT_ROOM_WAITING = 0,
	WAIT_MATCH_AND_TICKS = 1,
	WAIT_CMD_REPLICATION = 2,
	WAIT_RECONNECT_SYNC = 3,
	DONE = 4,
}

var server: HeadlessMatchServer = null
var client_blue: OnlineMatchClient = null
var client_red: OnlineMatchClient = null
var finder_beacon: LanRoomBeacon = null
var world_blue: SimulationWorld = null
var world_red: SimulationWorld = null

var _phase: int = Phase.WAIT_ROOM_WAITING
var _elapsed: float = 0.0
var _cleaned_up: bool = false
var _blue_waiting: bool = false
var _blue_started: bool = false
var _red_started: bool = false
var _blue_reconnected: bool = false
var _beacon_discovered: bool = false
var _moved_squad_id: int = -1
var _initial_squad_pos: Vector2 = Vector2.ZERO
var _pre_drop_tick: int = 0

func _initialize() -> void:
	if LanRoomBeacon.normalize_ws_url("192.168.43.1") != "ws://192.168.43.1:9095":
		_fail("LanRoomBeacon.normalize_ws_url failed for bare IP")
		return
	server = LanRoomBeacon.start_embedded_host(root, ROOM_CODE, SERVER_PORT)
	if server == null or not server.is_listening():
		_fail("LanRoomBeacon.start_embedded_host(%d) failed" % SERVER_PORT)
		return
	finder_beacon = LanRoomBeacon.new()
	root.add_child(finder_beacon)
	finder_beacon.room_found.connect(func(_ip: String, port: int, code: String) -> void:
		if port == SERVER_PORT and code == ROOM_CODE:
			_beacon_discovered = true
	)
	finder_beacon.start_client_finder()
	world_blue = SimulationWorld.new()
	world_red = SimulationWorld.new()
	client_blue = OnlineMatchClient.new()
	client_red = OnlineMatchClient.new()
	root.add_child(client_blue)
	root.add_child(client_red)
	client_blue.room_waiting.connect(_on_blue_room_waiting)
	client_blue.match_started.connect(_on_blue_match_started)
	client_red.match_started.connect(_on_red_match_started)
	client_blue.reconnected_synced.connect(_on_blue_reconnected_synced)
	client_blue.network_error.connect(_on_network_error)
	client_red.network_error.connect(_on_network_error)
	var blue_err: Error = client_blue.connect_and_enter_room("127.0.0.1:%d" % SERVER_PORT, ROOM_CODE, true, SimTypes.CommanderId.VAELOR, world_blue)
	if blue_err != OK:
		_fail("client_blue.connect_and_enter_room failed with err=%d" % int(blue_err))

func _process(delta: float) -> bool:
	if _phase == Phase.DONE:
		return false
	_elapsed += clampf(delta, 0.0, 0.25)
	if _elapsed >= TIMEOUT_SEC:
		_fail("Timeout %.1fs at phase=%d waiting=%s started=(%s,%s) ticks=(%d,%d) reconnected=%s" % [
			TIMEOUT_SEC, _phase, str(_blue_waiting), str(_blue_started), str(_red_started),
			client_blue.last_server_tick if client_blue != null else -1,
			client_red.last_server_tick if client_red != null else -1, str(_blue_reconnected),
		])
		return false
	match _phase:
		Phase.WAIT_ROOM_WAITING:
			if _blue_waiting:
				var red_err: Error = client_red.connect_and_enter_room(SERVER_URL, ROOM_CODE, false, SimTypes.CommanderId.LYRA, world_red)
				if red_err != OK:
					_fail("client_red.connect_and_enter_room failed with err=%d" % int(red_err))
					return false
				_phase = Phase.WAIT_MATCH_AND_TICKS
		Phase.WAIT_MATCH_AND_TICKS:
			if _blue_started and _red_started and client_blue.last_server_tick >= 3 and client_red.last_server_tick >= 3:
				if not _verify_fog_filtering():
					return false
				if not _has_alive_building(world_blue, SimTypes.Team.BLUE, EconomyTypes.BuildingType.KEEP, -1):
					_fail("Blue Keep missing in world_blue before commands")
					return false
				_moved_squad_id = _pick_blue_combat_squad(world_blue)
				if _moved_squad_id < 0:
					_fail("No active Blue combat squad found in world_blue")
					return false
				var sq: SimTypes.SquadState = world_blue.get_squad(_moved_squad_id)
				_initial_squad_pos = sq.center_pos if sq != null else Vector2.ZERO
				client_blue.send_cmd(NetProtocol.CMD_BUILD, {"socket_id": BUILD_SOCKET_ID, "building_type": EconomyTypes.BuildingType.BARRACKS})
				client_blue.send_cmd(NetProtocol.CMD_MOVE, {"squad_ids": PackedInt32Array([_moved_squad_id]), "target_pos": MOVE_GOAL})
				_phase = Phase.WAIT_CMD_REPLICATION
		Phase.WAIT_CMD_REPLICATION:
			var barracks_ok: bool = _has_alive_building(world_blue, SimTypes.Team.BLUE, EconomyTypes.BuildingType.BARRACKS, BUILD_SOCKET_ID)
			var sq_now: SimTypes.SquadState = world_blue.get_squad(_moved_squad_id)
			var move_ok: bool = sq_now != null and sq_now.active and sq_now.order_type == SimTypes.OrderType.MOVE and sq_now.center_pos.distance_to(_initial_squad_pos) >= 6.0
			if barracks_ok and move_ok:
				if not _verify_fog_filtering():
					return false
				_pre_drop_tick = client_blue.last_server_tick
				_blue_reconnected = false
				client_blue.simulate_network_drop()
				for s: EconomyTypes.SocketState in _get_sockets(world_blue):
					s.building_type = EconomyTypes.BuildingType.NONE
					s.hp = 0.0
				_phase = Phase.WAIT_RECONNECT_SYNC
		Phase.WAIT_RECONNECT_SYNC:
			if _blue_reconnected and client_blue.last_server_tick > _pre_drop_tick:
				if not _has_alive_building(world_blue, SimTypes.Team.BLUE, EconomyTypes.BuildingType.KEEP, -1):
					_fail("world_blue failed to restore Blue Keep after OP_FULL_SNAPSHOT")
					return false
				if not _has_alive_building(world_blue, SimTypes.Team.BLUE, EconomyTypes.BuildingType.BARRACKS, BUILD_SOCKET_ID):
					_fail("world_blue failed to restore Blue Barracks on socket 2 after OP_FULL_SNAPSHOT")
					return false
				if not _beacon_discovered:
					_fail("LanRoomBeacon client finder did not discover embedded host room")
					return false
				if not _verify_fog_filtering():
					return false
				_phase = Phase.DONE
				_cleanup()
				print("[PASS] test_online_headless_m3 HOTSPOT BEACON + SERVER 12HZ + FOG FILTER + RECONNECT PASSED")
				quit(0)
	return false

func _verify_fog_filtering() -> bool:
	if world_blue.get_team_alive_count(SimTypes.Team.BLUE) <= 0:
		return _fail("world_blue has no active Blue units")
	var red_seen_in_red_world: int = 0
	for ur: SimTypes.UnitState in world_red.units:
		if ur != null and ur.active and ur.team == SimTypes.Team.RED and ur.pos.x >= 1900.0:
			red_seen_in_red_world += 1
	if red_seen_in_red_world <= 0:
		return _fail("Expected Red starter squad near x=2380 to be active in world_red.units")
	for ub: SimTypes.UnitState in world_blue.units:
		if ub != null and ub.active and ub.team == SimTypes.Team.RED and ub.pos.x >= 1400.0:
			return _fail("Fog leak: far-away Red unit uid=%d at pos=%s is active in world_blue.units" % [ub.uid, str(ub.pos)])
	return true

func _pick_blue_combat_squad(world: SimulationWorld) -> int:
	var fallback_id: int = -1
	for sq: SimTypes.SquadState in world.squads:
		if sq != null and sq.active and sq.team == SimTypes.Team.BLUE and sq.alive_count > 0 and sq.role != SimTypes.UnitRole.WORKER:
			if sq.role != SimTypes.UnitRole.HERO:
				return sq.squad_id
			fallback_id = sq.squad_id
	return fallback_id

func _get_sockets(world: SimulationWorld) -> Array[EconomyTypes.SocketState]:
	var out: Array[EconomyTypes.SocketState] = []
	var raw: Variant = world.get(&"sockets")
	if not (raw is Array):
		var ec: Variant = world.get(&"economy")
		if ec is Object:
			raw = (ec as Object).get(&"sockets")
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is EconomyTypes.SocketState:
				out.append(item as EconomyTypes.SocketState)
	return out

func _has_alive_building(world: SimulationWorld, team: int, btype: int, socket_id: int) -> bool:
	for s: EconomyTypes.SocketState in _get_sockets(world):
		if s.team_owner == team and s.building_type == btype and s.hp > 0.0 and (socket_id < 0 or s.socket_id == socket_id):
			return true
	return false

func _on_blue_room_waiting(_code: String, _team: int) -> void:
	_blue_waiting = true

func _on_blue_match_started(_team: int) -> void:
	_blue_started = true

func _on_red_match_started(_team: int) -> void:
	_red_started = true

func _on_blue_reconnected_synced(_tick: int) -> void:
	_blue_reconnected = true

func _on_network_error(reason: String) -> void:
	_fail("Unexpected network_error: " + reason)

func _fail(reason: String) -> bool:
	if _phase != Phase.DONE:
		_phase = Phase.DONE
		print("[FAIL] " + reason)
		_cleanup()
		quit(1)
	return false

func _cleanup() -> void:
	if _cleaned_up:
		return
	_cleaned_up = true
	for c: OnlineMatchClient in [client_blue, client_red]:
		if c != null:
			c.disconnect_cleanly()
			if c.get_parent() != null:
				c.get_parent().remove_child(c)
			c.free()
	client_blue = null
	client_red = null
	if finder_beacon != null:
		finder_beacon.stop_beacon()
		if finder_beacon.get_parent() != null:
			finder_beacon.get_parent().remove_child(finder_beacon)
		finder_beacon.free()
		finder_beacon = null
	if server != null:
		server.stop_server()
		if server.get_parent() != null:
			server.get_parent().remove_child(server)
		server.free()
		server = null
