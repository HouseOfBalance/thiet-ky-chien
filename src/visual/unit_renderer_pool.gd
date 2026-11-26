class_name UnitRendererPool
extends Node2D

# Object Pool 140 khung hình ảnh binh sĩ (Node2D thuần, y-sort, chỉ 2 ShaderMaterial dùng chung).
# Nội suy mượt 60 FPS từ SimulationWorld, không cấp phát hay giải phóng node trong giao tranh.

const POOL_SIZE: int = SimTypes.MAX_TOTAL_UNITS
const DEFAULT_SHADER_PATH: String = "res://src/visual/shaders/palette_swap.gdshader"
const ANIM_CACHE_META: StringName = &"_unit_anim_cache"

const BLUE_PRIMARY: Color = Color(0.18, 0.58, 0.96, 1.0)
const BLUE_SECONDARY: Color = Color(0.08, 0.32, 0.68, 1.0)
const RED_PRIMARY: Color = Color(0.94, 0.24, 0.20, 1.0)
const RED_SECONDARY: Color = Color(0.62, 0.10, 0.12, 1.0)

const HP_BG_COLOR: Color = Color(0.05, 0.07, 0.10, 0.88)
const HP_BLUE_FILL: Color = Color(0.28, 0.80, 1.00, 0.96)
const HP_RED_FILL: Color = Color(0.98, 0.34, 0.28, 0.96)
const HP_BAR_W: float = 22.0
const HP_BAR_H: float = 3.2
const HP_INFANTRY_Y: float = -36.0
const HP_CAVALRY_Y: float = -44.0

var _world: SimulationWorld = null
var _shader: Shader = null
var _blue_material: ShaderMaterial = null
var _red_material: ShaderMaterial = null

var _rigs: Array[Node2D] = []
var _hp_bars: Array[Node2D] = []
var _hp_fills: Array[Polygon2D] = []
var _slot_teams: PackedInt32Array = PackedInt32Array()
var _slot_roles: PackedInt32Array = PackedInt32Array()
var _fallback_defs: Array[UnitDef] = [null, null, null, null]
var _art_cache_warmed: bool = false
var _active_visual_count: int = 0

func _init() -> void:
	y_sort_enabled = true
	_slot_teams.resize(POOL_SIZE)
	_slot_roles.resize(POOL_SIZE)
	_slot_teams.fill(-1)
	_slot_roles.fill(-1)

func _ready() -> void:
	y_sort_enabled = true
	_ensure_initialized(null)

func setup(p_world: SimulationWorld, p_shader: Shader = null) -> void:
	y_sort_enabled = true
	var prev_shader: Shader = _shader
	_ensure_initialized(p_shader)
	if _shader != prev_shader and not _rigs.is_empty():
		_slot_teams.fill(-1)
		_slot_roles.fill(-1)
	_set_world_events(_world, false)
	_world = p_world
	_set_world_events(_world, true)
	if _world != null:
		sync_visuals(1.0, 0.0)
	else:
		_hide_all_rigs()

func sync_visuals(interp_alpha: float, dt: float) -> void:
	if _world == null:
		_active_visual_count = 0
		return
	if _rigs.is_empty():
		_ensure_initialized(null)

	var alpha: float = clampf(interp_alpha, 0.0, 1.0)
	var sim_time: float = _world.sim_time
	var units: Array[SimTypes.UnitState] = _world.units
	var limit: int = mini(POOL_SIZE, units.size())
	var active_count: int = 0

	for i: int in range(limit):
		var unit: SimTypes.UnitState = units[i]
		var rig: Node2D = _rigs[i]
		if unit == null or not unit.active or unit.behavior == SimTypes.UnitBehaviorState.DEAD:
			if rig.visible:
				rig.visible = false
				_hp_bars[i].visible = false
				UnitAnimator.reset_rig_pose(rig)
			continue

		if _slot_teams[i] != unit.team or _slot_roles[i] != unit.role:
			_configure_slot_rig(i, unit.team, unit.role)
		if not rig.visible:
			UnitAnimator.reset_rig_pose(rig)
			rig.visible = true

		rig.position = unit.prev_pos.lerp(unit.pos, alpha)
		UnitAnimator.update_rig(rig, unit, sim_time, dt)
		var hp_bar: Node2D = _hp_bars[i]
		if unit.max_hp > 0.0 and unit.hp < unit.max_hp:
			hp_bar.visible = true
			_hp_fills[i].scale.x = clampf(unit.hp / unit.max_hp, 0.0, 1.0)
		elif hp_bar.visible:
			hp_bar.visible = false
		active_count += 1

	for i: int in range(limit, _rigs.size()):
		if _rigs[i].visible:
			_rigs[i].visible = false
			_hp_bars[i].visible = false
	_active_visual_count = active_count

func get_pool_size() -> int:
	return _rigs.size() if not _rigs.is_empty() else POOL_SIZE

func get_active_visual_count() -> int:
	return _active_visual_count

func get_team_material(team: int) -> ShaderMaterial:
	return _red_material if team == SimTypes.Team.RED else _blue_material

func get_unit_rig(uid: int) -> Node2D:
	return _rigs[uid] if (uid >= 0 and uid < _rigs.size()) else null

func _ensure_initialized(p_shader: Shader) -> void:
	if p_shader != null:
		_shader = p_shader
	elif _shader == null and ResourceLoader.exists(DEFAULT_SHADER_PATH):
		_shader = ResourceLoader.load(DEFAULT_SHADER_PATH) as Shader
	if _blue_material == null:
		_blue_material = ShaderMaterial.new()
	if _red_material == null:
		_red_material = ShaderMaterial.new()
	_apply_team_material(_blue_material, _shader, BLUE_PRIMARY, BLUE_SECONDARY)
	_apply_team_material(_red_material, _shader, RED_PRIMARY, RED_SECONDARY)
	if not _art_cache_warmed:
		ProceduralUnitArt.warm_cache()
		_art_cache_warmed = true
	if _rigs.is_empty():
		_allocate_rigs()

