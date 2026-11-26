class_name ProjectilePool
extends Node2D

# Pre-allocated object pool (160 slots) for parabolic arrows, shadows, and wind streaks.
# Zero instantiate()/queue_free() during combat; zero PhysicsBody2D/Area2D nodes.

const POOL_CAPACITY: int = SimTypes.MAX_PROJECTILES
const TRAIL_POINTS: int = 4
const GROUND_FADE_DURATION: float = 1.25

const COLOR_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.25)
const COLOR_TRAIL_HEAD: Color = Color(1.0, 1.0, 1.0, 0.42)
const COLOR_TRAIL_TAIL: Color = Color(1.0, 1.0, 1.0, 0.0)
const COLOR_SHAFT_OUTLINE: Color = Color(0.22, 0.14, 0.08, 0.92)
const COLOR_SHAFT_WOOD: Color = Color(0.70, 0.49, 0.27, 1.0)
const COLOR_STEEL_DARK: Color = Color(0.36, 0.41, 0.48, 1.0)
const COLOR_STEEL_LIGHT: Color = Color(0.87, 0.92, 0.97, 1.0)
const COLOR_STEEL_MID: Color = Color(0.60, 0.66, 0.74, 1.0)
const COLOR_FLETCH_TOP: Color = Color(0.95, 0.94, 0.90, 1.0)
const COLOR_FLETCH_BOT: Color = Color(0.80, 0.83, 0.86, 1.0)
const COLOR_BIND_BLUE: Color = Color(0.24, 0.58, 0.98, 1.0)
const COLOR_BIND_RED: Color = Color(0.94, 0.30, 0.26, 1.0)


class _SharedResources extends RefCounted:
	var shadow_poly: PackedVector2Array = PackedVector2Array([
		Vector2(-6.0, 0.0), Vector2(-4.2, -1.5), Vector2(4.2, -1.5),
		Vector2(6.0, 0.0), Vector2(4.2, 1.5), Vector2(-4.2, 1.5),
	])
	var fletch_top: PackedVector2Array = PackedVector2Array([Vector2(-12.5, -2.9), Vector2(-8.2, -2.9), Vector2(-6.4, -0.6), Vector2(-10.6, -0.6)])
	var fletch_bot: PackedVector2Array = PackedVector2Array([Vector2(-12.5, 2.9), Vector2(-8.2, 2.9), Vector2(-6.4, 0.6), Vector2(-10.6, 0.6)])
	var head_base: PackedVector2Array = PackedVector2Array([Vector2(8.8, 0.0), Vector2(2.4, -3.0), Vector2(3.8, 0.0), Vector2(2.4, 3.0)])
	var head_top: PackedVector2Array = PackedVector2Array([Vector2(8.6, 0.0), Vector2(2.8, -2.4), Vector2(4.0, 0.0)])
	var head_bot: PackedVector2Array = PackedVector2Array([Vector2(8.6, 0.0), Vector2(4.0, 0.0), Vector2(2.8, 2.4)])
	var trail_curve: Curve = Curve.new()
	var trail_gradient: Gradient = Gradient.new()

	func _init() -> void:
		trail_curve.add_point(Vector2(0.0, 0.2))
		trail_curve.add_point(Vector2(1.0, 1.0))
		trail_gradient.set_color(0, COLOR_TRAIL_TAIL)
		trail_gradient.set_color(1, COLOR_TRAIL_HEAD)


class _ArrowShadow extends Node2D:
	var shared: _SharedResources = null

	func _draw() -> void:
		if shared != null:
			draw_colored_polygon(shared.shadow_poly, COLOR_SHADOW)


