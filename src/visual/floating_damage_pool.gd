class_name FloatingDamagePool
extends Node2D

## Object pool of 56 pre-allocated Node2D + centered Label popups for floating combat damage.
## Zero runtime node allocation or destruction to maintain 60 FPS on budget mobile GPUs.

const POOL_SIZE: int = 56
const LIFETIME: float = 0.65
const LIFETIME_EPSILON: float = 0.00001
const SCALE_SETTLE_DURATION: float = 0.22

const FONT_SIZE_NORMAL: int = 15
const FONT_SIZE_COUNTER: int = 20
const FONT_SIZE_BLOCKED: int = 13

const OUTLINE_SIZE: int = 4
const OUTLINE_COLOR: Color = Color(0.08, 0.08, 0.1, 0.95)
const COLOR_NORMAL: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_COUNTER: Color = Color(1.0, 0.65, 0.12, 1.0)
const COLOR_BLOCKED: Color = Color(0.65, 0.84, 1.0, 0.95)

const SCALE_NORMAL: float = 1.0
const SCALE_COUNTER_INITIAL: float = 1.4
const SCALE_COUNTER_SETTLED: float = 1.15

const LABEL_BOX_SIZE: Vector2 = Vector2(120.0, 40.0)
const LABEL_BOX_OFFSET: Vector2 = Vector2(-60.0, -20.0)

const SPAWN_JITTER_X: float = 3.5
const SPAWN_OFFSET_Y: float = -6.0
const POP_VEL_Y_NORMAL: float = -80.0
const POP_VEL_Y_COUNTER: float = -96.0
const POP_VEL_Y_BLOCKED: float = -66.0
const POP_DECEL_Y: float = 90.0
const SCATTER_VEL_X_MIN: float = 10.0
const SCATTER_VEL_X_MAX: float = 24.0
const HORIZONTAL_DRAG: float = 22.0

var _holders: Array[Node2D] = []
var _labels: Array[Label] = []
var _active: Array[bool] = []
var _elapsed: Array[float] = []
var _vel_x: Array[float] = []
var _vel_y: Array[float] = []
var _start_scale: Array[float] = []
var _end_scale: Array[float] = []

var _active_count: int = 0
var _cursor: int = 0
var _spawn_serial: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	if _holders.is_empty():
		setup()


func setup() -> void:
	if _holders.size() == POOL_SIZE:
		_reset_active_slots()
		return

	_rng.seed = 0x52545334
	_holders.resize(POOL_SIZE)
	_labels.resize(POOL_SIZE)
	_active.resize(POOL_SIZE)
	_elapsed.resize(POOL_SIZE)
	_vel_x.resize(POOL_SIZE)
	_vel_y.resize(POOL_SIZE)
	_start_scale.resize(POOL_SIZE)
	_end_scale.resize(POOL_SIZE)

	for i: int in range(POOL_SIZE):
		var holder: Node2D = Node2D.new()
		holder.name = "DmgSlot_%d" % i
		holder.visible = false

		var label: Label = Label.new()
		label.name = "Label"
		label.custom_minimum_size = LABEL_BOX_SIZE
		label.size = LABEL_BOX_SIZE
		label.position = LABEL_BOX_OFFSET
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override(&"font_outline_color", OUTLINE_COLOR)
		label.add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
		label.add_theme_font_size_override(&"font_size", FONT_SIZE_NORMAL)
		label.add_theme_color_override(&"font_color", COLOR_NORMAL)

		holder.add_child(label)
		add_child(holder)

		_holders[i] = holder
		_labels[i] = label
		_active[i] = false
		_elapsed[i] = 0.0
		_vel_x[i] = 0.0
		_vel_y[i] = 0.0
		_start_scale[i] = SCALE_NORMAL
		_end_scale[i] = SCALE_NORMAL

	_active_count = 0
	_cursor = 0
	_spawn_serial = 0


