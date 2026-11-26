class_name Match1v1Main
extends Node2D
# Điều phối trung tâm trận 1v1: Đấu Máy Offline 100% (30Hz) & Đấu Online 1v1 (<= 248 dòng, 100% Static Typing).
const FIXED_SIM_DT: float = 1.0 / 30.0
const MAX_SUBSTEPS: int = 4
const BLUE_KEEP_FOCUS: Vector2 = Vector2(420.0, 840.0)
const RED_KEEP_FOCUS: Vector2 = Vector2(2460.0, 840.0)

@onready var battlefield_renderer: Battlefield1v1Renderer = $Battlefield1v1Renderer as Battlefield1v1Renderer
@onready var unit_renderer_pool: UnitRendererPool = $UnitRendererPool as UnitRendererPool
@onready var projectile_pool: ProjectilePool = $ProjectilePool as ProjectilePool
@onready var vfx_pool: VFXPool = $VFXPool as VFXPool; @onready var fog_renderer: FogOfWarRenderer = $FogOfWarRenderer as FogOfWarRenderer
@onready var order_feedback_vfx: OrderFeedbackVFX = $OrderFeedbackVFX as OrderFeedbackVFX
@onready var floating_damage_pool: FloatingDamagePool = $FloatingDamagePool as FloatingDamagePool
@onready var touch_camera: TouchCamera = $TouchCamera as TouchCamera; @onready var gesture_controller: GestureController = $GestureController as GestureController
@onready var online_client: OnlineMatchClient = $OnlineMatchClient as OnlineMatchClient
@onready var sfx_synthesizer: SFXSynthesizer = $SFXSynthesizer as SFXSynthesizer; @onready var haptics_manager: HapticsJuiceManager = $HapticsJuiceManager as HapticsJuiceManager
@onready var squad_bar_hud: SquadBarHUD = $HUDLayer/SquadBarHUD as SquadBarHUD; @onready var match_hud: MatchHUD = $HUDLayer/MatchHUD as MatchHUD
@onready var socket_radial_menu: SocketRadialMenu = $HUDLayer/SocketRadialMenu as SocketRadialMenu; @onready var sandbox_debug_hud: SandboxDebugHUD = $HUDLayer/SandboxDebugHUD as SandboxDebugHUD

var world: SimulationWorld; var bot_ai: StrategicBotAI; var _local_server: HeadlessMatchServer = null
var player_team: int = SimTypes.Team.BLUE; var is_online: bool = false
var _sim_accum: float = 0.0; var _dust_accum: float = 0.0; var _end_delay: float = 0.0
var _spawn_serial: int = 0; var _suppress_ground_order: bool = false; var _ending_match: bool = false

