class_name OnlineMatchClient
extends Node

# Lớp khách WebSocket Online 1v1: đệm nội suy 60 FPS (~95-100ms) & tự động kết nối lại khi rớt mạng.

signal room_waiting(room_code: String, team: int)
signal match_started(team: int)
signal connection_lost_retrying()
signal reconnected_synced(server_tick: int)
signal network_error(reason: String)

const INTERP_WINDOW_SEC: float = 0.095
const RECONNECT_INTERVAL_SEC: float = 1.0
const CONNECT_TIMEOUT_SEC: float = 3.5
const INBOUND_BUF_BYTES: int = 262144
const OUTBOUND_BUF_BYTES: int = 65536

var assigned_team: int = SimTypes.Team.BLUE
var reconnect_token: String = ""
var last_server_tick: int = 0
var is_reconnecting: bool = false

var server_url: String = ""
var room_code: String = ""
var create_mode: bool = true
var commander_id: int = SimTypes.CommanderId.VAELOR
var target_world: SimulationWorld = null
var intentionally_closed: bool = false

var _socket: WebSocketPeer = null
var _active_session: bool = false
var _handshake_sent: bool = false
var _has_reconnect_token: bool = false
var _match_started: bool = false
var _awaiting_reconnect_sync: bool = false
var _interp_elapsed: float = 0.0
var _retry_timer: float = 0.0
var _connect_elapsed: float = 0.0
var _cmd_seq: int = 0

func _exit_tree() -> void:
	disconnect_cleanly()

func connect_and_enter_room(url: String, p_room_code: String, p_create: bool, p_commander_id: int, p_world: SimulationWorld) -> Error:
	disconnect_cleanly()
	var raw_url: String = url.strip_edges() if not url.strip_edges().is_empty() else GameSession.server_address.strip_edges()
	if raw_url.is_empty() and not p_create:
		raw_url = LanRoomBeacon.guess_hotspot_gateway_ip()
	server_url = LanRoomBeacon.normalize_ws_url(raw_url)
	room_code = p_room_code.strip_edges() if not p_room_code.strip_edges().is_empty() else GameSession.room_code
	create_mode = p_create; commander_id = p_commander_id; target_world = p_world
	intentionally_closed = false; is_reconnecting = false; _awaiting_reconnect_sync = false
	_match_started = false; _has_reconnect_token = false; reconnect_token = ""
	last_server_tick = 0; _interp_elapsed = 0.0; _retry_timer = 0.0; _cmd_seq = 0
	GameSession.server_address = server_url; GameSession.room_code = room_code; GameSession.create_room = create_mode
	var err: Error = _open_socket()
	_active_session = (err == OK)
	if err != OK:
		network_error.emit("Failed to connect: " + error_string(err))
	return err

func disconnect_cleanly() -> void:
	intentionally_closed = true; _active_session = false; is_reconnecting = false
	_awaiting_reconnect_sync = false; _match_started = false; _handshake_sent = false; _retry_timer = 0.0
	if _socket != null:
		_socket.close(1000, "Client disconnect"); _socket = null

func simulate_network_drop() -> void:
	if intentionally_closed:
		return
	if _socket != null:
		_socket.close(1001, "Simulated network drop"); _socket = null
	_handshake_sent = false
	if _match_started:
		_active_session = true
	_on_unexpected_close()

func get_interp_alpha() -> float:
	return clampf(_interp_elapsed / INTERP_WINDOW_SEC, 0.0, 1.0)

func get_status_text() -> String:
	if intentionally_closed or not _active_session:
		return "Chưa kết nối"
	if is_reconnecting:
		return "Mất mạng — đang tự kết nối lại... (Phòng %s)" % room_code
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		return "Đang kết nối máy chủ..."
	if _match_started:
		return "Online 1v1 — Phòng %s (Tick #%d)" % [room_code, last_server_tick]
	return "Đang chờ đối thủ — Mã phòng: %s" % room_code

