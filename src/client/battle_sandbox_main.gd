class_name BattleSandboxMain
extends Node2D

# Điều phối tích hợp toàn bộ Milestone 1 Battle Sandbox (<= 250 dòng, 100% Static Typing).

const FIXED_SIM_DT: float = 1.0 / 30.0
const MAX_SUBSTEPS: int = 4

@onready var battlefield_ground: BattlefieldGround = $BattlefieldGround as BattlefieldGround
@onready var unit_renderer_pool: UnitRendererPool = $UnitRendererPool as UnitRendererPool
@onready var projectile_pool: ProjectilePool = $ProjectilePool as ProjectilePool
@onready var vfx_pool: VFXPool = $VFXPool as VFXPool
@onready var order_feedback_vfx: OrderFeedbackVFX = $OrderFeedbackVFX as OrderFeedbackVFX
@onready var floating_damage_pool: FloatingDamagePool = $FloatingDamagePool as FloatingDamagePool
@onready var touch_camera: TouchCamera = $TouchCamera as TouchCamera
@onready var gesture_controller: GestureController = $GestureController as GestureController
@onready var sfx_synthesizer: SFXSynthesizer = $SFXSynthesizer as SFXSynthesizer
@onready var haptics_manager: HapticsJuiceManager = $HapticsJuiceManager as HapticsJuiceManager
@onready var squad_bar_hud: SquadBarHUD = $HUDLayer/SquadBarHUD as SquadBarHUD
@onready var sandbox_debug_hud: SandboxDebugHUD = $HUDLayer/SandboxDebugHUD as SandboxDebugHUD

var world: SimulationWorld
var sandbox_bot: SandboxBot
var _sim_accum: float = 0.0
var _flow_debug_on: bool = false
var _last_flow_goal: Vector2 = Vector2(1280.0, 760.0)
var _spawn_serial: int = 0
var _dust_accum: float = 0.0


func _ready() -> void:
	world = SimulationWorld.new()
	sandbox_bot = SandboxBot.new()
	battlefield_ground.setup()
	world.set_obstacles(battlefield_ground.get_obstacles())
	var palette_shader: Shader = load("res://src/visual/shaders/palette_swap.gdshader") as Shader
	unit_renderer_pool.setup(world, palette_shader)
	projectile_pool.setup(world)
	vfx_pool.setup()
	order_feedback_vfx.setup(world)
	floating_damage_pool.setup()
	touch_camera.setup(SimTypes.MAP_SIZE)
	touch_camera.position = SimTypes.MAP_SIZE * 0.5
	gesture_controller.setup(world, touch_camera, SimTypes.Team.BLUE)
	sfx_synthesizer.setup()
	haptics_manager.setup()
	squad_bar_hud.setup()
	sandbox_debug_hud.setup()
	_bind_signals()
	_spawn_starter_armies()


func _process(delta: float) -> void:
	var clamped_dt: float = minf(delta, 0.1)
	haptics_manager.tick(clamped_dt)
	_sim_accum += clamped_dt * haptics_manager.get_sim_time_scale()
	var steps: int = 0
	while _sim_accum >= FIXED_SIM_DT and steps < MAX_SUBSTEPS:
		sandbox_bot.step(FIXED_SIM_DT, world, SimTypes.Team.RED)
		world.step(FIXED_SIM_DT)
		_sim_accum -= FIXED_SIM_DT
		steps += 1
	if steps == MAX_SUBSTEPS:
		_sim_accum = 0.0

	_emit_gallop_dust(clamped_dt)
	gesture_controller.prune_dead_squads()
	var selected_ids: PackedInt32Array = gesture_controller.get_selected_squads()
	order_feedback_vfx.set_selected_squads(selected_ids)
	order_feedback_vfx.set_order_anchor(gesture_controller.has_order_anchor, gesture_controller.last_order_anchor)

	var alpha: float = clampf(_sim_accum / FIXED_SIM_DT, 0.0, 1.0)
	unit_renderer_pool.sync_visuals(alpha, clamped_dt)
	projectile_pool.sync_projectiles(alpha, clamped_dt)
	vfx_pool.tick_pool(clamped_dt)
	floating_damage_pool.tick_pool(clamped_dt)
	order_feedback_vfx.tick_feedback(clamped_dt)
	if _flow_debug_on:
		battlefield_ground.set_flow_debug(true, world.flow_field, _last_flow_goal)

	squad_bar_hud.sync_hud(world, SimTypes.Team.BLUE, selected_ids)
	sandbox_debug_hud.update_metrics(
		world.get_team_alive_count(SimTypes.Team.BLUE),
		world.get_team_alive_count(SimTypes.Team.RED),
		world.last_step_usec
	)


