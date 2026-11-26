class_name SimTypes
extends RefCounted

# Hợp đồng hằng số, Enum và Struct dữ liệu thuần mở rộng cho Milestone 2 & 3 (100% Headless-Pure).
# Bản đồ 1v1 đối xứng 2880x1680, lưới 64x38, trần cứng 70 lính/bên (140 toàn map), 8 binh chủng + Dân phu + 3 Tướng.

const MAX_UNITS_PER_TEAM: int = 70
const MAX_TOTAL_UNITS: int = 140
const MAX_PROJECTILES: int = 180
const MAX_SQUADS: int = 40

const GRID_COLS: int = 64
const GRID_ROWS: int = 38
const CELL_SIZE: float = 45.0
const CELL_HEIGHT: float = 1680.0 / 38.0
const MAP_WIDTH: float = 2880.0
const MAP_HEIGHT: float = 1680.0
const MAP_SIZE: Vector2 = Vector2(MAP_WIDTH, MAP_HEIGHT)

const HIGH_GROUND_RANGE_MULT: float = 1.20
const HIGH_GROUND_DMG_MULT: float = 1.15
const UPHILL_MISS_CHANCE: float = 0.25
const BRUSH_REVEAL_DIST: float = 105.0

enum Team {
	BLUE = 0,
	RED = 1,
}

enum UnitRole {
	SHIELD = 0,
	SPEAR = 1,
	ARCHER = 2,
	CAVALRY = 3,
	CROSSBOW = 4,
	MYSTIC = 5,
	HEAVY_CAV = 6,
	SIEGE = 7,
	WORKER = 8,
	HERO = 9,
}

enum CommanderId {
	VAELOR = 0,
	LYRA = 1,
	ALDRIC = 2,
}

enum BotDifficulty {
	EASY = 0,
	NORMAL = 1,
	HARD = 2,
}

enum UnitBehaviorState {
	IDLE = 0,
	MOVING = 1,
	ENGAGING = 2,
	ATTACKING = 3,
	DEAD = 4,
}

enum OrderType {
	NONE = 0,
	MOVE = 1,
	ATTACK_TARGET = 2,
	FORMATION_MOVE = 3,
	ATTACK_BUILDING = 4,
}

class ObstacleDef extends RefCounted:
	var obstacle_id: int = 0
	var center: Vector2 = Vector2.ZERO
	var radius: float = 48.0
	var half_extents: Vector2 = Vector2(48.0, 36.0)

	func _init(p_id: int = 0, p_center: Vector2 = Vector2.ZERO, p_radius: float = 48.0) -> void:
		obstacle_id = p_id; center = p_center; radius = p_radius
		half_extents = Vector2(p_radius, p_radius * 0.8)

class TerrainZone extends RefCounted:
	var zone_id: int = 0
	var is_high_ground: bool = false
	var is_brush: bool = false
	var center: Vector2 = Vector2.ZERO
	var radius: float = 130.0

	func _init(p_id: int = 0, p_center: Vector2 = Vector2.ZERO, p_radius: float = 130.0, p_high: bool = false, p_brush: bool = false) -> void:
		zone_id = p_id; center = p_center; radius = p_radius
		is_high_ground = p_high; is_brush = p_brush

	func contains(pt: Vector2) -> bool:
		return center.distance_squared_to(pt) <= radius * radius