func send_cmd(cmd_type: int, payload: Dictionary) -> void:
	if not _is_socket_open():
		return
	_cmd_seq += 1
	var body: Dictionary = payload.duplicate()
	body["cmd_type"] = cmd_type; body["cmd"] = cmd_type; body["seq"] = _cmd_seq; body["payload"] = payload
	_send_packet(NetProtocol.OP_PLAYER_CMD, body)

func send_move(squad_ids: PackedInt32Array, target_pos: Vector2) -> void:
	send_cmd(NetProtocol.CMD_MOVE, {"squad_ids": squad_ids, "target_pos": target_pos, "pos": target_pos})

func send_formation(squad_ids: PackedInt32Array, line_start: Vector2, line_end: Vector2) -> void:
	send_cmd(NetProtocol.CMD_FORMATION, {"squad_ids": squad_ids, "line_start": line_start, "line_end": line_end, "drag_start": line_start, "drag_end": line_end})

func send_attack_squad(squad_ids: PackedInt32Array, enemy_squad_id: int) -> void:
	send_cmd(NetProtocol.CMD_ATTACK_SQUAD, {"squad_ids": squad_ids, "enemy_squad_id": enemy_squad_id, "target_squad_id": enemy_squad_id})

func send_attack_building(squad_ids: PackedInt32Array, socket_id: int) -> void:
	send_cmd(NetProtocol.CMD_ATTACK_BUILDING, {"squad_ids": squad_ids, "socket_id": socket_id, "target_socket_id": socket_id})

func send_build(socket_id: int, building_type: int) -> void:
	send_cmd(NetProtocol.CMD_BUILD, {"socket_id": socket_id, "building_type": building_type})

func send_train(role: int, socket_id: int = -1) -> void:
	send_cmd(NetProtocol.CMD_TRAIN, {"role": role, "unit_role": role, "socket_id": socket_id})

func send_age_up(doctrine_id: int = 0, target_age: int = 0) -> void:
	send_cmd(NetProtocol.CMD_AGE_UP, {"doctrine_id": doctrine_id, "doctrine": doctrine_id, "target_age": target_age})

func send_cast_skill(world_pos: Vector2 = Vector2.ZERO) -> void:
	send_cmd(NetProtocol.CMD_CAST_SKILL, {"world_pos": world_pos, "target_pos": world_pos, "pos": world_pos})

