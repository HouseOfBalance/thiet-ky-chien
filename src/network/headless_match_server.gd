class_name HeadlessMatchServer
extends Node

# Dedicated Server 1v1 Server-Authoritative @ 12Hz (83.3ms/tick) dùng TCPServer + WebSocketPeer thuần Godot 4.
const TICK_DT: float = 1.0 / 12.0
const RECONNECT_GRACE_SEC: float = 60.0
const POST_MATCH_CLEANUP_SEC: float = 10.0
@export var auto_listen_on_ready: bool = true
@export var listen_port: int = 9095
class PeerSession extends RefCounted:
	var ws: WebSocketPeer = null
	var room_code: String = ""
	var team: int = -1
class RoomInstance extends RefCounted:
	var room_code: String = ""
	var started: bool = false
	var post_finish_sec: float = -1.0
	var tick: int = 0
	var cmds: PackedInt32Array = PackedInt32Array([SimTypes.CommanderId.VAELOR, SimTypes.CommanderId.LYRA])
	var peers: Array[PeerSession] = []
	var tokens: PackedStringArray = PackedStringArray(["", ""])
	var ack_seq: PackedInt32Array = PackedInt32Array([0, 0])
	var disconnect_sec: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
	var world: SimulationWorld = null
	func _init() -> void:
		peers.resize(2)
var _tcp: TCPServer = null
var _peers: Array[PeerSession] = []
var _rooms: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _tick_accum: float = 0.0
func _ready() -> void:
	_rng.randomize()
	if auto_listen_on_ready:
		var cli_port: int = _parse_cli_port()
		if cli_port > 0: listen_port = cli_port
		var _err: Error = start_server(listen_port)
func _exit_tree() -> void:
	stop_server()
func start_server(port: int = 9095) -> Error:
	stop_server()
	listen_port = port; _tcp = TCPServer.new()
	var err: Error = _tcp.listen(listen_port, "0.0.0.0")
	if err != OK: err = _tcp.listen(listen_port)
	if err != OK:
		_tcp = null; push_error("[HeadlessMatchServer] Listen failed on %d (err=%d)" % [listen_port, err])
	return err
func stop_server() -> void:
	for s: PeerSession in _peers:
		if s != null and s.ws != null and s.ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
			s.ws.close(1000, "Server stopped")
	_peers.clear(); _rooms.clear(); _tick_accum = 0.0
	if _tcp != null:
		if _tcp.is_listening(): _tcp.stop()
		_tcp = null
func is_listening() -> bool:
	return _tcp != null and _tcp.is_listening()
func get_active_room_count() -> int:
	return _rooms.size()
func _process(delta: float) -> void:
	if is_listening():
		_accept_connections(); _poll_peers(); _step_rooms(delta)

func _accept_connections() -> void:
	while _tcp != null and _tcp.is_connection_available():
		var stream: StreamPeerTCP = _tcp.take_connection()
		if stream == null: continue
		var ws: WebSocketPeer = WebSocketPeer.new()
		ws.inbound_buffer_size = 262144; ws.outbound_buffer_size = 262144
		if ws.accept_stream(stream) == OK:
			var s: PeerSession = PeerSession.new()
			s.ws = ws; _peers.append(s)
func _poll_peers() -> void:
	for i: int in range(_peers.size() - 1, -1, -1):
		var s: PeerSession = _peers[i]
		if s == null or s.ws == null:
			_peers.remove_at(i); continue
		s.ws.poll()
		var st: WebSocketPeer.State = s.ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while s.ws.get_available_packet_count() > 0:
				_handle_packet(s, s.ws.get_packet())
		elif st == WebSocketPeer.STATE_CLOSED:
			_on_peer_closed(s); _peers.remove_at(i)
func _on_peer_closed(s: PeerSession) -> void:
	if s.room_code != "" and _rooms.has(s.room_code):
		var room: RoomInstance = _rooms[s.room_code] as RoomInstance
		if room != null and s.team >= 0 and s.team <= 1 and room.peers[s.team] == s:
			room.peers[s.team] = null; room.disconnect_sec[s.team] = 0.0
	s.room_code = ""; s.team = -1