func _ready() -> void:
	world = SimulationWorld.new(); bot_ai = StrategicBotAI.new(); is_online = (GameSession.match_mode == &"online_1v1")
	player_team = SimTypes.Team.BLUE; GameSession.assigned_team = player_team
	world.start_full_match(GameSession.player_commander, GameSession.bot_commander)
	var palette_shader: Shader = load("res://src/visual/shaders/palette_swap.gdshader") as Shader
	battlefield_renderer.setup(world, player_team); unit_renderer_pool.setup(world, palette_shader); projectile_pool.setup(world)
	vfx_pool.setup(); fog_renderer.setup(player_team); fog_renderer.update_from_fog_grid(world.fog, true)
	order_feedback_vfx.setup(world); floating_damage_pool.setup(); sfx_synthesizer.setup(); haptics_manager.setup()
	touch_camera.setup(SimTypes.MAP_SIZE); touch_camera.focus_on(BLUE_KEEP_FOCUS); gesture_controller.setup(world, touch_camera, player_team)
	squad_bar_hud.setup(); match_hud.setup(); socket_radial_menu.setup(); sandbox_debug_hud.setup(); sandbox_debug_hud.set_expanded(false)
	_bind_signals(); _enforce_fog_unit_visibility()
	if is_online:
		bot_ai.enabled = false; var connect_url: String = GameSession.server_address
		if GameSession.create_room and LanRoomBeacon.is_local_host_url(connect_url):
			_local_server = LanRoomBeacon.start_embedded_host(self, GameSession.room_code, 9095); connect_url = "ws://127.0.0.1:9095"
		var _err: Error = online_client.connect_and_enter_room(connect_url, GameSession.room_code, GameSession.create_room, GameSession.player_commander, world)
	else:
		bot_ai.setup(GameSession.bot_difficulty); gesture_controller.select_all_player_squads()
		match_hud.show_banner_toast("⚔ Khai chiến! Phá hủy Thành Chính đối phương!")

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.1); haptics_manager.tick(dt)
	if not _ending_match:
		if is_online and world.fog != null and world.economy != null:
			var _fs: bool = world.fog.step(dt, world.units, world.economy.sockets, world.economy.relic, world.terrain_zones)
		elif not is_online:
			_sim_accum += dt * haptics_manager.get_sim_time_scale(); var steps: int = 0
			while _sim_accum >= FIXED_SIM_DT and steps < MAX_SUBSTEPS:
				bot_ai.step(FIXED_SIM_DT, world, SimTypes.Team.RED); world.step(FIXED_SIM_DT); _sim_accum -= FIXED_SIM_DT; steps += 1
			if steps == MAX_SUBSTEPS: _sim_accum = 0.0
		if world.economy != null and world.economy.match_over:
			_on_match_ended(world.economy.winner_team, world.economy.win_reason)
	else:
		_end_delay -= dt
		if _end_delay <= 0.0:
			_shutdown_online(); var _err: Error = get_tree().change_scene_to_file("res://scenes/MatchResult.tscn"); return
	_emit_gallop_dust(dt); gesture_controller.prune_dead_squads()
	var sel: PackedInt32Array = gesture_controller.get_selected_squads()
	order_feedback_vfx.set_selected_squads(sel); order_feedback_vfx.set_order_anchor(gesture_controller.has_order_anchor, gesture_controller.last_order_anchor)
	var alpha: float = online_client.get_interp_alpha() if is_online else clampf(_sim_accum / FIXED_SIM_DT, 0.0, 1.0)
	battlefield_renderer.tick_visuals(dt); unit_renderer_pool.sync_visuals(alpha, dt); _enforce_fog_unit_visibility()
	projectile_pool.sync_projectiles(alpha, dt); vfx_pool.tick_pool(dt); fog_renderer.update_from_fog_grid(world.fog)
	floating_damage_pool.tick_pool(dt); order_feedback_vfx.tick_feedback(dt)
	squad_bar_hud.sync_hud(world, player_team, sel); sandbox_debug_hud.update_metrics(world.get_team_alive_count(SimTypes.Team.BLUE), world.get_team_alive_count(SimTypes.Team.RED), world.last_step_usec)
	var net_txt: String = ("📡 IP: %s · %s" % [LanRoomBeacon.get_primary_hotspot_ip(), online_client.get_status_text()]) if _local_server != null else (online_client.get_status_text() if is_online else "")
	match_hud.sync_match_hud(world, player_team, gesture_controller.skill_aim_active, net_txt)