func spawn_damage(
	world_pos: Vector2,
	amount: float,
	is_counter: bool,
	shield_blocked: bool,
	is_charge_hit: bool = false
) -> void:
	if _holders.size() < POOL_SIZE:
		setup()

	var slot: int = _acquire_slot()
	var holder: Node2D = _holders[slot]
	var label: Label = _labels[slot]

	var display_val: int = maxi(1, roundi(amount)) if amount > 0.0 else 0
	var is_heavy_hit: bool = is_counter or is_charge_hit

	if is_heavy_hit:
		label.text = "%d!" % display_val
		label.add_theme_font_size_override(&"font_size", FONT_SIZE_COUNTER)
		label.add_theme_color_override(&"font_color", COLOR_COUNTER)
		_start_scale[slot] = SCALE_COUNTER_INITIAL
		_end_scale[slot] = SCALE_COUNTER_SETTLED
		holder.scale = Vector2(SCALE_COUNTER_INITIAL, SCALE_COUNTER_INITIAL)
		_vel_y[slot] = POP_VEL_Y_COUNTER
	elif shield_blocked:
		label.text = str(display_val)
		label.add_theme_font_size_override(&"font_size", FONT_SIZE_BLOCKED)
		label.add_theme_color_override(&"font_color", COLOR_BLOCKED)
		_start_scale[slot] = SCALE_NORMAL
		_end_scale[slot] = SCALE_NORMAL
		holder.scale = Vector2.ONE
		_vel_y[slot] = POP_VEL_Y_BLOCKED
	else:
		label.text = str(display_val)
		label.add_theme_font_size_override(&"font_size", FONT_SIZE_NORMAL)
		label.add_theme_color_override(&"font_color", COLOR_NORMAL)
		_start_scale[slot] = SCALE_NORMAL
		_end_scale[slot] = SCALE_NORMAL
		holder.scale = Vector2.ONE
		_vel_y[slot] = POP_VEL_Y_NORMAL

	var dir_sign: float = 1.0 if (_spawn_serial & 1) == 0 else -1.0
	_spawn_serial += 1
	_vel_x[slot] = dir_sign * _rng.randf_range(SCATTER_VEL_X_MIN, SCATTER_VEL_X_MAX)
	_elapsed[slot] = 0.0

	var jitter_x: float = _rng.randf_range(-SPAWN_JITTER_X, SPAWN_JITTER_X)
	holder.position = Vector2(world_pos.x + jitter_x, world_pos.y + SPAWN_OFFSET_Y)
	holder.modulate = Color.WHITE
	holder.visible = true


func tick_pool(dt: float) -> void:
	if dt <= 0.0 or _active_count <= 0:
		return

	for i: int in range(POOL_SIZE):
		if not _active[i]:
			continue

		var next_elapsed: float = _elapsed[i] + dt
		if next_elapsed >= LIFETIME - LIFETIME_EPSILON:
			_active[i] = false
			_elapsed[i] = LIFETIME
			_holders[i].visible = false
			_active_count -= 1
			continue

		_elapsed[i] = next_elapsed
		var holder: Node2D = _holders[i]
		var vx: float = _vel_x[i]
		var vy: float = _vel_y[i]
		holder.position.x += vx * dt
		holder.position.y += vy * dt
		_vel_x[i] = move_toward(vx, 0.0, HORIZONTAL_DRAG * dt)
		_vel_y[i] = vy + POP_DECEL_Y * dt

		var s0: float = _start_scale[i]
		var s1: float = _end_scale[i]
		if s0 != s1:
			var settle_t: float = clampf(next_elapsed / SCALE_SETTLE_DURATION, 0.0, 1.0)
			var inv_s: float = 1.0 - settle_t
			var eased_s: float = 1.0 - inv_s * inv_s
			var cur_s: float = lerpf(s0, s1, eased_s)
			holder.scale = Vector2(cur_s, cur_s)

		var life_ratio: float = next_elapsed / LIFETIME
		var alpha: float = clampf(1.0 - life_ratio * life_ratio, 0.0, 1.0)
		holder.modulate = Color(1.0, 1.0, 1.0, alpha)


func get_pool_size() -> int:
	return POOL_SIZE


func get_active_count() -> int:
	return _active_count


func _acquire_slot() -> int:
	var oldest_slot: int = _cursor
	var oldest_elapsed: float = -1.0

	for offset: int in range(POOL_SIZE):
		var idx: int = (_cursor + offset) % POOL_SIZE
		if not _active[idx]:
			_active[idx] = true
			_active_count += 1
			_cursor = (idx + 1) % POOL_SIZE
			return idx
		if _elapsed[idx] > oldest_elapsed:
			oldest_elapsed = _elapsed[idx]
			oldest_slot = idx

	_cursor = (oldest_slot + 1) % POOL_SIZE
	return oldest_slot


func _reset_active_slots() -> void:
	for i: int in range(POOL_SIZE):
		_active[i] = false
		_elapsed[i] = 0.0
		_holders[i].visible = false
	_active_count = 0
	_cursor = 0