func _handle_packet(s: PeerSession, raw: PackedByteArray) -> void:
	var pkt: Dictionary = NetProtocol.decode_packet(raw)
	if pkt.is_empty(): return
	var b_var: Variant = pkt.get("body", {})
	var body: Dictionary = b_var as Dictionary if b_var is Dictionary else {}
	match int(pkt.get("op", 0)):
		NetProtocol.OP_CREATE_ROOM: _handle_create_room(s, body)
		NetProtocol.OP_JOIN_ROOM: _handle_join_room(s, body)
		NetProtocol.OP_PLAYER_CMD: _handle_player_cmd(s, body)
		NetProtocol.OP_RECONNECT: _handle_reconnect(s, body)
func _handle_create_room(s: PeerSession, body: Dictionary) -> void:
	_on_peer_closed(s)
	var req_code: String = String(body.get("room_code", body.get("code", ""))).strip_edges()
	var code: String = req_code if req_code.length() == 4 else _generate_room_code()
	if _rooms.has(code):
		var ex: RoomInstance = _rooms[code] as RoomInstance
		if ex == null or (ex.peers[0] == null and ex.peers[1] == null) or (ex.world != null and ex.world.economy.match_over):
			_rooms.erase(code)
		else:
			_send_error(s, "Mã phòng %s đang hoạt động" % code); return
	var room: RoomInstance = RoomInstance.new()
	room.room_code = code; room.cmds[0] = clampi(int(body.get("commander_id", body.get("commander", SimTypes.CommanderId.VAELOR))), 0, 2)
	var tok: String = _generate_token()
	room.tokens[0] = tok; room.peers[0] = s; s.room_code = code; s.team = SimTypes.Team.BLUE; _rooms[code] = room
	_send_packet(s, NetProtocol.OP_ROOM_STATUS, {"room_code": code, "team": 0, "assigned_team": 0, "token": tok, "reconnect_token": tok, "waiting": true})
func _handle_join_room(s: PeerSession, body: Dictionary) -> void:
	var code: String = String(body.get("room_code", body.get("code", ""))).strip_edges()
	if code == "" or not _rooms.has(code):
		_send_error(s, "Không tìm thấy phòng %s" % code); return
	var room: RoomInstance = _rooms[code] as RoomInstance
	if room == null or room.started or room.peers[0] == s:
		_send_error(s, "Phòng %s không thể tham gia" % code); return
	_on_peer_closed(s)
	room.cmds[1] = clampi(int(body.get("commander_id", body.get("commander", SimTypes.CommanderId.LYRA))), 0, 2)
	room.tokens[1] = _generate_token(); room.peers[1] = s; room.disconnect_sec[1] = 0.0; room.started = true; room.tick = 0
	room.world = SimulationWorld.new(); room.world.start_full_match(room.cmds[0], room.cmds[1])
	s.room_code = code; s.team = SimTypes.Team.RED
	for t: int in range(2):
		if room.peers[t] != null:
			var tok: String = room.tokens[t]
			_send_packet(room.peers[t], NetProtocol.OP_MATCH_START, {"room_code": code, "team": t, "assigned_team": t, "token": tok, "reconnect_token": tok, "blue_commander": room.cmds[0], "red_commander": room.cmds[1], "waiting": false, "tick": 0})
			_send_raw(room.peers[t], NetProtocol.pack_full_snapshot(room.world, t, room.tick))