class _ArrowBody extends Node2D:
	var shared: _SharedResources = null
	var _team: int = SimTypes.Team.BLUE

	func set_team(p_team: int) -> void:
		if _team != p_team:
			_team = p_team
			queue_redraw()

	func _draw() -> void:
		if shared == null:
			return
		draw_colored_polygon(shared.fletch_top, COLOR_FLETCH_TOP)
		draw_colored_polygon(shared.fletch_bot, COLOR_FLETCH_BOT)
		draw_line(Vector2(-11.0, 0.0), Vector2(3.6, 0.0), COLOR_SHAFT_OUTLINE, 2.8)
		draw_line(Vector2(-10.8, 0.0), Vector2(3.6, 0.0), COLOR_SHAFT_WOOD, 1.6)
		var bind_col: Color = COLOR_BIND_BLUE if _team == SimTypes.Team.BLUE else COLOR_BIND_RED
		draw_line(Vector2(-6.6, 0.0), Vector2(-4.8, 0.0), bind_col, 2.2)
		draw_colored_polygon(shared.head_base, COLOR_STEEL_DARK)
		draw_colored_polygon(shared.head_top, COLOR_STEEL_LIGHT)
		draw_colored_polygon(shared.head_bot, COLOR_STEEL_MID)


class _ArrowSlot extends RefCounted:
	var root: Node2D = Node2D.new()
	var shadow: _ArrowShadow = _ArrowShadow.new()
	var trail: Line2D = Line2D.new()
	var body: _ArrowBody = _ArrowBody.new()

	var was_active: bool = false
	var was_stuck: bool = false
	var last_flight_elapsed: float = -1.0
	var last_start_pos: Vector2 = Vector2.ZERO
	var prev_screen_pos: Vector2 = Vector2.ZERO
	var current_angle: float = 0.0
	var stuck_angle: float = 0.0
	var trail_world: PackedVector2Array = PackedVector2Array()

	func _init(p_shared: _SharedResources) -> void:
		root.visible = false
		shadow.shared = p_shared
		body.shared = p_shared
		trail.width = 1.8
		trail.width_curve = p_shared.trail_curve
		trail.gradient = p_shared.trail_gradient
		trail.default_color = COLOR_TRAIL_HEAD
		trail_world.resize(TRAIL_POINTS)
		for k: int in range(TRAIL_POINTS):
			trail.add_point(Vector2.ZERO)
			trail_world[k] = Vector2.ZERO
		root.add_child(shadow)
		root.add_child(trail)
		root.add_child(body)

	func reset() -> void:
		root.visible = false
		root.modulate.a = 1.0
		trail.visible = false
		was_active = false
		was_stuck = false
		last_flight_elapsed = -1.0
		last_start_pos = Vector2.ZERO
		prev_screen_pos = Vector2.ZERO
		current_angle = 0.0
		stuck_angle = 0.0


var _world: SimulationWorld = null
var _slots: Array[_ArrowSlot] = []
var _active_visual_count: int = 0
var _shared: _SharedResources = null


func setup(p_world: SimulationWorld) -> void:
	_world = p_world
	_active_visual_count = 0
	if _shared == null:
		_shared = _SharedResources.new()
	if _slots.is_empty():
		_slots.resize(POOL_CAPACITY)
		for i: int in range(POOL_CAPACITY):
			var slot: _ArrowSlot = _ArrowSlot.new(_shared)
			_slots[i] = slot
			add_child(slot.root)
	else:
		for i: int in range(_slots.size()):
			_slots[i].reset()


func sync_projectiles(interp_alpha: float, dt: float) -> void:
	if _world == null or _world.projectile_sim == null or _slots.is_empty():
		_active_visual_count = 0
		return
	var alpha: float = clampf(interp_alpha, 0.0, 1.0)
	var proj_list: Array[SimTypes.ProjectileState] = _world.projectile_sim.projectiles
	var limit: int = mini(proj_list.size(), _slots.size())
	var active_count: int = 0
	for i: int in range(limit):
		var slot: _ArrowSlot = _slots[i]
		var proj: SimTypes.ProjectileState = proj_list[i]
		if not proj.active:
			if slot.was_active:
				slot.reset()
			continue
		active_count += 1
		_sync_slot(slot, proj, alpha, dt)
	for i: int in range(limit, _slots.size()):
		if _slots[i].was_active:
			_slots[i].reset()
	_active_visual_count = active_count


func get_pool_size() -> int:
	return _slots.size() if not _slots.is_empty() else POOL_CAPACITY


func get_active_visual_count() -> int:
	return _active_visual_count