func _apply_team_material(mat: ShaderMaterial, shader_res: Shader, primary: Color, secondary: Color) -> void:
	mat.shader = shader_res
	mat.set_shader_parameter(&"team_primary", primary)
	mat.set_shader_parameter(&"team_secondary", secondary)
	mat.set_shader_parameter(&"hit_flash", 0.0)

func _allocate_rigs() -> void:
	_rigs.resize(POOL_SIZE)
	_hp_bars.resize(POOL_SIZE)
	_hp_fills.resize(POOL_SIZE)
	var hw: float = HP_BAR_W * 0.5
	var hh: float = HP_BAR_H * 0.5
	var bg_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-hw - 1.0, -hh - 1.0), Vector2(hw + 1.0, -hh - 1.0),
		Vector2(hw + 1.0, hh + 1.0), Vector2(-hw - 1.0, hh + 1.0),
	])
	var fill_pts: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -hh), Vector2(HP_BAR_W, -hh), Vector2(HP_BAR_W, hh), Vector2(0.0, hh),
	])
	for i: int in range(POOL_SIZE):
		var rig: Node2D = Node2D.new()
		rig.name = "UnitRig_%03d" % i
		rig.visible = false
		var hp_root: Node2D = Node2D.new()
		hp_root.name = "HpBar"
		hp_root.position = Vector2(0.0, HP_INFANTRY_Y)
		hp_root.z_index = 4
		hp_root.visible = false
		var bg_poly: Polygon2D = Polygon2D.new()
		bg_poly.name = "Bg"
		bg_poly.polygon = bg_pts
		bg_poly.color = HP_BG_COLOR
		hp_root.add_child(bg_poly)
		var fill_poly: Polygon2D = Polygon2D.new()
		fill_poly.name = "Fill"
		fill_poly.position = Vector2(-hw, 0.0)
		fill_poly.polygon = fill_pts
		fill_poly.color = HP_BLUE_FILL
		hp_root.add_child(fill_poly)
		ProceduralUnitArt.configure_unit_rig(rig, SimTypes.UnitRole.SHIELD, null, _blue_material)
		rig.add_child(hp_root)
		add_child(rig)
		_rigs[i] = rig
		_hp_bars[i] = hp_root
		_hp_fills[i] = fill_poly

func _configure_slot_rig(slot_idx: int, team: int, role: int) -> void:
	var rig: Node2D = _rigs[slot_idx]
	var hp_bar: Node2D = _hp_bars[slot_idx]
	var def: UnitDef = _resolve_unit_def(role)
	var mat: ShaderMaterial = get_team_material(team)
	if hp_bar.get_parent() == rig:
		rig.remove_child(hp_bar)
	ProceduralUnitArt.configure_unit_rig(rig, role, def, mat)
	rig.add_child(hp_bar)
	if rig.has_meta(ANIM_CACHE_META):
		rig.remove_meta(ANIM_CACHE_META)
	hp_bar.position = Vector2(0.0, HP_CAVALRY_Y if role == SimTypes.UnitRole.CAVALRY else HP_INFANTRY_Y)
	_hp_fills[slot_idx].color = HP_RED_FILL if team == SimTypes.Team.RED else HP_BLUE_FILL
	_slot_teams[slot_idx] = team
	_slot_roles[slot_idx] = role

func _resolve_unit_def(role: int) -> UnitDef:
	if _world != null and _world.combat != null:
		var world_def: UnitDef = _world.combat.get_unit_def(role)
		if world_def != null:
			return world_def
	var idx: int = clampi(role, 0, 3)
	if _fallback_defs[idx] == null:
		var fb: UnitDef = UnitDef.new()
		fb.role = idx
		_fallback_defs[idx] = fb
	return _fallback_defs[idx]

func _set_world_events(target_world: SimulationWorld, attach: bool) -> void:
	if target_world == null or target_world.events == null:
		return
	var ev: SimEvents = target_world.events
	if attach and not ev.unit_spawned.is_connected(_on_unit_spawned):
		ev.unit_spawned.connect(_on_unit_spawned)
	elif not attach and ev.unit_spawned.is_connected(_on_unit_spawned):
		ev.unit_spawned.disconnect(_on_unit_spawned)
	if attach and not ev.world_reset.is_connected(_hide_all_rigs):
		ev.world_reset.connect(_hide_all_rigs)
	elif not attach and ev.world_reset.is_connected(_hide_all_rigs):
		ev.world_reset.disconnect(_hide_all_rigs)

func _on_unit_spawned(uid: int, _squad_id: int, team: int, role: int, world_pos: Vector2) -> void:
	if uid < 0 or uid >= _rigs.size():
		return
	if _slot_teams[uid] != team or _slot_roles[uid] != role:
		_configure_slot_rig(uid, team, role)
	var rig: Node2D = _rigs[uid]
	UnitAnimator.reset_rig_pose(rig)
	rig.position = world_pos
	if not rig.visible:
		rig.visible = true
		_active_visual_count += 1
	_hp_bars[uid].visible = false

func _hide_all_rigs() -> void:
	for i: int in range(_rigs.size()):
		if _rigs[i].visible:
			_rigs[i].visible = false
			_hp_bars[i].visible = false
			UnitAnimator.reset_rig_pose(_rigs[i])
	_active_visual_count = 0