func _bind_signals() -> void:
	var ev: SimEvents = world.events
	ev.unit_melee_swing.connect(_on_unit_melee_swing); ev.unit_ranged_shot.connect(_on_unit_ranged_shot); ev.unit_damaged.connect(_on_unit_damaged)
	ev.unit_died.connect(func(_u: int, _sq: int, t: int, _r: int, p: Vector2) -> void: _play_burst(p, t, 0.07))
	ev.building_destroyed.connect(func(_sid: int, t: int, _b: int, p: Vector2) -> void: _play_burst(p, t, 0.32))
	ev.age_up_completed.connect(_on_age_up_completed); ev.commander_skill_cast.connect(_on_commander_skill_cast)
	ev.bloodlust_started.connect(_on_bloodlust_started); ev.match_ended.connect(_on_match_ended)
	gesture_controller.selection_changed.connect(_on_selection_changed); gesture_controller.move_order_requested.connect(_on_move_order_requested)
	gesture_controller.attack_order_requested.connect(_on_attack_order_requested); gesture_controller.formation_order_requested.connect(_on_formation_order_requested)
	gesture_controller.formation_preview_updated.connect(func(a: bool, s: Vector2, e: Vector2, n: int) -> void: order_feedback_vfx.set_formation_preview(a, s, e, n))
	gesture_controller.ground_tapped_raw.connect(_on_ground_tapped_raw); gesture_controller.skill_target_chosen.connect(_cast_skill)
	squad_bar_hud.squad_card_pressed.connect(func(sq_id: int) -> void: gesture_controller.select_single_squad(sq_id))
	squad_bar_hud.select_all_pressed.connect(func() -> void: gesture_controller.select_all_player_squads())
	match_hud.commander_skill_pressed.connect(_on_commander_skill_pressed); match_hud.exit_menu_pressed.connect(_on_exit_menu_pressed)
	match_hud.jump_home_pressed.connect(func() -> void: touch_camera.focus_on(BLUE_KEEP_FOCUS if player_team == SimTypes.Team.BLUE else RED_KEEP_FOCUS))
	socket_radial_menu.build_selected.connect(_on_build_selected); socket_radial_menu.train_selected.connect(_on_train_selected); socket_radial_menu.age_up_selected.connect(_on_age_up_selected)
	online_client.room_waiting.connect(func(code: String, t: int) -> void: _apply_player_team(t, ("📡 Chủ phòng Hotspot • IP: %s • Mã: %s" % [LanRoomBeacon.get_primary_hotspot_ip(), code]) if _local_server != null else ("🌐 Mã phòng %s — Đang chờ đối thủ..." % code)))
	online_client.match_started.connect(_on_online_match_started); online_client.reconnected_synced.connect(_on_reconnected)
	online_client.connection_lost_retrying.connect(func() -> void: match_hud.show_banner_toast("⚠ Mất mạng — Đang tự kết nối lại...", Color(1.0, 0.72, 0.28)))
	online_client.network_error.connect(func(msg: String) -> void: match_hud.show_banner_toast("Lỗi mạng: " + msg, Color(1.0, 0.38, 0.36)))
	sandbox_debug_hud.spawn_squad_requested.connect(_on_debug_spawn_squad); sandbox_debug_hud.reset_requested.connect(_on_debug_reset)
	sandbox_debug_hud.bot_toggled.connect(func(on: bool) -> void: bot_ai.enabled = on)

func _enforce_fog_unit_visibility() -> void:
	if world == null or world.fog == null: return
	for u: SimTypes.UnitState in world.units:
		if u != null and u.active and u.team != player_team and not world.fog.is_unit_visible_to_team(player_team, u, world.units):
			var rig: Node2D = unit_renderer_pool.get_unit_rig(u.uid)
			if rig != null: rig.visible = false
func _on_ground_tapped_raw(world_pos: Vector2) -> void:
	_suppress_ground_order = false
	var sock_id: int = world.economy.find_socket_at(world_pos, 68.0) if (world != null and world.economy != null) else -1
	var sock: EconomyTypes.SocketState = _get_socket_by_id(sock_id)
	if sock == null:
		socket_radial_menu.close_menu(); return
	if sock.is_alive() and sock.team_owner >= 0 and sock.team_owner != player_team:
		socket_radial_menu.close_menu()
		var sel: PackedInt32Array = gesture_controller.get_selected_squads()
		if not sel.is_empty():
			_suppress_ground_order = true; gesture_controller.has_order_anchor = false
			if is_online: online_client.send_cmd(NetProtocol.CMD_ATTACK_BUILDING, {"squad_ids": sel, "socket_id": sock_id})
			else: world.issue_attack_building_order(player_team, sel, sock_id)
			_play_order_feedback(sock.pos, true)
	elif sock.team_owner == player_team or sock.team_owner < 0:
		socket_radial_menu.open_for_socket(world, player_team, sock_id, touch_camera.get_canvas_transform() * sock.pos)
		if socket_radial_menu.is_open():
			_suppress_ground_order = true; sfx_synthesizer.play_order_confirm(false)
func _on_selection_changed(selected_ids: PackedInt32Array) -> void:
	order_feedback_vfx.set_selected_squads(selected_ids)
	if not selected_ids.is_empty(): sfx_synthesizer.play_order_confirm(false)
