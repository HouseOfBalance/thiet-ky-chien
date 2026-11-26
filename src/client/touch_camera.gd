class_name TouchCamera
extends Camera2D

# Camera chiến thuật 100% thuần cảm ứng Mobile (1 ngón Pan quán tính, 2 ngón Pinch-to-Zoom, kẹp biên & rung offset).
# Đã xóa sạch hoàn toàn điều khiển WASD / phím mũi tên / con lăn chuột PC.

const MIN_ZOOM: float = 0.50
const MAX_ZOOM: float = 1.45
const DEFAULT_VIEWPORT_SIZE: Vector2 = Vector2(1280.0, 720.0)
const MIN_PINCH_DIST: float = 8.0
const MIN_PINCH_RATIO: float = 0.75
const MAX_PINCH_RATIO: float = 1.35
const INERTIA_DAMPING: float = 7.5
const HOLD_STOP_DAMPING: float = 24.0
const PAN_VELOCITY_BLEND: float = 0.55
const MAX_INERTIA_SPEED: float = 2600.0
const MIN_INERTIA_SPEED_SQ: float = 4.0
const MAX_SHAKE_OFFSET: float = 14.0
const TRAUMA_DECAY_RATE: float = 2.1
const SHAKE_FREQUENCY: float = 38.0

var _map_size: Vector2 = Vector2(2880.0, 1680.0)
var _touches: Dictionary = {}
var _fresh_touch_mask: int = 0
var _prev_pinch: Vector3 = Vector3.ZERO
var _pan_velocity: Vector2 = Vector2.ZERO
var _frame_world_pan: Vector2 = Vector2.ZERO
var _had_pan_this_frame: bool = false
var _trauma: float = 0.0
var _shake_time: float = 0.0

func _ready() -> void:
	_apply_camera_defaults()
	var start_pos: Vector2 = (_map_size * 0.5) if position == Vector2.ZERO else position
	position = _get_clamped_position(start_pos)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		if not te.pressed and _touches.has(te.index):
			_deferred_release_touch.call_deferred(te.index)

func _process(delta: float) -> void:
	_fresh_touch_mask = 0
	if delta <= 0.0:
		return
	_update_pan_inertia(delta)
	_update_trauma_shake(delta)
	position = _get_clamped_position(position)

func setup(p_map_size: Vector2 = SimTypes.MAP_SIZE) -> void:
	_map_size = Vector2(maxf(p_map_size.x, 1.0), maxf(p_map_size.y, 1.0))
	enabled = true; _touches.clear(); _fresh_touch_mask = 0; _prev_pinch = Vector3.ZERO
	_reset_pan_motion(); _trauma = 0.0; offset = Vector2.ZERO
	_apply_camera_defaults(); position = _get_clamped_position(_map_size * 0.5)

func focus_on(world_pos: Vector2) -> void:
	_reset_pan_motion()
	position = _get_clamped_position(world_pos)

func pan_by_screen_delta(screen_delta: Vector2) -> void:
	if screen_delta == Vector2.ZERO:
		return
	var safe_zoom: Vector2 = Vector2(maxf(zoom.x, MIN_ZOOM), maxf(zoom.y, MIN_ZOOM))
	var world_delta: Vector2 = -screen_delta / safe_zoom
	position = _get_clamped_position(position + world_delta)
	_frame_world_pan += world_delta; _had_pan_this_frame = true

func zoom_by_factor(factor: float) -> void:
	if factor <= 0.0 or not is_finite(factor):
		return
	var target_z: float = clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(target_z, target_z); position = _get_clamped_position(position)

func handle_camera_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMagnifyGesture:
		var mag: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		_zoom_around_screen_pos(mag.factor, mag.position)

func is_pinching() -> bool:
	return _touches.size() >= 2

func add_trauma(amount: float) -> void:
	if amount > 0.0 and is_finite(amount):
		_trauma = clampf(_trauma + amount, 0.0, 1.0)

