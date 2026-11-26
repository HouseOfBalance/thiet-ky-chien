class_name UnitDef
extends Resource

# Resource định nghĩa đầy đủ 8 Binh chủng + Dân phu + 3 Vị Tướng & ma trận khắc chế mở rộng (100% Static Typing).

@export_group("Identity & Economy")
@export var unit_key: StringName = &"shield"
@export var display_name: String = "Bộ Binh Khiên"
@export var short_code: String = "KHIÊN"
@export var role: int = SimTypes.UnitRole.SHIELD
@export var required_age: int = 1
@export var cost_rations: int = 100
@export var cost_gold: int = 20
@export var squad_size: int = 8
@export var formation_spacing: float = 30.0

@export_group("Vitals & Mobility")
@export var max_hp: float = 140.0
@export var move_speed: float = 82.0
@export var unit_radius: float = 14.0

@export_group("Combat & Projectile")
@export var attack_damage: float = 13.0
@export var attack_range: float = 32.0
@export var min_attack_range: float = 0.0
@export var attack_interval: float = 1.1
@export var aggro_radius: float = 210.0
@export var is_ranged: bool = false
@export var projectile_speed: float = 400.0
@export var projectile_arc_height: float = 68.0
@export var projectile_hit_radius: float = 16.0
@export var aoe_radius: float = 0.0
@export var heal_per_sec: float = 0.0
@export var applies_slow: bool = false
@export var knockback_distance: float = 0.0
@export var vs_building_mult: float = 1.0

@export_group("Defense & Cavalry Charge")
@export var arrow_damage_reduction: float = 0.0
@export var melee_damage_reduction: float = 0.0
@export var has_charge: bool = false
@export var charge_windup_time: float = 1.4
@export var charge_speed_bonus: float = 1.38
@export var charge_damage_mult: float = 1.80
@export var charge_cooldown_time: float = 5.5

@export_group("Counter Multipliers (8 Core Units)")
@export var vs_shield_mult: float = 1.0
@export var vs_spear_mult: float = 1.0
@export var vs_archer_mult: float = 1.0
@export var vs_cavalry_mult: float = 1.0
@export var vs_crossbow_mult: float = 1.0
@export var vs_mystic_mult: float = 1.0
@export var vs_heavy_cav_mult: float = 1.0
@export var vs_siege_mult: float = 1.0

@export_group("Visual Swap Slot")
@export var sprite_sheet_override: Texture2D = null
@export var sprite_hframes: int = 1
@export var sprite_vframes: int = 1

func get_counter_multiplier(target_role: int) -> float:
	match target_role:
		SimTypes.UnitRole.SHIELD: return vs_shield_mult
		SimTypes.UnitRole.SPEAR: return vs_spear_mult
		SimTypes.UnitRole.ARCHER: return vs_archer_mult
		SimTypes.UnitRole.CAVALRY: return vs_cavalry_mult
		SimTypes.UnitRole.CROSSBOW: return vs_crossbow_mult
		SimTypes.UnitRole.MYSTIC: return vs_mystic_mult
		SimTypes.UnitRole.HEAVY_CAV: return vs_heavy_cav_mult
		SimTypes.UnitRole.SIEGE: return vs_siege_mult
		SimTypes.UnitRole.WORKER: return 1.85 if role == SimTypes.UnitRole.CAVALRY else 1.2
		_: return 1.0

func is_counter_advantage(target_role: int) -> bool:
	return get_counter_multiplier(target_role) >= 1.35