func _on_move_order_requested(squad_ids: PackedInt32Array, world_pos: Vector2) -> void:
	if _suppress_ground_order:
		_suppress_ground_order = false; gesture_controller.has_order_anchor = false; return
	if is_online: online_client.send_cmd(NetProtocol.CMD_MOVE, {"squad_ids": squad_ids, "target_pos": world_pos})
	else: world.issue_move_order(player_team, squad_ids, world_pos)
	_play_order_feedback(world_pos, false)
func _on_attack_order_requested(squad_ids: PackedInt32Array, enemy_squad_id: int, target_pos: Vector2) -> void:
	_suppress_ground_order = false
	if not is_online and not _is_pos_visible(target_pos):
		world.issue_move_order(player_team, squad_ids, target_pos); _play_order_feedback(target_pos, false); return
	if is_online: online_client.send_cmd(NetProtocol.CMD_ATTACK_SQUAD, {"squad_ids": squad_ids, "enemy_squad_id": enemy_squad_id})
	else: world.issue_attack_squad_order(player_team, squad_ids, enemy_squad_id)
	_play_order_feedback(target_pos, true)
func _on_formation_order_requested(squad_ids: PackedInt32Array, line_start: Vector2, line_end: Vector2) -> void:
	if is_online: online_client.send_cmd(NetProtocol.CMD_FORMATION, {"squad_ids": squad_ids, "drag_start": line_start, "drag_end": line_end})
	else: world.issue_formation_order(player_team, squad_ids, line_start, line_end)
	_play_order_feedback((line_start + line_end) * 0.5, false)

func _on_build_selected(socket_id: int, building_type: int) -> void:
	var sock: EconomyTypes.SocketState = _get_socket_by_id(socket_id)
	var pos: Vector2 = sock.pos if sock != null else touch_camera.position
	if is_online: online_client.send_cmd(NetProtocol.CMD_BUILD, {"socket_id": socket_id, "building_type": building_type})
	elif not world.try_build_structure(player_team, socket_id, building_type):
		match_hud.show_banner_toast("Chưa đủ tài nguyên hoặc chưa đủ Đời!", Color(1.0, 0.45, 0.38)); return
	_play_order_feedback(pos, false)
func _on_train_selected(role: int) -> void:
	if is_online: online_client.send_cmd(NetProtocol.CMD_TRAIN, {"role": role})
	elif world.try_train_squad(player_team, role) < 0:
		match_hud.show_banner_toast("Chưa đủ tài nguyên hoặc đã đạt trần 70 quân!", Color(1.0, 0.45, 0.38)); return
	_play_sfx_haptic(false)
func _on_age_up_selected(doctrine_id: int) -> void:
	if is_online: online_client.send_cmd(NetProtocol.CMD_AGE_UP, {"doctrine_id": doctrine_id})
	elif not world.try_age_up(player_team, doctrine_id):
		match_hud.show_banner_toast("Chưa đủ tài nguyên để Lên Đời!", Color(1.0, 0.45, 0.38)); return
	_play_sfx_haptic(false); match_hud.show_banner_toast("🏛 Bắt đầu nghiên cứu Lên Đời!")
func _on_commander_skill_pressed() -> void:
	var econ: EconomyTypes.TeamEconomy = world.economy.get_econ(player_team) if (world != null and world.economy != null) else null
	if econ == null or econ.age < 2 or econ.skill_cooldown > 0.0: return
	if CommanderRules.is_ground_targeted(econ.commander_id):
		gesture_controller.skill_aim_active = true; sfx_synthesizer.play_order_confirm(false)
		match_hud.show_banner_toast("Chạm vị trí trên bản đồ để Pháo Kích!")
	else: _cast_skill(_get_skill_origin(econ))
func _cast_skill(target_pos: Vector2) -> void:
	if is_online: online_client.send_cmd(NetProtocol.CMD_CAST_SKILL, {"target_pos": target_pos})
	elif not world.try_cast_commander_skill(player_team, target_pos): return
	_play_order_feedback(target_pos, true)
