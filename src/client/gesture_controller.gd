class_name GestureController
extends Node

# Bộ điều khiển cử chỉ cảm ứng Mobile & PC Test (emulate_touch_from_mouse=true):
# Chọn Cờ Hiệu, Chạm Lệnh, Kéo Đội Hình & Pan 1 ngón CHỈ qua InputEventScreenTouch/ScreenDrag (0% Double Input).

signal selection_changed(selected_squad_ids: PackedInt32Array)
signal move_order_requested(squad_ids: PackedInt32Array, world_pos: Vector2)
signal attack_order_requested(squad_ids: PackedInt32Array, enemy_squad_id: int, target_pos: Vector2)
signal formation_preview_updated(active: bool, line_start: Vector2, line_end: Vector2, squad_count: int)
signal formation_order_requested(squad_ids: PackedInt32Array, line_start: Vector2, line_end: Vector2)
signal ground_tapped_raw(world_pos: Vector2)
signal skill_target_chosen(world_pos: Vector2)

enum GestureMode { NONE, BANNER_PRESS, BANNER_FORMATION_DRAG, DEST_LINE_DRAG, GROUND_PRESS, CAMERA_PAN }

var skill_aim_active: bool = false

var world: SimulationWorld = null
var camera: TouchCamera = null
var player_team: int = SimTypes.Team.BLUE
var selected_squad_ids: PackedInt32Array = PackedInt32Array()
var has_order_anchor: bool = false
var last_order_anchor: Vector2 = Vector2.ZERO

var _active_touches: Dictionary = {}
var _pinching: bool = false
var _gesture_mode: int = GestureMode.NONE
var _touch_tracking: bool = false
var _active_touch_index: int = -1
var _pressed_banner_squad_id: int = -1
var _press_screen: Vector2 = Vector2.ZERO
var _press_world: Vector2 = Vector2.ZERO
var _drag_line_start: Vector2 = Vector2.ZERO
var _drag_line_end: Vector2 = Vector2.ZERO
var _preview_active: bool = false

func setup(p_world: SimulationWorld, p_camera: TouchCamera, p_player_team: int = SimTypes.Team.BLUE) -> void:
	world = p_world; camera = p_camera; player_team = p_player_team
	_active_touches.clear(); _pinching = false; last_order_anchor = Vector2.ZERO
	clear_selection()

func select_single_squad(squad_id: int) -> void:
	if world != null and not _is_valid_player_squad(squad_id):
		clear_selection(); return
	selected_squad_ids = PackedInt32Array([squad_id])
	var sq: SimTypes.SquadState = world.get_squad(squad_id) if world != null else null
	if sq != null and (sq.order_type == SimTypes.OrderType.MOVE or sq.order_type == SimTypes.OrderType.FORMATION_MOVE):
		has_order_anchor = true; last_order_anchor = sq.order_pos
	selection_changed.emit(selected_squad_ids.duplicate())

func toggle_squad_selection(squad_id: int) -> void:
	prune_dead_squads()
	var idx: int = selected_squad_ids.find(squad_id)
	if idx >= 0:
		selected_squad_ids.remove_at(idx)
	elif world != null and not _is_valid_player_squad(squad_id):
		return
	else:
		selected_squad_ids.append(squad_id)
	has_order_anchor = has_order_anchor and not selected_squad_ids.is_empty()
	selection_changed.emit(selected_squad_ids.duplicate())

func select_all_player_squads() -> void:
	selected_squad_ids.clear()
	if world != null:
		for sq: SimTypes.SquadState in world.squads:
			if sq != null and sq.active and sq.alive_count > 0 and sq.team == player_team:
				selected_squad_ids.append(sq.squad_id)
	has_order_anchor = has_order_anchor and not selected_squad_ids.is_empty()
	selection_changed.emit(selected_squad_ids.duplicate())

func clear_selection() -> void:
	_cancel_gesture(); selected_squad_ids.clear(); has_order_anchor = false
	selection_changed.emit(selected_squad_ids.duplicate())

func get_selected_squads() -> PackedInt32Array:
	return selected_squad_ids.duplicate()