class UnitState extends RefCounted:
	var uid: int = -1
	var squad_id: int = -1
	var slot_index: int = 0
	var team: int = Team.BLUE
	var role: int = UnitRole.SHIELD
	var commander_id: int = CommanderId.VAELOR
	var active: bool = false
	var behavior: int = UnitBehaviorState.IDLE

	var pos: Vector2 = Vector2.ZERO
	var prev_pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var facing: Vector2 = Vector2.RIGHT
	var slot_offset: Vector2 = Vector2.ZERO
	var goal_pos: Vector2 = Vector2.ZERO

	var hp: float = 100.0
	var max_hp: float = 100.0
	var radius: float = 14.0
	var move_speed: float = 84.0
	var attack_range: float = 30.0
	var min_attack_range: float = 0.0
	var attack_damage: float = 12.0
	var attack_interval: float = 1.1
	var attack_cooldown: float = 0.0
	var is_ranged: bool = false
	var aoe_radius: float = 0.0
	var vs_building_mult: float = 1.0

	var target_uid: int = -1
	var target_socket_id: int = -1
	var anim_swing_timer: float = 0.0
	var hit_flash_timer: float = 0.0
	var run_phase: float = 0.0

	var has_charge: bool = false
	var charge_timer: float = 0.0
	var charge_ready: bool = false
	var charge_cooldown: float = 0.0

	var slow_timer: float = 0.0
	var warcry_timer: float = 0.0
	var aegis_timer: float = 0.0
	var stun_timer: float = 0.0
	var heal_cooldown: float = 0.0
	var on_high_ground: bool = false
	var hidden_in_brush: bool = false
	var home_socket_id: int = -1
	var carrying_resource: bool = false

	func reset(p_uid: int) -> void:
		uid = p_uid; squad_id = -1; slot_index = 0; team = Team.BLUE; role = UnitRole.SHIELD
		commander_id = CommanderId.VAELOR; active = false; behavior = UnitBehaviorState.DEAD
		pos = Vector2.ZERO; prev_pos = Vector2.ZERO; vel = Vector2.ZERO; facing = Vector2.RIGHT
		slot_offset = Vector2.ZERO; goal_pos = Vector2.ZERO
		hp = 0.0; max_hp = 100.0; radius = 14.0; move_speed = 84.0
		attack_range = 30.0; min_attack_range = 0.0; attack_damage = 12.0
		attack_interval = 1.1; attack_cooldown = 0.0; is_ranged = false
		aoe_radius = 0.0; vs_building_mult = 1.0; target_uid = -1; target_socket_id = -1
		anim_swing_timer = 0.0; hit_flash_timer = 0.0; run_phase = 0.0
		has_charge = false; charge_timer = 0.0; charge_ready = false; charge_cooldown = 0.0
		slow_timer = 0.0; warcry_timer = 0.0; aegis_timer = 0.0; stun_timer = 0.0; heal_cooldown = 0.0
		on_high_ground = false; hidden_in_brush = false; home_socket_id = -1; carrying_resource = false

class SquadState extends RefCounted:
	var squad_id: int = -1
	var team: int = Team.BLUE
	var role: int = UnitRole.SHIELD
	var active: bool = false
	var unit_uids: PackedInt32Array = PackedInt32Array()
	var center_pos: Vector2 = Vector2.ZERO
	var banner_pos: Vector2 = Vector2.ZERO
	var avg_facing: Vector2 = Vector2.RIGHT
	var order_type: int = OrderType.NONE
	var order_pos: Vector2 = Vector2.ZERO
	var order_facing: Vector2 = Vector2.RIGHT
	var target_enemy_squad_id: int = -1
	var target_socket_id: int = -1
	var alive_count: int = 0
	var initial_count: int = 0
	var total_hp: float = 0.0
	var max_total_hp: float = 1.0

	func is_ranged_squad() -> bool:
		return role == UnitRole.ARCHER or role == UnitRole.CROSSBOW or role == UnitRole.MYSTIC or role == UnitRole.SIEGE

class ProjectileState extends RefCounted:
	var proj_id: int = -1
	var active: bool = false
	var stuck_in_ground: bool = false
	var ground_timer: float = 0.0
	var team: int = Team.BLUE
	var shooter_uid: int = -1
	var shooter_role: int = UnitRole.ARCHER
	var intended_target_uid: int = -1
	var target_socket_id: int = -1
	var start_pos: Vector2 = Vector2.ZERO
	var target_pos: Vector2 = Vector2.ZERO
	var pos: Vector2 = Vector2.ZERO
	var prev_pos: Vector2 = Vector2.ZERO
	var dir_2d: Vector2 = Vector2.RIGHT
	var height_z: float = 0.0
	var arc_peak: float = 68.0
	var flight_elapsed: float = 0.0
	var flight_duration: float = 0.55
	var base_damage: float = 11.0
	var hit_radius: float = 16.0
	var aoe_radius: float = 0.0
	var applies_slow: bool = false
	var shooter_high_ground: bool = false

	func reset(p_id: int) -> void:
		proj_id = p_id; active = false; stuck_in_ground = false; ground_timer = 0.0
		team = Team.BLUE; shooter_uid = -1; shooter_role = UnitRole.ARCHER
		intended_target_uid = -1; target_socket_id = -1
		start_pos = Vector2.ZERO; target_pos = Vector2.ZERO; pos = Vector2.ZERO; prev_pos = Vector2.ZERO
		dir_2d = Vector2.RIGHT; height_z = 0.0; arc_peak = 68.0
		flight_elapsed = 0.0; flight_duration = 0.55; base_damage = 11.0; hit_radius = 16.0
		aoe_radius = 0.0; applies_slow = false; shooter_high_ground = false