func _get_skill_origin(econ: EconomyTypes.TeamEconomy) -> Vector2:
	if econ.hero_uid >= 0 and econ.hero_uid < world.units.size() and world.units[econ.hero_uid].active:
		return world.units[econ.hero_uid].pos
	var sum: Vector2 = Vector2.ZERO; var cnt: int = 0
	for sq: SimTypes.SquadState in world.get_team_squads(player_team):
		if sq.alive_count > 0:
			sum += sq.center_pos; cnt += 1
	return (sum / float(cnt)) if cnt > 0 else (BLUE_KEEP_FOCUS if player_team == SimTypes.Team.BLUE else RED_KEEP_FOCUS)

func _apply_player_team(team: int, toast: String = "") -> void:
	player_team = clampi(team, SimTypes.Team.BLUE, SimTypes.Team.RED); GameSession.assigned_team = player_team
	gesture_controller.player_team = player_team; battlefield_renderer.viewer_team = player_team
	fog_renderer.set_viewer_team(player_team); touch_camera.focus_on(BLUE_KEEP_FOCUS if player_team == SimTypes.Team.BLUE else RED_KEEP_FOCUS)
	if not toast.is_empty(): match_hud.show_banner_toast(toast)
func _on_online_match_started(team: int) -> void:
	_apply_player_team(team, "⚔ Đối thủ đã vào! Trận Online 1v1 bắt đầu!")
	fog_renderer.update_from_fog_grid(world.fog, true); gesture_controller.select_all_player_squads()
func _on_reconnected(_tick: int) -> void:
	fog_renderer.update_from_fog_grid(world.fog, true); match_hud.show_banner_toast("✓ Đã đồng bộ lại trận đấu!", Color(0.42, 0.96, 0.64))
func _on_exit_menu_pressed() -> void:
	_shutdown_online(); var _err: Error = get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
func _shutdown_online() -> void:
	if is_online: online_client.disconnect_cleanly()
	if _local_server != null: _local_server.stop_server(); _local_server.queue_free(); _local_server = null
func _on_debug_spawn_squad(team: int, role: int) -> void:
	if not is_online:
		_spawn_serial += 1; var p: Vector2 = Vector2(520.0 if team == SimTypes.Team.BLUE else 2360.0, 420.0 + float(_spawn_serial % 6) * 140.0)
		if world.spawn_squad(team, role, p, Vector2.RIGHT if team == SimTypes.Team.BLUE else Vector2.LEFT) >= 0: sfx_synthesizer.play_order_confirm(false)
func _on_debug_reset() -> void:
	if not is_online:
		_ending_match = false; world.start_full_match(GameSession.player_commander, GameSession.bot_commander)
		bot_ai.setup(GameSession.bot_difficulty); fog_renderer.update_from_fog_grid(world.fog, true); gesture_controller.select_all_player_squads()
func _on_match_ended(winner_team: int, reason: String) -> void:
	if _ending_match: return
	_ending_match = true; _end_delay = 1.5
	var b_ec: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.BLUE) if world.economy != null else null
	var r_ec: EconomyTypes.TeamEconomy = world.economy.get_econ(SimTypes.Team.RED) if world.economy != null else null
	var clean_reason: String = reason if not reason.is_empty() else "Phá hủy Thành Chính đối phương"
	GameSession.last_result = {"winner_team": winner_team, "player_team": player_team, "reason": clean_reason, "duration_sec": world.sim_time, "player_commander": GameSession.player_commander, "blue_units_trained": b_ec.units_trained if b_ec != null else 0, "blue_units_killed": b_ec.units_killed if b_ec != null else 0, "blue_gold": roundi(b_ec.total_gold_gathered) if b_ec != null else 0, "blue_buildings_razed": b_ec.buildings_destroyed if b_ec != null else 0, "red_units_trained": r_ec.units_trained if r_ec != null else 0, "red_units_killed": r_ec.units_killed if r_ec != null else 0, "red_gold": roundi(r_ec.total_gold_gathered) if r_ec != null else 0, "red_buildings_razed": r_ec.buildings_destroyed if r_ec != null else 0}
	var won: bool = (winner_team == player_team)
	match_hud.show_banner_toast(("🏆 CHIẾN THẮNG! " if won else "💥 THẤT BẠI! ") + clean_reason, Color(1.0, 0.86, 0.28) if won else Color(1.0, 0.34, 0.34))