func _bind_signals() -> void:
	var ev: SimEvents = world.events
	ev.unit_melee_swing.connect(_on_unit_melee_swing)
	ev.unit_ranged_shot.connect(_on_unit_ranged_shot)
	ev.unit_damaged.connect(_on_unit_damaged)
	ev.unit_died.connect(_on_unit_died)
	gesture_controller.selection_changed.connect(_on_selection_changed)
	gesture_controller.move_order_requested.connect(_on_move_order_requested)
	gesture_controller.attack_order_requested.connect(_on_attack_order_requested)
	gesture_controller.formation_preview_updated.connect(_on_formation_preview_updated)
	gesture_controller.formation_order_requested.connect(_on_formation_order_requested)
	squad_bar_hud.squad_card_pressed.connect(_on_squad_card_pressed)
	squad_bar_hud.select_all_pressed.connect(_on_select_all_pressed)
	sandbox_debug_hud.spawn_squad_requested.connect(_on_spawn_squad_requested)
	sandbox_debug_hud.spawn_140_stress_requested.connect(_on_spawn_140_stress_requested)
	sandbox_debug_hud.reset_requested.connect(_on_reset_requested)
	sandbox_debug_hud.flow_debug_toggled.connect(_on_flow_debug_toggled)
	sandbox_debug_hud.bot_toggled.connect(_on_bot_toggled)


func _spawn_starter_armies() -> void:
	_spawn_serial = 0
	var roles: Array[int] = [SimTypes.UnitRole.SHIELD, SimTypes.UnitRole.SPEAR, SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.CAVALRY]
	for i: int in range(roles.size()):
		var y_pos: float = 430.0 + float(i) * 220.0
		var xb: float = 420.0 if roles[i] == SimTypes.UnitRole.ARCHER else 560.0
		var xr: float = 2140.0 if roles[i] == SimTypes.UnitRole.ARCHER else 2000.0
		world.spawn_squad(SimTypes.Team.BLUE, roles[i], Vector2(xb, y_pos), Vector2.RIGHT)
		world.spawn_squad(SimTypes.Team.RED, roles[i], Vector2(xr, y_pos), Vector2.LEFT)
	gesture_controller.select_all_player_squads()


func _on_spawn_140_stress_requested() -> void:
	world.reset_world()
	world.set_obstacles(battlefield_ground.get_obstacles())
	sandbox_bot.reset()
	var roster: Array[int] = [
		SimTypes.UnitRole.SHIELD, SimTypes.UnitRole.SHIELD,
		SimTypes.UnitRole.SPEAR, SimTypes.UnitRole.SPEAR,
		SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.ARCHER,
		SimTypes.UnitRole.CAVALRY, SimTypes.UnitRole.CAVALRY,
	]
	for i: int in range(roster.size()):
		var r: int = roster[i]
		var ly: float = 220.0 + float(i) * 135.0
		world.spawn_squad(SimTypes.Team.BLUE, r, Vector2(360.0 if r == SimTypes.UnitRole.ARCHER else 540.0, ly), Vector2.RIGHT)
		world.spawn_squad(SimTypes.Team.RED, r, Vector2(2200.0 if r == SimTypes.UnitRole.ARCHER else 2020.0, ly), Vector2.LEFT)
	gesture_controller.select_all_player_squads()
	world.issue_formation_order(SimTypes.Team.BLUE, gesture_controller.get_selected_squads(), Vector2(1180.0, 320.0), Vector2(1180.0, 1200.0))
	_last_flow_goal = Vector2(1180.0, 760.0)


func _on_spawn_squad_requested(team: int, role: int) -> void:
	var idx: int = _spawn_serial % 7
	_spawn_serial += 1
	var pos_y: float = 280.0 + float(idx) * 160.0
	var pos_x: float = (440.0 + float(_spawn_serial % 3) * 70.0) if team == SimTypes.Team.BLUE else (2120.0 - float(_spawn_serial % 3) * 70.0)
	var sq_id: int = world.spawn_squad(team, role, Vector2(pos_x, pos_y), Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT)
	if sq_id >= 0:
		sfx_synthesizer.play_order_confirm(false)


func _on_reset_requested() -> void:
	world.reset_world()
	world.set_obstacles(battlefield_ground.get_obstacles())
	sandbox_bot.reset()
	gesture_controller.clear_selection()
	_spawn_starter_armies()


