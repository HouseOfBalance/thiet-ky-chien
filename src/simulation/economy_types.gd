class_name EconomyTypes
extends RefCounted

# Hợp đồng dữ liệu Kinh tế, Công trình Ô Định Sẵn, Lên Đời 3 Cấp, Học Thuyết & Huyết Chiến (100% Headless-Pure).

const BLOODLUST_START_SEC: float = 510.0 # Phút 8:30 kích hoạt Huyết Chiến
const MATCH_HARD_LIMIT_SEC: float = 600.0 # Phút 10:00 kết thúc trận đấu
const WORKERS_PER_MINE: int = 3
const WORKER_RESPAWN_SEC: float = 16.0
const RELIC_GOLD_PER_SEC: float = 4.0
const RELIC_CAPTURE_SEC: float = 6.0

enum BuildingType {
	NONE = 0,
	KEEP = 1,
	BARRACKS = 2,
	ARCHERY_RANGE = 3,
	STABLE = 4,
	SANCTUM_SIEGE = 5,
	WATCHTOWER = 6,
	MINE_CAMP = 7,
}

enum SocketKind {
	KEEP_MAIN = 0,
	BASE_BUILD = 1,
	RESOURCE_MINE = 2,
	HIGH_OUTPOST = 3,
}

enum AgeDoctrine {
	NONE = 0,
	AGE2_BRONZE_SHIELD = 1, # +20% giảm tên Bộ binh & Công trình +15% máu
	AGE2_SWIFT_RAIDERS = 2, # +15% tốc chạy Kỵ binh & tặng ngay 70 Vàng
	AGE3_SIEGE_MASTERY = 3, # +20% tầm & sát thương Nỏ Thủ / Máy Bắn Đá
	AGE3_ROYAL_VALOR = 4,   # +20% HP tối đa toàn quân & giảm 25% hồi chiêu Tướng
}

class SocketState extends RefCounted:
	var socket_id: int = 0
	var kind: int = SocketKind.BASE_BUILD
	var team_owner: int = -1
	var building_type: int = BuildingType.NONE
	var is_gold_mine: bool = false
	var is_high_ground: bool = false
	var pos: Vector2 = Vector2.ZERO
	var radius: float = 48.0
	var hp: float = 0.0
	var max_hp: float = 600.0
	var attack_cooldown: float = 0.0
	var worker_uids: PackedInt32Array = PackedInt32Array([-1, -1, -1])
	var worker_respawn_timers: Array[float] = [0.0, 0.0, 0.0]

	func is_alive() -> bool:
		return building_type != BuildingType.NONE and hp > 0.0

class RelicPoint extends RefCounted:
	var pos: Vector2 = Vector2(1440.0, 840.0)
	var radius: float = 110.0
	var owner_team: int = -1
	var capture_team: int = -1
	var capture_progress: float = 0.0
	var hold_time_blue: float = 0.0
	var hold_time_red: float = 0.0

class TeamEconomy extends RefCounted:
	var team: int = SimTypes.Team.BLUE
	var commander_id: int = SimTypes.CommanderId.VAELOR
	var age: int = 1
	var researching_age: int = 0
	var pending_doctrine: int = AgeDoctrine.NONE
	var age_timer: float = 0.0
	var age_duration: float = 18.0
	var doctrine_age2: int = AgeDoctrine.NONE
	var doctrine_age3: int = AgeDoctrine.NONE

	var rations: float = 280.0
	var gold: float = 150.0

	var hero_uid: int = -1
	var hero_respawn_timer: float = 0.0
	var skill_cooldown: float = 0.0
	var skill_max_cooldown: float = 36.0
	var active_skill_zone_pos: Vector2 = Vector2.ZERO
	var active_skill_zone_timer: float = 0.0

	var total_rations_gathered: float = 0.0
	var total_gold_gathered: float = 0.0
	var units_trained: int = 0
	var units_killed: int = 0
	var buildings_destroyed: int = 0

	func reset(p_team: int, p_cmd: int) -> void:
		team = p_team; commander_id = p_cmd
		age = 1; researching_age = 0; pending_doctrine = AgeDoctrine.NONE
		age_timer = 0.0; age_duration = 18.0
		doctrine_age2 = AgeDoctrine.NONE; doctrine_age3 = AgeDoctrine.NONE
		rations = 280.0; gold = 150.0
		hero_uid = -1; hero_respawn_timer = 0.0
		skill_cooldown = 0.0; skill_max_cooldown = 36.0
		active_skill_zone_pos = Vector2.ZERO; active_skill_zone_timer = 0.0
		total_rations_gathered = 0.0; total_gold_gathered = 0.0
		units_trained = 0; units_killed = 0; buildings_destroyed = 0

static func get_building_cost(btype: int) -> Vector2i:
	# Vector2i(rations, gold)
	match btype:
		BuildingType.BARRACKS: return Vector2i(100, 0)
		BuildingType.ARCHERY_RANGE: return Vector2i(110, 20)
		BuildingType.STABLE: return Vector2i(130, 50)
		BuildingType.SANCTUM_SIEGE: return Vector2i(140, 80)
		BuildingType.WATCHTOWER: return Vector2i(95, 35)
		BuildingType.MINE_CAMP: return Vector2i(80, 0)
		_: return Vector2i(100, 0)

static func get_building_max_hp(btype: int) -> float:
	match btype:
		BuildingType.KEEP: return 2800.0
		BuildingType.WATCHTOWER: return 780.0
		BuildingType.MINE_CAMP: return 520.0
		_: return 850.0

static func get_age_up_cost(target_age: int) -> Vector2i:
	if target_age == 2:
		return Vector2i(260, 130)
	return Vector2i(440, 300)