func _handle_reconnect(s: PeerSession, body: Dictionary) -> void:
	var code: String = String(body.get("room_code", body.get("code", body.get("match_id", "")))).strip_edges()
	var tok: String = String(body.get("token", body.get("reconnect_token", body.get("player_token", ""))))
	if code == "" or tok == "" or not _rooms.has(code):
		_send_error(s, "Phòng không tồn tại hoặc đã hết hạn"); return
	var room: RoomInstance = _rooms[code] as RoomInstance
	var team: int = 0 if (room != null and tok == room.tokens[0]) else (1 if (room != null and tok == room.tokens[1]) else -1)
	if team < 0 or room.disconnect_sec[team] >= RECONNECT_GRACE_SEC:
		_send_error(s, "Token kết nối lại không hợp lệ hoặc quá 60s"); return
	var old_peer: PeerSession = room.peers[team]
	if old_peer != null and old_peer != s:
		old_peer.room_code = ""; old_peer.team = -1
		if old_peer.ws != null and old_peer.ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
			old_peer.ws.close(1000, "Replaced by reconnect")
	room.peers[team] = s; room.disconnect_sec[team] = 0.0; s.room_code = code; s.team = team
	if room.started and room.world != null:
		_send_raw(s, NetProtocol.pack_full_snapshot(room.world, team, room.tick))
	else:
		_send_packet(s, NetProtocol.OP_ROOM_STATUS, {"room_code": code, "team": team, "assigned_team": team, "token": tok, "reconnect_token": tok, "waiting": true})
func _handle_player_cmd(s: PeerSession, body: Dictionary) -> void:
	if s.room_code == "" or s.team < 0 or s.team > 1 or not _rooms.has(s.room_code): return
	if body.has("team") and int(body.get("team", s.team)) != s.team:
		_send_error(s, "Từ chối lệnh giả mạo phe đối phương"); return
	var room: RoomInstance = _rooms[s.room_code] as RoomInstance
	if room == null or not room.started or room.world == null or room.peers[s.team] != s: return
	var team: int = s.team
	room.ack_seq[team] = maxi(room.ack_seq[team], int(body.get("seq", body.get("cmd_seq", room.ack_seq[team]))))
	var p_var: Variant = body.get("payload", body.get("data", null))
	var p: Dictionary = p_var as Dictionary if p_var is Dictionary else body
	var w: SimulationWorld = room.world; var _ok: bool = false; var _sq: int = 0
	match int(body.get("cmd", body.get("cmd_type", p.get("cmd", p.get("cmd_type", 0))))):
		NetProtocol.CMD_MOVE: w.issue_move_order(team, _read_sids(p), _read_vec2(p, "target_pos", "pos", "world_pos"))
		NetProtocol.CMD_FORMATION: w.issue_formation_order(team, _read_sids(p), _read_vec2(p, "drag_start", "line_start", "start_pos"), _read_vec2(p, "drag_end", "line_end", "end_pos"))
		NetProtocol.CMD_ATTACK_SQUAD: w.issue_attack_squad_order(team, _read_sids(p), _read_int(p, "enemy_squad_id", "target_squad_id", "target_id", -1))
		NetProtocol.CMD_ATTACK_BUILDING: w.issue_attack_building_order(team, _read_sids(p), _read_int(p, "socket_id", "target_socket_id", "target_id", -1))
		NetProtocol.CMD_BUILD: _ok = w.try_build_structure(team, _read_int(p, "socket_id", "sid", "socket", -1), _read_int(p, "building_type", "btype", "building", 0))
		NetProtocol.CMD_TRAIN: _sq = w.try_train_squad(team, _read_int(p, "role", "unit_role", "unit_type", 0))
		NetProtocol.CMD_AGE_UP: _ok = w.try_age_up(team, _read_int(p, "doctrine_id", "doctrine", "age_doctrine", 0))
		NetProtocol.CMD_CAST_SKILL: _ok = w.try_cast_commander_skill(team, _read_vec2(p, "target_pos", "pos", "world_pos"))