func _process(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	_interp_elapsed += dt
	if not _active_session or intentionally_closed:
		return
	if _socket != null:
		_socket.poll()
		var state: WebSocketPeer.State = _socket.get_ready_state()
		if state == WebSocketPeer.STATE_CONNECTING and is_reconnecting:
			_connect_elapsed += dt
			if _connect_elapsed >= CONNECT_TIMEOUT_SEC:
				_socket.close(); _socket = null; _handshake_sent = false; _retry_timer = RECONNECT_INTERVAL_SEC
		elif state == WebSocketPeer.STATE_OPEN:
			if not _handshake_sent:
				_handshake_sent = true; _send_initial_or_reconnect()
			while _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN and _socket.get_available_packet_count() > 0:
				_handle_raw_packet(_socket.get_packet())
		elif state == WebSocketPeer.STATE_CLOSED:
			_socket = null; _handshake_sent = false; _on_unexpected_close()
	elif is_reconnecting and _match_started:
		_retry_timer -= dt
		if _retry_timer <= 0.0:
			_retry_timer = RECONNECT_INTERVAL_SEC
			var _err: Error = _open_socket()

func _open_socket() -> Error:
	if _socket != null:
		_socket.close(); _socket = null
	var ws: WebSocketPeer = WebSocketPeer.new()
	ws.inbound_buffer_size = INBOUND_BUF_BYTES
	ws.outbound_buffer_size = OUTBOUND_BUF_BYTES
	_handshake_sent = false; _connect_elapsed = 0.0
	var err: Error = ws.connect_to_url(server_url)
	if err == OK:
		_socket = ws
	return err

func _is_socket_open() -> bool:
	return _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN

func _send_packet(op: int, body: Dictionary) -> void:
	if _is_socket_open():
		var _err: Error = _socket.put_packet(NetProtocol.encode_packet(op, body))

func _send_initial_or_reconnect() -> void:
	if (_has_reconnect_token or not reconnect_token.is_empty()) and _match_started:
		_has_reconnect_token = true; _awaiting_reconnect_sync = true
		_send_packet(NetProtocol.OP_RECONNECT, {"room_code": room_code, "token": reconnect_token, "reconnect_token": reconnect_token, "last_tick": last_server_tick})
	else:
		var join_op: int = NetProtocol.OP_CREATE_ROOM if create_mode else NetProtocol.OP_JOIN_ROOM
		_send_packet(join_op, {"room_code": room_code, "commander_id": commander_id})

func _on_unexpected_close() -> void:
	if intentionally_closed:
		return
	if _match_started:
		var first_drop: bool = not is_reconnecting
		is_reconnecting = true; _awaiting_reconnect_sync = true; _retry_timer = RECONNECT_INTERVAL_SEC
		if first_drop:
			connection_lost_retrying.emit()
	else:
		_active_session = false; network_error.emit("Disconnected from server")

func _handle_raw_packet(raw: PackedByteArray) -> void:
	var pkt: Dictionary = NetProtocol.decode_packet(raw)
	if pkt.is_empty():
		return
	var op: int = int(pkt.get("op", -1))
	var raw_body: Variant = pkt.get("body", {})
	var body: Dictionary = (raw_body as Dictionary) if (raw_body is Dictionary) else {}
	if op == NetProtocol.OP_ROOM_STATUS:
		_apply_identity(body); room_waiting.emit(room_code, assigned_team)
	elif op == NetProtocol.OP_MATCH_START:
		_match_started = true; _apply_identity(body)
		if body.has("tick"):
			last_server_tick = int(body["tick"])
		if target_world != null and (body.get("snapshot", null) is Dictionary):
			NetProtocol.apply_snapshot_to_client_world(target_world, assigned_team, body["snapshot"] as Dictionary, true)
		match_started.emit(assigned_team)
	elif op == NetProtocol.OP_WORLD_DELTA or op == NetProtocol.OP_FULL_SNAPSHOT:
		var is_full: bool = (op == NetProtocol.OP_FULL_SNAPSHOT)
		if target_world != null:
			NetProtocol.apply_snapshot_to_client_world(target_world, assigned_team, body, is_full)
		_interp_elapsed = 0.0
		if body.has("tick"):
			last_server_tick = int(body["tick"])
		elif body.has("server_tick"):
			last_server_tick = int(body["server_tick"])
		if is_full and (is_reconnecting or _awaiting_reconnect_sync):
			is_reconnecting = false; _awaiting_reconnect_sync = false
			reconnected_synced.emit(last_server_tick)
	elif op == NetProtocol.OP_ERROR:
		var msg: String = str(body.get("reason", body.get("msg", body.get("message", body.get("error", "Network error")))))
		if is_reconnecting:
			is_reconnecting = false; _awaiting_reconnect_sync = false; _active_session = false
		network_error.emit(msg)

func _apply_identity(body: Dictionary) -> void:
	if body.has("room_code") and not str(body["room_code"]).strip_edges().is_empty():
		room_code = str(body["room_code"]).strip_edges(); GameSession.room_code = room_code
	if body.has("team") or body.has("assigned_team"):
		assigned_team = int(body.get("team", body.get("assigned_team", assigned_team))); GameSession.assigned_team = assigned_team
	var tok: String = str(body.get("token", body.get("reconnect_token", ""))).strip_edges()
	if not tok.is_empty():
		reconnect_token = tok; _has_reconnect_token = true; GameSession.reconnect_token = tok