func prune_dead_squads() -> void:
	if world == null or selected_squad_ids.is_empty():
		return
	var kept: PackedInt32Array = PackedInt32Array()
	for sq_id: int in selected_squad_ids:
		if _is_valid_player_squad(sq_id):
			kept.append(sq_id)
	if kept.size() == selected_squad_ids.size():
		return
	selected_squad_ids = kept
	if selected_squad_ids.is_empty():
		has_order_anchor = false; _cancel_gesture()
	selection_changed.emit(selected_squad_ids.duplicate())

func get_order_anchor(out_active_and_pos: Array = []) -> bool:
	out_active_and_pos.resize(2); out_active_and_pos[0] = has_order_anchor; out_active_and_pos[1] = last_order_anchor
	return has_order_anchor

func _input(event: InputEvent) -> void:
	if _touch_tracking and event is InputEventScreenTouch:
		var st_rel: InputEventScreenTouch = event as InputEventScreenTouch
		if not st_rel.pressed and st_rel.index == _active_touch_index:
			_active_touches.erase(_active_touch_index); _finish_release(st_rel.position)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_active_touches[st.index] = st.position
			if _active_touches.size() >= 2:
				_enter_pinch(st.index, st)
			elif not _pinching and not _touch_tracking and not (is_inside_tree() and _blocks_gui(get_viewport(), st.position)):
				_begin_press(st.position, st.index)
		else:
			_active_touches.erase(st.index)
			if _pinching:
				if camera != null:
					camera.handle_camera_input(st)
				_pinching = not _active_touches.is_empty()
			elif _touch_tracking and st.index == _active_touch_index:
				_finish_release(st.position)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_active_touches[sd.index] = sd.position
		if _pinching or _active_touches.size() >= 2:
			_enter_pinch(-1, sd)
		elif _touch_tracking and sd.index == _active_touch_index:
			_update_drag(sd.position, sd.relative)
	elif event is InputEventMagnifyGesture and camera != null:
		camera.handle_camera_input(event)

func _enter_pinch(skip_idx: int, cur_ev: InputEvent) -> void:
	if not _pinching:
		_pinching = true; _cancel_gesture()
		for raw_key: Variant in _active_touches:
			if camera != null and int(raw_key) != skip_idx:
				var sync_ev: InputEventScreenTouch = InputEventScreenTouch.new()
				sync_ev.index = int(raw_key); sync_ev.pressed = true; sync_ev.position = _active_touches[raw_key] as Vector2
				camera.handle_camera_input(sync_ev)
	if camera != null:
		camera.handle_camera_input(cur_ev)

func _begin_press(screen_pos: Vector2, touch_idx: int) -> void:
	prune_dead_squads()
	_touch_tracking = true; _active_touch_index = touch_idx
	_press_screen = screen_pos; _press_world = _screen_to_world(screen_pos)
	_pressed_banner_squad_id = world.find_squad_at_banner(_press_world, player_team, 54.0) if world != null else -1
	if _pressed_banner_squad_id >= 0:
		_gesture_mode = GestureMode.BANNER_PRESS
	elif not selected_squad_ids.is_empty() and has_order_anchor and _press_world.distance_to(last_order_anchor) <= 62.0:
		_gesture_mode = GestureMode.DEST_LINE_DRAG; _set_preview(_press_world, _press_world)
	else:
		_gesture_mode = GestureMode.GROUND_PRESS

func _update_drag(screen_pos: Vector2, screen_delta: Vector2) -> void:
	var drag_px: float = _press_screen.distance_to(screen_pos)
	_check_promote_banner(drag_px)
	if _gesture_mode == GestureMode.BANNER_FORMATION_DRAG:
		_update_banner_line(_screen_to_world(screen_pos)); _set_preview(_drag_line_start, _drag_line_end)
	elif _gesture_mode == GestureMode.DEST_LINE_DRAG:
		_set_preview(_press_world, _screen_to_world(screen_pos))
	elif (_gesture_mode == GestureMode.GROUND_PRESS and drag_px >= 14.0) or _gesture_mode == GestureMode.CAMERA_PAN:
		_gesture_mode = GestureMode.CAMERA_PAN
		if camera != null:
			camera.pan_by_screen_delta(screen_delta)