func _step_rooms(delta: float) -> void:
	if _rooms.is_empty():
		_tick_accum = 0.0; return
	var stale: Array[String] = []
	for k: Variant in _rooms.keys():
		var code: String = String(k)
		var room: RoomInstance = _rooms[code] as RoomInstance
		if room == null:
			stale.append(code); continue
		for t: int in range(2 if room.started else 1):
			room.disconnect_sec[t] = (room.disconnect_sec[t] + delta) if room.peers[t] == null else 0.0
		if not room.started and room.disconnect_sec[0] >= RECONNECT_GRACE_SEC:
			stale.append(code)
		elif room.started and room.world != null:
			if not room.world.economy.match_over:
				for t: int in range(2):
					if room.disconnect_sec[t] >= RECONNECT_GRACE_SEC:
						room.world.economy.match_over = true; room.world.economy.winner_team = 1 - t; room.world.economy.win_reason = "Đối thủ mất kết nối quá 60 giây"
			elif room.post_finish_sec >= 0.0:
				room.post_finish_sec += delta
			if room.post_finish_sec >= POST_MATCH_CLEANUP_SEC or (room.disconnect_sec[0] >= RECONNECT_GRACE_SEC and room.disconnect_sec[1] >= RECONNECT_GRACE_SEC):
				stale.append(code)
	for c: String in stale: _rooms.erase(c)
	_tick_accum = minf(_tick_accum + delta, TICK_DT * 4.0)
	while _tick_accum >= TICK_DT:
		_tick_accum -= TICK_DT
		for k: Variant in _rooms.keys():
			var room: RoomInstance = _rooms[String(k)] as RoomInstance
			if room == null or not room.started or room.world == null or room.post_finish_sec >= 0.0: continue
			room.world.step(TICK_DT); room.tick += 1
			for t: int in range(2):
				if room.peers[t] != null:
					_send_raw(room.peers[t], NetProtocol.pack_world_delta_for_team(room.world, t, room.tick, room.ack_seq[t]))
			if room.world.economy.match_over:
				room.post_finish_sec = 0.0

func _send_packet(peer: PeerSession, op: int, body: Dictionary) -> void:
	_send_raw(peer, NetProtocol.encode_packet(op, body))
func _send_error(peer: PeerSession, msg: String) -> void:
	_send_packet(peer, NetProtocol.OP_ERROR, {"reason": msg, "msg": msg, "message": msg, "error": msg})
func _send_raw(peer: PeerSession, bytes: PackedByteArray) -> void:
	if peer != null and peer.ws != null and peer.ws.get_ready_state() == WebSocketPeer.STATE_OPEN and not bytes.is_empty():
		var _err: Error = peer.ws.send(bytes, WebSocketPeer.WRITE_MODE_BINARY)
func _generate_room_code() -> String:
	for _i: int in range(32):
		var c: String = "%04d" % _rng.randi_range(1000, 9999)
		if not _rooms.has(c): return c
	return "%04d" % _rng.randi_range(1000, 9999)
func _generate_token() -> String:
	return "%08x%08x" % [_rng.randi(), _rng.randi()]
func _parse_cli_port() -> int:
	var args: PackedStringArray = OS.get_cmdline_args(); args.append_array(OS.get_cmdline_user_args())
	for i: int in range(args.size()):
		var p: int = args[i].substr(7).to_int() if args[i].begins_with("--port=") else (args[i + 1].to_int() if (args[i] == "--port" and i + 1 < args.size()) else -1)
		if p > 0 and p <= 65535: return p
	return -1
func _read_sids(d: Dictionary) -> PackedInt32Array:
	var v: Variant = d.get("squad_ids", d.get("squads", d.get("ids", null)))
	if v is PackedInt32Array: return v as PackedInt32Array
	var out: PackedInt32Array = PackedInt32Array()
	if v is Array:
		for item: Variant in (v as Array): out.append(int(item))
	return out
func _read_int(d: Dictionary, k1: String, k2: String, k3: String, fallback: int) -> int:
	if d.has(k1): return int(d[k1])
	return int(d[k2]) if d.has(k2) else (int(d[k3]) if d.has(k3) else fallback)
func _read_vec2(d: Dictionary, k1: String, k2: String, k3: String) -> Vector2:
	for k: String in [k1, k2, k3]:
		if k != "" and d.has(k):
			var v: Variant = d[k]
			if v is Vector2: return v as Vector2
			if v is Vector2i: return Vector2(v as Vector2i)
	if d.has("target_x") and d.has("target_y"): return Vector2(float(d["target_x"]), float(d["target_y"]))
	return Vector2(float(d["x"]), float(d["y"])) if (d.has("x") and d.has("y")) else Vector2.ZERO