func _on_flow_debug_toggled(enabled: bool) -> void:
	_flow_debug_on = enabled
	var _s: Vector2 = world.flow_field.sample_flow_for_squad(0, _last_flow_goal, Vector2(640.0, 760.0))
	battlefield_ground.set_flow_debug(enabled, world.flow_field, _last_flow_goal)


func _on_bot_toggled(enabled: bool) -> void:
	sandbox_bot.enabled = enabled


func _on_selection_changed(selected_ids: PackedInt32Array) -> void:
	order_feedback_vfx.set_selected_squads(selected_ids)
	if not selected_ids.is_empty():
		sfx_synthesizer.play_order_confirm(false)


func _on_squad_card_pressed(squad_id: int) -> void:
	gesture_controller.select_single_squad(squad_id)


func _on_select_all_pressed() -> void:
	gesture_controller.select_all_player_squads()


func _on_move_order_requested(squad_ids: PackedInt32Array, world_pos: Vector2) -> void:
	_last_flow_goal = world_pos
	world.issue_move_order(SimTypes.Team.BLUE, squad_ids, world_pos)
	order_feedback_vfx.spawn_order_ripple(world_pos, false)
	sfx_synthesizer.play_order_confirm(false)
	haptics_manager.on_order_issued(false)


func _on_attack_order_requested(squad_ids: PackedInt32Array, enemy_squad_id: int, target_pos: Vector2) -> void:
	_last_flow_goal = target_pos
	world.issue_attack_squad_order(SimTypes.Team.BLUE, squad_ids, enemy_squad_id)
	order_feedback_vfx.spawn_order_ripple(target_pos, true)
	sfx_synthesizer.play_order_confirm(true)
	haptics_manager.on_order_issued(true)


func _on_formation_preview_updated(active: bool, line_start: Vector2, line_end: Vector2, squad_count: int) -> void:
	order_feedback_vfx.set_formation_preview(active, line_start, line_end, squad_count)


func _on_formation_order_requested(squad_ids: PackedInt32Array, line_start: Vector2, line_end: Vector2) -> void:
	var mid: Vector2 = (line_start + line_end) * 0.5
	_last_flow_goal = mid
	world.issue_formation_order(SimTypes.Team.BLUE, squad_ids, line_start, line_end)
	order_feedback_vfx.spawn_order_ripple(mid, false)
	sfx_synthesizer.play_order_confirm(false)
	haptics_manager.on_order_issued(false)


func _on_unit_melee_swing(_a_uid: int, _t_uid: int, team: int, _role: int, a_pos: Vector2, t_pos: Vector2, is_charge: bool) -> void:
	vfx_pool.play_slash((a_pos + t_pos) * 0.5, (t_pos - a_pos).normalized(), team, is_charge)
	if is_charge:
		sfx_synthesizer.play_hoof_charge()
		touch_camera.add_trauma(0.34)
		haptics_manager.on_cavalry_charge_hit()
	else:
		sfx_synthesizer.play_sword_shield_hit(false)


func _on_unit_ranged_shot(_s_uid: int, _p_id: int, _team: int, _s_pos: Vector2, _t_pos: Vector2) -> void:
	sfx_synthesizer.play_bow_release()


func _on_unit_damaged(_v_uid: int, _v_team: int, _v_role: int, _a_role: int, pos: Vector2, amount: float, is_counter: bool, shield_blocked: bool, is_charge_hit: bool) -> void:
	floating_damage_pool.spawn_damage(pos + Vector2(0.0, -22.0), amount, is_counter, shield_blocked, is_charge_hit)
	if shield_blocked:
		vfx_pool.play_shield_spark(pos + Vector2(0.0, -12.0))
		sfx_synthesizer.play_sword_shield_hit(true)
	elif is_counter:
		haptics_manager.on_counter_hit()


func _on_unit_died(_uid: int, _sq_id: int, team: int, _role: int, pos: Vector2) -> void:
	vfx_pool.play_death_burst(pos, team)
	sfx_synthesizer.play_unit_down()
	touch_camera.add_trauma(0.07)


func _emit_gallop_dust(dt: float) -> void:
	_dust_accum += dt
	if _dust_accum < 0.14:
		return
	_dust_accum = 0.0
	for u: SimTypes.UnitState in world.units:
		if u.active and u.role == SimTypes.UnitRole.CAVALRY and u.vel.length_squared() > 9000.0:
			vfx_pool.play_cavalry_dust(u.pos + Vector2(0.0, 5.0))
