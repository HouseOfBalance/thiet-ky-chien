class_name HapticsJuiceManager
extends Node
## Manages mobile tactile haptics (strictly 20-35ms with 160ms anti-spam cooldown)
## and localized simulation hitstop time-dilation without touching Engine.time_scale.

const MIN_HAPTIC_MS: int = 20
const MAX_HAPTIC_MS: int = 35

const ORDER_MOVE_MS: int = 22
const ORDER_ATTACK_MS: int = 26
const CAVALRY_CHARGE_MS: int = 34
const COUNTER_HIT_MS: int = 20

const HAPTIC_COOLDOWN_SEC: float = 0.16
const COUNTER_HIT_COOLDOWN_SEC: float = 0.30

const NORMAL_SIM_TIME_SCALE: float = 1.0
const HITSTOP_SIM_TIME_SCALE: float = 0.78
const HITSTOP_DURATION_SEC: float = 0.045

const TIMER_EPSILON: float = 0.000001

@export var haptics_enabled: bool = true

var _haptic_cooldown_remaining: float = 0.0
var _counter_cooldown_remaining: float = 0.0
var _hitstop_remaining: float = 0.0
var _last_vibrate_ms: int = 0
var _vibrate_count: int = 0
var _is_mobile_os: bool = false


func _init() -> void:
	var os_name: String = OS.get_name()
	_is_mobile_os = (os_name == "Android" or os_name == "iOS")


func _ready() -> void:
	set_process(false)
	set_physics_process(false)


func setup() -> void:
	_haptic_cooldown_remaining = 0.0
	_counter_cooldown_remaining = 0.0
	_hitstop_remaining = 0.0
	_last_vibrate_ms = 0
	_vibrate_count = 0
	set_process(false)
	set_physics_process(false)


func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	if _haptic_cooldown_remaining > 0.0:
		_haptic_cooldown_remaining -= dt
		if _haptic_cooldown_remaining <= TIMER_EPSILON:
			_haptic_cooldown_remaining = 0.0
	if _counter_cooldown_remaining > 0.0:
		_counter_cooldown_remaining -= dt
		if _counter_cooldown_remaining <= TIMER_EPSILON:
			_counter_cooldown_remaining = 0.0
	if _hitstop_remaining > 0.0:
		_hitstop_remaining -= dt
		if _hitstop_remaining <= TIMER_EPSILON:
			_hitstop_remaining = 0.0


func get_sim_time_scale() -> float:
	if _hitstop_remaining > 0.0:
		return HITSTOP_SIM_TIME_SCALE
	return NORMAL_SIM_TIME_SCALE


func on_order_issued(is_attack: bool) -> void:
	var duration_ms: int = ORDER_ATTACK_MS if is_attack else ORDER_MOVE_MS
	_try_vibrate(duration_ms)


func on_cavalry_charge_hit() -> void:
	_hitstop_remaining = HITSTOP_DURATION_SEC
	_try_vibrate(CAVALRY_CHARGE_MS)


func on_counter_hit() -> void:
	if not haptics_enabled:
		return
	if _counter_cooldown_remaining > 0.0 or _haptic_cooldown_remaining > 0.0:
		return
	if _try_vibrate(COUNTER_HIT_MS):
		_counter_cooldown_remaining = COUNTER_HIT_COOLDOWN_SEC


func is_hitstop_active() -> bool:
	return _hitstop_remaining > 0.0


func get_last_vibrate_ms() -> int:
	return _last_vibrate_ms


func get_vibrate_count() -> int:
	return _vibrate_count


func _try_vibrate(duration_ms: int) -> bool:
	if not haptics_enabled:
		return false
	if _haptic_cooldown_remaining > 0.0:
		return false
	var clamped_ms: int = clampi(duration_ms, MIN_HAPTIC_MS, MAX_HAPTIC_MS)
	_haptic_cooldown_remaining = HAPTIC_COOLDOWN_SEC
	_last_vibrate_ms = clamped_ms
	_vibrate_count += 1
	if _is_mobile_os and DisplayServer.get_name() != "headless":
		Input.vibrate_handheld(clamped_ms)
	return true