func _sync_slot(slot: _ArrowSlot, proj: SimTypes.ProjectileState, alpha: float, dt: float) -> void:
	var is_new_spawn: bool = (
		not slot.was_active
		or (slot.was_stuck and not proj.stuck_in_ground)
		or proj.flight_elapsed < slot.last_flight_elapsed - 0.001
		or slot.last_start_pos.distance_squared_to(proj.start_pos) > 4.0
	)
	var ground_pos: Vector2 = proj.prev_pos.lerp(proj.pos, alpha)
	slot.root.visible = true
	slot.root.position = ground_pos
	slot.body.set_team(proj.team)
	if proj.dir_2d.length_squared() > 0.001:
		slot.shadow.rotation = proj.dir_2d.angle()

	if proj.stuck_in_ground:
		slot.trail.visible = false
		slot.body.position = Vector2.ZERO
		slot.shadow.scale = Vector2.ONE
		if not slot.was_stuck or is_new_spawn:
			if not is_new_spawn:
				var impact_delta: Vector2 = ground_pos - slot.prev_screen_pos
				if impact_delta.length_squared() > 0.25:
					slot.current_angle = lerp_angle(slot.current_angle, impact_delta.angle(), 0.75)
			else:
				slot.current_angle = _compute_ballistic_angle(proj, true)
			slot.stuck_angle = slot.current_angle
			slot.was_stuck = true
		slot.body.rotation = slot.stuck_angle
		slot.root.modulate.a = clampf(proj.ground_timer / GROUND_FADE_DURATION, 0.0, 1.0)
	else:
		var visual_z: float = maxf(proj.height_z, 0.0)
		var current_screen_pos: Vector2 = ground_pos + Vector2(0.0, -visual_z)
		slot.body.position = Vector2(0.0, -visual_z)
		slot.root.modulate.a = 1.0
		var shadow_s: float = clampf(1.0 - visual_z * 0.003, 0.65, 1.0)
		slot.shadow.scale = Vector2(shadow_s, shadow_s)

		if is_new_spawn:
			var launch_delta: Vector2 = current_screen_pos - proj.start_pos
			if launch_delta.length_squared() > 0.25 and proj.start_pos.distance_squared_to(ground_pos) < 3600.0:
				slot.current_angle = launch_delta.angle()
			else:
				slot.current_angle = _compute_ballistic_angle(proj, false)
			slot.prev_screen_pos = current_screen_pos
			for k: int in range(TRAIL_POINTS):
				slot.trail_world[k] = current_screen_pos
		else:
			var screen_delta: Vector2 = current_screen_pos - slot.prev_screen_pos
			if screen_delta.length_squared() > 0.04:
				var blend: float = 1.0 if dt <= 0.0 else clampf(dt * 30.0, 0.35, 1.0)
				slot.current_angle = lerp_angle(slot.current_angle, screen_delta.angle(), blend)
				slot.prev_screen_pos = current_screen_pos
			if current_screen_pos.distance_squared_to(slot.trail_world[TRAIL_POINTS - 2]) >= 2.25:
				for k: int in range(TRAIL_POINTS - 1):
					slot.trail_world[k] = slot.trail_world[k + 1]
			slot.trail_world[TRAIL_POINTS - 1] = current_screen_pos

		slot.body.rotation = slot.current_angle
		for k: int in range(TRAIL_POINTS):
			slot.trail.set_point_position(k, slot.trail_world[k] - ground_pos)
		slot.trail.visible = true
		slot.was_stuck = false

	slot.was_active = true
	slot.last_flight_elapsed = proj.flight_elapsed
	slot.last_start_pos = proj.start_pos


func _compute_ballistic_angle(proj: SimTypes.ProjectileState, at_impact: bool) -> float:
	var span: Vector2 = proj.target_pos - proj.start_pos
	if span.length_squared() < 1.0:
		span = proj.dir_2d * 160.0
	var dz_sign: float = 4.0 if at_impact else -4.0
	return (span + Vector2(0.0, dz_sign * maxf(proj.arc_peak, 32.0))).angle()
