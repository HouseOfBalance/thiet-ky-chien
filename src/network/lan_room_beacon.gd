class_name LanRoomBeacon
extends Node

# Tự động phát & dò phòng qua Wi-Fi Hotspot / LAN (UDP Broadcast + Unicast Reply, 0 cấu hình IP).
signal room_found(host_ip: String, port: int, room_code: String)

const BEACON_PORT: int = 9096
const MAGIC_ROOM: String = "TKC_ROOM"
const MAGIC_FIND: String = "TKC_FIND"
const BROADCAST_INTERVAL: float = 0.65

var _udp: PacketPeerUDP = null
var _is_host: bool = false
var _active: bool = false
var _game_port: int = 9095
var _room_code: String = "1024"
var _timer: float = 0.0

func _exit_tree() -> void:
	stop_beacon()

static func is_local_host_url(raw: String) -> bool:
	var s: String = raw.strip_edges().to_lower()
	if s.is_empty() or s == "auto" or s.contains("127.0.0.1") or s.contains("localhost") or s.contains("0.0.0.0"):
		return true
	for my_ip: String in get_lan_ipv4_list():
		if s == my_ip or s.begins_with("ws://" + my_ip + ":") or s == "ws://" + my_ip:
			return true
	return false

static func normalize_ws_url(raw: String, default_port: int = 9095) -> String:
	var s: String = raw.strip_edges()
	if s.is_empty() or s.to_lower() == "auto":
		return "ws://127.0.0.1:%d" % default_port
	if not s.begins_with("ws://") and not s.begins_with("wss://"):
		s = "ws://" + s
	var scheme_end: int = s.find("://") + 3
	var host_part: String = s.substr(scheme_end)
	var slash_idx: int = host_part.find("/")
	var authority: String = host_part.substr(0, slash_idx) if slash_idx >= 0 else host_part
	var path_part: String = host_part.substr(slash_idx) if slash_idx >= 0 else ""
	if not authority.contains(":"):
		authority = "%s:%d" % [authority, default_port]
	return s.substr(0, scheme_end) + authority + path_part

static func get_lan_ipv4_list() -> PackedStringArray:
	var tier1: PackedStringArray = PackedStringArray()
	var tier2: PackedStringArray = PackedStringArray()
	var tier3: PackedStringArray = PackedStringArray()
	for addr: String in IP.get_local_addresses():
		if addr.contains(":") or addr.begins_with("127.") or addr.begins_with("169.254.") or addr == "0.0.0.0":
			continue
		var parts: PackedStringArray = addr.split(".")
		if parts.size() != 4:
			continue
		if addr.begins_with("192.168."):
			if not tier1.has(addr): tier1.append(addr)
		elif addr.begins_with("172."):
			var second: int = parts[1].to_int()
			if second >= 16 and second <= 31 and not tier2.has(addr):
				tier2.append(addr)
		elif not tier3.has(addr):
			tier3.append(addr)
	var out: PackedStringArray = PackedStringArray()
	out.append_array(tier1); out.append_array(tier2); out.append_array(tier3)
	return out

static func get_primary_hotspot_ip() -> String:
	var ips: PackedStringArray = get_lan_ipv4_list()
	return ips[0] if not ips.is_empty() else "192.168.43.1"

static func guess_hotspot_gateway_ip() -> String:
	for ip: String in get_lan_ipv4_list():
		var p: PackedStringArray = ip.split(".")
		if p.size() == 4 and (p[0] == "192" or p[0] == "172"):
			return "%s.%s.%s.1" % [p[0], p[1], p[2]]
	return "192.168.43.1"

static func start_embedded_host(parent: Node, room_code: String, port: int = 9095) -> HeadlessMatchServer:
	var srv: HeadlessMatchServer = HeadlessMatchServer.new()
	srv.name = "EmbeddedHotspotServer"; srv.auto_listen_on_ready = false
	parent.add_child(srv)
	if srv.start_server(port) != OK:
		parent.remove_child(srv); srv.free(); return null
	var beacon: LanRoomBeacon = LanRoomBeacon.new()
	beacon.name = "HostLanBeacon"; srv.add_child(beacon)
	beacon.start_host_beacon(port, room_code)
	return srv

func start_host_beacon(game_port: int, room_code: String) -> void:
	stop_beacon()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(BEACON_PORT) != OK:
		_udp.close(); _udp = null; return
	_is_host = true; _active = true; _game_port = game_port; _room_code = room_code; _timer = 0.0
	_send_host_broadcast()

func start_client_finder() -> void:
	stop_beacon()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(BEACON_PORT) != OK:
		if _udp.bind(0) != OK:
			_udp.close(); _udp = null; return
	_is_host = false; _active = true; _timer = 0.0
	_send_client_probe()

func stop_beacon() -> void:
	_active = false
	if _udp != null:
		_udp.close(); _udp = null

func _process(delta: float) -> void:
	if not _active or _udp == null:
		return
	while _udp != null and _udp.get_available_packet_count() > 0:
		var pkt_str: String = _udp.get_packet().get_string_from_utf8().strip_edges()
		var sender_ip: String = _udp.get_packet_ip()
		var sender_port: int = _udp.get_packet_port()
		if _is_host and pkt_str == MAGIC_FIND and not sender_ip.is_empty() and sender_port > 0:
			_send_to(sender_ip, sender_port, "%s|%d|%s" % [MAGIC_ROOM, _game_port, _room_code])
		elif not _is_host and pkt_str.begins_with(MAGIC_ROOM + "|"):
			var segs: PackedStringArray = pkt_str.split("|")
			if segs.size() >= 3 and not sender_ip.is_empty():
				var clean_ip: String = sender_ip.trim_prefix("::ffff:")
				room_found.emit(clean_ip, clampi(segs[1].to_int(), 1, 65535), segs[2])
	_timer += delta
	if _timer >= BROADCAST_INTERVAL:
		_timer = 0.0
		if _is_host: _send_host_broadcast()
		else: _send_client_probe()

func _send_host_broadcast() -> void:
	var msg: String = "%s|%d|%s" % [MAGIC_ROOM, _game_port, _room_code]
	for bcast: String in _get_broadcast_targets():
		_send_to(bcast, BEACON_PORT, msg)

func _send_client_probe() -> void:
	for bcast: String in _get_broadcast_targets():
		_send_to(bcast, BEACON_PORT, MAGIC_FIND)
	for ip: String in get_lan_ipv4_list():
		var p: PackedStringArray = ip.split(".")
		if p.size() == 4:
			_send_to("%s.%s.%s.1" % [p[0], p[1], p[2]], BEACON_PORT, MAGIC_FIND)
	_send_to("192.168.43.1", BEACON_PORT, MAGIC_FIND)
	_send_to("172.20.10.1", BEACON_PORT, MAGIC_FIND)
	_send_to("127.0.0.1", BEACON_PORT, MAGIC_FIND)

func _get_broadcast_targets() -> PackedStringArray:
	var targets: PackedStringArray = PackedStringArray(["255.255.255.255"])
	for ip: String in get_lan_ipv4_list():
		var p: PackedStringArray = ip.split(".")
		if p.size() == 4:
			var sub_bcast: String = "%s.%s.%s.255" % [p[0], p[1], p[2]]
			if not targets.has(sub_bcast):
				targets.append(sub_bcast)
	return targets

func _send_to(ip: String, port: int, text: String) -> void:
	if _udp != null and _udp.set_dest_address(ip, port) == OK:
		var _err: Error = _udp.put_packet(text.to_utf8_buffer())