func _apply_camera_defaults() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER; ignore_rotation = true; position_smoothing_enabled = false
	var clamped_z: float = clampf(zoom.x, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(clamped_z, clamped_z)

func _handle_screen_touch(touch_event: InputEventScreenTouch) -> void:
	var idx: int = touch_event.index
	if touch_event.pressed:
		_touches[idx] = touch_event.position
		_fresh_touch_mask |= (1 << clampi(idx, 0, 60))
		_reset_pan_motion()
		if _touches.size() >= 2:
			_prev_pinch = _calc_pinch_state()
	else:
		var was_pinching: bool = _touches.size() >= 2
		_touches.erase(idx)
		if was_pinching:
			_reset_pan_motion()
			_prev_pinch = _calc_pinch_state() if _touches.size() >= 2 else Vector3.ZERO

func _handle_screen_drag(drag_event: InputEventScreenDrag) -> void:
	var idx: int = drag_event.index
	if not _touches.has(idx):
		_touches[idx] = drag_event.position
		_fresh_touch_mask |= (1 << clampi(idx, 0, 60))
		if _touches.size() >= 2:
			_prev_pinch = _calc_pinch_state(); _reset_pan_motion(); return
	else:
		_touches[idx] = drag_event.position
	if _touches.size() == 1:
		pan_by_screen_delta(drag_event.relative)
	elif _touches.size() >= 2:
		_reset_pan_motion()
		var cur: Vector3 = _calc_pinch_state()
		var prev_mid: Vector2 = Vector2(_prev_pinch.x, _prev_pinch.y)
		if _prev_pinch.z > MIN_PINCH_DIST and cur.z > MIN_PINCH_DIST:
			_zoom_around_screen_pos(clampf(cur.z / _prev_pinch.z, MIN_PINCH_RATIO, MAX_PINCH_RATIO), prev_mid)
			position = _get_clamped_position(position - (Vector2(cur.x, cur.y) - prev_mid) / zoom)
		_prev_pinch = cur

func _zoom_around_screen_pos(factor: float, screen_pos: Vector2) -> void:
	var prev_pos: Vector2 = position; var old_zoom: Vector2 = zoom
	zoom_by_factor(factor)
	if zoom != old_zoom:
		var offset_scr: Vector2 = screen_pos - _get_viewport_size() * 0.5
		position = _get_clamped_position(prev_pos + offset_scr / old_zoom - offset_scr / zoom)

func _update_pan_inertia(delta: float) -> void:
	if is_pinching():
		_reset_pan_motion(); return
	if _had_pan_this_frame:
		var inst_vel: Vector2 = (_frame_world_pan / maxf(delta, 0.001)).limit_length(MAX_INERTIA_SPEED)
		_pan_velocity = _pan_velocity.lerp(inst_vel, PAN_VELOCITY_BLEND)
		_frame_world_pan = Vector2.ZERO; _had_pan_this_frame = false
	elif not _touches.is_empty():
		_pan_velocity = _pan_velocity.lerp(Vector2.ZERO, 1.0 - exp(-HOLD_STOP_DAMPING * delta))
	elif _pan_velocity.length_squared() > MIN_INERTIA_SPEED_SQ:
		var next_pos: Vector2 = position + _pan_velocity * delta
		var clamped_pos: Vector2 = _get_clamped_position(next_pos)
		_pan_velocity.x = _pan_velocity.x if is_equal_approx(clamped_pos.x, next_pos.x) else 0.0
		_pan_velocity.y = _pan_velocity.y if is_equal_approx(clamped_pos.y, next_pos.y) else 0.0
		position = clamped_pos
		_pan_velocity = _pan_velocity.lerp(Vector2.ZERO, 1.0 - exp(-INERTIA_DAMPING * delta))
	else:
		_pan_velocity = Vector2.ZERO

func _update_trauma_shake(delta: float) -> void:
	_trauma = maxf(_trauma - TRAUMA_DECAY_RATE * delta, 0.0)
	if _trauma <= 0.0:
		offset = Vector2.ZERO; return
	var max_disp: float = MAX_SHAKE_OFFSET * _trauma * _trauma
	_shake_time += delta * SHAKE_FREQUENCY
	var nx: float = sin(_shake_time) * 0.65 + cos(_shake_time * 2.37 + 1.3) * 0.35
	var ny: float = cos(_shake_time * 1.31 + 0.7) * 0.65 + sin(_shake_time * 2.73 + 2.9) * 0.35
	offset = (Vector2(nx, ny) * max_disp).limit_length(max_disp)

func _reset_pan_motion() -> void:
	_pan_velocity = Vector2.ZERO; _frame_world_pan = Vector2.ZERO; _had_pan_this_frame = false

func _deferred_release_touch(idx: int) -> void:
	var bit: int = 1 << clampi(idx, 0, 60)
	if _touches.has(idx) and (_fresh_touch_mask & bit) == 0:
		_touches.erase(idx)
		if _touches.size() < 2:
			_prev_pinch = Vector3.ZERO

func _calc_pinch_state() -> Vector3:
	var k0: int = 999999; var k1: int = 999999
	for raw_key: Variant in _touches:
		var idx: int = int(raw_key)
		if idx < k0:
			k1 = k0; k0 = idx
		elif idx < k1:
			k1 = idx
	var p0: Vector2 = _touches[k0] as Vector2; var p1: Vector2 = _touches[k1] as Vector2
	var mid: Vector2 = (p0 + p1) * 0.5
	return Vector3(mid.x, mid.y, p0.distance_to(p1))

func _get_clamped_position(pos: Vector2) -> Vector2:
	var vp_size: Vector2 = _get_viewport_size()
	var half_view: Vector2 = Vector2(vp_size.x / maxf(zoom.x, MIN_ZOOM), vp_size.y / maxf(zoom.y, MIN_ZOOM)) * 0.5
	var cx: float = clampf(pos.x, half_view.x, _map_size.x - half_view.x) if _map_size.x > half_view.x * 2.0 else _map_size.x * 0.5
	var cy: float = clampf(pos.y, half_view.y, _map_size.y - half_view.y) if _map_size.y > half_view.y * 2.0 else _map_size.y * 0.5
	return Vector2(cx, cy)

func _get_viewport_size() -> Vector2:
	var vp: Vector2 = get_viewport_rect().size if is_inside_tree() else DEFAULT_VIEWPORT_SIZE
	return vp if (vp.x > 1.0 and vp.y > 1.0) else DEFAULT_VIEWPORT_SIZE