func _on_unit_melee_swing(_a: int, _t: int, team: int, _r: int, a_pos: Vector2, t_pos: Vector2, is_charge: bool) -> void:
	if not _is_pos_visible(t_pos): return
	vfx_pool.play_slash((a_pos + t_pos) * 0.5, (t_pos - a_pos).normalized(), team, is_charge)
	if is_charge: sfx_synthesizer.play_hoof_charge(); touch_camera.add_trauma(0.34); haptics_manager.on_cavalry_charge_hit()
	else: sfx_synthesizer.play_sword_shield_hit(false)
func _on_unit_ranged_shot(_s: int, _p: int, _t: int, sp: Vector2, _tp: Vector2) -> void:
	if _is_pos_visible(sp): sfx_synthesizer.play_bow_release()
func _on_unit_damaged(_v: int, _vt: int, _vr: int, _ar: int, pos: Vector2, amount: float, is_counter: bool, blocked: bool, charge_hit: bool) -> void:
	if not _is_pos_visible(pos): return
	floating_damage_pool.spawn_damage(pos + Vector2(0.0, -22.0), amount, is_counter, blocked, charge_hit)
	if blocked: vfx_pool.play_shield_spark(pos + Vector2(0.0, -12.0)); sfx_synthesizer.play_sword_shield_hit(true)
	elif is_counter: haptics_manager.on_counter_hit()
func _play_burst(pos: Vector2, team: int, trauma: float) -> void:
	if _is_pos_visible(pos): vfx_pool.play_death_burst(pos, team); sfx_synthesizer.play_unit_down(); touch_camera.add_trauma(trauma)
func _on_age_up_completed(team: int, new_age: int, _doc: int) -> void:
	if team == player_team: match_hud.show_banner_toast("🏛 Đã tiến lên ĐỜI %s!" % ("II" if new_age == 2 else "III"))
func _on_commander_skill_cast(team: int, cmd_id: int, _pos: Vector2, _rad: float) -> void:
	touch_camera.add_trauma(0.38); sfx_synthesizer.play_hoof_charge()
	if team == player_team: match_hud.show_banner_toast("⚡ " + CommanderRules.get_skill_title(cmd_id) + "!")
func _on_bloodlust_started() -> void:
	touch_camera.add_trauma(0.45); match_hud.show_banner_toast("🔥 HUYẾT CHIẾN! +50% sát thương Phá Nhà!", Color(1.0, 0.32, 0.30))
func _emit_gallop_dust(dt: float) -> void:
	_dust_accum += dt
	if _dust_accum < 0.14: return
	_dust_accum = 0.0
	for u: SimTypes.UnitState in world.units:
		if u.active and (u.role == SimTypes.UnitRole.CAVALRY or u.role == SimTypes.UnitRole.HEAVY_CAV) and u.vel.length_squared() > 9000.0 and (u.team == player_team or (world.fog != null and world.fog.is_unit_visible_to_team(player_team, u, world.units))):
			vfx_pool.play_cavalry_dust(u.pos + Vector2(0.0, 5.0))
func _play_order_feedback(pos: Vector2, is_attack: bool) -> void:
	order_feedback_vfx.spawn_order_ripple(pos, is_attack); _play_sfx_haptic(is_attack)
func _play_sfx_haptic(is_attack: bool) -> void:
	sfx_synthesizer.play_order_confirm(is_attack); haptics_manager.on_order_issued(is_attack)
func _get_socket_by_id(sock_id: int) -> EconomyTypes.SocketState:
	for s: EconomyTypes.SocketState in (world.economy.sockets if (sock_id >= 0 and world != null and world.economy != null) else []):
		if s != null and s.socket_id == sock_id: return s
	return null
func _is_pos_visible(pos: Vector2) -> bool:
	return world == null or world.fog == null or world.fog.is_world_visible(player_team, pos)