func _finish_release(screen_pos: Vector2) -> void:
	var drag_px: float = _press_screen.distance_to(screen_pos)
	var rel_world: Vector2 = _screen_to_world(screen_pos)
	_check_promote_banner(drag_px)
	var mode: int = _gesture_mode; var banner_id: int = _pressed_banner_squad_id
	_cancel_gesture()
	if mode == GestureMode.BANNER_PRESS:
		select_single_squad(banner_id)
	elif mode == GestureMode.BANNER_FORMATION_DRAG or mode == GestureMode.DEST_LINE_DRAG:
		if mode == GestureMode.DEST_LINE_DRAG:
			_drag_line_start = _press_world; _drag_line_end = rel_world
		elif rel_world.distance_squared_to(_press_world) > 1.0:
			_update_banner_line(rel_world)
		prune_dead_squads()
		if not selected_squad_ids.is_empty():
			has_order_anchor = true; last_order_anchor = (_drag_line_start + _drag_line_end) * 0.5
			formation_order_requested.emit(selected_squad_ids.duplicate(), _drag_line_start, _drag_line_end)
	elif mode == GestureMode.GROUND_PRESS and drag_px < 14.0:
		if skill_aim_active:
			skill_aim_active = false
			skill_target_chosen.emit(rel_world)
			return
		ground_tapped_raw.emit(rel_world)
		prune_dead_squads()
		if not selected_squad_ids.is_empty():
			var enemy_team: int = SimTypes.Team.RED if player_team == SimTypes.Team.BLUE else SimTypes.Team.BLUE
			var enemy_id: int = world.find_squad_at_banner(rel_world, enemy_team, 56.0) if world != null else -1
			var enemy_sq: SimTypes.SquadState = world.get_squad(enemy_id) if (world != null and enemy_id >= 0) else null
			if enemy_id >= 0:
				attack_order_requested.emit(selected_squad_ids.duplicate(), enemy_id, enemy_sq.center_pos if enemy_sq != null else rel_world)
			else:
				has_order_anchor = true; last_order_anchor = rel_world
				move_order_requested.emit(selected_squad_ids.duplicate(), rel_world)

func _check_promote_banner(drag_px: float) -> void:
	if _gesture_mode == GestureMode.BANNER_PRESS and drag_px >= 18.0:
		_gesture_mode = GestureMode.BANNER_FORMATION_DRAG
		if not selected_squad_ids.has(_pressed_banner_squad_id):
			select_single_squad(_pressed_banner_squad_id)

func _set_preview(a: Vector2, b: Vector2) -> void:
	_drag_line_start = a; _drag_line_end = b; _preview_active = true
	formation_preview_updated.emit(true, a, b, selected_squad_ids.size())

func _cancel_gesture() -> void:
	if _preview_active:
		_preview_active = false; formation_preview_updated.emit(false, Vector2.ZERO, Vector2.ZERO, 0)
	_gesture_mode = GestureMode.NONE; _touch_tracking = false; _active_touch_index = -1; _pressed_banner_squad_id = -1

func _update_banner_line(cur_world: Vector2) -> void:
	var diff: Vector2 = cur_world - _press_world
	var fwd: Vector2 = diff.normalized() if diff.length_squared() > 0.0001 else Vector2.RIGHT
	var half_vec: Vector2 = Vector2(fwd.y, -fwd.x) * (60.0 if selected_squad_ids.size() <= 1 else float(selected_squad_ids.size() - 1) * 67.5)
	_drag_line_start = cur_world - half_vec; _drag_line_end = cur_world + half_vec

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	if camera != null and camera.is_inside_tree():
		return camera.get_canvas_transform().affine_inverse() * screen_pos
	if is_inside_tree():
		return get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	return camera.position + (screen_pos - Vector2(640.0, 360.0)) / camera.zoom if camera != null else screen_pos

func _is_valid_player_squad(squad_id: int) -> bool:
	var sq: SimTypes.SquadState = world.get_squad(squad_id) if world != null else null
	return (squad_id >= 0) if world == null else (sq != null and sq.active and sq.alive_count > 0 and sq.team == player_team)

func _blocks_gui(node: Node, screen_pos: Vector2) -> bool:
	if node == null or (node is Viewport and node != get_viewport()) or (node is CanvasLayer and not (node as CanvasLayer).visible) or (node is CanvasItem and not (node as CanvasItem).visible):
		return false
	if node is Control and (node as Control).mouse_filter == Control.MOUSE_FILTER_STOP and Rect2(Vector2.ZERO, (node as Control).size).has_point((node as Control).get_global_transform_with_canvas().affine_inverse() * screen_pos):
		return true
	for child: Node in node.get_children():
		if _blocks_gui(child, screen_pos):
			return true
	return false
